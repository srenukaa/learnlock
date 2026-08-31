import asyncio

from fastapi.testclient import TestClient

from app.main import app
from app.models.schemas import Question, TopicRequest
from app.services.generation import GenerationJob, JobStore, _run_job

client = TestClient(app)


class FakeProvider:
    def __init__(self):
        self.calls = 0

    async def generate_questions(self, topics, count):
        base = self.calls * 1000
        self.calls += 1
        return [
            Question(
                topic=topics[0].name,
                difficulty=topics[0].difficulty,
                question=f"Q{base + i} about {topics[0].name}?",
                choices=["a", "b", "c"],
                correct_answer_index=0,
                explanation="Because.",
            )
            for i in range(count)
        ]


class DuplicateSpewingProvider:
    async def generate_questions(self, topics, count):
        return [
            Question(
                topic=topics[0].name,
                question="Always the same question?",
                choices=["a", "b", "c"],
                correct_answer_index=0,
                explanation="Because.",
            )
        ]


class InvalidThenValidProvider:
    def __init__(self):
        self.calls = 0

    async def generate_questions(self, topics, count):
        i = self.calls
        self.calls += 1
        return [
            Question(
                topic=topics[0].name,
                question=f"Valid question {i}?",
                choices=["a", "b", "c"],
                correct_answer_index=0,
                explanation="Because.",
            ),
            Question(
                topic=topics[0].name,
                question=f"No explanation {i}?",
                choices=["a", "b", "c"],
                correct_answer_index=0,
                explanation="",
            ),
            Question(
                topic=topics[0].name,
                question=f"Dup choices {i}?",
                choices=["same", "same", "c"],
                correct_answer_index=0,
                explanation="Because.",
            ),
        ]


class StubStore:
    def __init__(self):
        self.last_requested = None

    def create(self, requested: int) -> GenerationJob:
        self.last_requested = requested
        return GenerationJob("stub-job", requested)

    def launch(self, job, topics, provider=None) -> None:
        pass

    def get(self, job_id: str) -> GenerationJob | None:
        return None


def test_generate_returns_202_with_job_id(monkeypatch):
    stub = StubStore()
    monkeypatch.setattr("app.api.routes.job_store", stub)
    res = client.post(
        "/v1/questions/generate",
        json={"topics": [{"name": "History", "difficulty": "beginner"}], "count": 30},
    )
    assert res.status_code == 202
    body = res.json()
    assert body["job_id"]
    assert body["status"] == "pending"


def test_generate_clamps_count(monkeypatch):
    stub = StubStore()
    monkeypatch.setattr("app.api.routes.job_store", stub)
    client.post(
        "/v1/questions/generate",
        json={"topics": [{"name": "Math"}], "count": 500},
    )
    assert stub.last_requested == 50


def test_job_not_found():
    assert client.get("/v1/jobs/nope").status_code == 404


def test_job_completes_with_valid_questions_only():
    store = JobStore()
    job = store.create(10)
    asyncio.run(
        _run_job(
            job,
            [TopicRequest(name="Science", difficulty="beginner")],
            InvalidThenValidProvider(),
        )
    )
    assert job.status == "done"
    assert job.requested == 10
    assert len(job.questions) == 10
    assert all(q.explanation for q in job.questions)
    assert all(
        len(set(c.lower() for c in q.choices)) == len(q.choices) for q in job.questions
    )


def test_job_batches_and_dedupes():
    store = JobStore()
    job = store.create(25)
    asyncio.run(_run_job(job, [TopicRequest(name="Math")], FakeProvider()))
    assert job.status == "done"
    assert len(job.questions) == 25
    assert len({q.question for q in job.questions}) == 25


def test_job_terminates_when_provider_stalls():
    store = JobStore()
    job = store.create(25)
    asyncio.run(
        _run_job(job, [TopicRequest(name="Math")], DuplicateSpewingProvider())
    )
    assert job.status == "done"
    assert len(job.questions) == 1
