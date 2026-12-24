from fastapi import APIRouter, Body, Depends, HTTPException, Request, Query
from fastapi.security import OAuth2PasswordRequestForm
from fastapi.responses import RedirectResponse, JSONResponse, HTMLResponse
from sqlalchemy.orm import Session
from sqlalchemy import or_, and_, func
from sqlalchemy.exc import IntegrityError
import jwt
from jwt import PyJWTError as JWTError
from datetime import datetime, timedelta, date, timezone
from pydantic import BaseModel
from typing import Optional, List
from urllib.parse import urlencode
import hashlib
import hmac
import secrets
from ..database import get_db
from ..models import Utente, UtenteCategoria, Categoria, Invito, Societa
from ..rate_limit import limiter
from ..core import login_guard
from ..core.security import (
    SECRET_KEY,
    ALGORITHM,
    ACCESS_TOKEN_EXPIRE_MINUTES,
    verify_password,
    hash_password,
    validate_password,
    genera_password_temporanea,
    create_token,
    get_current_user,
    get_admin,
    get_super_admin,
    check_societa,
    imposta_cookie_sessione,
    rimuovi_cookie_sessione,
    _token_da_richiesta,
)
from ..core.naming import format_nome, format_cognome
from ..services.oauth_google import get_google_config, get_google_authorize_url, exchange_google_code
from ..services.invitations import (
    FRONTEND_URL,
    get_invitation,
    is_invitation_used,
    is_invitation_expired,
    costruisci_email_password_iniziale,
)
from ..services.email import send_email
import secrets

router = APIRouter(prefix="/auth", tags=["auth"])

class UtenteCreate(BaseModel):
    username: str
    # Il campo password qui non c'e' piu', e non e' un dettaglio estetico: finche' chi crea un
    # account poteva sceglierla, quell'admin conosceva una credenziale valida per quell'account
    # e poteva entrarci. La password viene generata in crea_utente e consegnata via mail
    # all'interessato. Un client che la invia comunque viene scartato da Pydantic, che ignora
    # i campi non dichiarati (verificato in test: login con quel valore -> 401)
    email: Optional[str] = None
    is_admin: Optional[int] = 0
    is_super_admin: Optional[int] = 0
    societa_id: Optional[int] = None
    nome: str
    cognome: str
    data_nascita: Optional[date] = None
    codice_fiscale: Optional[str] = None
    cellulare: Optional[str] = None
    tesserino: Optional[str] = None
    ruolo: Optional[str] = None

class UtenteUpdate(BaseModel):
    nome: Optional[str] = None
    cognome: Optional[str] = None
    data_nascita: Optional[date] = None
    codice_fiscale: Optional[str] = None
    cellulare: Optional[str] = None
    societa_id: Optional[int] = None
    tesserino: Optional[str] = None
    ruolo: Optional[str] = None
    is_super_admin: Optional[int] = None

class AssegnaCategorie(BaseModel):
    categoria_ids: List[int]

class PasswordChange(BaseModel):
    vecchia: Optional[str] = None
    nuova: str

# Il decorator della rotta deve stare FUORI, il limiter VICINO alla funzione: i decorator
# si applicano dal basso, quindi con @limiter.limit sopra FastAPI registrava nella rotta la
# funzione NON avvolta e il limite non veniva mai eseguito (verificato: 30 POST su /auth/token,
# zero 429). Stesso ordine usato correttamente in persone.py, dove infatti il 429 arriva.
@router.post("/token")
@limiter.limit("10/minute")
def login(request: Request, form: OAuth2PasswordRequestForm = Depends(), db: Session = Depends(get_db)):
    # Il limiter qui sopra conta per indirizzo, ma openresty sul router accorpa X-Forwarded-For
    # invece di sostituirlo: quell'indirizzo e' deciso da chi attacca, quindi il conteggio non lo
    # ferma. Questo invece conta sull'username. Vedi core/login_guard.py per il perche' e per il
    # rischio che si accetta in cambio (lockout di un utente legittimo).
    login_guard.verifica_non_bloccato(db, form.username)

    user = db.query(Utente).filter(Utente.username == form.username).first()
    if not user or not user.password_hash or not verify_password(form.password, user.password_hash):
        if not user:
            # si verifica comunque un hash fasullo per non far capire, dal tempo di risposta,
            # se l'username esiste o no
            verify_password(form.password, "$2b$12$260mdxWoPqJ9blHKaB4fKuiJbLr7WbMYw6K78Q3vGHxRRz8xZzqEi")
        login_guard.registra_tentativo_fallito(db, form.username)
        raise HTTPException(status_code=401, detail="Credenziali errate")

    if not getattr(user, "is_active", True):
        raise HTTPException(status_code=403, detail="Account disattivato")

    login_guard.login_avvenuto(db, form.username)
    token = create_token({
        "sub": user.username,
        "is_admin": user.is_admin,
        "societa_id": user.societa_id,
        "is_super_admin": user.is_super_admin,
        "tv": getattr(user, "token_version", 1) or 1,
    })
    # Il frontend usa questo flag per aprire subito la finestra di cambio password: da solo non
    # e' sufficiente, l'applicazione vera del vincolo sta in get_current_user
    corpo = {"access_token": token, "token_type": "bearer",
             "deve_cambiare_password": bool(getattr(user, "deve_cambiare_password", False))}
    resp = JSONResponse(corpo)
    # Il token esce ANCHE nel cookie httpOnly: per il browser e' l'unica copia che uno script
    # iniettato non puo' leggere. Il body resta per l'APK (che autentica con Bearer) e per i
    # test API: nessuno dei due legge i cookie.
    imposta_cookie_sessione(resp, token, request)
    return resp


