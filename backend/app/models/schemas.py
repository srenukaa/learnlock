from typing import Literal

from pydantic import BaseModel, Field

Difficulty = Literal["beginner", "intermediate", "advanced"]

VALID_DIFFICULTIES = ("beginner", "intermediate", "advanced")


class TopicRequest(BaseModel):
    name: str
    difficulty: Difficulty = "beginner"


class GenerateRequest(BaseModel):
    topics: list[TopicRequest] = Field(min_length=1)
    count: int = 30


class Question(BaseModel):
    topic: str
    difficulty: str = "beginner"
    question: str
    choices: list[str]
    correct_answer_index: int
    explanation: str


class JobCreated(BaseModel):
    job_id: str
    status: str = "pending"


class JobProgress(BaseModel):
    validated: int
    requested: int


class JobStatus(BaseModel):
    job_id: str
    status: Literal["pending", "running", "done", "failed"]
    progress: JobProgress | None = None
    questions: list[Question] | None = None
    error: str | None = None
