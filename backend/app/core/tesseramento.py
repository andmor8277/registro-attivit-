"""La regola «il ragazzo e' ancora tesserato», scritta una volta sola.

Quattro posti la leggono, e sono quattro porte diverse:

  - `GET /persone/` (`routers/persone.py`): e' il roster di TUTTA l'app — Registro, Convocazioni,
    Liste Tornei, Infermeria, Valutazioni, Dati Matricole, Home.
  - `POST /categorie/importa-giocatori/{id}` (`routers/categorie.py`): copia la rosa dalla
    categoria archiviata dell'anno scorso a ogni nuova stagione.
  - `GET /convocazioni/presenze-settimana/{cat}/{data}` (`routers/convocazioni.py`): i conteggi
    che il mister vede prima di fare la distinta.
  - `POST /liste-torneo/{id}/giocatori` (`routers/liste_tornei.py`): l'unico punto che scrive nel
    foglio che viene consegnato all'organizzatore.

Scriverla quattro volte e' il modo in cui un ragazzo trasferito sparisce da tre elenchi e resta
nel quarto — e il quarto e' il foglio di un torneo, un documento che esce dall'app e finisce in
chat agli organizzatori.

La data e' il giorno **dell'uscita**, non l'ultimo giorno in lista: da `data_uscita` in poi il
ragazzo non compare piu'. Una data futura quindi lo tiene ancora dentro, ed e' voluto perche' la
segreteria registra il passaggio il giorno in cui avviene, non la sera prima.

Le due forme (frammento SQL per le query scritte a mano, funzione Python per i controlli su un
oggetto gia' caricato) sono la stessa regola: `scripts/test/test_uscita_giocatore.sh` le confronta
sulle quattro date che contano (NULL, ieri, oggi, domani), perche' due forme della stessa regola
che non vengono confrontate sono due regole che divergono il giorno che qualcuno ne tocca una.
"""
from datetime import date as _date

# Il nome della colonna, in un solo punto: se un giorno cambia, cambia qui e le due forme si
# muovono insieme.
_GIORNO_USCITA = "data_uscita"

_REGOLA = "{t}." + _GIORNO_USCITA + " IS NULL OR {t}." + _GIORNO_USCITA + " > CURRENT_DATE"


def frammento_tesserato(alias: str = "persone") -> str:
    """La regola come frammento SQL, per le query costruite con `text()`.

    `CURRENT_DATE` resta a Postgres: la decisione di chi sta in lista la prende il DB, non il
    processo Python. Deciderla in due posti con due orologi diversi e' il modo in cui un ragazzo
    sparisce a meta' serata.
    """
    return "(" + _REGOLA.format(t=alias) + ")"


# La stessa regola per i filtri ORM, dove la tabella non ha alias.
FRAMMENTO_ORM = frammento_tesserato("persone")


def e_usciato(data_uscita, oggi=None) -> bool:
    """La regola in Python, per una riga gia' caricata (il guard di `add_giocatore_lista`).

    `oggi` e' un appiglio per i test: senza, l'esito dipende dall'orologio della macchina e
    l'asserzione sul "domani" non e' riproducibile.
    """
    if not data_uscita:
        return False
    return data_uscita <= (oggi or _date.today())
