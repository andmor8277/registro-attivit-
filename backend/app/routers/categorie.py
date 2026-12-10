from fastapi import APIRouter, Depends, HTTPException, Query, Request
from sqlalchemy.orm import Session
from sqlalchemy import func, text
from sqlalchemy.exc import IntegrityError
from .. import models
from ..database import get_db
from ..routers.auth import get_current_user, get_admin
from ..core.deps import get_societa_filter
from ..core.tesseramento import FRAMMENTO_ORM
from ..models import Utente, UtenteCategoria
from pydantic import BaseModel
from typing import Optional, List, Dict
from datetime import date

router = APIRouter(prefix="/categorie", tags=["categorie"])

RUOLI_ASSEGNABILI = {"admin", "mister", "dirigente", "segreteria", "infermeria"}
RUOLI_RESPONSABILI = {"admin", "mister", "dirigente"}

class CategoriaCreate(BaseModel):
    nome: str
    anno: Optional[int] = None
    stagione: Optional[int] = None
    giorni: Optional[str] = None
    ora_allenamento: Optional[str] = None
    orari_giorni: Optional[Dict[str, str]] = None
    is_portieri: bool = False
    societa_id: Optional[int] = None
    parent_id: Optional[int] = None
    data_inizio_stagione: Optional[date] = None
    data_fine_stagione: Optional[date] = None

@router.get("/")
def get_categorie(
    db: Session = Depends(get_db), 
    current_user: Utente = Depends(get_current_user),
    societa_id: Optional[int] = Query(None),
    request: Request = None
):
    filter_societa_id = get_societa_filter(current_user, societa_id, request)
    
    query = db.query(models.Categoria).filter(models.Categoria.is_archiviata == 0)
    if filter_societa_id:
        query = query.filter(models.Categoria.societa_id == filter_societa_id)
    tutte = query.order_by(models.Categoria.anno.desc()).all()
    
    # Super admin, admin e segreteria vedono tutte le categorie della loro società
    if current_user.is_super_admin or current_user.is_admin or current_user.ruolo == 'segreteria':
        return tutte
    assegnate = db.query(UtenteCategoria).filter(UtenteCategoria.utente_id == current_user.id).all()
    ids = {r.categoria_id for r in assegnate}
    return [c for c in tutte if c.id in ids]


@router.get("/mie")
def get_mie_categorie(
    db: Session = Depends(get_db),
    current_user: Utente = Depends(get_current_user)
):
    """Le categorie assegnate a **chi chiede**, sempre e solo quelle: lista nuda di id (interi).

    Perche' esiste, quando GET /categorie/ gia' filtra per `utente_categorie`: quel filtro ha
    un'eccezione di ruolo -- super admin, admin e segreteria ricevono TUTTE le categorie della societa'
    (riga sopra, ed e' una convenzione che esiste da prima della pagina Tornei). Per dipingere le sezioni
    del calendario dei tornei mi serve invece l'elenco **proprio di chiunque**, admin compreso: usare
    GET /categorie/ vorrebbe dire che per l'admin la whitelist delle sezioni sarebbe "tutte", e un torneo
    iscritto a quattro categorie -- di cui una sola mia -- ricomparirebbe nelle altre tre. E' lo stesso
    errore di `costruisciSezioni(lista)` chiamato senza secondo argomento, che mostrava la sezione
    "2015 - Esordienti" anche con i Pulcini selezionati.

    Nessun'eccezione di ruolo, di proposito: qui "le mie categorie" significa le mie per tutti. Il fatto
    che admin e segreteria poi *vedano* tutti i tornei e' deciso altrove, in
    `tornei.py::_vede_tutti_i_tornei`, e le due cose non devono mai finire nello stesso if.

    Id, non oggetti: il chiamante deve solo confrontare identicatori, e una lista di interi non puo'
    essere scambiata per la lista di categorie di GET /categorie/.

    Scritto con l'ORM e non con db.execute(text(...)): `text` NON e' importato in questo file (solo
    `func`), e un NameError dentro un endpoint non lo vede nessuno -- ne' `py_compile`, che e' gia'
    stato ingannato due volte qui dentro su difetti di questo tipo.
    """
    righe = db.query(UtenteCategoria.categoria_id).filter(
        UtenteCategoria.utente_id == current_user.id
    ).distinct().order_by(UtenteCategoria.categoria_id).all()
    return [r[0] for r in righe]

@router.get("/all")
def get_all_categorie(
    db: Session = Depends(get_db), 
    current_user: Utente = Depends(get_current_user),
    societa_id: Optional[int] = Query(None),
    request: Request = None
):
    filter_societa_id = get_societa_filter(current_user, societa_id, request)
    query = db.query(models.Categoria).filter(models.Categoria.is_archiviata == 0)
    if filter_societa_id:
        query = query.filter(models.Categoria.societa_id == filter_societa_id)
    return query.order_by(models.Categoria.anno.desc()).all()

