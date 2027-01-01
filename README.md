# Oasis

Oasis is a cross-platform music streaming app powered by the **Internet Archive Audio API** (no external API keys required).

## Quick Test (Browser MVP)
Open [`backend/app/static/mvp.html`](backend/app/static/mvp.html) directly in any browser to test Internet Archive search, album tracklists, and MP3 playback without running Docker or Flutter.

## Backend (FastAPI + PostgreSQL + Redis)
```bash
cd backend
cp .env.example .env
# Edit SECRET_KEY in .env (SMTP_* are optional for local dev; OTP codes print to logs)
docker compose up --build
```
- API root: `http://localhost:8000/api/v1`
- Healthcheck: `http://localhost:8000/api/v1/healthcheck`
- Browser MVP: `http://localhost:8000/api/v1/mvp`

## Mobile App (Flutter)
Local persistence uses a pure-Dart JSON store (`LocalStore` via `path_provider`) — no Isar or `build_runner` required.

```bash
cd mobile/oasis
flutter pub get
flutter run
```
To point at a custom backend URL (e.g. a real device or deployed server):
```bash
flutter run --dart-define=BACKEND_URL=https://your-server.example/api/v1
```
Default URLs:
- Android emulator: `http://10.0.2.2:8000/api/v1`
- iOS simulator / macOS / desktop: `http://localhost:8000/api/v1`

## Backend Unit Tests
```bash
python3 -m unittest discover -s backend/tests -v
```
