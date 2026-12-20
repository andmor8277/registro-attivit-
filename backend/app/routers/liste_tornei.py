from fastapi import APIRouter, Depends, HTTPException, Request, Query
from sqlalchemy.orm import Session
from sqlalchemy import text
from pydantic import BaseModel
from typing import Optional, List
from datetime import date
from app.models import Utente, UtenteCategoria, ListaTorneo, ListaTorneoGiocatore, Persona
from app.database import get_db
from app.routers.auth import get_current_user
from app.core.encryption import safe_decrypt
from app.core.deps import get_societa_filter, resolve_tenant_societa_id
from app.core.tesseramento import e_usciato

router = APIRouter(prefix="/liste-torneo", tags=["liste-torneo"])

class ListaTorneoOut(BaseModel):
    id: int
    nome: str
    categoria_id: int
    societa_id: Optional[int] = None
    class Config:
        from_attributes = True

class ListaTorneoIn(BaseModel):
    nome: str
    categoria_id: int
    societa_id: Optional[int] = None

class GiocatoreListaOut(BaseModel):
    id: int
    persona_id: int
    nome: str
    cognome: str
    ordine: int
    class Config:
        from_attributes = True


# Chi puo' modificare una lista. Prima bastava essere autenticati: un dirigente o uno scouting,
# che nel resto dell'applicazione hanno accesso di sola lettura, potevano aggiungere e togliere
# giocatori e cancellare l'intera lista. L'allowlist segue i ruoli che ListeTornei.vue gia'
# tratta come operatori (il lucchetto GDPR e' mostrato a admin, mister e segreteria).
# Nota: infermeria resta fuori dalle scritture. Vede i dati sensibili per il suo lavoro, ma non
# decide chi entra nella lista che viene consegnata all'organizzatore.
RUOLI_GESTIONE_LISTA = ("mister", "segreteria")


def get_gestore_lista(current_user: Utente = Depends(get_current_user)):
    if current_user.is_admin or current_user.is_super_admin:
        return current_user
    if current_user.ruolo in RUOLI_GESTIONE_LISTA:
        return current_user
    raise HTTPException(status_code=403, detail=(
        "Non puoi modificare le liste torneo: sono il documento che viene consegnato "
        "all'organizzatore"))


def get_amministratore_lista(current_user: Utente = Depends(get_current_user)):
    if current_user.is_admin or current_user.is_super_admin:
        return current_user
    raise HTTPException(status_code=403, detail="Solo un admin puo' eliminare una lista torneo")

@router.get("/", response_model=list[ListaTorneoOut])
def get_liste_torneo(categoria_id: Optional[int] = None, torneo_id: Optional[int] = Query(None), societa_id: Optional[int] = Query(None), request: Request = None, db: Session = Depends(get_db), current_user: Utente = Depends(get_current_user)):
    sid = get_societa_filter(current_user, societa_id, request)
    query = db.query(ListaTorneo)
    if sid:
        query = query.filter(ListaTorneo.societa_id == sid)
    if categoria_id:
        query = query.filter(ListaTorneo.categoria_id == categoria_id)
    # Il filtro per torneo serve alla convocazione delle gare di torneo: il roster da cui si sceglie
    # e' la lista bloccata del torneo per quella categoria, non l'intero tesserato della categoria.
    # Senza questo filtro il client dovrebbe scaricare TUTTE le liste e cercare la sua a mano.
    if torneo_id:
        query = query.filter(ListaTorneo.torneo_id == torneo_id)
    return query.order_by(ListaTorneo.creato_il.desc()).all()

@router.post("/", response_model=ListaTorneoOut)
def create_lista_torneo(data: ListaTorneoIn, request: Request = None, db: Session = Depends(get_db), current_user: Utente = Depends(get_gestore_lista)):
    societa_id = resolve_tenant_societa_id(current_user, data.societa_id, request, categoria_id=data.categoria_id, db=db)
    lista = ListaTorneo(nome=data.nome, categoria_id=data.categoria_id, societa_id=societa_id, creato_il=text("NOW()"))
    db.add(lista)
    db.commit()
    db.refresh(lista)
    return lista

