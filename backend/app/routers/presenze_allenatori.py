from fastapi import APIRouter, Depends, HTTPException, Request, Query
from sqlalchemy.orm import Session
from sqlalchemy import extract
from sqlalchemy.dialects.postgresql import insert as pg_insert
from typing import Optional
from datetime import date
from pydantic import BaseModel
from ..database import get_db
from ..models import PresenzaAllenatore, Utente, UtenteCategoria, Categoria
from .auth import get_current_user
from ..core.security import get_staff_admin
from ..core.deps import get_societa_filter, resolve_tenant_societa_id

router = APIRouter(prefix="/presenze-allenatori", tags=["presenze-allenatori"])

class PresenzaAllenatoreIn(BaseModel):
    utente_id: int
    data: date
    codice: Optional[str] = None
    societa_id: Optional[int] = None

class PresenzaAllenatoreOut(BaseModel):
    id: int
    utente_id: int
    data: date
    codice: Optional[str] = None
    societa_id: Optional[int] = None

    class Config:
        from_attributes = True

@router.get("/mese/{anno}/{mese}", response_model=list[PresenzaAllenatoreOut])
def get_mese(anno: int, mese: int, societa_id: Optional[int] = Query(None), request: Request = None, db: Session = Depends(get_db), current_user: Utente = Depends(get_staff_admin)):
    sid = get_societa_filter(current_user, societa_id, request)
    query = db.query(PresenzaAllenatore).filter(
        extract("year", PresenzaAllenatore.data) == anno,
        extract("month", PresenzaAllenatore.data) == mese
    )
    if sid:
        query = query.filter(
            (PresenzaAllenatore.societa_id == sid) |
            (PresenzaAllenatore.societa_id.is_(None) & PresenzaAllenatore.utente_id.in_(
                db.query(Utente.id).filter(Utente.societa_id == sid)
            ))
        )
    return query.all()

@router.post("/", response_model=PresenzaAllenatoreOut)
def upsert_presenza(entry: PresenzaAllenatoreIn, request: Request = None, db: Session = Depends(get_db), current_user: Utente = Depends(get_staff_admin)):
    u = db.query(Utente).filter(Utente.id == entry.utente_id).first()
    if not u:
        raise HTTPException(status_code=404, detail="Utente non trovato")
    if not current_user.is_super_admin and u.societa_id != current_user.societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato su questo utente")
    societa_id = u.societa_id if u.societa_id else resolve_tenant_societa_id(current_user, entry.societa_id, request)
    data = entry.model_dump()
    data["societa_id"] = societa_id
    data.pop("id", None)
    stmt = pg_insert(PresenzaAllenatore).values(**data)
    stmt = stmt.on_conflict_do_update(
        index_elements=[PresenzaAllenatore.utente_id, PresenzaAllenatore.data],
        set_={
            "codice": stmt.excluded.codice,
            "societa_id": stmt.excluded.societa_id,
        }
    )
    db.execute(stmt)
    db.commit()
    r = db.query(PresenzaAllenatore).filter(
        PresenzaAllenatore.utente_id == entry.utente_id,
        PresenzaAllenatore.data == entry.data
    ).first()
    return r

@router.get("/mister")
def get_mister(societa_id: Optional[int] = Query(None), request: Request = None, db: Session = Depends(get_db), current_user: Utente = Depends(get_staff_admin)):
    sid = get_societa_filter(current_user, societa_id, request)
    query = db.query(Utente).filter(Utente.ruolo == "mister")
    if sid:
        query = query.filter(Utente.societa_id == sid)
    mister_list = query.order_by(Utente.cognome).all()

    result = []
    for m in mister_list:
        # Get training days from assigned categories (excluding portieri)
        cat_ids = db.query(UtenteCategoria.categoria_id).filter(
            UtenteCategoria.utente_id == m.id
        ).all()
        cat_ids = [c[0] for c in cat_ids]

        giorni_set = set()
        for cat_id in cat_ids:
            cat = db.query(Categoria).filter(
                Categoria.id == cat_id
            ).first()
            if cat and cat.giorni:
                for g in cat.giorni.split(","):
                    g = g.strip()
                    if g.isdigit():
                        giorni_set.add(int(g))

        result.append({
            "id": m.id,
            "nome": m.nome,
            "cognome": m.cognome,
            "cellulare": m.cellulare,
            "ruolo": m.ruolo,
            "societa_id": m.societa_id,
            "giorni": sorted(giorni_set)
        })

    return result
