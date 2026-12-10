import os
import secrets
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException, Request, Query
from sqlalchemy.orm import Session
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError
from .. import models, schemas
from ..database import get_db
from ..routers.auth import get_current_user, get_super_admin
from ..core.security import get_persona_staff, get_persona_admin, check_societa
from ..models import Utente, UtenteCategoria
from ..rate_limit import limiter
from ..utils.codice_fiscale import genera_codice_fiscale
from ..core import encryption
from ..core.naming import format_nome, format_cognome
from ..core.deps import get_societa_filter, resolve_tenant_societa_id
from ..core.tesseramento import frammento_tesserato
from ..core.encryption import (
    safe_encrypt,
    safe_decrypt,
    safe_decrypt_with_key,
    safe_encrypt_with_key,
)
from typing import Optional

router = APIRouter(prefix="/persone", tags=["persone"])

SENSITIVE_FIELDS = frozenset(['codice_fiscale', 'tel_papa', 'tel_mamma', 'tel_ragazzo', 'tel_nonni', 'anamnesi',
                               'prof_papa', 'prof_mamma', 'nome_papa', 'nome_mamma', 'comune_nato',
                               'totale_da_pagare', 'rata_iscrizione', 'rata1', 'rata2', 'rata3', 'rata4', 'rata_saldo'])