@router.get("/{lista_id}/giocatori")
def get_giocatori_lista(lista_id: int, db: Session = Depends(get_db), current_user: Utente = Depends(get_current_user)):
    lista = db.query(ListaTorneo).filter(ListaTorneo.id == lista_id).first()
    if not lista:
        raise HTTPException(status_code=404, detail="Lista non trovata")
    societa_id = get_societa_filter(current_user)
    if societa_id and lista.societa_id != societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato")

    # Chi puo' vedere CF, telefoni, email, data di nascita e scadenza certificato: la stessa
    # policy gia' usata da GET /persone e da POST /auth/verify-gdpr (admin, segreteria,
    # infermeria; il mister solo se assegnato alla categoria della lista).
    # Perche': in ListeTornei.vue queste colonne sono dietro un lucchetto che chiede il codice
    # fiscale dell'operatore, ma la risposta conteneva comunque i valori gia' decifrati. Il
    # lucchetto era solo visivo: bastavano gli strumenti del browser per leggere i dati
    # anagrafici dei minori senza inserire nulla, e lista_id e' sequenziale.
    is_admin = current_user.is_admin or current_user.is_super_admin or current_user.ruolo == 'segreteria'
    puo_vedere_sensibili = is_admin or current_user.ruolo == 'infermeria'
    if not puo_vedere_sensibili and current_user.ruolo == 'mister':
        assegnato = db.query(UtenteCategoria).filter(
            UtenteCategoria.utente_id == current_user.id,
            UtenteCategoria.categoria_id == lista.categoria_id
        ).first()
        puo_vedere_sensibili = bool(assegnato)

    # Il filtro di societa' sulla JOIN non era superfluo: liste_torneo_giocatori.persona_id non
    # era validato in scrittura, quindi una persona di un'altra societa' poteva essere inserita
    # in una lista della propria e questa query l'avrebbe restituita con l'anagrafica (e con CF e
    # telefoni decifrati, per chi ha puo_vedere_sensibili). Ora l'ingresso e' bloccato in
    # add_giocatore_lista; questo resta il secondo livello, perche' qui non costa nulla e senza
    # di esso basterebbe una riga gia' presente nel DB o un bug futuro nella scrittura.
    params = {"lid": lista_id}
    filtro_soc = ""
    if societa_id:
        filtro_soc = "AND p.societa_id = :sid"
        params["sid"] = societa_id

    result = db.execute(text(f"""
        SELECT p.id as persona_id, p.nome, p.cognome, p.data_nascita, p.sesso,
               p.comune_nato, p.residenza, p.indirizzo, p.codice_fiscale,
               p.matricola, p.numero_maglia, p.scadenza_certificato,
               p.tel_papa, p.tel_mamma, p.email1,
               g.nome as gruppo_nome, g.is_misto as gruppo_is_misto,
               lg.id, lg.ordine
        FROM liste_torneo_giocatori lg
        JOIN persone p ON p.id = lg.persona_id
        LEFT JOIN gruppi g ON g.id = p.gruppo_id
        WHERE lg.lista_id = :lid {filtro_soc}
        ORDER BY lg.ordine, p.cognome
    """), params).fetchall()
    return [{
        "id": r.id, "persona_id": r.persona_id,
        "nome": r.nome, "cognome": r.cognome,
        "data_nascita": str(r.data_nascita) if (r.data_nascita and puo_vedere_sensibili) else None,
        "sesso": r.sesso,
        "comune_nato": r.comune_nato,
        "residenza": r.residenza,
        "indirizzo": r.indirizzo,
        "codice_fiscale": safe_decrypt(db, r.codice_fiscale) if puo_vedere_sensibili else None,
        "matricola": r.matricola,
        "numero_maglia": r.numero_maglia,
        "scadenza_certificato": str(r.scadenza_certificato) if (r.scadenza_certificato and puo_vedere_sensibili) else None,
        "tel_papa": safe_decrypt(db, r.tel_papa) if puo_vedere_sensibili else None,
        "tel_mamma": safe_decrypt(db, r.tel_mamma) if puo_vedere_sensibili else None,
        "email1": r.email1 if puo_vedere_sensibili else None,
        "gruppo_nome": r.gruppo_nome,
        "gruppo_is_misto": r.gruppo_is_misto,
        "ordine": r.ordine
    } for r in result]

