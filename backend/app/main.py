# backend/app/main.py
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse

from api import api_router
from config import settings
from core.exception_handlers import register_exception_handlers
from redis_client import redis_client

STATIC_DIR = Path(__file__).parent / "static"


@asynccontextmanager
async def lifespan(app: FastAPI):
    await redis_client.connect()
    yield
    await redis_client.disconnect()


app = FastAPI(
    title="Oasis API",
    version="1.0.0",
    root_path="/api/v1",
    lifespan=lifespan
)

register_exception_handlers(app)

allow_credentials = "*" not in settings.CORS_ORIGINS
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.CORS_ORIGINS,
    allow_credentials=allow_credentials,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(api_router)


@app.get("/health", include_in_schema=False)
async def health_check():
    return {"status": "ok"}


@app.get("/mvp", include_in_schema=False)
async def mvp_page():
    return FileResponse(STATIC_DIR / "mvp.html")