@router.get("/")
@limiter.limit("60/minute")
def get_persone(
    request: Request,
    categoria_id: Optional[int] = None,
    societa_id: Optional[int] = Query(None),
    includi_usciti: bool = Query(False),
    db: Session = Depends(get_db),
    current_user: Utente = Depends(get_current_user)
):
    societa_id = get_societa_filter(current_user, societa_id, request)
    is_admin = current_user.is_admin or current_user.is_super_admin or current_user.ruolo == 'segreteria'

    # Se la categoria è Portieri (is_portieri=1), restituisci tutti i portieri di tutte le categorie
    is_portieri = False
    if categoria_id:
        cat_row = db.execute(text("SELECT is_portieri FROM categorie WHERE id = :id"), {"id": categoria_id}).first()
        is_portieri = cat_row and cat_row.is_portieri == 1

    cat_label = ", CASE WHEN pc.anno IS NOT NULL THEN pc.nome || ' ' || pc.anno::text ELSE pc.nome END as categoria_nome" if is_portieri else ""

    can_see_sensitive = is_admin or current_user.ruolo == 'infermeria'
    if not can_see_sensitive and current_user.ruolo == 'mister' and categoria_id:
        assegnato = db.query(UtenteCategoria).filter(
            UtenteCategoria.utente_id == current_user.id,
            UtenteCategoria.categoria_id == categoria_id
        ).first()
        if assegnato:
            can_see_sensitive = True

    if is_admin:
        query = f"""
            SELECT p.id, p.nome, p.cognome, p.gruppo_id, p.categoria_id,
                    p.data_nascita, p.sesso, p.codice_fiscale, p.matricola,
                    p.numero_maglia, p.scadenza_certificato, p.societa_id,
                    p.residenza, p.indirizzo, p.cittadinanza, p.tel_papa, p.tel_mamma,
                    p.email1, p.email2, p.prof_papa, p.prof_mamma, p.nome_papa, p.nome_mamma, p.comune_nato,
                    p.anamnesi, p.taglia, p.note,
                    p.totale_da_pagare, p.rata_iscrizione, p.rata1, p.rata2, p.rata3, p.rata4, p.rata_saldo,
                    p.pagamenti_in_regola,
                    p.tel_ragazzo, p.tel_nonni, p.societa_provenienza, p.scadenza_certificato_2,
                    p.ricevuta_preiscrizione, p.ricevuta_iscrizione, p.ricevuta_saldo,
                    p.safeguarding_accettato, p.regole_accettate, p.dotazione_materiale,
                    p.data_uscita
                    {cat_label}
            FROM persone p
            LEFT JOIN categorie pc ON p.categoria_id = pc.id
        """
    elif can_see_sensitive:
        query = f"""
            SELECT p.id, p.nome, p.cognome, p.gruppo_id, p.categoria_id,
                    p.data_nascita, p.sesso, p.codice_fiscale, p.matricola,
                    p.numero_maglia, p.scadenza_certificato, p.societa_id,
                    p.residenza, p.indirizzo, p.cittadinanza, p.tel_papa, p.tel_mamma,
                    p.email1, p.email2, p.prof_papa, p.prof_mamma, p.nome_papa, p.nome_mamma, p.comune_nato,
                    p.anamnesi, p.taglia, p.note,
                    p.pagamenti_in_regola,
                    p.tel_ragazzo, p.tel_nonni, p.societa_provenienza, p.scadenza_certificato_2,
                    p.safeguarding_accettato, p.regole_accettate, p.dotazione_materiale,
                    p.data_uscita
                    {cat_label}
            FROM persone p
            LEFT JOIN categorie pc ON p.categoria_id = pc.id
        """
    else:
        query = f"""
            SELECT p.id, p.nome, p.cognome, p.gruppo_id, p.categoria_id,
                    p.data_nascita, p.sesso, p.comune_nato, p.matricola,
                    p.numero_maglia, p.scadenza_certificato, p.societa_id,
                    p.residenza, p.indirizzo, p.cittadinanza,
                    p.email1, p.email2, p.taglia, p.note,
                    p.pagamenti_in_regola,
                    p.data_uscita
                    {cat_label}
            FROM persone p
            LEFT JOIN categorie pc ON p.categoria_id = pc.id
        """

    conditions = []
    params = {}
    if is_portieri:
        # Tutti i giocatori nei gruppi "Portieri" di tutte le categorie attive
        conditions.append("""p.gruppo_id IN (
            SELECT g.id FROM gruppi g
            INNER JOIN categorie c ON g.categoria_id = c.id
            WHERE LOWER(g.nome) = 'portieri' AND c.is_archiviata = 0
        )""")
    elif categoria_id:
        conditions.append("p.categoria_id = :cid")
        params["cid"] = categoria_id
    if societa_id:
        # Usa COALESCE per includere persone con societa_id NULL ma categoria con societa_id valido
        conditions.append("COALESCE(p.societa_id, pc.societa_id) = :sid")
        params["sid"] = societa_id
    if not includi_usciti:
        # La regola sta in `core/tesseramento.py`, perche' e' la stessa dell'importazione dei
        # giocatori dall'anno scorso, dei conteggi di Convocazioni e del guard del foglio torneo:
        # quattro porte, una regola sola. Qui e' il punto che le chiude tutte e venti le schermate
        # che pescano il roster da `GET /persone/`.
        #
        # La riga di anagrafica RESTA: e' questa la strada non distruttiva per un trasferimento,
        # perche' `registro`, `valutazioni`, `infortuni` e `schede_allenamento` sono agganciati a
        # persona_id e sopravvivono finche' esiste la riga. `DELETE /persone/{id}` fa il contrario
        # e si porta via anche quello storico.
        #
        # Nessun gate di ruolo su `includi_usciti`: chi ha un login vede gia' il roster della
        # propria societa' col filtro e senza. Il filtro serve a NON proporre un ragazzo che non
        # c'e' piu' (sarebbe convocabile e finirebbe nel foglio da consegnare), non a nasconderlo.
        conditions.append(frammento_tesserato("p"))

    if conditions:
        query += " WHERE " + " AND ".join(conditions)
    query += " ORDER BY p.cognome"

    rows = db.execute(text(query), params).fetchall()

    results = []
    for row in rows:
        if can_see_sensitive:
            r = decrypt_row(db, row)
        else:
            r = dict(row._mapping) if hasattr(row, '_mapping') else dict(row)
        results.append(r)

    return results

