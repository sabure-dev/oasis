import logging

from fastapi import HTTPException, Request, status

from redis_client import redis_client

logger = logging.getLogger(__name__)


def _client_ip(request: Request) -> str:
    forwarded = request.headers.get("x-forwarded-for")
    if forwarded:
        return forwarded.split(",")[0].strip()
    if request.client and request.client.host:
        return request.client.host
    return "unknown"


def rate_limit(scope: str, limit: int, window_seconds: int):
    """Lightweight Redis sliding-window rate limiter dependency.

    Fails open if Redis is temporarily unavailable so transient cache restarts
    never take down user requests.
    """
    async def _dependency(request: Request) -> None:
        key = f"rl:{scope}:{_client_ip(request)}"
        try:
            count = await redis_client.incr(key)
            if count == 1:
                await redis_client.expire(key, window_seconds)
            if count > limit:
                raise HTTPException(
                    status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                    detail="Too many requests. Please wait a moment and try again.",
                )
        except HTTPException:
            raise
        except Exception as exc:
            logger.debug("Rate limit skipped for %s: %s", key, exc)

    return _dependency
