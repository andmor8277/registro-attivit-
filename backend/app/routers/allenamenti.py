from fastapi import APIRouter, Depends, HTTPException, Request, Query
from sqlalchemy.orm import Session
from sqlalchemy import text, or_, and_
from .. import models
from ..database import get_db
from pydantic import BaseModel
from typing import Optional, List, Any
from datetime import date, datetime, timedelta
from .auth import get_current_user
from ..core.deps import get_societa_filter, resolve_tenant_societa_id

router = APIRouter(prefix="/allenamenti", tags=["allenamenti"])

class EsercizioElemento(BaseModel):
    tipo: str
    x: Optional[float] = None
    y: Optional[float] = None
    rotazione: float = 0
    colore: Optional[str] = None
    numero: Optional[int] = None
    length: Optional[float] = None
    wavy: Optional[bool] = None
    size: Optional[float] = None
    w: Optional[float] = None
    h: Optional[float] = None
    scaleX: Optional[float] = None
    scaleY: Optional[float] = None
    x1: Optional[float] = None
    y1: Optional[float] = None
    x2: Optional[float] = None
    y2: Optional[float] = None
    points: Optional[List] = None
    text: Optional[str] = None

class EsercizioCreate(BaseModel):
    ordine: int
    titolo: Optional[str] = None
    descrizione: Optional[str] = None
    focus: Optional[str] = None
    spazio: Optional[str] = None
    tempo: Optional[str] = None
    campo_con_righe: Any = True
    elementi: List[EsercizioElemento] = []

class GiornoCreate(BaseModel):
    data: date
    note: Optional[str] = None
    esercizi: List[EsercizioCreate] = []

class SettimanaCreate(BaseModel):
    numero_settimana: int
    data_inizio: date
    giorni: List[GiornoCreate] = []

class MeseCreate(BaseModel):
    nome_mese: str
    settimane: List[SettimanaCreate] = []

class AllenamentoJson(BaseModel):
    categoria_id: int
    data: date
    esercizi: List[EsercizioCreate] = []

@router.get("/giorno-by-data/{categoria_id}/{data}")
def get_giorno_by_data(categoria_id: int, data: str, db: Session = Depends(get_db), current_user: models.Utente = Depends(get_current_user)):
    from datetime import datetime
    cat = db.query(models.Categoria).filter(models.Categoria.id == categoria_id).first()
    if not cat:
        raise HTTPException(status_code=404, detail="Categoria non trovata")
    if not current_user.is_super_admin and cat.societa_id != current_user.societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato")
    data_date = datetime.strptime(data, "%Y-%m-%d").date()
    
    row = db.query(models.Allenamento).filter(
        models.Allenamento.categoria_id == categoria_id,
        models.Allenamento.data == data_date
    ).first()
    
    if not row:
        return {"giorno": {"id": None, "data": data_date}, "esercizi": []}
    
    esercizi = row.esercizi or []
    return {"giorno": {"id": row.id, "data": row.data}, "esercizi": esercizi}

