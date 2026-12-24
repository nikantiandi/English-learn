from __future__ import annotations

from pathlib import Path

import uvicorn

from server.app import create_app, load_dotenv_file
from server.config import CloudSettings


def main() -> None:
    root = Path(__file__).resolve().parent
    load_dotenv_file(root / ".env")
    settings = CloudSettings.from_env()
    app = create_app(settings)
    uvicorn.run(
        app,
        host=settings.host,
        port=settings.port,
        log_level="info",
    )


if __name__ == "__main__":
    main()
