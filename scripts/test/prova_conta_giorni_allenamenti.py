#!/usr/bin/env python3
"""
prova_conta_giorni_allenamenti.py — il conteggio dei giorni "con esercizi" non esplode sui dati sporchi.

Perche' esiste. `GET /allenamenti/giorni-con-esercizi/{categoria_id}` (30/11/2026, per il "copia l'allenamento
di un altro giorno") fa un giro su `allenamenti.esercizi`, che e' un JSONB scritto dalla pagina: niente schema,
nessun vincolo, e nessuna delle sue chiavi e' garantita. E' li' dentro che un `.get` su una riga sbagliata
diventa un 500 sulla modale del mister, e un 500 su questa rotta significa "la copia non funziona" senza che
nessun altro test possa vederlo -- ne' `py_compile` (il file compila anche con l'attributo sbagliato), ne' il
guard-rail del frontend (`prova_copia_allenamenti.cjs`, che prova la logica di copia, non il conteggio), ne'
i test API, che girano su DEV e DEV oggi e' irraggiungibile da questa postazione.

Cosa fa: legge il file VERO del router, ritaglia il blocco `for r in righe:` e lo esegue su una sagoma di
righe sporche. Non riscrive la logica: se qualcuno sposta o rinomina il blocco, QUESTO file si ferma dicendo
quale àncora e' sparita, invece di valutare in silenzio una copia che non esiste piu'.

Uso:
  python3 scripts/test/prova_conta_giorni_allenamenti.py                  -> asserzioni sul codice attuale
  python3 scripts/test/prova_conta_giorni_allenamenti.py --prova-arnese   -> idem sul codice GUASTO: deve essere rosso
"""
import os
import re
import sys
import types
from datetime import date

ROUTER = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'backend', 'app', 'routers', 'allenamenti.py')
ANCORA_INIZIO = '    giorni = []'
ANCORA_FINE = '    return {"giorni"'

PASS = 0
FAIL = 0


def ck(nome, atteso, reale):
    global PASS, FAIL
    if atteso == reale:
        PASS += 1
        print(f'  ok   {nome}')
    else:
        FAIL += 1
        print(f'  FAIL {nome}\n         atteso: {atteso!r}\n         reale:  {reale!r}')


def ck_vero(nome, cond, perche=''):
    global PASS, FAIL
    if cond:
        PASS += 1
        print(f'  ok   {nome}')
    else:
        FAIL += 1
        print(f'  FAIL {nome}' + (f' -- {perche}' if perche else ''))


def estrai_blocco(testo):
    """Il `for r in righe:` fino al suo `return`, righe intere cosi' come stanno nel file."""
    righe_txt = testo.split('\n')
    inizio = ANCORA_INIZIO.rstrip('\n')
    i = next((k for k, r in enumerate(righe_txt) if r == inizio), -1)
    if i < 0:
        return None
    # il `return` serve: e' li' che sta la forma della risposta. Contare `giorni` senza di esso lascerebbe
    # verde un blocco che lo calcola e poi non lo restituisce
    j = next((k for k in range(i, len(righe_txt)) if righe_txt[k].startswith('    return {"giorni"')), -1)
    if j < 0:
        return None
    return '\n'.join(righe_txt[i:j + 1])


def esegui(blocco, righe):
    """Esegue il blocco vero dentro una funzione finta, con `righe` finte. Ritorna il dict di risposta."""
    # il blocco ha gia' l'indentazione da corpo di funzione, quindi `def` basta e il suo `return` e' legale;
    # avvolgerlo era il modo per non riscriverlo: copiarlo qui dentro avrebbe provato una copia, non il file
    ns = {'data_da': date(2026, 8, 1), 'data_a': date(2026, 12, 31)}
    src = 'def _f(righe):\n' + blocco + '\n'
    exec(compile(src, '<estrazione da allenamenti.py>', 'exec'), ns)  # noqa: S102 - esegue il file del progetto
    return ns['_f'](righe)


