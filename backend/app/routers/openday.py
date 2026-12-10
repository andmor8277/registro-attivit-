from fastapi import APIRouter, Depends, HTTPException, Request, Query
from sqlalchemy.orm import Session
from sqlalchemy import text
from datetime import datetime
from .. import models, schemas
from ..database import get_db
from ..routers.auth import get_current_user
from ..core.security import get_segreteria
from ..models import Utente
from ..schemas import OpendayCreate, OpendayUpdate
from ..core.deps import get_societa_filter, resolve_tenant_societa_id
from ..core.encryption import safe_encrypt, safe_decrypt
from typing import Optional

router = APIRouter()

@router.get("/")
def get_openday(
    societa_id: Optional[int] = Query(None),
    request: Request = None,
    current_user: Utente = Depends(get_segreteria),
    db: Session = Depends(get_db)
):
    eff_soc = get_societa_filter(current_user, societa_id, request)
    if eff_soc is not None:
        query = """
            SELECT o.id, o.nome, o.cognome, o.data_nascita, o.iscritto, o.persona_id, o.creato_il,
                   o.date_prova, o.nulla_osta, o.certificato_medico, o.scadenza_certificato,
                   o.tel_papa, o.tel_mamma, o.email_papa, o.email_mamma,
                   pc.anno as categoria_anno, pc.nome as categoria_nome, pc.id as categoria_id
            FROM openday o
            LEFT JOIN persone p ON o.persona_id = p.id
            LEFT JOIN categorie pc ON p.categoria_id = pc.id
            WHERE o.societa_id = :sid
            ORDER BY o.iscritto DESC, o.cognome, o.nome
        """
        rows = db.execute(text(query), {"sid": eff_soc}).fetchall()
    else:
        query = """
            SELECT o.id, o.nome, o.cognome, o.data_nascita, o.iscritto, o.persona_id, o.creato_il,
                   o.date_prova, o.nulla_osta, o.certificato_medico, o.scadenza_certificato,
                   o.tel_papa, o.tel_mamma, o.email_papa, o.email_mamma,
                   pc.anno as categoria_anno, pc.nome as categoria_nome, pc.id as categoria_id
            FROM openday o
            LEFT JOIN persone p ON o.persona_id = p.id
            LEFT JOIN categorie pc ON p.categoria_id = pc.id
            ORDER BY o.iscritto DESC, o.cognome, o.nome
        """
        rows = db.execute(text(query)).fetchall()
    result = []
    for r in rows:
        d = dict(r._mapping)
        d['date_prova'] = d['date_prova'] if d['date_prova'] else []
        if d.get('tel_papa'):
            d['tel_papa'] = safe_decrypt(db, d['tel_papa'])
        if d.get('tel_mamma'):
            d['tel_mamma'] = safe_decrypt(db, d['tel_mamma'])
        result.append(d)
    return result

def format_cognome(val):
    return val.upper() if val else val

def format_nome(val):
    if not val: return val
    return ' '.join(w[:1].upper() + w[1:].lower() for w in val.split())

@router.post("/")
def create_openday(
    entry: OpendayCreate,
    societa_id: Optional[int] = Query(None),
    request: Request = None,
    current_user: Utente = Depends(get_segreteria),
    db: Session = Depends(get_db)
):
    eff_soc = resolve_tenant_societa_id(current_user, societa_id, request)
    if not eff_soc:
        raise HTTPException(status_code=400, detail="Specificare una societa_id valida")
    o = models.Openday(
        societa_id=eff_soc,
        nome=format_nome(entry.nome),
        cognome=format_cognome(entry.cognome),
        data_nascita=entry.data_nascita,
        date_prova=entry.date_prova or [],
        nulla_osta=entry.nulla_osta or False,
        certificato_medico=entry.certificato_medico or False,
        scadenza_certificato=entry.scadenza_certificato,
        tel_papa=safe_encrypt(db, entry.tel_papa) if entry.tel_papa else None,
        tel_mamma=safe_encrypt(db, entry.tel_mamma) if entry.tel_mamma else None,
        email_papa=entry.email_papa,
        email_mamma=entry.email_mamma,
        creato_il=datetime.now()
    )
    db.add(o)
    db.commit()
    db.refresh(o)
    return {
        "id": o.id, "nome": o.nome, "cognome": o.cognome,
        "data_nascita": str(o.data_nascita), "iscritto": False, "persona_id": None,
        "date_prova": o.date_prova or [], "nulla_osta": o.nulla_osta,
        "certificato_medico": o.certificato_medico, "scadenza_certificato": str(o.scadenza_certificato) if o.scadenza_certificato else None,
        "tel_papa": safe_decrypt(db, o.tel_papa) if o.tel_papa else None,
        "tel_mamma": safe_decrypt(db, o.tel_mamma) if o.tel_mamma else None,
        "email_papa": o.email_papa, "email_mamma": o.email_mamma
    }

