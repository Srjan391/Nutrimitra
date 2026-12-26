from pathlib import Path

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import RedirectResponse
from fastapi.staticfiles import StaticFiles
from starlette.middleware.sessions import SessionMiddleware

from app.config import settings
from app.routers import admin, auth, foods, logs, predictions, profile, weights

app = FastAPI(title="NutriMitra API", version="0.1.0")

# Admin panel session cookie. Same-site=lax plus the per-form CSRF token protects the admin forms.
app.add_middleware(SessionMiddleware, secret_key=settings.admin_session_secret, same_site="lax", max_age=8 * 3600)
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])

app.mount("/static", StaticFiles(directory=Path(__file__).resolve().parent / "static"), name="static")

for module in (auth, profile, foods, predictions, logs, weights, admin):
    app.include_router(module.router)


@app.get("/", include_in_schema=False)
def root():
    return RedirectResponse("/docs")


@app.get("/health", tags=["health"])
def health():
    return {"status": "ok"}