FINANCIAL_FIELDS = frozenset([
    'totale_da_pagare', 'rata_iscrizione', 'rata1', 'rata2', 'rata3', 'rata4', 'rata_saldo',
    'pagamenti_in_regola', 'ricevuta_preiscrizione', 'ricevuta_iscrizione', 'ricevuta_saldo',
])


def _valida_refs_tenant(db: Session, societa_id: Optional[int], categoria_id: Optional[int], gruppo_id: Optional[int]):
    if not societa_id:
        return
    if categoria_id is not None:
        cat = db.execute(text("SELECT societa_id FROM categorie WHERE id = :id"), {"id": categoria_id}).first()
        if not cat:
            raise HTTPException(status_code=404, detail="Categoria non trovata")
        if cat.societa_id != societa_id:
            raise HTTPException(status_code=403, detail="Non autorizzato su questa categoria")
    if gruppo_id is not None:
        grp = db.execute(text("SELECT societa_id FROM gruppi WHERE id = :id"), {"id": gruppo_id}).first()
        if not grp:
            raise HTTPException(status_code=404, detail="Gruppo non trovato")
        if grp.societa_id != societa_id:
            raise HTTPException(status_code=403, detail="Non autorizzato su questo gruppo")


@router.post("/")
def create_persona(p: schemas.PersonaCreate, request: Request = None, db: Session = Depends(get_db), current_user: Utente = Depends(get_persona_staff)):
    societa_id = resolve_tenant_societa_id(current_user, getattr(p, 'societa_id', None), request, categoria_id=p.categoria_id, db=db)
    data = p.model_dump()
    is_segreteria = current_user.is_admin or current_user.is_super_admin or current_user.ruolo == 'segreteria'
    # Nessun ragazzo nasce gia' uscito, e comunque non lo scrive un mister: stesso gate della
    # PUT, perche' `POST /persone/` e' aperto agli stessi quattro ruoli.
    if data.get("data_uscita") and not is_segreteria:
        raise HTTPException(status_code=403, detail="Solo la segreteria puo' registrare una data uscita")
    if not current_user.is_super_admin:
        _valida_refs_tenant(db, societa_id, data.get("categoria_id"), data.get("gruppo_id"))
    if not is_segreteria:
        for campo in FINANCIAL_FIELDS:
            if campo != "pagamenti_in_regola" and data.get(campo) is not None:
                data[campo] = None
        data["pagamenti_in_regola"] = True
    data["societa_id"] = societa_id
    if data.get("pagamenti_in_regola") is None:
        data["pagamenti_in_regola"] = True
    data["cognome"] = format_cognome(data.get("cognome") or "")
    data["nome"] = format_nome(data.get("nome") or "")
    
    if data.get("codice_fiscale"):
        data["codice_fiscale"] = safe_encrypt(db, data["codice_fiscale"])
    if data.get("tel_papa"):
        data["tel_papa"] = safe_encrypt(db, data["tel_papa"])
    if data.get("tel_mamma"):
        data["tel_mamma"] = safe_encrypt(db, data["tel_mamma"])
    if data.get("tel_ragazzo"):
        data["tel_ragazzo"] = safe_encrypt(db, data["tel_ragazzo"])
    if data.get("tel_nonni"):
        data["tel_nonni"] = safe_encrypt(db, data["tel_nonni"])

    persona = models.Persona(**data)
    db.add(persona); db.commit(); db.refresh(persona)
    return persona