@router.post("/{lista_id}/giocatori")
def add_giocatore_lista(lista_id: int, persona_id: int, db: Session = Depends(get_db), current_user: Utente = Depends(get_gestore_lista)):
    lista = db.query(ListaTorneo).filter(ListaTorneo.id == lista_id).first()
    if not lista:
        raise HTTPException(status_code=404, detail="Lista non trovata")
    societa_id = get_societa_filter(current_user)
    if societa_id and lista.societa_id != societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato")
    # persona_id arrivava dall'esterno senza alcuna verifica: chi poteva scrivere una lista
    # poteva inserirci una persona qualsiasi, anche di un'altra societa', e poi leggersi
    # l'anagrafica da GET /giocatori, che non filtrava per societa' sulla JOIN con persone.
    # Per un minore di un'altra societa' significa nome, cognome, residenza e indirizzo, e per
    # chi ha i permessi sensibili anche il codice fiscale e i telefoni dei genitori decifrati.
    persona = db.query(Persona).filter(Persona.id == persona_id).first()
    if not persona:
        raise HTTPException(status_code=404, detail="Persona non trovata")
    if societa_id and persona.societa_id != societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato su questa persona")
    # Il pool che la pagina propone viene da `GET /persone/`, gia' filtrato, quindi dall'app un
    # ragazzo uscito non si puo' nemmeno scegliere. Questo e' il secondo livello, la stessa
    # convenzione del doppio filtro di tenant qui sopra: una scheda aperta in un'altra
    # finestra, un POST arrivato da una tab vecchia, o un client che chiama l'API a mano
    # rimetterebbero dentro un ragazzo che non c'e' piu'. E questo e' l'unico punto che scrive
    # nel foglio che viene CONSEGNATO all'organizzatore: un nome di troppo li' non e' un errore
    # a schermo, e' un documento plausibile e falso che esce dall'app.
    if e_usciato(persona.data_uscita):
        raise HTTPException(
            status_code=400,
            detail=(f"{persona.cognome} {persona.nome} risulta uscito dalla societa' il "
                    f"{persona.data_uscita}: non puo' essere aggiunto al foglio giocatori. "
                    f"Se e' di nuovo tesserato, togli la data uscita dalla sua scheda.")
        )
    existing = db.query(ListaTorneoGiocatore).filter(
        ListaTorneoGiocatore.lista_id == lista_id,
        ListaTorneoGiocatore.persona_id == persona_id
    ).first()
    if existing:
        raise HTTPException(status_code=400, detail="Giocatore già nella lista")
    max_ordine = db.execute(text("SELECT COALESCE(MAX(ordine), -1) FROM liste_torneo_giocatori WHERE lista_id = :lid"), {"lid": lista_id}).scalar()
    giocatore = ListaTorneoGiocatore(lista_id=lista_id, persona_id=persona_id, ordine=max_ordine + 1)
    db.add(giocatore)
    db.commit()
    db.refresh(giocatore)
    return {"success": True}

@router.delete("/{lista_id}/giocatori/{persona_id}")
def remove_giocatore_lista(lista_id: int, persona_id: int, db: Session = Depends(get_db), current_user: Utente = Depends(get_gestore_lista)):
    lista = db.query(ListaTorneo).filter(ListaTorneo.id == lista_id).first()
    if not lista:
        raise HTTPException(status_code=404, detail="Lista non trovata")
    societa_id = get_societa_filter(current_user)
    if societa_id and lista.societa_id != societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato")
    giocatore = db.query(ListaTorneoGiocatore).filter(
        ListaTorneoGiocatore.lista_id == lista_id,
        ListaTorneoGiocatore.persona_id == persona_id
    ).first()
    if giocatore:
        db.delete(giocatore)
        db.commit()
    return {"success": True}

@router.delete("/{lista_id}")
def delete_lista_torneo(lista_id: int, db: Session = Depends(get_db), current_user: Utente = Depends(get_amministratore_lista)):
    lista = db.query(ListaTorneo).filter(ListaTorneo.id == lista_id).first()
    if not lista:
        return {"success": True}
    societa_id = get_societa_filter(current_user)
    if societa_id and lista.societa_id != societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato")
    db.query(ListaTorneoGiocatore).filter(ListaTorneoGiocatore.lista_id == lista_id).delete()
    db.delete(lista)
    db.commit()
    return {"success": True}

@router.put("/{lista_id}/riordina")
def riordina_giocatori(lista_id: int, giocatori: List[dict], db: Session = Depends(get_db), current_user: Utente = Depends(get_gestore_lista)):
    lista = db.query(ListaTorneo).filter(ListaTorneo.id == lista_id).first()
    if not lista:
        raise HTTPException(status_code=404, detail="Lista non trovata")
    societa_id = get_societa_filter(current_user)
    if societa_id and lista.societa_id != societa_id:
        raise HTTPException(status_code=403, detail="Non autorizzato")
    for i, g in enumerate(giocatori):
        db.execute(text("UPDATE liste_torneo_giocatori SET ordine = :ord WHERE lista_id = :lid AND persona_id = :pid"),
                   {"ord": i, "lid": lista_id, "pid": g["persona_id"]})
    db.commit()
    return {"success": True}