@router.get("/archived")
def get_categorie_archived(
    societa_id: Optional[int] = Query(None),
    request: Request = None,
    db: Session = Depends(get_db),
    current_user: Utente = Depends(get_admin)
):
    query = db.query(models.Categoria).filter(models.Categoria.is_archiviata == 1)
    filter_id = get_societa_filter(current_user, societa_id, request)
    if filter_id:
        query = query.filter(models.Categoria.societa_id == filter_id)
    return query.order_by(models.Categoria.anno.desc()).all()

@router.get("/stagioni")
def get_stagioni(
    db: Session = Depends(get_db), 
    current_user: Utente = Depends(get_current_user),
    societa_id: Optional[int] = Query(None),
    request: Request = None
):
    query_attive = db.query(models.Categoria.stagione).filter(
        models.Categoria.is_archiviata == 0,
        models.Categoria.stagione.isnot(None)
    )
    query_archiviate = db.query(models.Categoria.stagione).filter(
        models.Categoria.is_archiviata == 1,
        models.Categoria.stagione.isnot(None)
    )
    filter_id = get_societa_filter(current_user, societa_id, request)
    if filter_id:
        query_attive = query_attive.filter(models.Categoria.societa_id == filter_id)
        query_archiviate = query_archiviate.filter(models.Categoria.societa_id == filter_id)
    
    stagioni_attive = query_attive.distinct().order_by(models.Categoria.stagione.desc()).all()
    stagioni_archiviate = query_archiviate.distinct().order_by(models.Categoria.stagione.desc()).all()
    
    return {
        "attiva": [s.stagione for s in stagioni_attive],
        "archiviate": [s.stagione for s in stagioni_archiviate]
    }

@router.post("/archivia/{stagione}")
def archivia_stagione(
    stagione: int,
    societa_id: Optional[int] = Query(None),
    db: Session = Depends(get_db),
    current_user: Utente = Depends(get_admin)
):
    # Super admin DEVE specificare la società: le stagioni sono per-società
    if current_user.is_super_admin and not societa_id:
        raise HTTPException(status_code=400, detail="Super admin deve specificare la società")
    if current_user.is_super_admin:
        filter_id = societa_id
    else:
        filter_id = current_user.societa_id
    query = db.query(models.Categoria).filter(models.Categoria.stagione == stagione)
    if filter_id:
        query = query.filter(models.Categoria.societa_id == filter_id)
    count = query.update({"is_archiviata": 1})
    db.commit()
    return {"ok": True, "messaggio": f"Stagione {stagione}/{stagione+1} archiviata", "categorie_aggiornate": count}

@router.post("/ripristina/{stagione}")
def ripristina_stagione(
    stagione: int,
    societa_id: Optional[int] = Query(None),
    db: Session = Depends(get_db),
    current_user: Utente = Depends(get_admin)
):
    # Super admin DEVE specificare la società: le stagioni sono per-società
    if current_user.is_super_admin and not societa_id:
        raise HTTPException(status_code=400, detail="Super admin deve specificare la società")
    if current_user.is_super_admin:
        filter_id = societa_id
    else:
        filter_id = current_user.societa_id
    query = db.query(models.Categoria).filter(models.Categoria.stagione == stagione)
    if filter_id:
        query = query.filter(models.Categoria.societa_id == filter_id)
    count = query.update({"is_archiviata": 0})
    db.commit()
    return {"ok": True, "messaggio": f"Stagione {stagione}/{stagione+1} ripristinata", "categorie_aggiornate": count}

@router.get("/by-stagione/{stagione}")
def get_categorie_by_stagione(
    stagione: int,
    societa_id: Optional[int] = Query(None),
    request: Request = None,
    db: Session = Depends(get_db),
    current_user: Utente = Depends(get_current_user)
):
    query = db.query(models.Categoria).filter(models.Categoria.stagione == stagione)
    filter_id = get_societa_filter(current_user, societa_id, request)
    if filter_id:
        query = query.filter(models.Categoria.societa_id == filter_id)
    categorie = query.order_by(models.Categoria.nome).all()
    if not categorie:
        raise HTTPException(status_code=404, detail="Nessuna categoria per questa stagione")
    return categorie