@router.post("/logout")
def logout(request: Request, db: Session = Depends(get_db)):
    # Nessuna dipendenza di autenticazione: deve funzionare anche con la sessione gia'
    # scaduta, altrimenti il "Esci" di un utente con token morto non pulirebbe il cookie.
    # Se pero' la richiesta porta un JWT valido, incrementa token_version cosi' la sessione
    # e' revocata anche server-side (inclusi eventuali token copiati o in Bearer).
    token = _token_da_richiesta(request)
    if token:
        try:
            payload = jwt.decode(token, SECRET_KEY, algorithms=[ALGORITHM])
            username = payload.get("sub")
            if username:
                user = db.query(Utente).filter(Utente.username == username).first()
                if user:
                    user.token_version = (getattr(user, "token_version", 1) or 1) + 1
                    db.commit()
        except JWTError:
            pass
    resp = JSONResponse({"ok": True})
    return rimuovi_cookie_sessione(resp)

@router.get("/me")
def me(current_user: Utente = Depends(get_current_user), db: Session = Depends(get_db)):
    if current_user.is_super_admin:
        categorie_ids = None  # super_admin vede tutto
    elif current_user.is_admin:
        # admin vede tutto, ma può essere assegnato a categorie specifiche
        rows = db.query(UtenteCategoria).filter(UtenteCategoria.utente_id == current_user.id).all()
        categorie_ids = [r.categoria_id for r in rows]
    else:
        rows = db.query(UtenteCategoria).filter(UtenteCategoria.utente_id == current_user.id).all()
        categorie_ids = [r.categoria_id for r in rows]
    return {
        "id": current_user.id,
        "username": current_user.username,
        "is_admin": current_user.is_admin,
        "is_super_admin": current_user.is_super_admin,
        "societa_id": None if current_user.is_super_admin else current_user.societa_id,
        "categorie_ids": categorie_ids,
        "nome": current_user.nome,
        "cognome": current_user.cognome,
        "data_nascita": current_user.data_nascita,
        "cellulare": current_user.cellulare,
        "tesserino": current_user.tesserino,
        "ruolo": current_user.ruolo,
        # Serve anche qui, non solo nella risposta del login: dopo un refresh della pagina il
        # frontend riparte da /me e l'obbligo di cambio password non deve perdersi
        "deve_cambiare_password": bool(getattr(current_user, "deve_cambiare_password", False))
    }