@router.post("/")
def save_allenamento(data: AllenamentoJson, db: Session = Depends(get_db), current_user: models.Utente = Depends(get_current_user)):
    from datetime import datetime
    import logging
    logger = logging.getLogger(__name__)
    
    # Autorizzazione: admin/super_admin possono modificare, mister/segreteria solo se assegnati alla categoria
    if not current_user.is_admin and not current_user.is_super_admin:
        assegnazioni = db.query(models.UtenteCategoria).filter(
            models.UtenteCategoria.utente_id == current_user.id,
            models.UtenteCategoria.categoria_id == data.categoria_id
        ).first()
        if not assegnazioni:
            raise HTTPException(status_code=403, detail="Non autorizzato a modificare questa categoria")
    
    logger.info(f"save_allenamento: categoria_id={data.categoria_id}, data={data.data}, esercizi={len(data.esercizi)}")
    
    existing = db.query(models.Allenamento).filter(
        models.Allenamento.categoria_id == data.categoria_id,
        models.Allenamento.data == data.data
    ).first()
    
    logger.info(f"save_allenamento: existing={existing is not None}")
    
    esercizi_list = [
        {
            "ordine": e.ordine,
            "titolo": e.titolo,
            "descrizione": e.descrizione,
            "focus": e.focus,
            "spazio": e.spazio,
            "tempo": e.tempo,
            "campo_con_righe": e.campo_con_righe,
            "elementi": [
                {
                    "tipo": el.tipo, 
                    "x": el.x, 
                    "y": el.y, 
                    "rotazione": el.rotazione, 
                    "colore": el.colore, 
                    "numero": el.numero,
                    "length": el.length,
                    "wavy": el.wavy,
                    "size": el.size,
                    "w": el.w,
                    "h": el.h,
                    "scaleX": el.scaleX,
                    "scaleY": el.scaleY,
                    "x1": el.x1,
                    "y1": el.y1,
                    "x2": el.x2,
                    "y2": el.y2,
                    "points": el.points,
                    "text": el.text
                }
                for el in e.elementi
            ]
        }
        for e in data.esercizi
    ]
    
    logger.info(f"save_allenamento: esercizi_list={len(esercizi_list)}, first elementi={len(esercizi_list[0]['elementi']) if esercizi_list else 0}")
    
    if existing:
        existing.esercizi = esercizi_list
        existing.updated_at = datetime.now()
        logger.info(f"save_allenamento: updated existing row id={existing.id}")
    else:
        new_row = models.Allenamento(
            categoria_id=data.categoria_id,
            data=data.data,
            esercizi=esercizi_list
        )
        db.add(new_row)
        logger.info(f"save_allenamento: added new row")
    
    try:
        db.commit()
        logger.info(f"save_allenamento: committed successfully")
    except Exception as e:
        logger.error(f"save_allenamento: commit failed: {e}")
        db.rollback()
        raise
    
    return {"success": True}

@router.get("/giorni-con-esercizi/{categoria_id}")
def get_giorni_con_esercizi(
    categoria_id: int,
    da: Optional[str] = Query(None),
    a: Optional[str] = Query(None),
    db: Session = Depends(get_db),
    current_user: models.Utente = Depends(get_current_user),
):
    """Le date che HANNO un allenamento, con quanti esercizi e i titoli.

    Perche' esiste: la pagina sa quali giorni sono *selezionabili* (`categorie.giorni`), non quali hanno
    qualcosa dentro. Senza questa domanda il "copia da un altro giorno" dovrebbe elencare tutti i giorni
    del mese e lasciarli provare uno per uno, e un elenco di venti voci di cui diciannove vuote non e'
    una scelta, e' un lavoro per il mister.

    Il filtro per categoria c'e' gia' nella query, ma il controllo di societa' va fatto PRIMA: senza,
    indovinando un `categoria_id` di un'altra societa' si leggono i titoli degli esercizi altrui (sono
    dati della concorrenza, non un numero). Stesso ordine di verdetti di `giorno-by-data`: 404 se la
    categoria non c'e', 403 se non e' della tua societa'.

    Le righe si contano in Python e non con `json_array_length`: sono poche (una per giorno di
    allenamento di una categoria in un intervallo) e la query resta la stessa su Postgres e su qualsiasi
    altro backend, senza una funzione JSONB che altrove non esiste.
    """
    cat = db.query(models.Categoria).filter(models.Categoria.id == categoria_id).first()
    if not cat:
        raise HTTPException(status_code=404, detail="Categoria non trovata")
    if not current_user.is_super_admin and cat.societa_id != current_user.societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato")

    def leggi_data(valore, nome, di_default):
        if valore in (None, ""):
            return di_default
        try:
            return datetime.strptime(valore, "%Y-%m-%d").date()
        except ValueError:
            raise HTTPException(
                status_code=400,
                detail=f"Parametro {nome} non valido: atteso AAAA-MM-GG, ricevuto {valore!r}")

    oggi = date.today()
    data_da = leggi_data(da, "da", oggi - timedelta(days=120))
    data_a = leggi_data(a, "a", oggi + timedelta(days=60))
    if data_da > data_a:
        raise HTTPException(status_code=400, detail="La data 'da' viene dopo la 'a'")

    righe = db.query(models.Allenamento).filter(
        models.Allenamento.categoria_id == categoria_id,
        models.Allenamento.data >= data_da,
        models.Allenamento.data <= data_a,
    ).order_by(models.Allenamento.data.desc()).all()

    giorni = []
    for r in righe:
        esercizi = r.esercizi or []
        # una riga con la lista vuota NON e' un allenamento da cui copiare: offrirla significherebbe
        # far premere un pulsante che poi dice "copiati 0 esercizi". E `esercizi` e' JSONB senza vincoli:
        # se qualcuno ci ha scritto un oggetto, `if not esercizi` lo lascia passare e `len()` conta le
        # CHIAVI, cosi' la modale offre un giorno con "1 esercizio" che poi non copia niente
        if not isinstance(esercizi, list) or not esercizi:
            continue
        titoli = [ (e.get("titolo") or "").strip() for e in esercizi if isinstance(e, dict) ]
        giorni.append({
            "data": r.data.isoformat(),
            "n_esercizi": len(esercizi),
            "n_elementi": sum(len(e.get("elementi") or []) for e in esercizi if isinstance(e, dict)),
            "titoli": [t for t in titoli if t][:3],
            "titoli_mancanti": sum(1 for t in titoli if not t),
        })

    return {"giorni": giorni, "totale": len(giorni), "da": data_da.isoformat(), "a": data_a.isoformat()}


