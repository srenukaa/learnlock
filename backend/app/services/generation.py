import asyncio
import logging
import uuid

from app.models.schemas import Question, TopicRequest
from app.services.ai_provider import AIProvider
from app.services.validation import filter_valid

logger = logging.getLogger("learnlock")
BATCH_SIZE = 10
MAX_STALLED_BATCHES = 3


class GenerationJob:
    def __init__(self, job_id: str, requested: int):
        self.job_id = job_id
        self.requested = requested
        self.status = "pending"
        self.questions: list[Question] = []
        self.error: str | None = None

    @property
    def validated(self) -> int:
        return len(self.questions)


class JobStore:
    def __init__(self) -> None:
        self._jobs: dict[str, GenerationJob] = {}

    def create(self, requested: int) -> GenerationJob:
        job = GenerationJob(str(uuid.uuid4()), requested)
        self._jobs[job.job_id] = job
        return job

    def launch(
        self,
        job: GenerationJob,
        topics: list[TopicRequest],
        provider: AIProvider | None = None,
    ) -> None:
        asyncio.create_task(_run_job(job, topics, provider or AIProvider()))

    def get(self, job_id: str) -> GenerationJob | None:
        return self._jobs.get(job_id)


job_store = JobStore()


async def _run_job(
    job: GenerationJob, topics: list[TopicRequest], provider: AIProvider
) -> None:
    topic_str = ", ".join(f"{t.name}({t.difficulty})" for t in topics)
    logger.info(f"Job {job.job_id} started — requested={job.requested}, topics=[{topic_str}]")
    job.status = "running"
    try:
        seen: set[str] = set()
        stalled = 0
        batch_idx = 0
        while len(job.questions) < job.requested and stalled < MAX_STALLED_BATCHES:
            batch_idx += 1
            batch_n = min(BATCH_SIZE, job.requested - len(job.questions))
            logger.info(f"  Job {job.job_id} batch {batch_idx}: requesting {batch_n} from AI")
            raw = await provider.generate_questions(topics, batch_n)
            if not raw:
                logger.warning(f"  Job {job.job_id} batch {batch_idx}: AI returned 0 questions — stopping")
                break
            valid, rejected = filter_valid(raw)
            logger.info(
                f"  Job {job.job_id} batch {batch_idx}: AI returned {len(raw)}, "
                f"valid={len(valid)}, rejected={len(rejected)} (total {len(job.questions)}/{job.requested})"
            )
            if rejected:
                for _, reason in rejected[:3]:
                    logger.info(f"    rejected: {reason}")
            added = 0
            for q in valid:
                key = q.question.strip().lower()
                if key not in seen:
                    seen.add(key)
                    job.questions.append(q)
                    added += 1
            stalled = 0 if added else stalled + 1
            if stalled:
                logger.warning(f"  Job {job.job_id} stalled batch {batch_idx} (no new) — {stalled}/{MAX_STALLED_BATCHES}")
        job.status = "done"
        logger.info(f"Job {job.job_id} done — {len(job.questions)}/{job.requested} questions ready (stalled={stalled})")
    except Exception as exc:  # noqa: BLE001 - report any failure to the client
        logger.error(f"Job {job.job_id} failed: {exc}", exc_info=True)
        job.status = "failed"
        job.error = str(exc)
