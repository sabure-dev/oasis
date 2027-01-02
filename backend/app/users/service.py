import json
import secrets
from datetime import timedelta
from urllib.parse import urlencode

import aiohttp
from fastapi import BackgroundTasks
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from config import settings
from core.email import is_email_configured, send_email
from core.exceptions import (
    InvalidCredentials,
    InvalidToken,
    UserAlreadyExists,
    UserNotFound,
)
from core.security import verify_password, create_token, decode_token, hash_password
from redis_client import redis_client
from users.models import User
from users.repository import UserRepository
from users.schemas import TokenResponse


def _generate_otp_code(length: int = 6) -> str:
    return "".join(str(secrets.randbelow(10)) for _ in range(length))


class UserService:
    def __init__(self, db: AsyncSession):
        self.db = db
        self.repository = UserRepository()

    async def register(self, username: str, email: str, password: str,
                       background_tasks: BackgroundTasks) -> TokenResponse:
        existing_email = await self.repository.get_by_email(self.db, email)
        if existing_email:
            raise UserAlreadyExists("User with this email already exists")

        existing_username = await self.repository.get_by_username(self.db, username)
        if existing_username:
            raise UserAlreadyExists("User with this username already exists")

        try:
            user = await self.repository.create(
                self.db,
                username,
                email,
                password,
                ext_password_encrypted=None,
            )
        except IntegrityError:
            await self.db.rollback()
            raise UserAlreadyExists("User with this email or username already exists")

        await self._send_verification_code(user, background_tasks)
        return self._generate_tokens(user.id)

    async def login(self, email: str, password: str) -> TokenResponse:
        user = await self.repository.get_by_email(self.db, email)

        if not user or not verify_password(password, user.hashed_password):
            raise InvalidCredentials()

        if not user.is_active:
            raise InvalidCredentials("User is inactive")

        return self._generate_tokens(user.id)

    async def refresh_tokens(self, refresh_token: str) -> TokenResponse:
        payload = decode_token(refresh_token)
        if not payload or payload.get("type") != "refresh":
            raise InvalidToken("Invalid refresh token")

        raw_user_id = payload.get("sub")
        try:
            user_id = int(raw_user_id)
        except (TypeError, ValueError):
            raise InvalidToken("Invalid token payload")

        user = await self.repository.get_by_id(self.db, user_id)
        if not user:
            raise InvalidToken("User not found")

        if not user.is_active:
            raise InvalidCredentials("User is inactive")

        access_token = create_token(
            data={"sub": str(user_id)},
            expires_delta=timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES),
            token_type="access",
        )

        return TokenResponse(
            access_token=access_token,
            refresh_token=refresh_token,
        )

    async def logout(self, user_id: int):
        # Stateless JWT logout; hook for future token revocation list in Redis.
        return None

    async def delete_account(self, user_id: int) -> None:
        from sqlalchemy import delete
        from music.models import Playlist, UserSyncState

        user = await self.repository.get_by_id(self.db, user_id)
        if not user:
            raise UserNotFound("User not found")
        # Explicitly clear child rows so deletion works even on DBs without CASCADE.
        await self.db.execute(delete(Playlist).where(Playlist.user_id == user_id))
        await self.db.execute(delete(UserSyncState).where(UserSyncState.user_id == user_id))
        await self.db.delete(user)
        await self.db.commit()

    async def request_verification(self, user_id: int, background_tasks: BackgroundTasks):
        user = await self.repository.get_by_id(self.db, user_id)
        if not user:
            raise UserNotFound("User not found")

        if user.is_verified:
            raise ValueError("User already verified")

        await self._send_verification_code(user, background_tasks)
        return {"message": "Verification code sent"}

    async def _send_verification_code(self, user: User, background_tasks: BackgroundTasks):
        code = _generate_otp_code()
        await redis_client.set(f"verification:{user.id}", code, ex=600)

        subject = "Oasis App Verification Code"
        body = f"Hello {user.username},\n\nYour verification code is: {code}\n\nThis code expires in 10 minutes."

        if not settings.SMTP_USER or not settings.SMTP_PASSWORD:
            print(f"[DEV] Verification code for {user.email}: {code}")

        background_tasks.add_task(send_email, user.email, subject, body)

    async def verify_email(self, user_id: int, code: str):
        cached_code = await redis_client.get(f"verification:{user_id}")

        if not cached_code:
            raise InvalidCredentials("Verification code expired")

        if not secrets.compare_digest(cached_code, code):
            raise InvalidCredentials("Invalid verification code")

        user = await self.repository.get_by_id(self.db, user_id)
        if not user:
            raise UserNotFound("User not found")

        user.is_verified = True
        await self.db.commit()
        await self.db.refresh(user)

        await redis_client.delete(f"verification:{user_id}")
        return {"message": "Email verified successfully"}

    async def forgot_password(self, email: str, background_tasks: BackgroundTasks):
        user = await self.repository.get_by_email(self.db, email)
        if user:
            code = _generate_otp_code()
            await redis_client.set(f"reset:{email}", code, ex=600)

            subject = "Reset Your Password"
            body = (
                f"Hello {user.username},\n\n"
                f"Your password reset code is: {code}\n\n"
                f"If you did not request this, please ignore this email."
            )

            if not settings.SMTP_USER or not settings.SMTP_PASSWORD:
                print(f"[DEV] Password reset code for {email}: {code}")

            background_tasks.add_task(send_email, email, subject, body)

        return {"message": "If an account with this email exists, a reset code has been sent"}

    async def reset_password(self, email: str, code: str, new_password: str):
        if len(new_password) < 6:
            raise ValueError("Password must be at least 6 characters")

        cached_code = await redis_client.get(f"reset:{email}")

        if not cached_code:
            raise InvalidCredentials("Reset code expired or invalid")

        if not secrets.compare_digest(cached_code, code):
            raise InvalidCredentials("Invalid reset code")

        user = await self.repository.get_by_email(self.db, email)
        if not user:
            raise InvalidCredentials("Invalid reset code")

        user.hashed_password = hash_password(new_password)
        await self.db.commit()
        await redis_client.delete(f"reset:{email}")

        return {"message": "Password updated successfully"}

    def _generate_tokens(self, user_id: int) -> TokenResponse:
        access_token = create_token(
            data={"sub": str(user_id)},
            expires_delta=timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES),
            token_type="access",
        )

        refresh_token = create_token(
            data={"sub": str(user_id)},
            expires_delta=timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS),
            token_type="refresh",
        )

        return TokenResponse(
            access_token=access_token,
            refresh_token=refresh_token,
        )

    # --- Modern Passwordless & OAuth Flows ---

    @staticmethod
    def get_auth_providers() -> dict:
        return {
            "google": bool(settings.GOOGLE_CLIENT_ID and settings.GOOGLE_CLIENT_SECRET),
            "github": bool(settings.GITHUB_CLIENT_ID and settings.GITHUB_CLIENT_SECRET),
            "magic_link": True,
            "qr": True,
            "smtp_configured": is_email_configured(),
        }

    async def _find_or_create_verified_user(self, email: str, preferred_username: str = "") -> User:
        clean_email = email.strip().lower()
        existing = await self.repository.get_by_email(self.db, clean_email)
        if existing:
            if not existing.is_active:
                raise InvalidCredentials("User is inactive")
            if not existing.is_verified:
                existing.is_verified = True
                await self.db.commit()
                await self.db.refresh(existing)
            return existing

        base = (preferred_username or clean_email.split("@", 1)[0]).strip()
        sanitized = "".join(ch for ch in base if ch.isalnum() or ch in "_-")[:40]
        if len(sanitized) < 3:
            sanitized = f"oasis_{secrets.token_hex(3)}"
        candidate = sanitized
        suffix = 1
        while await self.repository.get_by_username(self.db, candidate):
            suffix += 1
            candidate = f"{sanitized[:38]}_{suffix}"

        random_pw = secrets.token_urlsafe(32)
        user = await self.repository.create(
            self.db,
            username=candidate,
            email=clean_email,
            password=random_pw,
            ext_password_encrypted=None,
        )
        user.is_verified = True
        await self.db.commit()
        await self.db.refresh(user)
        return user

    async def request_magic_link(
        self,
        email: str,
        background_tasks: BackgroundTasks,
        mobile: bool = False,
    ) -> dict:
        clean_email = email.strip().lower()
        token = secrets.token_urlsafe(32)
        await redis_client.set(f"magic_link:{token}", clean_email, ex=900)
        if mobile:
            link = (
                f"{settings.BACKEND_PUBLIC_URL.rstrip('/')}"
                f"/api/v1/auth/magic-link/open?token={token}"
            )
        else:
            base_url = settings.FRONTEND_URL.rstrip("/")
            link = f"{base_url}/#magic_token={token}"

        smtp_ready = is_email_configured()
        if smtp_ready:
            subject = "Your Oasis sign-in link"
            body = (
                f"Click the link below to sign in to Oasis (expires in 15 minutes):\n\n"
                f"{link}\n\n"
                f"If you didn't request this, you can safely ignore this email."
            )
            background_tasks.add_task(send_email, clean_email, subject, body)
            return {"message": "Sign-in link sent to your email"}

        print(f"[DEV] Magic sign-in link for {clean_email}: {link}")
        return {
            "message": "Dev mode: SMTP is not configured, use the generated link below",
            "dev_token": token,
            "dev_link": link,
        }

    async def verify_magic_link(self, token: str) -> TokenResponse:
        clean_token = token.strip()
        if not clean_token:
            raise InvalidToken("Missing magic link token")
        email = await redis_client.get(f"magic_link:{clean_token}")
        if not email:
            raise InvalidToken("Magic link expired or already used")
        await redis_client.delete(f"magic_link:{clean_token}")
        user = await self._find_or_create_verified_user(email)
        return self._generate_tokens(user.id)

    async def start_qr_login(self) -> dict:
        code = secrets.token_urlsafe(24)
        alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        short_code = "".join(secrets.choice(alphabet) for _ in range(6))
        while await redis_client.get(f"qr_short:{short_code}"):
            short_code = "".join(secrets.choice(alphabet) for _ in range(6))

        payload = json.dumps({"status": "pending", "short_code": short_code})
        await redis_client.set(f"qr:{code}", payload, ex=300)
        await redis_client.set(f"qr_short:{short_code}", code, ex=300)
        return {
            "code": code,
            "short_code": short_code,
            "qr_url": f"{settings.FRONTEND_URL.rstrip('/')}/#qr={code}",
            "expires_in": 300,
        }

    async def approve_qr_login(self, raw_code: str, user_id: int) -> dict:
        cleaned = raw_code.strip()
        if not cleaned:
            raise InvalidToken("Missing QR code")

        code = cleaned
        if len(cleaned) == 6:
            resolved = await redis_client.get(f"qr_short:{cleaned.upper()}")
            if not resolved:
                raise InvalidToken("QR code expired or invalid")
            code = resolved

        raw_session = await redis_client.get(f"qr:{code}")
        if not raw_session:
            raise InvalidToken("QR session expired or invalid")
        session = json.loads(raw_session)
        session["status"] = "approved"
        session["user_id"] = user_id
        await redis_client.set(f"qr:{code}", json.dumps(session), ex=120)
        short = session.get("short_code")
        if short:
            await redis_client.delete(f"qr_short:{short}")
        return {"message": "Device sign-in approved"}

    async def poll_qr_login(self, code: str) -> dict:
        raw_session = await redis_client.get(f"qr:{code}")
        if not raw_session:
            return {"status": "expired"}
        session = json.loads(raw_session)
        if session.get("status") != "approved":
            return {"status": "pending"}

        user_id = int(session["user_id"])
        await redis_client.delete(f"qr:{code}")
        user = await self.repository.get_by_id(self.db, user_id)
        if not user or not user.is_active:
            return {"status": "expired"}
        tokens = self._generate_tokens(user.id)
        return {
            "status": "approved",
            "access_token": tokens.access_token,
            "refresh_token": tokens.refresh_token,
        }

    async def start_oauth(self, provider: str, mobile: bool = False) -> str:
        provider = provider.lower()
        state = secrets.token_urlsafe(24)
        callback = f"{settings.BACKEND_PUBLIC_URL.rstrip('/')}/api/v1/auth/oauth/{provider}/callback"
        state_payload = json.dumps({"provider": provider, "mobile": mobile})

        if provider == "google":
            if not settings.GOOGLE_CLIENT_ID or not settings.GOOGLE_CLIENT_SECRET:
                raise InvalidCredentials("Google OAuth is not configured on this server")
            await redis_client.set(f"oauth_state:{state}", state_payload, ex=600)
            params = urlencode({
                "client_id": settings.GOOGLE_CLIENT_ID,
                "redirect_uri": callback,
                "response_type": "code",
                "scope": "openid email profile",
                "state": state,
                "prompt": "select_account",
            })
            return f"https://accounts.google.com/o/oauth2/v2/auth?{params}"

        if provider == "github":
            if not settings.GITHUB_CLIENT_ID or not settings.GITHUB_CLIENT_SECRET:
                raise InvalidCredentials("GitHub OAuth is not configured on this server")
            await redis_client.set(f"oauth_state:{state}", state_payload, ex=600)
            params = urlencode({
                "client_id": settings.GITHUB_CLIENT_ID,
                "redirect_uri": callback,
                "scope": "read:user user:email",
                "state": state,
            })
            return f"https://github.com/login/oauth/authorize?{params}"

        raise InvalidCredentials(f"Unsupported OAuth provider: {provider}")

    async def handle_oauth_callback(self, provider: str, code: str, state: str) -> tuple[TokenResponse, bool]:
        provider = provider.lower()
        raw_state = await redis_client.get(f"oauth_state:{state}")
        if not raw_state:
            raise InvalidToken("Invalid or expired OAuth state")
        is_mobile = False
        saved_provider = raw_state
        if raw_state.startswith("{"):
            try:
                parsed = json.loads(raw_state)
                saved_provider = parsed.get("provider", "")
                is_mobile = bool(parsed.get("mobile", False))
            except Exception:
                raise InvalidToken("Invalid or expired OAuth state")
        if saved_provider != provider:
            raise InvalidToken("Invalid or expired OAuth state")
        await redis_client.delete(f"oauth_state:{state}")

        callback = f"{settings.BACKEND_PUBLIC_URL.rstrip('/')}/api/v1/auth/oauth/{provider}/callback"
        async with aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=12)) as session:
            if provider == "google":
                async with session.post(
                    "https://oauth2.googleapis.com/token",
                    data={
                        "client_id": settings.GOOGLE_CLIENT_ID,
                        "client_secret": settings.GOOGLE_CLIENT_SECRET,
                        "code": code,
                        "grant_type": "authorization_code",
                        "redirect_uri": callback,
                    },
                ) as resp:
                    token_data = await resp.json()
                    access = token_data.get("access_token")
                    if not access:
                        raise InvalidCredentials("Failed to exchange Google OAuth code")
                async with session.get(
                    "https://www.googleapis.com/oauth2/v3/userinfo",
                    headers={"Authorization": f"Bearer {access}"},
                ) as resp:
                    info = await resp.json()
                    email = info.get("email")
                    name = info.get("name") or ""
                    if not email:
                        raise InvalidCredentials("Google account did not return an email")
                user = await self._find_or_create_verified_user(email, name)
                return self._generate_tokens(user.id), is_mobile

            if provider == "github":
                async with session.post(
                    "https://github.com/login/oauth/access_token",
                    headers={"Accept": "application/json"},
                    data={
                        "client_id": settings.GITHUB_CLIENT_ID,
                        "client_secret": settings.GITHUB_CLIENT_SECRET,
                        "code": code,
                        "redirect_uri": callback,
                    },
                ) as resp:
                    token_data = await resp.json()
                    access = token_data.get("access_token")
                    if not access:
                        raise InvalidCredentials("Failed to exchange GitHub OAuth code")
                headers = {"Authorization": f"Bearer {access}", "Accept": "application/vnd.github+json"}
                async with session.get("https://api.github.com/user", headers=headers) as resp:
                    info = await resp.json()
                    username = info.get("login") or ""
                    email = info.get("email")
                if not email:
                    async with session.get("https://api.github.com/user/emails", headers=headers) as resp:
                        emails = await resp.json()
                        if isinstance(emails, list):
                            primary = next((e for e in emails if e.get("primary") and e.get("verified")), None)
                            fallback = next((e for e in emails if e.get("verified")), None)
                            chosen = primary or fallback
                            email = chosen.get("email") if chosen else None
                if not email:
                    raise InvalidCredentials("GitHub account did not return a verified email")
                user = await self._find_or_create_verified_user(email, username)
                return self._generate_tokens(user.id), is_mobile

        raise InvalidCredentials(f"Unsupported OAuth provider: {provider}")