@router.get("/focus-list")
def get_focus_list(db: Session = Depends(get_db)):
    return {
        "focus_options": [
            {"value": "", "label": "Tutti"},
            {"value": "attivazione", "label": "Attivazione"},
            {"value": "tecnica", "label": "Tecnica"},
            {"value": "tattica", "label": "Tattica"},
            {"value": "fisico", "label": "Fisico"},
            {"value": "capacita-coordinativa", "label": "Capacità Coordinativa"},
            {"value": "palleggio", "label": "Palleggio"},
            {"value": "passaggio", "label": "Passaggio"},
            {"value": "conclusione", "label": "Conclusione"},
            {"value": "difesa", "label": "Difesa"},
            {"value": "attacco", "label": "Attacco"},
            {"value": "possessione", "label": "Possesso"},
            {"value": "set-piece", "label": "Set Piece"}
        ]
    }

@router.get("/catalogo-new")
def get_catalogo_new(
    focus: Optional[str] = None,
    societa_id: Optional[int] = Query(None),
    request: Request = None,
    db: Session = Depends(get_db),
    current_user: models.Utente = Depends(get_current_user)
):
    query = db.query(models.CatalogoEsercizio)
    if focus:
        query = query.filter(models.CatalogoEsercizio.focus == focus)

    # Filter: public exercises + society-only exercises from active society
    eff_soc = get_societa_filter(current_user, societa_id, request)
    if eff_soc is not None:
        query = query.filter(
            or_(
                models.CatalogoEsercizio.visibilita == 'pubblico',
                and_(
                    models.CatalogoEsercizio.visibilita == 'societa',
                    models.CatalogoEsercizio.societa_id == eff_soc
                )
            )
        )
    elif not current_user.is_super_admin:
        query = query.filter(
            or_(
                models.CatalogoEsercizio.visibilita == 'pubblico',
                and_(
                    models.CatalogoEsercizio.visibilita == 'societa',
                    models.CatalogoEsercizio.societa_id == current_user.societa_id
                )
            )
        )

    esercizi = query.order_by(models.CatalogoEsercizio.titolo).all()
    
    focus_nomi = {
        'attivazione': 'Attivazione', 'tecnica': 'Tecnica', 'tattica': 'Tattica', 'fisico': 'Fisico',
        'capacita-coordinativa': 'Cap. Coordinativa', 'palleggio': 'Palleggio',
        'passaggio': 'Passaggio', 'conclusione': 'Conclusione', 'difesa': 'Difesa',
        'attacco': 'Attacco', 'possessione': 'Possesso', 'set-piece': 'Set Piece'
    }
    
    return {
        "esercizi": [
            {
                "id": e.id,
                "titolo": e.titolo,
                "focus": e.focus or '',
                "spazio": e.spazio or '',
                "tempo": e.tempo or '',
                "focus_label": focus_nomi.get(e.focus, 'Nessuno'),
                "descrizione": e.descrizione or '',
                "campo_con_righe": e.campo_con_righe,
                "elementi": e.elementi or [],
                "creato_da": e.creato_da,
                "creato_il": e.creato_il.isoformat() if e.creato_il else None,
                "visibilita": e.visibilita or 'pubblico',
                "can_delete": current_user.is_super_admin or e.creato_da == current_user.id
            }
            for e in esercizi
        ],
        "totale": len(esercizi),
        "current_user_id": current_user.id,
        "is_super_admin": current_user.is_super_admin
    }