@router.post("/utenti")
def crea_utente(data: UtenteCreate, current_user: Utente = Depends(get_admin), db: Session = Depends(get_db)):
    if db.query(Utente).filter(Utente.username == data.username).first():
        raise HTTPException(status_code=400, detail="Username già esistente")

    # Se il ruolo è super_admin, imposta is_super_admin = 1 e is_admin = 1
    is_super = 1 if data.ruolo == 'super_admin' else 0
    is_admin = 1 if data.ruolo in ('super_admin', 'admin') else 0

    # Solo super_admin può creare super_admin
    if is_super and not current_user.is_super_admin:
        raise HTTPException(status_code=403, detail="Non autorizzato a creare super admin")

    # Admin locale può creare utenti solo per la propria società
    if not current_user.is_super_admin and data.societa_id != current_user.societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato a creare utenti per altre società")

    # Destinatario della password: il campo email, oppure lo username quando e' gia' un indirizzo
    # (e' il caso degli account creati con l'email come username). Stesso criterio usato in
    # inviti.py per validare l'indirizzo dell'invito: due regole diverse per la stessa cosa
    # vorrebbe dire account creabili ma non raggiungibili
    destinatario = (data.email or "").strip()
    if not destinatario and "@" in (data.username or "") and "." in (data.username or ""):
        destinatario = data.username.strip()
    if not destinatario or "@" not in destinatario or "." not in destinatario:
        raise HTTPException(status_code=400, detail=(
            "Serve un indirizzo email valido per consegnare la password iniziale. "
            "L'amministratore non puo' ne' sceglierla ne' vederla."))

    societa = db.query(Societa).filter(Societa.id == data.societa_id).first()
    societa_nome = societa.nome if societa else str(data.societa_id)

    # La password non viene mai mostrata all'admin: esce solo da questa mail. Il flag
    # deve_cambiare_password chiude anche la finestra in cui il valore generato fosse finito in
    # una mail letta da altri: finche' l'interessato non la sostituisce, l'app risponde 403
    password_iniziale = genera_password_temporanea()
    utente = Utente(
        username=data.username,
        password_hash=hash_password(password_iniziale),
        deve_cambiare_password=True,
        is_admin=is_admin,
        is_super_admin=is_super,
        societa_id=data.societa_id,
        nome=format_nome(data.nome),
        cognome=format_cognome(data.cognome),
        data_nascita=data.data_nascita,
        codice_fiscale=data.codice_fiscale,
        cellulare=data.cellulare,
        tesserino=data.tesserino,
        ruolo=data.ruolo
    )
    db.add(utente)
    db.commit()

    body_html = costruisci_email_password_iniziale(
        nome=utente.nome, cognome=utente.cognome, societa_nome=societa_nome,
        username=utente.username, password=password_iniziale,
        url_login=f"{FRONTEND_URL}/login"
    )
    email_ok = send_email(destinatario, f"Le tue credenziali per {societa_nome}", body_html)

    # Mai rimandare la password al client, nemmeno a chi ha appena fatto la richiesta: la
    # risposta finisce nei log del browser e di nginx
    risultato = {"ok": True, "id": utente.id, "username": utente.username,
                 "email_inviata": email_ok}
    if not email_ok:
        risultato["avviso"] = (
            f"Account creato ma la mail a {destinatario} non e' partita. L'utente non ha ancora "
            "una password utilizzabile: usa Reset Password per generarne una da comunicargli a voce."
        )
    return risultato

@router.put("/utenti/{uid}")
def modifica_utente(uid: int, data: UtenteUpdate, current_user: Utente = Depends(get_admin), db: Session = Depends(get_db)):
    utente = db.query(Utente).filter(Utente.id == uid).first()
    if not utente:
        raise HTTPException(status_code=404, detail="Utente non trovato")
    # Non super_admin può modificare solo utenti della propria società
    if not current_user.is_super_admin and utente.societa_id != current_user.societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato a modificare utenti di altre società")
    # Non super_admin non può modificare super_admin
    if utente.is_super_admin and not current_user.is_super_admin:
        raise HTTPException(status_code=403, detail="Non autorizzato a modificare super admin")
    if data.nome is not None:
        utente.nome = format_nome(data.nome)
    if data.cognome is not None:
        utente.cognome = format_cognome(data.cognome)
    if data.data_nascita is not None:
        utente.data_nascita = data.data_nascita
    if data.codice_fiscale is not None:
        utente.codice_fiscale = data.codice_fiscale
    if data.cellulare is not None:
        utente.cellulare = data.cellulare
    if data.tesserino is not None:
        utente.tesserino = data.tesserino
    # Solo super_admin può modificare società dell'utente
    if current_user.is_super_admin and data.societa_id is not None:
        if isinstance(data.societa_id, str):
            utente.societa_id = int(data.societa_id)
        else:
            utente.societa_id = data.societa_id
    # Non super_admin non può assegnare ruolo super_admin
    if data.ruolo == 'super_admin' and not current_user.is_super_admin:
        raise HTTPException(status_code=403, detail="Non autorizzato ad assegnare ruolo super_admin")
    if data.ruolo is not None:
        utente.ruolo = data.ruolo
        utente.is_admin = 1 if data.ruolo in ('admin', 'super_admin') else 0
        if current_user.is_super_admin:
            utente.is_super_admin = 1 if data.ruolo == 'super_admin' else 0
    if data.is_super_admin is not None and current_user.is_super_admin:
        utente.is_super_admin = data.is_super_admin
    db.commit()
    return {"ok": True}

@router.get("/utenti")
def lista_utenti(
    societa_id: Optional[int] = None,
    current_user: Utente = Depends(get_admin), 
    db: Session = Depends(get_db)
):
    # Se non è super_admin, mostra solo utenti della propria società (escludendo super_admin)
    if not current_user.is_super_admin:
        utenti = db.query(Utente).filter(
            and_(
                Utente.societa_id == current_user.societa_id,
                or_(Utente.is_super_admin == 0, Utente.is_super_admin == None)
            )
        ).all()
    else:
        # Superadmin: filtra per società se specificata
        if societa_id:
            utenti = db.query(Utente).filter(Utente.societa_id == societa_id).all()
        else:
            utenti = db.query(Utente).all()
    result = []
    for u in utenti:
        rows = db.query(UtenteCategoria).filter(UtenteCategoria.utente_id == u.id).all()
        result.append({
            "id": u.id,
            "username": u.username,
            "is_admin": u.is_admin,
            "is_super_admin": u.is_super_admin,
            "societa_id": u.societa_id,
            "categorie_ids": [r.categoria_id for r in rows],
            "nome": u.nome,
            "cognome": u.cognome,
            "data_nascita": u.data_nascita,
            "cellulare": u.cellulare,
            "tesserino": u.tesserino,
            "ruolo": u.ruolo,
            # Non si espone password_hash, ma serve dirlo alla UI: un account Google-only non ha
            # un pulsante di reset da mostrare, e l'admin deve capire perche'
            "accesso_locale": u.password_hash is not None,
            "deve_cambiare_password": bool(getattr(u, "deve_cambiare_password", False))
        })
    return result

