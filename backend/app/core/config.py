import os
from dataclasses import dataclass
from pathlib import Path

# Auto-load backend/.env if present (so `AI_API_KEY=...` in .env works without manual $env:)
try:
    from dotenv import load_dotenv

    load_dotenv(Path(__file__).resolve().parents[2] / ".env", override=False)
    # also support OPENAI_API_KEY -> AI_API_KEY alias
    if not os.environ.get("AI_API_KEY") and os.environ.get("OPENAI_API_KEY"):
        os.environ["AI_API_KEY"] = os.environ["OPENAI_API_KEY"]
except ImportError:
    pass


@dataclass(frozen=True)
class Settings:
    """All secrets/config come from the environment. Never hardcode keys."""

    ai_api_key: str = os.environ.get("AI_API_KEY", "")
    ai_base_url: str = os.environ.get("AI_BASE_URL", "https://api.openai.com/v1")
    ai_model: str = os.environ.get("AI_MODEL", "gpt-4o-mini")

    min_batch_size: int = 10
    max_batch_size: int = 50


settings = Settings()