class CatalogoEsercizioIn(BaseModel):
    titolo: str
    focus: Optional[str] = ''
    spazio: Optional[str] = ''
    tempo: Optional[str] = ''
    descrizione: Optional[str] = ''
    campo_con_righe: Any = True
    elementi: List[EsercizioElemento] = []
    visibilita: str = 'pubblico'

@router.post("/catalogo-new")
def save_to_catalogo(data: CatalogoEsercizioIn, request: Request = None, db: Session = Depends(get_db), current_user: models.Utente = Depends(get_current_user)):
    from datetime import datetime
    
    titolo = data.titolo.strip()
    if not titolo:
        raise HTTPException(status_code=400, detail="Titolo richiesto")
    
    existing = db.query(models.CatalogoEsercizio).filter(
        models.CatalogoEsercizio.titolo == titolo
    ).first()
    
    if existing:
        # Solo il creatore o super_admin possono aggiornare un esercizio esistente
        if not (current_user.is_super_admin or existing.creato_da == current_user.id):
            raise HTTPException(status_code=403, detail="Solo l'autore può modificare questo esercizio")
        existing.focus = data.focus
        existing.spazio = data.spazio
        existing.tempo = data.tempo
        existing.descrizione = data.descrizione
        existing.campo_con_righe = data.campo_con_righe
        existing.elementi = [e.model_dump() for e in data.elementi]
        existing.visibilita = data.visibilita
        existing.aggiornato_il = datetime.now()
    else:
        soc_id = resolve_tenant_societa_id(current_user, None, request)
        new_ex = models.CatalogoEsercizio(
            titolo=titolo,
            focus=data.focus,
            spazio=data.spazio,
            tempo=data.tempo,
            descrizione=data.descrizione,
            campo_con_righe=data.campo_con_righe,
            elementi=[e.model_dump() for e in data.elementi],
            creato_da=current_user.id,
            creato_il=datetime.now(),
            visibilita=data.visibilita,
            societa_id=soc_id
        )
        db.add(new_ex)
    
    db.commit()
    return {"success": True}

@router.delete("/catalogo-new/{esercizio_id}")
def delete_from_catalogo(esercizio_id: int, db: Session = Depends(get_db), current_user: models.Utente = Depends(get_current_user)):
    esercizio = db.query(models.CatalogoEsercizio).filter(
        models.CatalogoEsercizio.id == esercizio_id
    ).first()
    
    if not esercizio:
        raise HTTPException(status_code=404, detail="Esercizio non trovato")
    
    if not (current_user.is_super_admin or esercizio.creato_da == current_user.id):
        raise HTTPException(status_code=403, detail="Non hai i permessi per eliminare questo esercizio")
    
    db.delete(esercizio)
    db.commit()
    return {"success": True}
