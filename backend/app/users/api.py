from typing import Annotated

from fastapi import APIRouter, Depends, BackgroundTasks, status
from fastapi.responses import HTMLResponse, RedirectResponse

from config import settings
from core.dependencies import get_current_user_id
from core.rate_limit import rate_limit
from users.dependencies import get_user_service, get_current_user
from users.models import User
from users.schemas import (
    UserRegister, UserLogin, TokenResponse, RefreshTokenRequest, UserRead,
    VerificationRequest, ForgotPasswordRequest, ResetPasswordRequest,
    MagicLinkRequest, MagicLinkVerifyRequest, QrApproveRequest,
)
from users.service import UserService

router = APIRouter(prefix="/auth", tags=["Auth"])


@router.post(
    "/register",
    response_model=TokenResponse,
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(rate_limit("auth_register", 8, 3600))],
)
async def register(
        background_tasks: BackgroundTasks,
        user_data: UserRegister,
        service: Annotated[UserService, Depends(get_user_service)]
):
    return await service.register(
        user_data.username,
        user_data.email,
        user_data.password,
        background_tasks
    )


@router.post(
    "/login",
    response_model=TokenResponse,
    dependencies=[Depends(rate_limit("auth_login", 15, 300))],
)
async def login(
        credentials: UserLogin,
        service: Annotated[UserService, Depends(get_user_service)]
):
    return await service.login(credentials.email, credentials.password)


@router.post("/refresh", response_model=TokenResponse)
async def refresh_tokens(
        request: RefreshTokenRequest,
        service: Annotated[UserService, Depends(get_user_service)]
):
    return await service.refresh_tokens(
        request.refresh_token,
    )


@router.post("/logout")
async def logout(
        user_id: Annotated[int, Depends(get_current_user_id)],
        service: Annotated[UserService, Depends(get_user_service)]
):
    await service.logout(user_id)
    return {"message": "Logged out successfully"}


@router.get("/me", response_model=UserRead)
async def read_users_me(
        current_user: Annotated[User, Depends(get_current_user)]
):
    return current_user


@router.delete("/me")
async def delete_my_account(
        user_id: Annotated[int, Depends(get_current_user_id)],
        service: Annotated[UserService, Depends(get_user_service)],
):
    await service.delete_account(user_id)
    return {"message": "Account deleted"}


@router.post(
    "/verify/request",
    dependencies=[Depends(rate_limit("auth_verify", 5, 900))],
)
async def request_verification_code(
        background_tasks: BackgroundTasks,
        current_user: Annotated[User, Depends(get_current_user)],
        service: Annotated[UserService, Depends(get_user_service)]
):
    return await service.request_verification(current_user.id, background_tasks)


@router.post("/verify/confirm")
async def confirm_email(
        data: VerificationRequest,
        current_user: Annotated[User, Depends(get_current_user)],
        service: Annotated[UserService, Depends(get_user_service)]
):
    return await service.verify_email(current_user.id, data.code)


@router.post(
    "/forgot-password",
    dependencies=[Depends(rate_limit("auth_forgot", 5, 900))],
)
async def forgot_password(
        data: ForgotPasswordRequest,
        background_tasks: BackgroundTasks,
        service: Annotated[UserService, Depends(get_user_service)]
):
    return await service.forgot_password(data.email, background_tasks)


@router.post("/reset-password")
async def reset_password(
        data: ResetPasswordRequest,
        service: Annotated[UserService, Depends(get_user_service)]
):
    return await service.reset_password(data.email, data.code, data.new_password)


@router.get("/providers")
async def get_auth_providers(
        service: Annotated[UserService, Depends(get_user_service)]
):
    return service.get_auth_providers()


@router.post(
    "/magic-link/request",
    dependencies=[Depends(rate_limit("auth_magic", 5, 600))],
)
async def request_magic_link(
        data: MagicLinkRequest,
        background_tasks: BackgroundTasks,
        service: Annotated[UserService, Depends(get_user_service)]
):
    return await service.request_magic_link(
        data.email, background_tasks, mobile=data.mobile
    )