@router.put("/{persona_id}")
def update_persona(persona_id: int, p: schemas.PersonaCreate, db: Session = Depends(get_db), current_user: Utente = Depends(get_persona_staff)):
    persona = db.query(models.Persona).filter(models.Persona.id == persona_id).first()
    if not persona:
        raise HTTPException(status_code=404, detail="Persona non trovata")
    societa_id = get_societa_filter(current_user)
    if societa_id and persona.societa_id != societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato")
    # Solo i campi davvero presenti nel payload, None compreso. Prima si usava
    # p.dict(exclude_none=True), che rendeva impossibile svuotare un campo: la segreteria
    # cancellava un telefono o un codice fiscale sbagliato nel form, salvava, e il valore
    # restava li'. Non si puo' semplicemente togliere exclude_none perche' questa rotta e'
    # chiamata anche con payload parziali ({rata1: null}, {pagamenti_in_regola: value}) e
    # cosi' si azzererebbero nome, codice fiscale e telefoni a ogni modifica di una rata.
    presenti = p.model_fields_set
    is_segreteria = current_user.is_admin or current_user.is_super_admin or current_user.ruolo == 'segreteria'
    if "data_uscita" in presenti and p.data_uscita != persona.data_uscita:
        if not is_segreteria:
            raise HTTPException(
                status_code=403,
                detail="Solo la segreteria puo' registrare o togliere la data uscita di un ragazzo"
            )
    data = {k: v for k, v in p.model_dump().items() if k in presenti}
    # C-01: nessun utente non super_admin puo' spostare una persona su un'altra societa'
    if not current_user.is_super_admin:
        if "societa_id" in data and data["societa_id"] is not None and data["societa_id"] != persona.societa_id:
            raise HTTPException(status_code=403, detail="Non autorizzato a cambiare società")
        data.pop("societa_id", None)
        _valida_refs_tenant(
            db,
            persona.societa_id,
            data.get("categoria_id") if "categoria_id" in data else None,
            data.get("gruppo_id") if "gruppo_id" in data else None,
        )
    # Campi contabili/pagamenti riservati ad admin/segreteria: se un ruolo diverso prova a
    # modificarne il valore rispetto a quello salvato, rifiuta; se li rimanda invariati (es.
    # payload completo dalla scheda), li scarta silenziosamente.
    if not is_segreteria:
        for campo in list(data.keys()):
            if campo in FINANCIAL_FIELDS:
                attuale = getattr(persona, campo, None)
                nuovo = data[campo]
                if nuovo is not None and nuovo != attuale:
                    raise HTTPException(
                        status_code=403,
                        detail="Solo admin e segreteria possono modificare i dati contabili"
                    )
                data.pop(campo, None)
    if data.get("cognome"): data["cognome"] = format_cognome(data["cognome"])
    if data.get("nome"): data["nome"] = format_nome(data["nome"])

    if data.get("codice_fiscale"):
        data["codice_fiscale"] = safe_encrypt(db, data["codice_fiscale"])
    if data.get("tel_papa"):
        data["tel_papa"] = safe_encrypt(db, data["tel_papa"])
    if data.get("tel_mamma"):
        data["tel_mamma"] = safe_encrypt(db, data["tel_mamma"])
    if data.get("tel_ragazzo"):
        data["tel_ragazzo"] = safe_encrypt(db, data["tel_ragazzo"])
    if data.get("tel_nonni"):
        data["tel_nonni"] = safe_encrypt(db, data["tel_nonni"])

    for key, value in data.items():
        setattr(persona, key, value)
    db.commit(); db.refresh(persona)
    return persona

@router.patch("/{persona_id}/certificato")
def update_scadenza_certificato(
    persona_id: int,
    p: schemas.PersonaCertificatoUpdate,
    db: Session = Depends(get_db),
    current_user: Utente = Depends(get_persona_staff),
):
    persona = db.query(models.Persona).filter(models.Persona.id == persona_id).first()
    if not persona:
        raise HTTPException(status_code=404, detail="Persona non trovata")
    societa_id = get_societa_filter(current_user)
    if societa_id and persona.societa_id != societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato")

    persona.scadenza_certificato = p.scadenza_certificato
    db.commit()
    db.refresh(persona)
    return {
        "ok": True,
        "id": persona.id,
        "scadenza_certificato": str(persona.scadenza_certificato) if persona.scadenza_certificato else None,
    }

