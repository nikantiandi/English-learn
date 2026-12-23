from __future__ import annotations

import sys
from pathlib import Path

import uvicorn

from server.app import create_app, load_dotenv_file
from server.config import CloudSettings


def main() -> None:
    root = Path(__file__).resolve().parent
    load_dotenv_file(root / ".env")
    settings = CloudSettings.from_env()
    if not settings.token:
        print(
            "ERROR: ENGLISH_LEARN_CLOUD_TOKEN is not set. "
            "Configure it in .env or environment variables before starting.",
            file=sys.stderr,
        )
        sys.exit(1)
    app = create_app(settings)
    uvicorn.run(
        app,
        host=settings.host,
        port=settings.port,
        log_level="info",
    )


if __name__ == "__main__":
    main()