@router.put("/utenti/{uid}/categorie")
def assegna_categorie(uid: int, data: AssegnaCategorie, current_user: Utente = Depends(get_admin), db: Session = Depends(get_db)):
    utente = db.query(Utente).filter(Utente.id == uid).first()
    if not utente:
        raise HTTPException(status_code=404, detail="Utente non trovato")
    if not current_user.is_super_admin and utente.societa_id != current_user.societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato a operare su utenti di altre società")
    for cid in data.categoria_ids:
        cat = db.query(Categoria).filter(Categoria.id == cid).first()
        if not cat:
            raise HTTPException(status_code=404, detail=f"Categoria {cid} non trovata")
        if not current_user.is_super_admin and cat.societa_id != current_user.societa_id:
            raise HTTPException(status_code=403, detail="Non autorizzato a assegnare categorie di altre società")
        if utente.societa_id and cat.societa_id != utente.societa_id:
            raise HTTPException(status_code=400, detail=f"La categoria {cid} non appartiene alla società dell'utente")
        if cat.parent_id is None:
            raise HTTPException(status_code=400, detail=f"Non è possibile assegnare la categoria padre '{cat.nome}'")
    db.query(UtenteCategoria).filter(UtenteCategoria.utente_id == uid).delete()
    for cid in data.categoria_ids:
        db.add(UtenteCategoria(utente_id=uid, categoria_id=cid, ruolo=utente.ruolo))
    db.commit()
    return {"ok": True}

@router.delete("/utenti/{uid}")
def elimina_utente(uid: int, current_user: Utente = Depends(get_admin), db: Session = Depends(get_db)):
    utente = db.query(Utente).filter(Utente.id == uid).first()
    if not utente:
        raise HTTPException(status_code=404, detail="Utente non trovato")
    # Non super_admin può eliminare solo utenti della propria società
    if not current_user.is_super_admin and utente.societa_id != current_user.societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato a eliminare utenti di altre società")
    # Non super_admin non può eliminare super_admin
    if utente.is_super_admin and not current_user.is_super_admin:
        raise HTTPException(status_code=403, detail="Non autorizzato a eliminare super admin")
    try:
        db.query(UtenteCategoria).filter(UtenteCategoria.utente_id == uid).delete(synchronize_session=False)
        db.query(Utente).filter(Utente.id == uid).delete(synchronize_session=False)
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail="Impossibile eliminare l'utente: sono presenti dati collegati (presenze allenatore, segnalazioni o inviti)."
        )
    return {"ok": True}

# Ordine decorator: vedi la nota su login(). Con @limiter.limit sopra, il reset password
# non era mai limitato.
@router.put("/utenti/{uid}/reset-password")
@limiter.limit("5/minute")
def reset_password(request: Request, uid: int, current_user: Utente = Depends(get_admin), db: Session = Depends(get_db)):
    utente = db.query(Utente).filter(Utente.id == uid).first()
    if not utente:
        raise HTTPException(status_code=404, detail="Utente non trovato")
    # Non super_admin può resettare solo utenti della propria società
    if not current_user.is_super_admin and utente.societa_id != current_user.societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato a resettare utenti di altre società")
    # Non super_admin non può resettare super_admin
    if utente.is_super_admin and not current_user.is_super_admin:
        raise HTTPException(status_code=403, detail="Non autorizzato a resettare super admin")
    # Un account senza password_hash entra solo con Google: non ha niente da "reimpostare".
    # Lasciarlo fare significava creare di nascosto una via locale con una password nota a
    # chi la conosce (verificato in esecuzione: reset + login locale = anagrafiche lette).
    # Vale anche per il super_admin, su decisione del titolare 2026-11-16: non deve esistere
    # nessuna strada, nemmeno quella deliberata, che trasformi un account Google in un account
    # con password. Se un utente perde l'accesso Google si disattiva e gli si rifà l'invito.
    if not utente.password_hash:
        raise HTTPException(status_code=403, detail=(
            "L'utente accede con Google e non ha una password locale da resettare. "
            "Per dargli accesso disattivalo e rifagli l'invito."))
    # Prima era hash_password(DEFAULT_PASSWORD), unica e condivisa: chiunque la conoscesse
    # poteva entrare in qualunque account appena resettato. Qui il valore e' proprio, monouso
    # e non viene salvato da nessuna parte: esce una volta sola da questa risposta.
    password_temporanea = genera_password_temporanea()
    utente.password_hash = hash_password(password_temporanea)
    utente.deve_cambiare_password = True
    utente.token_version = (getattr(utente, "token_version", 1) or 1) + 1
    db.commit()
    return {"ok": True, "password_temporanea": password_temporanea,
            "message": "Password reimpostata: comunicala all'utente, dovra' cambiarla al primo accesso"}