@router.get("/magic-link/open", response_class=HTMLResponse, include_in_schema=False)
async def open_magic_link(token: str):
    safe_token = token.replace('"', "").replace("<", "").replace(">", "")
    app_url = f"oasis://auth#magic_token={safe_token}"
    web_url = f"{settings.FRONTEND_URL.rstrip('/')}/#magic_token={safe_token}"
    html = f"""<!doctype html>
<html>
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width,initial-scale=1" />
    <title>Open Oasis</title>
    <meta http-equiv="refresh" content="0;url={app_url}" />
    <style>
      body {{ font-family: -apple-system, BlinkMacSystemFont, sans-serif; background:#14111a; color:#f5ece6; display:flex; align-items:center; justify-content:center; min-height:100vh; margin:0; padding:24px; text-align:center; }}
      .card {{ max-width:340px; }}
      a {{ display:block; margin-top:14px; padding:12px 18px; border-radius:999px; text-decoration:none; font-weight:700; }}
      .primary {{ background:#de9537; color:#1f1612; }}
      .secondary {{ border:1px solid rgba(255,255,255,.22); color:#f5ece6; }}
    </style>
  </head>
  <body>
    <div class="card">
      <h2>Opening Oasis…</h2>
      <p>If the app didn’t open automatically, tap below:</p>
      <a class="primary" href="{app_url}">Open Oasis App</a>
      <a class="secondary" href="{web_url}">Continue in Browser</a>
    </div>
  </body>
</html>"""
    return HTMLResponse(content=html)


@router.post("/magic-link/verify", response_model=TokenResponse)
async def verify_magic_link(
        data: MagicLinkVerifyRequest,
        service: Annotated[UserService, Depends(get_user_service)]
):
    return await service.verify_magic_link(data.token)


@router.post("/qr/start")
async def start_qr_login(
        service: Annotated[UserService, Depends(get_user_service)]
):
    return await service.start_qr_login()


@router.get("/qr/poll/{code}")
async def poll_qr_login(
        code: str,
        service: Annotated[UserService, Depends(get_user_service)]
):
    return await service.poll_qr_login(code)


@router.post("/qr/approve")
async def approve_qr_login(
        data: QrApproveRequest,
        current_user: Annotated[User, Depends(get_current_user)],
        service: Annotated[UserService, Depends(get_user_service)]
):
    return await service.approve_qr_login(data.code, current_user.id)


@router.get("/oauth/{provider}/start")
async def start_oauth(
        provider: str,
        service: Annotated[UserService, Depends(get_user_service)],
        mobile: bool = False,
):
    url = await service.start_oauth(provider, mobile=mobile)
    return {"url": url}


@router.get("/oauth/{provider}/callback")
async def oauth_callback(
        provider: str,
        code: str,
        state: str,
        service: Annotated[UserService, Depends(get_user_service)]
):
    tokens, is_mobile = await service.handle_oauth_callback(provider, code, state)
    if is_mobile:
        app_url = (
            f"oasis://auth"
            f"#access_token={tokens.access_token}&refresh_token={tokens.refresh_token or ''}"
        )
        web_url = (
            f"{settings.FRONTEND_URL.rstrip('/')}"
            f"/#access_token={tokens.access_token}&refresh_token={tokens.refresh_token or ''}"
        )
        html = f"""<!doctype html>
<html>
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width,initial-scale=1" />
    <title>Open Oasis</title>
    <meta http-equiv="refresh" content="0;url={app_url}" />
    <style>
      body {{ font-family: -apple-system, BlinkMacSystemFont, sans-serif; background:#0d0d10; color:#f3f3f5; display:flex; align-items:center; justify-content:center; min-height:100vh; margin:0; padding:24px; text-align:center; }}
      .card {{ max-width:360px; }}
      p {{ color:#9a9aa6; font-size:14px; line-height:1.5; }}
      a {{ display:block; margin-top:14px; padding:12px 18px; border-radius:999px; text-decoration:none; font-weight:700; font-size:14px; }}
      .primary {{ background:#68c7b8; color:#0b1917; }}
      .secondary {{ border:1px solid rgba(255,255,255,.18); color:#f3f3f5; }}
    </style>
  </head>
  <body>
    <div class="card">
      <h2>Signed in to Oasis</h2>
      <p>Returning to the app… If it didn’t open automatically, tap below:</p>
      <a class="primary" href="{app_url}">Open Oasis App</a>
      <a class="secondary" href="{web_url}">Continue in Browser</a>
    </div>
    <script>setTimeout(function(){{ window.location.href = {app_url!r}; }}, 120);</script>
  </body>
</html>"""
        return HTMLResponse(content=html)
    dest = (
        f"{settings.FRONTEND_URL.rstrip('/')}"
        f"/#access_token={tokens.access_token}&refresh_token={tokens.refresh_token or ''}"
    )
    return RedirectResponse(url=dest, status_code=302)
