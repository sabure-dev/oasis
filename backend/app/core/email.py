from email.message import EmailMessage

import aiohttp
import aiosmtplib

from config import settings


def is_email_configured() -> bool:
    return bool(
        settings.RESEND_API_KEY or (settings.SMTP_USER and settings.SMTP_PASSWORD)
    )


async def send_email(to_email: str, subject: str, body: str):
    # Prefer HTTPS API (Resend) so emails work on platforms that block SMTP (e.g. Render Free).
    if settings.RESEND_API_KEY:
        try:
            async with aiohttp.ClientSession(
                timeout=aiohttp.ClientTimeout(total=12)
            ) as session:
                async with session.post(
                    "https://api.resend.com/emails",
                    headers={
                        "Authorization": f"Bearer {settings.RESEND_API_KEY}",
                        "Content-Type": "application/json",
                    },
                    json={
                        "from": settings.EMAIL_FROM,
                        "to": [to_email],
                        "subject": subject,
                        "text": body,
                    },
                ) as resp:
                    if resp.status >= 400:
                        text = await resp.text()
                        print(
                            f"Resend failed ({resp.status}) for {to_email}: {text[:240]}"
                        )
                    return
        except Exception as e:
            print(f"Failed to send email via Resend to {to_email}: {e}")
            return

    if not settings.SMTP_USER or not settings.SMTP_PASSWORD:
        print("Email credentials not set (RESEND_API_KEY / SMTP). Email not sent.")
        return

    message = EmailMessage()
    message["From"] = settings.SMTP_USER
    message["To"] = to_email
    message["Subject"] = subject
    message.set_content(body)

    try:
        use_tls = settings.SMTP_PORT == 465
        start_tls = settings.SMTP_PORT == 587
        await aiosmtplib.send(
            message,
            hostname=settings.SMTP_HOST,
            port=settings.SMTP_PORT,
            username=settings.SMTP_USER,
            password=settings.SMTP_PASSWORD,
            use_tls=use_tls,
            start_tls=start_tls,
            timeout=15,
        )
    except Exception as e:
        print(f"Failed to send email to {to_email}: {e}")
