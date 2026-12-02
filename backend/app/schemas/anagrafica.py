from pydantic import BaseModel
from datetime import date
from typing import Optional


class PersonaCreate(BaseModel):
    nome: Optional[str] = None
    cognome: Optional[str] = None
    gruppo_id: Optional[int] = None
    categoria_id: Optional[int] = None
    data_nascita: Optional[date] = None
    sesso: Optional[str] = None
    codice_fiscale: Optional[str] = None
    matricola: Optional[str] = None
    numero_maglia: Optional[int] = None
    scadenza_certificato: Optional[date] = None
    societa_id: Optional[int] = None
    residenza: Optional[str] = None
    indirizzo: Optional[str] = None
    cittadinanza: Optional[str] = None
    tel_papa: Optional[str] = None
    tel_mamma: Optional[str] = None
    email1: Optional[str] = None
    email2: Optional[str] = None
    prof_papa: Optional[str] = None
    prof_mamma: Optional[str] = None
    nome_papa: Optional[str] = None
    nome_mamma: Optional[str] = None
    comune_nato: Optional[str] = None
    anamnesi: Optional[str] = None
    taglia: Optional[str] = None
    note: Optional[str] = None
    totale_da_pagare: Optional[float] = None
    rata_iscrizione: Optional[float] = None
    rata1: Optional[float] = None
    rata2: Optional[float] = None
    rata3: Optional[float] = None
    rata4: Optional[float] = None
    rata_saldo: Optional[float] = None
    pagamenti_in_regola: Optional[bool] = None
    tel_ragazzo: Optional[str] = None
    tel_nonni: Optional[str] = None
    societa_provenienza: Optional[str] = None
    # Il giorno dal quale il ragazzo non fa piu' parte della societa' (None = ancora tesserato).
    # Deve stare qui, non solo nel modello: `PUT /persone/{id}` scrive solo i campi presenti nel
    # payload perche' Pydantic scarta quelli non dichiarati, quindi un campo assente da questo
    # schema non e' "non ancora esposto", e' un campo che nessuna schermata puo' piu' scrivere.
    data_uscita: Optional[date] = None
    scadenza_certificato_2: Optional[date] = None
    ricevuta_preiscrizione: Optional[str] = None
    ricevuta_iscrizione: Optional[str] = None
    ricevuta_saldo: Optional[str] = None
    safeguarding_accettato: Optional[bool] = None
    regole_accettate: Optional[bool] = None
    dotazione_materiale: Optional[dict] = None


class PersonaOut(BaseModel):
    id: int
    nome: str
    cognome: str
    gruppo_id: Optional[int]
    categoria_id: Optional[int]
    data_nascita: Optional[date]
    sesso: Optional[str] = None
    codice_fiscale: Optional[str]
    matricola: Optional[str]
    numero_maglia: Optional[int]
    scadenza_certificato: Optional[date]
    societa_id: Optional[int]
    residenza: Optional[str] = None
    indirizzo: Optional[str] = None
    cittadinanza: Optional[str] = None
    tel_papa: Optional[str] = None
    tel_mamma: Optional[str] = None
    email1: Optional[str] = None
    email2: Optional[str] = None
    prof_papa: Optional[str] = None
    prof_mamma: Optional[str] = None
    nome_papa: Optional[str] = None
    nome_mamma: Optional[str] = None
    comune_nato: Optional[str] = None
    anamnesi: Optional[str] = None
    taglia: Optional[str] = None
    note: Optional[str] = None
    pagamenti_in_regola: Optional[bool] = True
    tel_ragazzo: Optional[str] = None
    tel_nonni: Optional[str] = None
    societa_provenienza: Optional[str] = None
    data_uscita: Optional[date] = None
    scadenza_certificato_2: Optional[date] = None
    ricevuta_preiscrizione: Optional[str] = None
    ricevuta_iscrizione: Optional[str] = None
    ricevuta_saldo: Optional[str] = None
    safeguarding_accettato: Optional[bool] = None
    regole_accettate: Optional[bool] = None
    dotazione_materiale: Optional[dict] = None

    class Config:
        from_attributes = True


class PersonaCertificatoUpdate(BaseModel):
    scadenza_certificato: Optional[date] = None