@router.delete("/{persona_id}")
def delete_persona(persona_id: int, db: Session = Depends(get_db), current_user: Utente = Depends(get_persona_admin)):
    persona = db.query(models.Persona).filter(models.Persona.id == persona_id).first()
    if not persona:
        raise HTTPException(status_code=404, detail="Persona non trovata")
    societa_id = get_societa_filter(current_user)
    if societa_id and persona.societa_id != societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato")
    try:
        db.query(models.Registro).filter(models.Registro.persona_id == persona_id).delete(synchronize_session=False)
        db.query(models.Valutazione).filter(models.Valutazione.persona_id == persona_id).delete(synchronize_session=False)
        db.query(models.Infortunio).filter(models.Infortunio.persona_id == persona_id).delete(synchronize_session=False)
        db.query(models.SchedaAllenamento).filter(models.SchedaAllenamento.persona_id == persona_id).delete(synchronize_session=False)
        db.query(models.ListaTorneoGiocatore).filter(models.ListaTorneoGiocatore.persona_id == persona_id).delete(synchronize_session=False)
        db.query(models.ConvocazioneGiocatore).filter(models.ConvocazioneGiocatore.persona_id == persona_id).delete(synchronize_session=False)
        db.query(models.Openday).filter(models.Openday.persona_id == persona_id).delete(synchronize_session=False)
        db.delete(persona)
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(status_code=409, detail="Eliminazione non riuscita: ci sono dati collegati che impediscono la cancellazione.")
    return {"ok": True}

@router.post("/genera-cf")
def genera_cf(data: dict, db: Session = Depends(get_db), current_user: Utente = Depends(get_persona_staff)):
    try:
        cf = genera_codice_fiscale(
            nome=data.get("nome"),
            cognome=data.get("cognome"),
            data_nascita=data.get("data_nascita"),
            sesso=data.get("sesso"),
            comune_nato=data.get("comune_nato"),
        )
        return {"codice_fiscale": cf}
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))

# --- Public endpoints (no authentication required) ---

def decrypt_row(db: Session, row) -> dict:
    r = dict(row._mapping) if hasattr(row, '_mapping') else dict(row)
    for field in ['codice_fiscale', 'tel_papa', 'tel_mamma', 'tel_ragazzo', 'tel_nonni']:
        if field in r and r[field]:
            r[field] = safe_decrypt(db, r.get(field))
    return r

@router.get("/public/categoria/{categoria_id}")
def get_public_categoria(categoria_id: int, db: Session = Depends(get_db)):
    row = db.execute(text("SELECT id, nome, stagione FROM categorie WHERE id = :id"), {"id": categoria_id}).first()
    if not row:
        raise HTTPException(status_code=404, detail="Categoria non trovata")
    return dict(row._mapping) if hasattr(row, '_mapping') else dict(row)

TOKEN_PUBBICO_GIORNI = int(os.environ.get("PUBLIC_LINK_GIORNI", "30"))


def _adesso_utc():
    """Naive UTC: la colonna e' TIMESTAMP senza fuso, confrontare con un valore tz-aware
    darebbe errori di confronto o confronti silenziosamente sbagliati."""
    return datetime.now(timezone.utc).replace(tzinfo=None)


def _persona_da_token(db: Session, token: str):
    """Il token di possesso e' l'unica credenziale del form pubblico: 32 byte casuali, con
    scadenza, revocabile rigenerandolo. Non basta piu' conoscere l'ID della persona, che e'
    sequenziale e quindi enumerabile da chiunque.
    """
    if not token or len(token) < 16:
        raise HTTPException(status_code=404, detail="Link non valido")
    persona = db.query(models.Persona).filter(models.Persona.public_token == token).first()
    if not persona:
        raise HTTPException(status_code=404, detail="Link non valido")
    if persona.public_token_scadenza and persona.public_token_scadenza < _adesso_utc():
        raise HTTPException(status_code=410, detail="Link scaduto: chiedi un nuovo link alla segreteria")
    return persona