@router.post("/")
def create_categoria(c: CategoriaCreate, db: Session = Depends(get_db), current_user: Utente = Depends(get_admin)):
    # Super admin deve specificare società, admin locale usa la sua
    if current_user.is_super_admin:
        if not c.societa_id:
            raise HTTPException(status_code=400, detail="Specificare la società")
        societa_id = c.societa_id
    else:
        societa_id = current_user.societa_id
    cat = models.Categoria(
        societa_id=societa_id,
        nome=c.nome,
        anno=c.anno,
        stagione=c.stagione,
        giorni=c.giorni,
        ora_allenamento=c.ora_allenamento,
        orari_giorni=c.orari_giorni,
        is_portieri=1 if c.is_portieri else 0,
        parent_id=c.parent_id,
        data_inizio_stagione=c.data_inizio_stagione,
        data_fine_stagione=c.data_fine_stagione
    )
    db.add(cat)
    db.commit()
    db.refresh(cat)
    if not current_user.is_super_admin and not current_user.is_admin:
        db.add(UtenteCategoria(utente_id=current_user.id, categoria_id=cat.id))
        db.commit()
    return cat

@router.put("/{categoria_id}")
def update_categoria(categoria_id: int, c: CategoriaCreate, db: Session = Depends(get_db), current_user: Utente = Depends(get_admin)):
    cat = db.query(models.Categoria).filter(models.Categoria.id == categoria_id).first()
    if not cat:
        raise HTTPException(status_code=404, detail="Categoria non trovata")
    # Verifica che la categoria sia della stessa società
    # Superadmin può modificare solo categorie della società specificata o tutte
    if not current_user.is_super_admin:
        if cat.societa_id != current_user.societa_id:
            raise HTTPException(status_code=403, detail="Non autorizzato")
    data = c.model_dump(exclude_unset=True)
    data.pop("societa_id", None)
    for campo, valore in data.items():
        if campo == "is_portieri":
            valore = 1 if valore else 0
        setattr(cat, campo, valore)
    db.commit(); db.refresh(cat)
    return cat

@router.delete("/{categoria_id}")
def delete_categoria(categoria_id: int, db: Session = Depends(get_db), current_user: Utente = Depends(get_admin)):
    cat = db.query(models.Categoria).filter(models.Categoria.id == categoria_id).first()
    if not cat:
        raise HTTPException(status_code=404, detail="Categoria non trovata")
    # Verifica che la categoria sia della stessa società
    if not current_user.is_super_admin:
        if cat.societa_id != current_user.societa_id:
            raise HTTPException(status_code=403, detail="Non autorizzato")

    # Controlla se ha sottocategorie
    has_children = db.query(models.Categoria).filter(models.Categoria.parent_id == categoria_id).count() > 0
    if has_children:
        raise HTTPException(
            status_code=400,
            detail="Impossibile eliminare: la categoria contiene sottocategorie. Elimina prima le sottocategorie."
        )

    try:
        db.query(models.Registro).filter(models.Registro.categoria_id == categoria_id).delete(synchronize_session=False)
        db.query(models.Persona).filter(models.Persona.categoria_id == categoria_id).delete(synchronize_session=False)
        db.query(UtenteCategoria).filter(UtenteCategoria.categoria_id == categoria_id).delete(synchronize_session=False)
        db.delete(cat)
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail="Impossibile eliminare la categoria: sono presenti dati collegati (partite, schede allenamento, infortuni, valutazioni o convocazioni)."
        )
    return {"ok": True}

class AssegnaUtenti(BaseModel):
    utente_ids: List[int]
    ruolo: Optional[str] = None

@router.get("/{categoria_id}/utenti")
def get_categoria_utenti(categoria_id: int, db: Session = Depends(get_db), current_user: Utente = Depends(get_admin)):
    cat = db.query(models.Categoria).filter(models.Categoria.id == categoria_id).first()
    if not cat:
        raise HTTPException(status_code=404, detail="Categoria non trovata")
    societa_id = get_societa_filter(current_user)
    if societa_id and cat.societa_id != societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato su questa categoria")
    assegnazioni = db.query(UtenteCategoria).filter(UtenteCategoria.categoria_id == categoria_id).all()
    return [a.utente_id for a in assegnazioni]

@router.put("/{categoria_id}/utenti")
def assegna_utenti_categoria(categoria_id: int, data: AssegnaUtenti, db: Session = Depends(get_db), current_user: Utente = Depends(get_admin)):
    # None solo per il super_admin, che opera legittimamente su tutte le societa'
    societa_id = get_societa_filter(current_user)

    # La categoria deve essere della societa' dell'admin. Qui sotto si cancellano TUTTE le
    # assegnazioni esistenti: senza questo controllo un admin della societa' A poteva svuotare
    # quelle della societa' B, e dato che GET /categorie filtra per assegnazione i mister di B
    # non avrebbero piu' visto la squadra.
    cat = db.query(models.Categoria).filter(models.Categoria.id == categoria_id).first()
    if not cat:
        raise HTTPException(status_code=404, detail="Categoria non trovata")
    if societa_id and cat.societa_id != societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato su questa categoria")

    # Anche gli utenti da assegnare devono essere della stessa societa': altrimenti si da' a un
    # tesserato di un'altra societa' l'accesso a una categoria che non gli compete.
    # Si valida tutto prima di toccare le assegnazioni esistenti.
    if societa_id and data.utente_ids:
        for uid in data.utente_ids:
            u = db.query(Utente).filter(Utente.id == uid).first()
            if u and u.societa_id != societa_id:
                raise HTTPException(status_code=403, detail="Non autorizzato su un utente di un'altra societa'")

    # Remove ALL existing assignments for this category
    db.query(UtenteCategoria).filter(
        UtenteCategoria.categoria_id == categoria_id
    ).delete()
    
    # Re-add only the users in the new list
    for uid in data.utente_ids:
        user = db.query(Utente).filter(Utente.id == uid).first()
        ruolo = user.ruolo if user and user.ruolo in RUOLI_ASSEGNABILI else None
        
        if ruolo:
            db.add(UtenteCategoria(utente_id=uid, categoria_id=categoria_id, ruolo=ruolo))
    
    db.commit()
    return {"ok": True}