SAGOMA = [
    # (data, esercizi) -- le sporche sono il motivo del file
    types.SimpleNamespace(data=date(2026, 11, 30), esercizi=[
        {'titolo': '  Rondo 4+2  ', 'elementi': [{}, {}]},
        {'titolo': ''},
        {'descrizione': 'senza titolo'},
    ]),
    types.SimpleNamespace(data=date(2026, 11, 28), esercizi=[]),                    # riga vuota: non e' un allenamento
    types.SimpleNamespace(data=date(2026, 11, 26), esercizi=None),                  # JSONB null
    types.SimpleNamespace(data=date(2026, 11, 24), esercizi=['non è un dizionario', {'titolo': 'X'}]),  # spazzatura dentro
    types.SimpleNamespace(data=date(2026, 11, 22), esercizi=[{'titolo': None, 'elementi': None}]),        # chiavi a null
]


def corri(titolo, blocco):
    print(f'\n== %s ==' % titolo)
    # tutto dentro un try: se il blocco guasto fa saltare un'asserzione (KeyError su una chiave rinominata)
    # il file NON deve morire senza riepilogo -- un test che sparisce dal conteggio e' peggio di un rosso,
    # e' il difetto gia' registrato per la suite DEV ("NESSUN RIASSUNTO (test rotto)")
    try:
        _asserisci(blocco)
    except Exception as e:
        global FAIL
        FAIL += 1
        print(f'  FAIL il codice guasto ha fatto cadere il test ({type(e).__name__}: {e}) -- il riepilogo '
              'resta valido perche\' le asserzioni eseguite prima sono contate')


def _asserisci(blocco):
    risposta = None
    try:
        risposta = esegui(blocco, SAGOMA)
    except Exception as e:  # un'eccezione QUI e' il 500 del mister: non e' un errore del test
        global FAIL
        FAIL += 1
        print(f'  FAIL il blocco è esploso ({type(e).__name__}: {e}) -- sulla modale sarebbe 500')
        return
    ck_vero('la risposta porta le quattro chiavi che la pagina legge',
            sorted(risposta) == ['a', 'da', 'giorni', 'totale'], str(sorted(risposta)))
    ck('totale dice quanti giorni offre la risposta stessa', len(risposta['giorni']), risposta['totale'])
    ck_vero('da/a sono nel formato AAAA-MM-GG che l\'endpoint validerebbe in ingresso',
            bool(re.fullmatch(r'\d{4}-\d{2}-\d{2}', risposta['da'])) and bool(re.fullmatch(r'\d{4}-\d{2}-\d{2}', risposta['a'])),
            risposta['da'] + ' / ' + risposta['a'])
    giorni = risposta['giorni']
    ck('i giorni senza esercizi (o null) non vengono offerti', 3, len(giorni))
    ck('le date restano quelle con qualcosa dentro', ['2026-11-30', '2026-11-24', '2026-11-22'],
       [g['data'] for g in giorni])
    ck('i titoli vengono tolti dagli spazi e i vuoti scartati', ['Rondo 4+2'], giorni[0]['titoli'])
    ck('n_esercizi conta gli esercizi della lista', 3, giorni[0]['n_esercizi'])
    ck('n_elementi conta gli elementi reali', 2, giorni[0]['n_elementi'])
    ck('titoli_mancanti dice quanti sono senza titolo (la modale deve poterlo dire)', 2, giorni[0]['titoli_mancanti'])
    ck('un esercizio senza `elementi` non esplode e conta zero', 0, giorni[2]['n_elementi'])
    ck('una voce che non è un dizionario non ferma il conteggio degli altri', 2, giorni[1]['n_esercizi'])
    ck_vero('la forma della risposta ha le cinque chiavi che la pagina legge',
            all(set(g) == {'data', 'n_esercizi', 'n_elementi', 'titoli', 'titoli_mancanti'} for g in giorni),
            str(sorted(giorni[0]) if giorni else 'nessuna riga'))
    ck('titoli al massimo tre (la modale non deve diventare un elenco di venti righe)', 3,
       len(esegui(blocco, [types.SimpleNamespace(data=date(2026, 11, 1),
             esercizi=[{'titolo': f'E{i}', 'elementi': []} for i in range(9)])])['giorni'][0]['titoli']))
    ck_vero('un JSONB che non è una lista non esplode',
            esegui(blocco, [types.SimpleNamespace(data=date(2026, 11, 1), esercizi={'a': 1})])['giorni'] == [],
            'un oggetto al posto della lista deve contare come "non c\'e\' niente da copiare"')