@router.put("/utenti/{uid}/password")
def cambia_password(uid: int, data: PasswordChange, request: Request, current_user: Utente = Depends(get_current_user), db: Session = Depends(get_db)):
    validate_password(data.nuova)
    # Prima il controllo era `if not current_user.is_admin and current_user.id != uid`, e nel
    # ramo admin la password vecchia non veniva mai chiesta: un admin qualsiasi poteva
    # impostarne una a sua scelta su un utente della propria societa' ed entrare con quel nome
    # utente (verificato in esecuzione, anagrafiche lette col token ottenuto cosi').
    # Cambiare la password e' un atto del titolare. Per dare accesso a qualcuno c'e' il reset,
    # che genera una password monouso con cambio obbligatorio al primo accesso.
    if current_user.id != uid:
        raise HTTPException(status_code=403, detail="Puoi cambiare solo la tua password")
    if not current_user.password_hash:
        raise HTTPException(status_code=400, detail="L'account non ha una password locale: accedi con Google")
    if not data.vecchia or not verify_password(data.vecchia, current_user.password_hash):
        raise HTTPException(status_code=400, detail="Password attuale errata")
    current_user.password_hash = hash_password(data.nuova)
    # chi ha scelto la propria password non deve piu' cambiarla in forza
    current_user.deve_cambiare_password = False
    # Revoca eventuali altri token attivi e rilascia un nuovo token per la sessione corrente
    current_user.token_version = (getattr(current_user, "token_version", 1) or 1) + 1
    db.commit()
    nuovo_token = create_token({
        "sub": current_user.username,
        "is_admin": current_user.is_admin,
        "societa_id": current_user.societa_id,
        "is_super_admin": current_user.is_super_admin,
        "tv": current_user.token_version,
    })
    resp = JSONResponse({"ok": True, "access_token": nuovo_token, "token_type": "bearer"})
    imposta_cookie_sessione(resp, nuovo_token, request)
    return resp
class GdprVerifyBody(BaseModel):
    codice_fiscale: Optional[str] = None
    categoria_id: Optional[int] = None