@router.get("/{categoria_id}/responsabili")
def get_categoria_responsabili(categoria_id: int, db: Session = Depends(get_db), current_user: Utente = Depends(get_current_user)):
    cat = db.query(models.Categoria).filter(models.Categoria.id == categoria_id).first()
    if not cat:
        raise HTTPException(status_code=404, detail="Categoria non trovata")
    societa_id = get_societa_filter(current_user)
    if societa_id and cat.societa_id != societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato su questa categoria")
    assegnazioni = db.query(UtenteCategoria).filter(
        UtenteCategoria.categoria_id == categoria_id
    ).all()
    result = []
    for a in assegnazioni:
        u = db.query(Utente).filter(Utente.id == a.utente_id).first()
        if u and u.ruolo in RUOLI_RESPONSABILI and (not societa_id or u.societa_id == societa_id):
            result.append({
                "id": u.id,
                "nome": u.nome,
                "cognome": u.cognome,
                "cellulare": u.cellulare,
                "ruolo": u.ruolo
            })
    return result

@router.post("/importa-giocatori/{nuova_categoria_id}")
def importa_giocatori(nuova_categoria_id: int, db: Session = Depends(get_db), current_user: Utente = Depends(get_admin)):
    nuova_cat = db.query(models.Categoria).filter(models.Categoria.id == nuova_categoria_id).first()
    if not nuova_cat:
        raise HTTPException(status_code=404, detail="Categoria non trovata")

    # None solo per il super_admin. Sotto si copiano nome, cognome e gruppo dei tesserati:
    # senza questi due filtri un admin poteva importare nella propria categoria i dati dei
    # tesserati di un'altra societa' (le "vecchie" categorie non erano filtrate per societa').
    societa_id = get_societa_filter(current_user)
    if societa_id and nuova_cat.societa_id != societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato su questa categoria")

    if nuova_cat.is_portieri:
        vecchie = db.query(models.Categoria).filter(
            models.Categoria.is_portieri == 1,
            models.Categoria.is_archiviata == 1,
            models.Categoria.societa_id == nuova_cat.societa_id,
            models.Categoria.id != nuova_categoria_id
        ).all()
    else:
        vecchie = db.query(models.Categoria).filter(
            models.Categoria.anno == nuova_cat.anno,
            models.Categoria.is_portieri == 0,
            models.Categoria.is_archiviata == 1,
            models.Categoria.societa_id == nuova_cat.societa_id,
            models.Categoria.id != nuova_categoria_id
        ).all()
    
    if not vecchie:
        return {"ok": True, "giocatori_importati": 0, "messaggio": "Nessuna categoria precedente trovata"}
    
    vecchia_cat = vecchie[0]
    # Solo i ragazzi ancora tesserati (regola in `core/tesseramento.py`). Senza questo filtro,
    # ogni nuova stagione riporterebbe dentro i trasferiti: l'importazione COPIA la riga di
    # anagrafica dalla categoria archiviata dell'anno prima, quindi un ragazzo andato via a
    # marzo rinascerebbe in lista a settembre con un `data_uscita` gia' scritto -- invisibile lo
    # stesso, ma con una riga in piu' che nessuno ha messo e nessuno si spieghera'.
    giocatori = db.query(models.Persona).filter(
        models.Persona.categoria_id == vecchia_cat.id,
        text(FRAMMENTO_ORM)
    ).all()
    
    importati = 0
    for g in giocatori:
        nuovo_giocatore = models.Persona(
            nome=g.nome,
            cognome=g.cognome,
            societa_id=nuova_cat.societa_id,
            categoria_id=nuova_categoria_id,
            gruppo_id=g.gruppo_id
        )
        db.add(nuovo_giocatore)
        importati += 1
    
    db.commit()
    return {
        "ok": True, 
        "giocatori_importati": importati,
        "messaggio": f"Importati {importati} giocatori dalla categoria '{vecchia_cat.nome}'"
    }
