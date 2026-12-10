from fastapi import FastAPI, Depends, Request
from fastapi.middleware.cors import CORSMiddleware

from fastapi.staticfiles import StaticFiles
from fastapi.responses import FileResponse, JSONResponse
from slowapi.errors import RateLimitExceeded
from slowapi.middleware import SlowAPIMiddleware
import os
from .rate_limit import limiter
# Base/engine non servono piu' qui: create_all e le migrazioni stanno entrambe in
# app/migrations/run.py, sotto la stessa advisory lock.
from .routers import persone, registro, codici, categorie, convocazioni, allenatori, societa, allenamenti, partite, weekend, spogliatoi, campi, presenze_allenatori, valutazioni, infortuni, openday, planning_eventi, schede_allenamento, scouting
from .routers.gruppi import router as gruppi_router
from .routers.liste_tornei import router as liste_tornei_router
from .routers.tornei import router as tornei_router
from .routers.inviti import router as inviti_router
from .routers.auth import router as auth_router, get_current_user
from sqlalchemy import text

# docs/redoc/openapi disattivati: rispondevano 200 pubblici su https://thof.crickethouse.mywire.org
# (/docs, /redoc, /openapi.json e gli equivalenti /api/*), esponendo a internet la mappa completa
# dell'API, inclusi tutti gli endpoint e gli schemi. Nessun codice del frontend legge openapi.json.
app = FastAPI(title="Registro Presenze API", docs_url=None, redoc_url=None, openapi_url=None)
app.state.limiter = limiter
app.add_middleware(SlowAPIMiddleware)

@app.exception_handler(RateLimitExceeded)
async def rate_limit_exceeded_handler(request, exc):
    return JSONResponse(status_code=429, content={"detail": "Rate limit exceeded"})

@app.middleware("http")
async def security_headers(request: Request, call_next):
    response = await call_next(request)
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["X-Frame-Options"] = "DENY"
    response.headers["X-XSS-Protection"] = "1; mode=block"
    response.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"
    response.headers["Content-Security-Policy"] = "default-src 'self'; frame-ancestors 'none'"
    response.headers["Referrer-Policy"] = "strict-origin-when-cross-origin"
    response.headers["Permissions-Policy"] = "camera=(), microphone=(), geolocation=()"
    if "Server" in response.headers:
        del response.headers["Server"]
    return response

def _build_cors_origins() -> list[str]:
    env_origins = os.environ.get("CORS_ALLOW_ORIGINS", "").strip()
    if env_origins:
        return [o.strip().rstrip("/") for o in env_origins.split(",") if o.strip()]
    frontend_url = os.environ.get("FRONTEND_URL", "http://localhost:5173").strip().rstrip("/")
    origins = [
        frontend_url,
        "https://localhost",
        "capacitor://localhost",
        "ionic://localhost",
    ]
    # Le origini di sviluppo/LAN si aggiungono solo fuori da PROD
    if frontend_url != "https://thof.crickethouse.mywire.org":
        origins.extend([
            "https://dev-thof.crickethouse.mywire.org",
            "http://localhost:5173",
            "http://localhost:3000",
            "http://192.168.178.133:3000",
            "http://localhost",
        ])
    # Deduplica preservando l'ordine
    return list(dict.fromkeys(o for o in origins if o))


app.add_middleware(
    CORSMiddleware,
    allow_origins=_build_cors_origins(),
    allow_credentials=True,
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type", "Accept", "Origin", "X-Requested-With"],
    expose_headers=["Content-Disposition"],
)



UPLOAD_DIR = os.path.join(os.path.dirname(__file__), "..", "uploads")
os.makedirs(UPLOAD_DIR, exist_ok=True)
app.mount("/uploads", StaticFiles(directory=UPLOAD_DIR), name="uploads")

from .migrations import run_migrations

# Base.metadata.create_all() NON va rimesso qui. Stava a questo livello, all'import del modulo, e
# ognuno dei 4 worker uvicorn (`--workers 4` nel Dockerfile) lo eseguiva per conto proprio: alla
# prima creazione di una tabella nuova i 4 hanno corso sulla stessa sequenza e tre sono morti con
# UniqueViolation su pg_class_relname_nsp_index (successo davvero su PROD il 2026-11-20 col deploy
# dei tornei; uvicorn li ha respawnati e i nuovi, trovando la tabella gia' creata, sono partiti
# puliti, per questo il servizio non si era mai fermato). Ora e' la prima cosa dentro
# run_migrations(), sotto la stessa pg_advisory_lock: un solo processo la esegue, gli altri tre
# aspettano. Con lo schema gia' creato non si vedeva mai, perche' create_all non fa nulla se la
# tabella esiste gia'.
run_migrations()

app.include_router(auth_router)
app.include_router(inviti_router)
app.include_router(societa.router, dependencies=[Depends(get_current_user)])
app.include_router(persone.router)
app.include_router(registro.router, dependencies=[Depends(get_current_user)])
app.include_router(codici.router, dependencies=[Depends(get_current_user)])
app.include_router(categorie.router, dependencies=[Depends(get_current_user)])
app.include_router(convocazioni.router, dependencies=[Depends(get_current_user)])
app.include_router(allenatori.router, dependencies=[Depends(get_current_user)])
app.include_router(allenamenti.router, dependencies=[Depends(get_current_user)])
app.include_router(gruppi_router, dependencies=[Depends(get_current_user)])
app.include_router(partite.router, dependencies=[Depends(get_current_user)])
app.include_router(weekend.router, dependencies=[Depends(get_current_user)])
app.include_router(spogliatoi.router, dependencies=[Depends(get_current_user)])
app.include_router(campi.router, dependencies=[Depends(get_current_user)])
app.include_router(presenze_allenatori.router, dependencies=[Depends(get_current_user)])
app.include_router(valutazioni.router, dependencies=[Depends(get_current_user)])
app.include_router(scouting.router, dependencies=[Depends(get_current_user)])
app.include_router(infortuni.router, dependencies=[Depends(get_current_user)])
app.include_router(openday.router, prefix="/openday", dependencies=[Depends(get_current_user)])
app.include_router(planning_eventi.router, dependencies=[Depends(get_current_user)])
app.include_router(schede_allenamento.router, dependencies=[Depends(get_current_user)])
app.include_router(liste_tornei_router, dependencies=[Depends(get_current_user)])
app.include_router(tornei_router, dependencies=[Depends(get_current_user)])

@app.get("/")
def root():
    return {"status": "ok"}