@router.post("/verify-gdpr")
@limiter.limit("10/minute")
def verify_gdpr(
    request: Request,
    body: Optional[GdprVerifyBody] = Body(None),
    codice_fiscale: Optional[str] = Query(None),
    categoria_id: Optional[int] = Query(None),
    current_user: Utente = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    cf = (body.codice_fiscale if body and body.codice_fiscale is not None else codice_fiscale)
    cid = (body.categoria_id if body and body.categoria_id is not None else categoria_id)
    # Verifica obbligatoria: il codice fiscale della persona loggata
    if not cf or not current_user.codice_fiscale:
        raise HTTPException(status_code=403, detail="Codice fiscale non valido")
    if cf.strip().upper() != current_user.codice_fiscale.strip().upper():
        raise HTTPException(status_code=403, detail="Codice fiscale non valido")
    # Admin, segreteria e infermeria possono sempre sbloccare
    if current_user.is_admin or current_user.ruolo in ('segreteria', 'infermeria'):
        return {"ok": True}
    # Mister può sbloccare solo se assegnato alla categoria richiesta (e nella propria società)
    if cid and current_user.ruolo == 'mister':
        cat = db.query(Categoria).filter(Categoria.id == cid).first()
        if not cat or (not current_user.is_super_admin and cat.societa_id != current_user.societa_id):
            raise HTTPException(status_code=403, detail="Non autorizzato")
        assegnato = db.query(UtenteCategoria).filter(
            UtenteCategoria.utente_id == current_user.id,
            UtenteCategoria.categoria_id == cid
        ).first()
        if assegnato:
            return {"ok": True}
    raise HTTPException(status_code=403, detail="Non autorizzato")


# ── Google OAuth ──

@router.get("/google/authorize")
def google_authorize(request: Request, invito: Optional[str] = Query(None), mobile: Optional[bool] = Query(False), db: Session = Depends(get_db)):
    """Redirect to Google OAuth. Pass ?invito=token to link invitation."""
    # CSRF state: autofirmato (random + scadenza + HMAC). Nel flusso browser lo verifica anche
    # col cookie; nel flusso app (App Links) il cookie non c'e' e resta la firma.
    state = _state_firmato(mobile)
    login_hint = None
    if invito:
        invito_row = get_invitation(db, invito)
        if not invito_row:
            print("Google OAuth: authorize invito non trovato")
            raise HTTPException(status_code=400, detail="Invito non valido")
        if is_invitation_used(invito_row):
            print("Google OAuth: authorize invito già utilizzato")
            raise HTTPException(status_code=400, detail="Invito già utilizzato")
        if is_invitation_expired(invito_row):
            print("Google OAuth: authorize invito scaduto")
            raise HTTPException(status_code=400, detail="Invito scaduto")
        login_hint = invito_row.email
    url = get_google_authorize_url(state, login_hint)
    secure = request.url.scheme == "https" or request.headers.get("x-forwarded-proto", "").lower() == "https"

    resp = RedirectResponse(url=url)
    resp.set_cookie(
        key="oauth_state",
        value=state,
        httponly=True,
        samesite="lax",
        secure=secure,
        path="/",
        max_age=600,
    )
    if mobile:
        resp.set_cookie(
            key="oauth_mobile",
            value="1",
            httponly=True,
            samesite="lax",
            secure=secure,
            path="/",
            max_age=600,
        )
    else:
        resp.delete_cookie("oauth_mobile", path="/")

    if invito:
        resp.set_cookie(
            key="oauth_invito",
            value=invito,
            httponly=True,
            samesite="lax",
            secure=secure,
            path="/",
            max_age=600,
        )
    else:
        resp.delete_cookie("oauth_invito", path="/")
    return resp


def _state_firmato(mobile: bool) -> str:
    """State OAuth autofirmato: random + scadenza + HMAC con il SECRET del server.

    Perche' esiste: nel flusso browser il callback verifica lo state col cookie (stesso browser,
    stesso barattolo di cookie). Nel flusso APP (App Links: il redirect di Google apre l'APK
    direttamente) il cookie sta nel Chrome di sistema e l'app non lo ha: l'unica verifica
    possibile e' che lo state stesso porti la prova di essere nato da NOI. Firma + scadenza a
    10 minuti: un attaccante non puo' fabbricarsi uno state valido, e uno rubato muore presto.
    """
    raw = f"{secrets.token_urlsafe(16)}.{int((datetime.now(timezone.utc) + timedelta(minutes=10)).timestamp())}"
    corpo = ("mob_" if mobile else "") + raw
    sig = hmac.new(SECRET_KEY.encode(), corpo.encode(), hashlib.sha256).hexdigest()[:32]
    return f"{corpo}.{sig}"


def _state_valido(state: str) -> bool:
    """Verifica lo state autofirmato senza cookie (flusso app via App Links)."""
    if not state or state.count(".") < 2:
        return False
    corpo, sig = state.rsplit(".", 1)
    atteso = hmac.new(SECRET_KEY.encode(), corpo.encode(), hashlib.sha256).hexdigest()[:32]
    if not secrets.compare_digest(sig, atteso):
        return False
    try:
        raw = corpo[4:] if corpo.startswith("mob_") else corpo
        exp = int(raw.rsplit(".", 1)[1])
        return exp >= int(datetime.now(timezone.utc).timestamp())
    except (ValueError, IndexError):
        return False


def _clear_oauth_cookies(resp):
    resp.delete_cookie("oauth_state", path="/")
    resp.delete_cookie("oauth_invito", path="/")
    resp.delete_cookie("oauth_mobile", path="/")
    return resp





@router.get("/google/callback")
async def google_callback(
    code: str,
    request: Request,
    state: Optional[str] = Query(None),
    db: Session = Depends(get_db)
):
    """Google OAuth callback. Exchanges code for user info."""
    cookie_state = request.cookies.get("oauth_state")
    is_mobile = (state and state.startswith("mob_")) or request.cookies.get("oauth_mobile") == "1"

    # Verifica CSRF: nel flusso browser il parametro state deve corrispondere al cookie. Nel
    # flusso APP (App Links: il redirect di Google apre l'APK direttamente) il cookie sta nel
    # Chrome di sistema e l'app non lo ha: vale la firma dello state, che solo il server sa
    # fabbricare e che scade in 10 minuti. Un 400 qui e' "sessione scaduta o non valida".
    if cookie_state and cookie_state == state:
        pass  # flusso browser: coppia cookie/parametro intatta
    elif _state_valido(state):
        print("Google OAuth: callback senza cookie ma con state firmato valido (flusso app)")
    else:
        print("Google OAuth: callback state mismatch")
        raise HTTPException(status_code=400, detail="Richiesta non valida (sessione scaduta o non valida)")

    config = get_google_config()
    if not config:
        raise HTTPException(status_code=500, detail="Google OAuth non configurato sul server")

    google_user = await exchange_google_code(code, config)

    google_email = google_user.get("email", "").lower()
    google_name = google_user.get("name", "")
    # L'endpoint userinfo (vedi services/oauth_google.py) restituisce l'identificativo stabile
    # nel campo "id", non "sub": "sub" e' il nome usato nell'id_token, che qui non viene mai
    # letto. Leggere solo "sub" lo lasciava sempre vuoto, quindi il match "per google_sub" piu'
    # sotto non e' mai stato eseguito e il riconoscimento dipendeva solo dal confronto email.
    google_sub = google_user.get("id") or google_user.get("sub") or ""
    email_verified = google_user.get("verified_email", False)

    if not google_email:
        print("Google OAuth: callback email non trovata")
        raise HTTPException(status_code=400, detail="Email non trovata nell'account Google")

    # Verifica email confirmata da Google
    if not email_verified:
        print("Google OAuth: callback email Google non verificata")
        raise HTTPException(status_code=400, detail="Email Google non verificata")

    email_domain = google_email.split("@")[-1] if "@" in google_email else "none"
    print(f"Google OAuth: callback email_domain={email_domain} sub_len={len(google_sub)}")

    # In un flusso di invito, l'invito va validato prima del login esistente
    invito_token = request.cookies.get("oauth_invito")
    invito = None
    if invito_token:
        invito = get_invitation(db, invito_token)
        if not invito:
            print("Google OAuth: callback invito non trovato")
            raise HTTPException(status_code=404, detail="Invito non trovato o non valido")
        if is_invitation_used(invito):
            print("Google OAuth: callback invito già utilizzato")
            raise HTTPException(status_code=400, detail="Questo invito è già stato utilizzato")
        if is_invitation_expired(invito):
            print("Google OAuth: callback invito scaduto")
            raise HTTPException(status_code=400, detail="Questo invito è scaduto")
        if invito.email.lower() != google_email:
            print("Google OAuth: callback email Google non corrispondente all'invito")
            raise HTTPException(status_code=400, detail="L'email Google non corrisponde a quella dell'invito")

    # Match utente per google_sub prima, poi per email (backward compat)
    existing_user = None
    if google_sub:
        existing_user = db.query(Utente).filter(Utente.google_sub == google_sub).first()
    if not existing_user:
        existing_user = db.query(Utente).filter(func.lower(Utente.username) == google_email).first()

    if existing_user:
        if invito:
            match_tipo = "google_sub" if google_sub and existing_user.google_sub == google_sub else "email"
            print(f"Google OAuth: callback utente già registrato (match={match_tipo}) con invito attivo")
            raise HTTPException(status_code=400, detail="Utente già registrato. Contatta un amministratore.")

        if not getattr(existing_user, "is_active", True):
            raise HTTPException(status_code=403, detail="Account disattivato")

        if google_sub:
            existing_user.google_sub = google_sub
            db.commit()
        # Return existing JWT
        token = create_token({
            "sub": existing_user.username,
            "is_admin": existing_user.is_admin,
            "societa_id": existing_user.societa_id,
            "is_super_admin": existing_user.is_super_admin,
            "tv": getattr(existing_user, "token_version", 1) or 1,
        })

        resp = JSONResponse({
            "access_token": token,
            "token_type": "bearer",
            "user": {
                "id": existing_user.id,
                "username": existing_user.username,
                "is_admin": existing_user.is_admin,
                "is_super_admin": existing_user.is_super_admin,
                "societa_id": existing_user.societa_id,
                "nome": existing_user.nome,
                "cognome": existing_user.cognome,
                "ruolo": existing_user.ruolo
            },
            "requires_registration": False,
            "is_mobile": is_mobile
        })
        # Stesso motivo del login: nel browser il JWT deve stare nel cookie httpOnly, non in
        # localStorage. Il body resta per il percorso mobile (intent:// verso l'APK).
        imposta_cookie_sessione(resp, token, request)
        return _clear_oauth_cookies(resp)

    if not invito:
        print("Google OAuth: callback senza invito")
        raise HTTPException(status_code=400, detail="Nessun account THOF trovato per questa email Google. Contatta un amministratore.")

    # Verify society exists
    societa = db.query(Societa).filter(Societa.id == invito.societa_id).first()
    if not societa:
        print("Google OAuth: callback società non trovata")
        raise HTTPException(status_code=404, detail="Società associata all'invito non trovata")

    categoria_invito = db.query(Categoria).filter(Categoria.id == invito.categoria_id).first() if invito.categoria_id else None

    print("Google OAuth: callback ok, emissione reg_token")
    # Emi un reg_token temporaneo firmato: prova che questo utente ha
    # completato la callback OAuth. Serve a POST /google/registra.
    reg_token = jwt.encode({
        "invito_token": invito.token,
        "google_sub": google_sub,
        "exp": datetime.now(timezone.utc) + timedelta(minutes=10)
    }, SECRET_KEY, algorithm=ALGORITHM)

    name_parts = google_name.split(" ", 1)
    resp = JSONResponse({
        "requires_registration": True,
        "reg_token": reg_token,
        "google_email": google_email,
        "google_name": google_name,
        "google_nome": name_parts[0] if len(name_parts) > 0 else "",
        "google_cognome": name_parts[1] if len(name_parts) > 1 else "",
        "ruolo": invito.ruolo,
        "societa_id": invito.societa_id,
        "societa_nome": societa.nome,
        "categoria_id": invito.categoria_id,
        "categoria_nome": f"{categoria_invito.anno} {categoria_invito.nome}" if categoria_invito else None,
        "is_mobile": is_mobile
    })
    return _clear_oauth_cookies(resp)


class RegistrazioneData(BaseModel):
    nome: str
    cognome: str
    cellulare: str
    data_nascita: str
    codice_fiscale: str
    tesserino: Optional[str] = None
    reg_token: str


@router.post("/google/registra")
def registra_utente_google(
    data: RegistrazioneData,
    request: Request,
    db: Session = Depends(get_db)
):
    """Crea utente dopo Google OAuth + form registrazione.
    Richiede il reg_token emesso dal callback (prova di possesso Google)."""
    from datetime import datetime as dt

    # Verifica il reg_token firmato: chi chiama deve aver completato il callback
    try:
        payload = jwt.decode(data.reg_token, SECRET_KEY, algorithms=[ALGORITHM])
        invito_token = payload.get("invito_token")
        google_sub = payload.get("google_sub")
    except JWTError:
        raise HTTPException(status_code=400, detail="Sessione di registrazione non valida o scaduta. Riprova.")
    if not invito_token:
        raise HTTPException(status_code=400, detail="Sessione di registrazione non valida")

    # Verify invitation
    invito = get_invitation(db, invito_token)
    if not invito:
        raise HTTPException(status_code=404, detail="Invito non trovato")
    if is_invitation_used(invito):
        raise HTTPException(status_code=400, detail="Invito già utilizzato")
    if is_invitation_expired(invito):
        raise HTTPException(status_code=400, detail="Invito scaduto")

    email_norm = invito.email.lower()
    if db.query(Utente).filter(func.lower(Utente.username) == email_norm).first():
        raise HTTPException(status_code=400, detail="Utente già esistente")
    if google_sub and db.query(Utente).filter(Utente.google_sub == google_sub).first():
        raise HTTPException(status_code=400, detail="Account Google già associato a un altro utente")

    # Parse date
    try:
        data_nascita = dt.strptime(data.data_nascita, "%Y-%m-%d").date()
    except ValueError:
        raise HTTPException(status_code=400, detail="Data di nascita non valida")

    # Create user (no password hash needed for Google-only)
    is_admin = 1 if invito.ruolo == "admin" else 0
    is_super = 1 if invito.ruolo == "super_admin" else 0

    utente = Utente(
        username=email_norm,
        password_hash=None,
        google_sub=google_sub or None,
        is_admin=is_admin,
        is_super_admin=is_super,
        societa_id=invito.societa_id,
        nome=format_nome(data.nome),
        cognome=format_cognome(data.cognome),
        data_nascita=data_nascita,
        codice_fiscale=data.codice_fiscale.upper() if data.codice_fiscale else None,
        cellulare=data.cellulare,
        tesserino=data.tesserino,
        ruolo=invito.ruolo
    )
    db.add(utente)
    db.commit()
    db.refresh(utente)

    if invito.categoria_id and invito.ruolo in {"mister", "dirigente"}:
        db.add(UtenteCategoria(
            utente_id=utente.id,
            categoria_id=invito.categoria_id,
            ruolo=invito.ruolo
        ))
        db.commit()

    # Mark invitation as used
    invito.usato = True
    db.commit()

    # Create JWT
    token = create_token({
        "sub": utente.username,
        "is_admin": utente.is_admin,
        "societa_id": utente.societa_id,
        "is_super_admin": utente.is_super_admin,
        "tv": getattr(utente, "token_version", 1) or 1,
    })

    resp = JSONResponse({
        "access_token": token,
        "token_type": "bearer",
        "user": {
            "id": utente.id,
            "username": utente.username,
            "is_admin": utente.is_admin,
            "is_super_admin": utente.is_super_admin,
            "societa_id": utente.societa_id,
            "nome": utente.nome,
            "cognome": utente.cognome,
            "ruolo": utente.ruolo
        }
    })
    # Come login e callback: il browser riceve il JWT nel cookie httpOnly, il body resta
    # per il percorso mobile (l'APK lo riceve via intent:// e usa Bearer).
    imposta_cookie_sessione(resp, token, request)
    return resp
