from app.models.schemas import VALID_DIFFICULTIES, Question

Rejection = tuple[Question, str]


def rejection_reason(q: Question) -> str | None:
    if not q.topic.strip():
        return "missing_topic"
    if not q.question.strip():
        return "missing_question"
    if not q.explanation.strip():
        return "missing_explanation"
    if len(q.choices) < 3:
        return "too_few_choices"
    if len(q.choices) > 5:
        return "too_many_choices"
    cleaned = [c.strip() for c in q.choices]
    if any(not c for c in cleaned):
        return "empty_choice"
    lowered = [c.lower() for c in cleaned]
    if len(set(lowered)) != len(lowered):
        return "duplicate_choices"
    if not 0 <= q.correct_answer_index < len(q.choices):
        return "correct_answer_out_of_range"
    if q.difficulty not in VALID_DIFFICULTIES:
        return "bad_difficulty"
    return None


def filter_valid(questions: list[Question]) -> tuple[list[Question], list[Rejection]]:
    valid: list[Question] = []
    rejected: list[Rejection] = []
    for q in questions:
        reason = rejection_reason(q)
        if reason is None:
            valid.append(q)
        else:
            rejected.append((q, reason))
    return valid, rejected
