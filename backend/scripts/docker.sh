#!/bin/bash
set -e
uv run alembic upgrade head
cd app
exec uv run gunicorn main:app --workers 1 --worker-class uvicorn.workers.UvicornWorker --bind="0.0.0.0:${PORT:-8000}" --access-logfile - --log-level info --timeout 120