BLOCCHI_TESTATI = [
    ('la guardia sui giorni vuoti tolta (offre "copiati 0 esercizi")',
     lambda b: b.replace('if not isinstance(esercizi, list) or not esercizi:', 'if False:')),
    ('il JSONB non verificato come lista (un oggetto diventa un giorno con "1 esercizio" che non copia niente)',
     lambda b: b.replace('if not isinstance(esercizi, list) or not esercizi:', 'if not esercizi:')),
    ('n_elementi esplode su un esercizio senza elementi',
     lambda b: b.replace("len(e.get(\"elementi\") or [])", "len(e.get(\"elementi\"))")),
    ('i titoli non vengono ripuliti (la modale mostra spazi e stringhe vuote)',
     lambda b: b.replace('(e.get("titolo") or "").strip()', 'e.get("titolo")')),
    ('la chiave rinominata (la pagina legge n_esercizi e resta a undefined)',
     lambda b: b.replace('"n_esercizi": len(esercizi)', '"nEsercizi": len(esercizi)')),
]


def main():
    prova_arnese = '--prova-arnese' in sys.argv
    with open(ROUTER, encoding='utf-8') as f:
        testo = f.read()
    blocco = estrai_blocco(testo)
    if blocco is None:
        print(f'ERRORE: non ho trovato il blocco fra {ANCORA_INIZIO!r} e {ANCORA_FINE!r} in {ROUTER}')
        print('        le ancore vanno mosse INSIEME al codice, non dopo: un\'estrazione che fallisce')
        print('        deve fermare il test, non fargli valutare una copia che non esiste piu\'.')
        sys.exit(1)

    corri('codice attuale', blocco)
    # il verdetto deve guardare i rossi del codice PRISTINO, non il totale: i giri manomessi mettono rosso
    # di proposito, e sommarli al verdetto direbbe "arnese da rivedere" proprio quando l'arnese funziona
    pristine_fail = FAIL
    pristine_pass = PASS

    if not prova_arnese:
        print(f'\n{PASS} passati / {FAIL} falliti')
        sys.exit(1 if FAIL else 0)

    print(f'\n== prova arnese: {len(BLOCCHI_TESTATI)} manomissioni del router ==')
    viste = cieche = 0
    for nome, metam in BLOCCHI_TESTATI:
        guasto = metam(blocco)
        if guasto == blocco:
            print(f'  MANCATA  {nome} -- la sostituzione non ha trovato il testo: l\'arnese non sta guardando niente')
            cieche += 1
            continue
        p0, f0 = PASS, FAIL
        corri(f'guasto: {nome}', guasto)
        if FAIL > f0:
            print(f'  ROSSO  {nome}')
            viste += 1
        else:
            print(f'  VERDE  {nome} -- NESSUNA asserzione se n\'e\' accorta')
            cieche += 1
    print(f'\n{viste}/{len(BLOCCHI_TESTATI)} manomissioni viste rosse, {cieche} cieche '
          f'(pristino: {pristine_pass} passati / {pristine_fail} falliti)')
    cattivo = pristine_fail > 0 or cieche > 0 or viste != len(BLOCCHI_TESTATI)
    print('RISULTATO: arnese da rivedere' if cattivo else 'RISULTATO: codice attuale verde e ogni manomissione vista rossa')
    sys.exit(1 if cattivo else 0)


if __name__ == '__main__':
    main()