@router.put("/{entry_id}")
def update_openday(entry_id: int, entry: OpendayUpdate, request: Request = None, current_user: Utente = Depends(get_segreteria), db: Session = Depends(get_db)):
    o = db.query(models.Openday).filter(models.Openday.id == entry_id).first()
    if not o:
        raise HTTPException(status_code=404, detail="Non trovato")
    eff_soc = get_societa_filter(current_user, None, request)
    if eff_soc is not None and o.societa_id != eff_soc:
        raise HTTPException(status_code=403, detail="Non autorizzato")
    fields = entry.model_dump(exclude_unset=True)
    for field, val in fields.items():
        if field == "cognome" and val is not None: val = format_cognome(val)
        if field == "nome" and val is not None: val = format_nome(val)
        if field in ("tel_papa", "tel_mamma") and val:
            val = safe_encrypt(db, val)
        setattr(o, field, val)
    db.commit()
    db.refresh(o)
    return {
        "id": o.id, "nome": o.nome, "cognome": o.cognome,
        "data_nascita": str(o.data_nascita), "iscritto": o.iscritto, "persona_id": o.persona_id,
        "date_prova": o.date_prova or [], "nulla_osta": o.nulla_osta,
        "certificato_medico": o.certificato_medico, "scadenza_certificato": str(o.scadenza_certificato) if o.scadenza_certificato else None,
        "tel_papa": safe_decrypt(db, o.tel_papa) if o.tel_papa else None,
        "tel_mamma": safe_decrypt(db, o.tel_mamma) if o.tel_mamma else None,
        "email_papa": o.email_papa, "email_mamma": o.email_mamma
    }

@router.delete("/{entry_id}")
def delete_openday(entry_id: int, request: Request = None, current_user: Utente = Depends(get_segreteria), db: Session = Depends(get_db)):
    o = db.query(models.Openday).filter(models.Openday.id == entry_id).first()
    if not o:
        raise HTTPException(status_code=404, detail="Non trovato")
    eff_soc = get_societa_filter(current_user, None, request)
    if eff_soc is not None and o.societa_id != eff_soc:
        raise HTTPException(status_code=403, detail="Non autorizzato")
    persona_id = o.persona_id
    db.delete(o)
    db.commit()
    if persona_id:
        p = db.query(models.Persona).filter(models.Persona.id == persona_id).first()
        if p:
            try:
                db.delete(p)
                db.commit()
            except Exception:
                db.rollback()
    return {"ok": True}

@router.post("/{entry_id}/iscrivi")
def iscrivi_openday(entry_id: int, request: Request = None, current_user: Utente = Depends(get_segreteria), db: Session = Depends(get_db)):
    o = db.query(models.Openday).filter(models.Openday.id == entry_id).first()
    if not o:
        raise HTTPException(status_code=404, detail="Non trovato")
    eff_soc = get_societa_filter(current_user, None, request)
    if eff_soc is not None and o.societa_id != eff_soc:
        raise HTTPException(status_code=403, detail="Non autorizzato")
    if o.iscritto:
        return {"ok": True, "persona_id": o.persona_id}

    anno_nascita = o.data_nascita.year
    cat_query = """
        SELECT id, anno FROM categorie
        WHERE societa_id = :sid AND anno = :anno AND is_archiviata = 0
        ORDER BY stagione DESC LIMIT 1
    """
    cat = db.execute(text(cat_query), {"sid": o.societa_id, "anno": anno_nascita}).first()
    if not cat:
        raise HTTPException(status_code=400, detail=f"Nessuna categoria attiva per l'anno {anno_nascita}")

    plain_papa = safe_decrypt(db, o.tel_papa) if o.tel_papa else None
    plain_mamma = safe_decrypt(db, o.tel_mamma) if o.tel_mamma else None
    p = models.Persona(
        societa_id=o.societa_id,
        nome=o.nome,
        cognome=o.cognome,
        data_nascita=o.data_nascita,
        categoria_id=cat.id,
        tel_papa=safe_encrypt(db, plain_papa) if plain_papa else None,
        tel_mamma=safe_encrypt(db, plain_mamma) if plain_mamma else None,
        email1=o.email_papa,
        email2=o.email_mamma,
        scadenza_certificato=o.scadenza_certificato
    )
    db.add(p)
    db.commit()
    db.refresh(p)

    o.iscritto = True
    o.persona_id = p.id
    db.commit()

    return {"ok": True, "persona_id": p.id, "categoria_id": cat.id, "categoria_anno": cat.anno}

@router.post("/{entry_id}/disiscrivi")
def disiscrivi_openday(entry_id: int, request: Request = None, current_user: Utente = Depends(get_segreteria), db: Session = Depends(get_db)):
    o = db.query(models.Openday).filter(models.Openday.id == entry_id).first()
    if not o:
        raise HTTPException(status_code=404, detail="Non trovato")
    eff_soc = get_societa_filter(current_user, None, request)
    if eff_soc is not None and o.societa_id != eff_soc:
        raise HTTPException(status_code=403, detail="Non autorizzato")
    if not o.iscritto:
        return {"ok": True, "persona_id": o.persona_id}

    persona_id = o.persona_id
    if persona_id:
        p = db.query(models.Persona).filter(models.Persona.id == persona_id).first()
        if p:
            p.categoria_id = None

    o.iscritto = False
    o.persona_id = None
    db.commit()

    return {"ok": True}
