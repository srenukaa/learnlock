import json

from openai import AsyncOpenAI

from app.core.config import Settings, settings as default_settings
from app.models.schemas import Question, TopicRequest

QUESTION_BATCH_SCHEMA = {
    "type": "object",
    "properties": {
        "questions": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "topic": {"type": "string"},
                    "difficulty": {
                        "type": "string",
                        "enum": ["beginner", "intermediate", "advanced"],
                    },
                    "question": {"type": "string"},
                    "choices": {
                        "type": "array",
                        "items": {"type": "string"},
                        "minItems": 3,
                        "maxItems": 5,
                    },
                    "correct_answer_index": {"type": "integer"},
                    "explanation": {"type": "string"},
                },
                "required": [
                    "topic",
                    "difficulty",
                    "question",
                    "choices",
                    "correct_answer_index",
                    "explanation",
                ],
                "additionalProperties": False,
            },
        }
    },
    "required": ["questions"],
    "additionalProperties": False,
}

SYSTEM_PROMPT = (
    "You are an expert quiz creator for a learning app that reduces screen time. "
    "Generate diverse, NON-REPETITIVE multiple-choice questions.\n"
    "STRICT RULES:\n"
    "- Every question in the batch must be UNIQUE — no duplicates or paraphrases\n"
    "- VARY the format every time: mix stems like 'Which...?', 'Why does...?', "
    "'In which scenario...?', 'Identify...', 'What happens if...?', "
    "'Choose the best...', 'How would you...?', 'Fill in the blank: ___', "
    "'Scenario: ... What should you do?', 'Compare...', 'True or False (as MCQ)'\n"
    "- Mix types: factual recall, conceptual, application, scenario-based, cause-effect, example-based\n"
    "- Each question: exactly one unambiguously correct answer, 3-5 plausible distinct choices, "
    "and a concise 1-2 sentence 'Aha! Trick' explanation that teaches why\n"
    "- Match difficulty: beginner=basic recall, intermediate=applied understanding, advanced=nuanced analysis\n"
    "- Use the requested topic name verbatim\n"
    "- Choices must be distinct, plausible, not trivially eliminable"
)


class AIProvider:
    def __init__(self, settings: Settings | None = None):
        self._settings = settings or default_settings
        self._client: AsyncOpenAI | None = None

    @property
    def _openai(self) -> AsyncOpenAI:
        if self._client is None:
            self._client = AsyncOpenAI(
                api_key=self._settings.ai_api_key,
                base_url=self._settings.ai_base_url,
            )
        return self._client

    async def generate_questions(
        self, topics: list[TopicRequest], count: int
    ) -> list[Question]:
        topic_line = "; ".join(f"{t.name} ({t.difficulty})" for t in topics)
        completion = await self._openai.chat.completions.create(
            model=self._settings.ai_model,
            messages=[
                {"role": "system", "content": SYSTEM_PROMPT},
                {
                    "role": "user",
                    "content": f"Generate {count} quiz questions about: {topic_line}",
                },
            ],
            response_format={
                "type": "json_schema",
                "json_schema": {
                    "name": "question_batch",
                    "strict": True,
                    "schema": QUESTION_BATCH_SCHEMA,
                },
            },
            temperature=0.8,
        )
        payload = json.loads(completion.choices[0].message.content or "{}")
        return [Question.model_validate(item) for item in payload.get("questions", [])]
