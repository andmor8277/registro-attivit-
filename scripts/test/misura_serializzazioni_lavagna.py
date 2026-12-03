#!/usr/bin/env python3
"""Rimisura l'invariante delle serializzazioni della lavagna, senza Chrome.

Perche' esiste. La lavagna disegna lo stesso elemento in QUATTRO posti separati, e nessuno di questi
chiama gli altri: `getElements` (legge l'oggetto da Konva), `loadElement` (lo ricrea sul campo),
`placeElement`/`createLineElement` (lo fa nascere al click) e `drawElementsCanvas` in Allenamenti.vue
(lo ridipinge nella miniatura del catalogo). Aggiungere uno strumento senza scriverlo in uno di questi
quattro non da' nessun errore: l'elemento si vede a schermo e scompare, o arriva a terra storto.

Il guard-rail vero e' `ui_lavagna.cjs` (148 asserzioni + 6 controlli sul DB), che pero' vuole Chrome e
non puo' stare nella suite. Qui la stessa invariante si rimisura in un secondo, e in piu' si guarda la
miniatura del catalogo, che nessun test col browser apre.

Sei controlli, perche' sono sei modi diversi di rompere la lavagna:
  1. PRESENZA -- ogni tipo della palette deve essere nominato da una guardia di ogni catena. Le catene
                  sono CINQUE e non quattro: `getElements` ne ha DUE separate (colore e geometria) e
                  vengono misurate una per una, perche' scriverlo in una sola delle due e' il difetto
                  reale di quella funzione e l'unione delle due lo nascondeva;
  2. CATENA   -- gli strumenti LINEA devono essere diramati alla catena principale, non citati da
                 qualche parte. Un tipo tolto dalla lista ['pass','dribble',...].includes(tipo) della
                 miniatura resta nominato dal suo ramo annidato, e il solo controllo di presenza non lo
                 vede: e' il buco che NESSUNA delle due misure vedeva, chiuso qui;
  3. PAYLOAD  -- ogni campo che la lavagna produce deve essere nella lista bianca del salvataggio,
                 altrimenti lo vedi a schermo e lo perdi al DB senza nessun errore. L'elenco dei campi
                 NON e' scritto a mano qui: viene da `var el={...}` di getElements e dalle assegnazioni,
                 perche' una lista a mano smette silenziosamente di testare qualcosa appena un campo
                 viene rinominato.
  4. MAPPA    -- le due copie di `legacyTipi` (lavagna e miniatura) devono essere LA STESSA mappa.
  5. ACCESSORI-- nessun accessorio Konva inventato (`strokeLineCap`): nel costruttore e' un no-op,
                 chiamato come metodo fa sparire l'oggetto alla riapertura.
  6. PYDANTIC -- ogni campo del payload deve essere un campo di `EsercizioElemento`. E' la QUINTA
                 serializzazione e il controllo 3 non la vede perche' sta dall'altra parte del filo:
                 il modello ha i campi dichiarati a mano e `tipo: str` senza enum, quindi un campo che
                 li' non c'e' cade in silenzio SIA in POST (non viene salvato) SIA in GET (non torna).

Non verifica che l'elemento si DISEGNI davvero: quello lo fa `verifica_ui_lavagna.sh` col browser.
Che questo script sappia diventare rosso lo verifica `prova_misura_serializzazioni_lavagna.py`.

  python3 scripts/test/misura_serializzazioni_lavagna.py            # sul repo
  python3 scripts/test/misura_serializzazioni_lavagna.py <radice>   # su un albero mutato
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, '..', '..'))
ROOT = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else REPO
HTML = os.path.join(ROOT, 'frontend', 'public', 'lavagna-20250702.html')
VUE = os.path.join(ROOT, 'frontend', 'src', 'features', 'allenamenti', 'Allenamenti.vue')
# La QUINTA serializzazione sta nel backend: `EsercizioElemento` e' il filtro che il payload attraversa
# prima di finire nel JSONB, e i suoi campi sono dichiarati a mano
PYD = os.path.join(ROOT, 'backend', 'app', 'routers', 'allenamenti.py')

# I tipi legacy normalizzati PRIMA dei rami (player-home -> player, arrow -> pass, ...): non sono
# strumenti della palette e un regex ingenuo li conterebbe come rami "in piu'"
LEGACY = {'player-home', 'player-away', 'player-gk', 'arrow', 'arrow-curve', 'arrow-dash',
          'arrow-curve-dash', 'movement-legacy', 'unknown'}
# Tool della palette che non creano un elemento: per loro nessun ramo e' corretto, non e' un buco
NON_TIPO = {'select'}
# Sono il mirror Konva di x/y/x1..y2 (li legge getElements per ricostruirli): non vanno nel payload
SPECCHIO_KONVA = {'fieldX', 'fieldY', 'origX1', 'origY1', 'origX2', 'origY2'}


def corpo(testo, inizio, fine):
    """Il testo tra l'inizio di `inizio` e l'inizio di `fine` (come `corpo()` in ui_lavagna.cjs)."""
    i = testo.index(inizio)
    return testo[i:testo.index(fine, i + len(inizio))]


def guardie(testo, var):
    """Le condizioni if/else if del blocco: (indentazione, tipi che ammettono, testo della guardia)."""
    out = []
    for riga in testo.splitlines():
        m = re.search(r'\bif\s*\((.*)\)', riga)
        if not m:
            continue
        cond = m.group(1)
        tipi = set(re.findall(var + r"\s*===?\s*'([a-z0-9-]+)'", cond))
        for lista in re.findall(r"\[([^\]]*?)\]\s*\.(?:includes|indexOf)\(", cond):
            tipi |= set(re.findall(r"'([a-z0-9-]+)'", lista))
        if tipi:
            out.append((len(riga) - len(riga.lstrip()), tipi, cond.strip()))
    return out


html = open(HTML, encoding='utf-8').read()
vue = open(VUE, encoding='utf-8').read()

# 1. la palette: e' lei che decide quali sono "gli strumenti"
palette = re.findall(r"\{type:'([a-z0-9-]+)',label:'", html)
tipi_palette = [t for t in palette if t not in NON_TIPO]

# 2. gli strumenti-tratto (quelli che si disegnano trascinando: frecce, linea, penna). Li decide il
#    DISPATCHER DEL GESTO (`startDraw`), non la lista dei rami di `createLineElement`: se la lista dei
#    rami fosse anche la verifica, cancellare un ramo cancellerebbe l'attesa e il giro resterebbe verde
#    per costruzione. E' successo il 2026-12-03 scrivendo la penna: `free` tolto dalla catena di nascita
#    non muoveva nessun numero, perche' LINEE lo leggeva proprio da quel ramo e lo stesso tipo era
#    nominato da `startDraw`, finito nello stesso blocco per un bound largo. Da qui le due derivazioni
#    separate, e il confronto fra loro
_LINE_TOOLS = re.search(r"var\s+lineTools\s*=\s*\[([^\]]*)\]", html)
assert _LINE_TOOLS, ('var lineTools non c\'e\' piu\': gli strumenti-tratto non si possono derivare, '
                     'e una lista scritta a mano qui smetterebbe di testare qualcosa al primo strumento nuovo')
_SD = corpo(html, 'function startDraw(', "fieldLayer.on('mousedown")
_SD_STRUMENTI = {m.group(1) for m in re.finditer(r"currentTool\s*===?\s*'([a-z0-9-]+)'", _SD)} - NON_TIPO
assert _SD_STRUMENTI, ('startDraw non nomina nessuno strumento: il dispatcher del gesto e\' stato riscritto '
                       'e questa misura non sa piu\' quali sono gli strumenti-tratto')
LINEE = (set(re.findall(r"'([a-z0-9-]+)'", _LINE_TOOLS.group(1))) | _SD_STRUMENTI) - NON_TIPO

# Le àncore dei blocchi sono le stesse di ui_lavagna.cjs, non inventate qui.
_GE = corpo(html, 'function getElements(', 'function loadElement(')

# getElements ha DUE catene if/else separate e nessuna delle due chiama l'altra: la prima decide COME SI
# LEGGE IL COLORE dal nodo Konva (firstStroke / firstFill / firstFillOf, perche' un cono ha il riempimento
# e una freccia ha il tratto), la seconda decide la GEOMETRIA (size, w, h, x1..y2, points). Misurare il
# blocco come testo UNICO era il buco: `trovati` era l'unione delle due, quindi un tipo scritto in una
# sola delle due catene risultava "a posto" e l'oggetto nasceva senza colore o senza misura continuando
# a esistere -- che e' esattamente il difetto reale di questa funzione (AGENTS.md). Da qui il taglio e la
# misura delle due meta' separate. Il taglio e' la riga che COSTRUISCE l'oggetto: prima si legge il nodo,
# dopo lo si scrive, quindi le due meta' sono le due catene e non due pezzi a caso del corpo.
_TAGLIO = 'var el={tipo:'
assert _GE.count(_TAGLIO) == 1, (
    f'getElements non si puo\' tagliare nelle sue due catene: {_GE.count(_TAGLIO)} occorrenze di '
    f'{_TAGLIO!r} (la riga che costruisce l\'oggetto e\' stata rinominata: le due catene non si '
    f'separano piu\' e un tipo scritto in una sola delle due tornerebbe invisibile a questa misura)')
_GE_COLORE, _GE_GEOMETRIA = _GE.split(_TAGLIO, 1)
_GE_GEOMETRIA = _TAGLIO + _GE_GEOMETRIA

# 3. i punti di serializzazione. `placeElement` e `createLineElement` sono DUE blocchi e non uno: sono i
#    due modi in cui un elemento nasce (un click piazza un oggetto puntale, un tratto ne disegna uno di
#    geometria), e finche' stavano nello stesso blocco -- bound largo fino a `resizeStage`, che quindi si
#    portava dietro anche `startDraw` -- un tipo scritto dal solo dispatcher del gesto risultava "nato"
#    anche se nessun ramo lo costruiva. Ognuno porta cosa DEVE nominare: `palette` tutti i tipi,
#    `puntuali` quelli che nascono al click, `tratti` quelli che nascono dal gesto
POSTI = {
    'getElements (catena colore)': (_GE_COLORE, 'tipo', 'palette'),
    'getElements (catena geometria)': (_GE_GEOMETRIA, 'tipo', 'palette'),
    'loadElement (ricreazione)': (corpo(html, 'function loadElement(', 'function doLoadElements('), r'el\.tipo', 'palette'),
    'placeElement (nascita al click)': (corpo(html, 'function placeElement(', 'function createLineElement('), 'currentTool', 'puntuali'),
    'createLineElement (nascita al tratto)': (corpo(html, 'function createLineElement(', "elementLayer.on('dragend'"), 'currentTool', 'tratti'),
    'drawElementsCanvas (miniatura)': (corpo(vue, 'function drawElementsCanvas(', 'function saveEsercizio('), 'tipo', 'palette'),
}

print(f'  palette: {len(palette)} pulsanti, {len(tipi_palette)} tipi di elemento')
print(f'  strumenti-tratto (da startDraw/lineTools): {", ".join(sorted(LINEE))}')
print()

buchi = 0
for nome, (testo, var, modo) in POSTI.items():
    g = guardie(testo, var)
    if not g:
        print(f'  {nome:37s} NESSUNA GUARDIA TROVATA: àncora del blocco sbagliata')
        buchi += 1
        continue
    minimo = min(i for i, _, _ in g)
    trovati = set().union(*(n for _, n, _ in g)) - LEGACY - NON_TIPO
    principali = set().union(*(n for i, n, _ in g if i == minimo)) - LEGACY - NON_TIPO

    # cosa deve nominare QUESTO blocco. I tipi puntuali NON stanno in createLineElement e i tratti non
    # stanno in placeElement: chiederli a tutti e due sarebbe un falso positivo fisso, e una misura che
    # sul pristino dice rotto e' rumore -- il rumore e' il posto dove un buco vero si nasconde
    serviti = (set(tipi_palette) if modo == 'palette'
               else set(tipi_palette) - LINEE if modo == 'puntuali'
               else LINEE & set(tipi_palette))
    mancanti = sorted(serviti - trovati)
    # la regola "catena principale" nasce per il buco storico della miniatura (un tipo linea nominato solo
    # da un ramo ANNIDATO resta contato fra i presenti); nei blocchi-nascita l'attesa coincide gia' con
    # la catena principale, quindi la stessa regola la verifica anche li'
    linee_fuori = sorted(serviti - principali)
    extra = sorted(trovati - set(tipi_palette))
    buchi += len(mancanti) + len(linee_fuori)

    stato = 'allineato' if not (mancanti or linee_fuori) else f'{len(mancanti) + len(linee_fuori)} BUCHI'
    print(f'  {nome:37s} rami={len(trovati):2d}  catena@{minimo:<2d} {stato}')
    if mancanti:
        print(f'    {"":37s} strumenti senza ramo in questo punto: {", ".join(mancanti)}')
    if linee_fuori:
        print(f'    {"":37s} strumenti NON diramati alla catena principale (ramo annidato o morto): '
              f'{", ".join(linee_fuori)}')
    if extra:
        # non e' un difetto di per se' (tipo legacy o interno), ma va nominato: e' qui che si vede un
        # ramo scritto per uno strumento poi tolto dalla palette
        print(f'    {"":37s} rami senza pulsante in palette: {", ".join(extra)}')

# 4. il verso opposto del blocco-nascita dei tratti: un ramo che `startDraw` non chiama mai e' codice che
#    non si puo' disegnare. Non e' la stessa asserzione di sopra letta al contrario -- li' si chiede che
#    ogni strumento abbia il ramo, qui che ogni ramo abbia uno strumento che lo invoca
_RAMI_TRATTI = {m.group(1) for m in re.finditer(
    r"currentTool\s*===?\s*'([a-z0-9-]+)'",
    corpo(html, 'function createLineElement(', "elementLayer.on('dragend'"))} - NON_TIPO
_morti = sorted(_RAMI_TRATTI - LINEE)
if _morti:
    print(f'    {"":37s} rami di createLineElement che il gesto non invoca MAI (non si possono disegnare): '
          f'{", ".join(_morti)}')
    buchi += len(_morti)

# 3. la lista bianca dei campi del payload: il punto piu' silenzioso. Àncora = ui_lavagna.cjs riga 170.
payload = corpo(vue, 'const payload = {', '\n  saveAllenamenti(')
campi = {m.group(1) for m in re.finditer(r'(\w+):\s+el\.', payload)}
# cosa produce la lavagna: l'oggetto che si costruisce in getElements + le assegnazioni/setAttr
m = re.search(r'var el=\{([^}]*)\}', _GE)
dichiarati = set(re.findall(r'(?:^|[,{])([a-zA-Z][a-zA-Z0-9_]*)\s*:', m.group(1))) if m else set()
ascritti = set(re.findall(r"el\.setAttr\('([a-zA-Z0-9_]+)'", html)) | \
           set(re.findall(r"\bel\.([a-zA-Z0-9_]+)\s*=", html))
prodotti = (dichiarati | ascritti) - SPECCHIO_KONVA
persi = sorted(prodotti - campi)
vestigiali = sorted(campi - prodotti)
buchi += len(persi)
print()
print(f'  lista bianca del payload: {len(campi)} campi -> {", ".join(sorted(campi))}')
print(f'  campi prodotti dalla lavagna: {len(prodotti)} (da var el={{...}} + assegnazioni)')
if persi:
    print(f'    {"":37s} prodotti dalla lavagna ma NON nel payload (li perdi al salvataggio): {", ".join(persi)}')
if vestigiali:
    # non e' un buco: un campo che la lavagna non produce porta solo il suo default. Va nominato perche'
    # e' codice che finge di trasportare qualcosa (wavy: l'ondulazione viaggia gia' in `points`)
    print(f'    {"":37s} nel payload ma mai prodotti dalla lavagna (vestigiali): {", ".join(vestigiali)}')

# 4. le due copie della mappa legacy devono essere LA STESSA mappa. I 5 tipi di una versione vecchia
# della lavagna vivono in DUE file che non possono importarsi fra loro (iframe IIFE vs SFC): se una
# chiave sparisce da una sola delle due, l'elemento si dipinge in campo e non in miniatura (o il
# contrario) senza nessun errore. Sono 132 elementi su PROD, e la classe di difetto e' la stessa delle
# quattro serializzazioni -- solo che qui la "catena" e' una mappa.
LEGACY_ATTESI = {'player-red': 'player', 'player-blue': 'player', 'player-yellow': 'player',
                 'disk-orange': 'disc', 'disk-yellow': 'disc'}


def mappa_legacy(testo):
    m = re.search(r'(?:var|const)\s+legacyTipi\s*=\s*\{([^}]*)\}', testo)
    if not m:
        return None
    return dict(re.findall(r"'([^']+)'\s*:\s*'([^']+)'", m.group(1)))


ml_h, ml_v = mappa_legacy(html), mappa_legacy(vue)
print()
print(f'  mappa legacy: lavagna={len(ml_h) if ml_h is not None else "ASSENTE"} '
      f'miniatura={len(ml_v) if ml_v is not None else "ASSENTE"} (attesi {len(LEGACY_ATTESI)})')
for nome, mappa in (('lavagna', ml_h), ('miniatura', ml_v)):
    if mappa is None:
        print(f'    {"":37s} legacyTipi non trovato in {nome}: quei tipi non si dipingono piu\'; '
              f'nessun ramo li nomina e nessun errore lo dice')
        buchi += 1
        continue
    if mappa == LEGACY_ATTESI:
        continue
    # nominare la differenza, non dire solo "sbagliata": chi legge deve capire se manca una chiave
    # (un tipo che torna invisibile) o se e' cambiato un valore (un tipo dipinto come un altro)
    if set(mappa) != set(LEGACY_ATTESI):
        print(f'    {"":37s} {nome}: chiavi diverse dagli attesi -- in meno '
              f'{", ".join(sorted(set(LEGACY_ATTESI) - set(mappa))) or "nessuna"}, in piu'
              f' {", ".join(sorted(set(mappa) - set(LEGACY_ATTESI))) or "nessuna"}')
    for k in sorted(set(mappa) & set(LEGACY_ATTESI)):
        if mappa[k] != LEGACY_ATTESI[k]:
            print(f'    {"":37s} {nome}: {k} -> {mappa[k]} (atteso {LEGACY_ATTESI[k]})')
    buchi += len(set(mappa) ^ set(LEGACY_ATTESI)) + sum(
        1 for k in set(mappa) & set(LEGACY_ATTESI) if mappa[k] != LEGACY_ATTESI[k])

# 5. gli accessori Konva che SEMBRANO giusti e non esistono. Il 3/12/2026 la penna e' nata con
#    `strokeLineCap:'round'` nei costruttori e `line.strokeLineCap('round')` dentro loadElement. Misurato
#    su konva.min.js 9.3.22 servito da DEV: ZERO occorrenze di quei due nomi; gli accessori sono
#    `addGetterSetter(Line,"lineCap")` e `..."lineJoin")`, e il contesto legge `t.attrs.lineCap` in
#    `_applyLineCap`. Le due meta' del difetto sono diverse e pericolose in due modi diversi: il nome
#    sbagliato in un COSTRUTTORE non dice niente (imposta due attributi che nessuno legge, e il tratto
#    resta con gli spigoli a `butt` mentre il codice racconta "round"), quello chiamato come METODO fa
#    volare loadElement -- e li' il disegno sparisce alla riapertura in silenzio, la classe di difetto
#    che questo file esiste per vedere. Il guard-rail col browser l'ha beccato, ma lo vede solo chi ha
#    Chrome e DEV su: questa riga lo vede in un secondo e sempre.
#
#    Si guarda solo il CODICE, non i commenti: la prima versione di questo controllo diceva `2 BUCHI` sul
#    file pristino, perche' il commento che SPIEGA perche' quel nome e' sbagliato contiene il nome stesso
#    (gia' visto con `rotation:45` e con `ux_liste_torneo_torneo ON`: un marker cercato nel commento che
#    ne annuncia la rimozione). Un controllo che sul pristino grida non e' un controllo, e' rumore -- e il
#    rumore e' il posto dove un buco vero si nasconde. Lo scanner toglie `//` e `/* */` senza toccare le
#    stringhe, e ASSERTA di non essersi mangiato il file: un apice in un testo HTML aprirebbe una stringa
#    immaginaria e accecherebbe il controllo in silenzio, che e' il modo peggiore di fallire
def codice_puro(testo, nome):
    out, i, n, quote = [], 0, len(testo), None
    while i < n:
        c = testo[i]
        if quote:
            if c == '\\':
                out.append(testo[i:i + 2]); i += 2; continue
            if c == quote: quote = None
            out.append(c); i += 1; continue
        if c in ('"', "'", '`'):
            quote = c; out.append(c); i += 1; continue
        if c == '/' and i + 1 < n:
            d = testo[i + 1]
            if d == '/':
                j = testo.find('\n', i); i = n if j < 0 else j; continue
            if d == '*':
                j = testo.find('*/', i + 2); i = n if j < 0 else j + 2; out.append(' '); continue
        out.append(c); i += 1
    codice = ''.join(out)
    assert len(codice) > 0.5 * len(testo), (
        f'codice_puro({nome}) ha scartato {100 - len(codice) * 100 // len(testo)}% del file: un apice fuori '
        'da una stringa ha aperto una stringa immaginaria. Il controllo sugli accessori Konva sarebbe '
        'ACCECATO, non verde: preferisco morire qui')
    return codice

ACCESSORI_KONVA_FALSI = ('strokeLineCap', 'strokeLineJoin')
for nome, testo in (('lavagna', html), ('Allenamenti.vue', vue)):
    codice = codice_puro(testo, nome)
    colpiti = [a for a in ACCESSORI_KONVA_FALSI
               if re.search(r'\.\s*' + a + r'\s*\(', codice) or re.search(r'\b' + a + r'\s*:', codice)]
    if colpiti:
        print(f'    {"accessori Konva inesistenti":37s} {nome}: {", ".join(colpiti)} '
              f'(in Konva 9.3.22 l\'accessore e\' lineCap/lineJoin: nel costruttore e\' un no-op silenzioso, '
              f'chiamato come metodo fa volare loadElement)')
    buchi += len(colpiti)

# 6. la QUINTA serializzazione: il modello Pydantic che riceve il payload. Il controllo 3 verifica che
#    la lavagna e `saveDataToServer` si intendano sui campi; qui si verifica che il SERVER li conosca.
#    `EsercizioElemento` (backend/app/routers/allenamenti.py) ha i campi dichiarati a uno a uno e
#    `tipo: str` SENZA enum: un campo che li' non c'e' cade in silenzio SIA in POST (non viene salvato)
#    SIA in GET (non torna mai indietro), e nessuno dei due lati si lamenta -- la lista bianca del
#    payload, che e' quella che il controllo 3 presidia, resta perfetta. Misurato il 3/12/2026 sui 46
#    elementi "invisibili" di PROD: tutte le loro chiavi stanno dentro i 19 campi, quindi la
#    conservazione scritta quel giorno non perde niente; la coincidenza pero' va MISURATA a ogni campo
#    nuovo, perche' questo era l'unico filtro che nessuno guardava
def campi_pydantic(testo):
    """I campi dichiarati di `class EsercizioElemento(BaseModel)`, o None se la classe non c'e' piu'.

    L'àncora e' `^class EsercizioElemento\\(` e NON un `find('class EsercizioElemento')`: il `find`
    matcha anche la classe RINOMINATA da un refactoring (`class EsercizioElementoVecchio`), e il
    controllo 6 continuerebbe a leggere i suoi 19 campi dichiarando tutto a posto. E' il gemello del
    `startsWith('convoca')` che rendeva invisibile il pulsante spento: un'àncora a prefisso vede cio'
    che non deve vedere, e il verde arriva nel momento esatto in cui il difetto compare
    """
    m = re.search(r'^class EsercizioElemento\(', testo, re.M)
    if not m:
        return None
    j = testo.find('\nclass ', m.start() + 5)
    blocco = testo[m.start():j if j > 0 else len(testo)]
    return [x.group(1) for x in re.finditer(r'^ {4}([A-Za-z_]\w*)\s*:', blocco, re.M)]


try:
    pyd_texto = open(PYD, encoding='utf-8').read()
except OSError as e:
    pyd_texto = None
    print(f'\n  modello Pydantic non leggibile ({e})')
campi_pyd = campi_pydantic(pyd_texto) if pyd_texto is not None else None
print()
if campi_pyd is None:
    # NON e' un verde: e' il controllo che non ha guardato niente, e un filtro non misurato e' il posto
    # dove un campo nuovo sparisce in silenzio. Conta come buco, con il perche' scritto accanto
    print(f'  modello Pydantic EsercizioElemento NON trovato in {os.path.relpath(PYD, ROOT)}')
    print(f'    {"":37s} la quinta serializzazione non e\' stata misurata: un campo del payload che li\' non c\'e\'')
    print(f'    {"":37s} cade in silenzio in POST e in GET, e nessun errore lo dice')
    buchi += 1
else:
    # guardia sulla lettura: una classe svuotata o l'indentazione cambiata darebbero una lista corta, e
    # "nessun campo mancante" ottenuto su una lista vuota e' un verde per assenza
    assert len(campi_pyd) >= 15, (
        f'letti solo {len(campi_pyd)} campi da EsercizioElemento ({", ".join(campi_pyd)}): l\'àncora non '
        'coincide piu\' con il modello. Meglio morire qui che dire "nessun campo perso" su una lista vuota')
    pyd_set = set(campi_pyd)
    persi_pyd = sorted(campi - pyd_set)
    print(f'  modello Pydantic (quinta serializzazione): {len(campi_pyd)} campi')
    if persi_pyd:
        print(f'    {"":37s} nel payload ma NON nel modello: {", ".join(persi_pyd)} '
              f'(il server li scarta in silenzio: non vengono salvati e non tornano indietro)')
    # il verso opposto NON e' un buco: un campo che il modello dichiara e la pagina non manda porta solo
    # il suo default. Nominato perche' e' codice che finge di trasportare qualcosa (`wavy` docet)
    mai_mandati = sorted(pyd_set - campi)
    if mai_mandati:
        print(f'    {"":37s} nel modello ma mai mandati dalla pagina (non e\' un buco): {", ".join(mai_mandati)}')
    buchi += len(persi_pyd)

print()
print(f'  {"0 buchi: le serializzazioni sono allineate alla palette e al modello Pydantic" if not buchi else str(buchi) + " BUCHI da chiudere"}')
sys.exit(1 if buchi else 0)
