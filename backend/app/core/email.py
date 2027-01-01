from email.message import EmailMessage

import aiohttp
import aiosmtplib

from config import settings


def is_email_configured() -> bool:
    return bool(
        settings.BREVO_API_KEY or (settings.SMTP_USER and settings.SMTP_PASSWORD)
    )


async def send_email(to_email: str, subject: str, body: str):
    # Prefer HTTPS API (Brevo) so emails work on platforms that block SMTP (e.g. Render Free).
    if settings.BREVO_API_KEY:
        sender_email = (settings.EMAIL_FROM or settings.SMTP_USER).strip()
        if not sender_email:
            print("BREVO_API_KEY is set, but EMAIL_FROM / SMTP_USER is empty.")
            return
        try:
            async with aiohttp.ClientSession(
                timeout=aiohttp.ClientTimeout(total=12)
            ) as session:
                async with session.post(
                    "https://api.brevo.com/v3/smtp/email",
                    headers={
                        "api-key": settings.BREVO_API_KEY,
                        "Content-Type": "application/json",
                        "Accept": "application/json",
                    },
                    json={
                        "sender": {
                            "name": settings.EMAIL_FROM_NAME or "Oasis",
                            "email": sender_email,
                        },
                        "to": [{"email": to_email}],
                        "subject": subject,
                        "textContent": body,
                    },
                ) as resp:
                    if resp.status >= 400:
                        text = await resp.text()
                        print(
                            f"Brevo failed ({resp.status}) for {to_email}: {text[:240]}"
                        )
                    return
        except Exception as e:
            print(f"Failed to send email via Brevo to {to_email}: {e}")
            return

    if not settings.SMTP_USER or not settings.SMTP_PASSWORD:
        print("Email credentials not set (BREVO_API_KEY / SMTP). Email not sent.")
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