@router.post("/{persona_id}/public-link")
def genera_link_pubblico(
    persona_id: int,
    db: Session = Depends(get_db),
    current_user: Utente = Depends(get_persona_staff)
):
    """Conia (o rigenera) il link del form d'iscrizione per una persona. Ogni chiamata invalida
    il link precedente, quindi e' anche lo strumento di revoca.
    """
    persona = db.query(models.Persona).filter(models.Persona.id == persona_id).first()
    if not persona:
        raise HTTPException(status_code=404, detail="Persona non trovata")
    sid = get_societa_filter(current_user)
    if sid and persona.societa_id != sid:
        raise HTTPException(status_code=403, detail="Non autorizzato")
    persona.public_token = secrets.token_urlsafe(32)
    persona.public_token_scadenza = _adesso_utc() + timedelta(days=TOKEN_PUBBICO_GIORNI)
    db.commit()
    return {
        "token": persona.public_token,
        "scadenza": persona.public_token_scadenza.isoformat(),
        "giorni": TOKEN_PUBBICO_GIORNI,
    }


@router.get("/public/by-token/{token}")
@limiter.limit("10/minute")
def get_public_persona_by_token(request: Request, token: str, db: Session = Depends(get_db)):
    persona = _persona_da_token(db, token)
    # Stesse colonne di prima: nessun campo cifrato (codice fiscale e telefoni) esce da qui,
    # quindi il token non amplia l'esposizione oltre quello che il form gia' mostrava.
    query = """
        SELECT p.id, p.nome, p.cognome, p.gruppo_id, p.categoria_id,
                p.data_nascita, p.matricola,
                p.numero_maglia, p.scadenza_certificato,
                p.residenza, p.indirizzo, p.cittadinanza,
                p.email1, p.email2, p.taglia,
                p.note
        FROM persone p
        WHERE p.id = :id
    """
    row = db.execute(text(query), {"id": persona.id}).first()
    if not row:
        raise HTTPException(status_code=404, detail="Persona non trovata")
    result = dict(row._mapping) if hasattr(row, '_mapping') else dict(row)
    gruppo = db.execute(text("SELECT nome FROM gruppi WHERE id = :id"), {"id": result.get("gruppo_id")}).first()
    result["gruppo_nome"] = gruppo.nome if gruppo else None
    return result

@router.put("/public/by-token/{token}")
@limiter.limit("10/minute")
def update_public_persona_by_token(request: Request, token: str, p: schemas.PersonaCreate, db: Session = Depends(get_db)):
    persona = _persona_da_token(db, token)
    allowed_fields = {"nome", "cognome", "residenza", "indirizzo", "cittadinanza", "email1", "email2", "tel_papa", "tel_mamma", "anamnesi", "taglia", "note"}
    data = {k: v for k, v in p.dict(exclude_none=True).items() if k in allowed_fields}
    if "cognome" in data: data["cognome"] = format_cognome(data["cognome"])
    if "nome" in data: data["nome"] = format_nome(data["nome"])
    if data.get("tel_papa"):
        data["tel_papa"] = safe_encrypt(db, data["tel_papa"])
    if data.get("tel_mamma"):
        data["tel_mamma"] = safe_encrypt(db, data["tel_mamma"])
    for key, value in data.items():
        setattr(persona, key, value)
    db.commit(); db.refresh(persona)
    return {"ok": True}

