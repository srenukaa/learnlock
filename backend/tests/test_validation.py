import pytest

from app.models.schemas import Question
from app.services.validation import filter_valid, rejection_reason


def make_question(**overrides) -> Question:
    base = dict(
        topic="History",
        difficulty="beginner",
        question="Who was the first US president?",
        choices=["Washington", "Adams", "Jefferson"],
        correct_answer_index=0,
        explanation="George Washington was the first president.",
    )
    base.update(overrides)
    return Question(**base)


def test_valid_question_passes():
    assert rejection_reason(make_question()) is None


@pytest.mark.parametrize(
    "override, reason",
    [
        ({"topic": "  "}, "missing_topic"),
        ({"question": ""}, "missing_question"),
        ({"explanation": " "}, "missing_explanation"),
        ({"choices": ["a", "b"]}, "too_few_choices"),
        ({"choices": ["a", "b", "c", "d", "e", "f"]}, "too_many_choices"),
        ({"choices": ["a", " ", "c"]}, "empty_choice"),
        ({"choices": ["Rome", "rome", "Paris"]}, "duplicate_choices"),
        ({"correct_answer_index": 3}, "correct_answer_out_of_range"),
        ({"correct_answer_index": -1}, "correct_answer_out_of_range"),
        ({"difficulty": "expert"}, "bad_difficulty"),
    ],
)
def test_rejection_rules(override, reason):
    assert rejection_reason(make_question(**override)) == reason


def test_filter_valid_splits_lists():
    good = make_question()
    bad = make_question(question="", choices=["x", "y", "z"])
    valid, rejected = filter_valid([good, bad])
    assert valid == [good]
    assert len(rejected) == 1
    assert rejected[0][1] == "missing_question"