@router.post("/public/")
@limiter.limit("5/minute")
def create_public_persona(request: Request, p: schemas.PersonaCreate, db: Session = Depends(get_db)):
    allowed_fields = {"nome", "cognome", "categoria_id", "residenza", "indirizzo", "cittadinanza", "email1", "email2", "tel_papa", "tel_mamma", "anamnesi", "taglia", "note", "data_nascita", "matricola", "numero_maglia", "scadenza_certificato"}
    data = {k: v for k, v in p.dict(exclude_none=True).items() if k in allowed_fields}
    data["cognome"] = format_cognome(data.get("cognome") or "")
    data["nome"] = format_nome(data.get("nome") or "")
    if not data.get("nome") or not data.get("cognome"):
        raise HTTPException(status_code=400, detail="Nome e cognome sono obbligatori")
    if not data.get("categoria_id"):
        raise HTTPException(status_code=400, detail="Categoria_id è richiesto")
    cat = db.execute(text("SELECT societa_id FROM categorie WHERE id = :id"), {"id": data["categoria_id"]}).first()
    if not cat:
        raise HTTPException(status_code=400, detail="Categoria non trovata")
    data["societa_id"] = cat.societa_id
    if data.get("tel_papa"):
        data["tel_papa"] = safe_encrypt(db, data["tel_papa"])
    if data.get("tel_mamma"):
        data["tel_mamma"] = safe_encrypt(db, data["tel_mamma"])
    persona = models.Persona(**data)
    persona.public_token = secrets.token_urlsafe(32)
    persona.public_token_scadenza = _adesso_utc() + timedelta(days=TOKEN_PUBBICO_GIORNI)
    db.add(persona); db.commit(); db.refresh(persona)
    # Il token torna subito: dopo la creazione il form continua a salvare con la PUT, che ormai
    # richiede il token. Senza restituirlo, il secondo salvataggio non avrebbe come autenticarsi.
    return {"id": persona.id, "token": persona.public_token, "ok": True}

@router.put("/encryption-key")
def update_encryption_key(
    data: dict,
    db: Session = Depends(get_db),
    current_user: Utente = Depends(get_super_admin),
    reencrypt: bool = False
):
    new_key = data.get("key")
    old_key = data.get("old_key", encryption.ENCRYPTION_KEY)
    if not new_key or not isinstance(new_key, str) or len(new_key) < 16:
        raise HTTPException(status_code=400, detail="Chiave non valida (min 16 caratteri)")
    
    if reencrypt:
        rows = db.execute(text("SELECT id, codice_fiscale, tel_papa, tel_mamma FROM persone")).fetchall()
        updated = 0
        for row in rows:
            persona_id = row.id
            old_cf = row.codice_fiscale
            old_papa = row.tel_papa
            old_mamma = row.tel_mamma

            decrypted_cf = safe_decrypt_with_key(db, old_cf, old_key)
            if not decrypted_cf:
                decrypted_cf = safe_decrypt_with_key(db, old_cf, encryption.ENCRYPTION_KEY)

            decrypted_papa = safe_decrypt_with_key(db, old_papa, old_key)
            if not decrypted_papa:
                decrypted_papa = safe_decrypt_with_key(db, old_papa, encryption.ENCRYPTION_KEY)

            decrypted_mamma = safe_decrypt_with_key(db, old_mamma, old_key)
            if not decrypted_mamma:
                decrypted_mamma = safe_decrypt_with_key(db, old_mamma, encryption.ENCRYPTION_KEY)

            if decrypted_cf or decrypted_papa or decrypted_mamma:
                new_cf = safe_encrypt_with_key(db, decrypted_cf, new_key) if decrypted_cf else None
                new_papa = safe_encrypt_with_key(db, decrypted_papa, new_key) if decrypted_papa else None
                new_mamma = safe_encrypt_with_key(db, decrypted_mamma, new_key) if decrypted_mamma else None

                db.execute(text(
                    "UPDATE persone SET codice_fiscale = :cf, tel_papa = :papa, tel_mamma = :mamma WHERE id = :id"
                ), {"cf": new_cf, "papa": new_papa, "mamma": new_mamma, "id": persona_id})
                updated += 1

        db.commit()
        encryption.set_encryption_key(new_key)
        return {"ok": True, "message": f"Chiave aggiornata e {updated} record ricifrati"}

    encryption.set_encryption_key(new_key)
    return {"ok": True, "message": "Chiave aggiornata"}
