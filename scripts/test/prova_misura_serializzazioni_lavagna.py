#!/usr/bin/env python3
"""Prova che `misura_serializzazioni_lavagna.py` sappia diventare rosso.

Perche' esiste. Un negative che non cambia l'output non ha testato niente: la misura della lavagna dice
"0 buchi" e se nessuno la guasta mai quella frase e' solo un'opinione. Qui i sorgenti della lavagna
vengono rotti in quindici modi che DEVONO essere visti, piu' il pristino che deve restare verde, piu'
UNA manomissione legittima che verde lo deve RESTARE (vedi `VERDI` in fondo).

Ogni mutazione e' verificata all'atto: se il pattern non trova nulla l'asserzione esplode invece di
contare un verde bugiardo (e' il modo in cui due giri di questa prova erano passati verdi per colpa
dell'arness, non della lavagna).

Le quindici mutazioni, e perche' proprio queste:
   a  strumento nuovo in palette, nessun ramo scritto da nessuna parte
   b  un tipo tolto da TUTTI i rami di getElements (una sola occorrenza non basta: ce n'e' un'altra)
   c  un campo tolto dalla lista bianca del payload
   d  un tipo linea tolto dalla lista ['pass','dribble',...].includes(tipo) della miniatura -- il ramo
      annidato lo nomina ancora: SOLO la regola "catena principale" lo vede, ed e' il buco che le altre
      due misure non coprivano
   e  il ramo text in fondo a drawElementsCanvas (prova che il bound del blocco arriva a riga ~1191)
   f  il ramo line della miniatura
   g  lo sbaglio realistico: un sesto strumento linea in palette e sulla lavagna, dimenticato in miniatura
   h  un campo nuovo sull'elemento, dimenticato nella lista bianca del payload
   i  la mappa `legacyTipi` diverge fra i due file: una chiave tolta dalla SOLA miniatura (un tipo
      che si dipinge in campo e non nel PDF, senza nessun errore -- sono 132 elementi su PROD)
   l  la mappa diverge per VALORE nella sola lavagna: il tipo viene disegnato, ma come un altro oggetto
   m  la mappa cancellata del tutto dalla miniatura: i cinque tipi tornano invisibili in miniatura/PDF
   n  la PENNA (`free`) tolta dalla SOLA catena colore di getElements -- esiste solo da quando le due
      catene si misurano separate: prima la guardia ancora intatta nell'altra copriva il buco
   o  la penna tolta dalla SOLA catena geometria di getElements: l'oggetto parte senza `points` e il
      tratto diventa un segmento tra i due capi, a schermo ancora "quasi" giusto
   p  il ramo `free` della miniatura: a schermo c'e', nel PDF del mister no
   q  la penna tolta dalla catena di nascita (createLineElement): le quattro serializzazioni sono scritte
      ma lo strumento non disegna piu' niente

   u  un campo (`points`) tolto dal MODELLO Pydantic `EsercizioElemento`: la lista bianca del payload --
      quella che il controllo 3 presidia -- resta perfetta, e il campo cade in silenzio in POST e in GET
   v  la forma che sfugge ai grep: il campo non e' tolto, e' RINOMINATO (`colore` -> `coloreServe`)
   w  la classe rinominata da un refactoring: il controllo NON deve diventare verde per assenza

   r  (deve RESTARE verde) il pulsante della penna tolto dalla palette lasciando i rami: e' la regola
      «si toglie il pulsante, non il tipo», quella per cui `player` e' ancora disegnabile

   python3 scripts/test/prova_misura_serializzazioni_lavagna.py
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, '..', '..'))
MISURA = os.path.join(HERE, 'misura_serializzazioni_lavagna.py')
REL_HTML = os.path.join('frontend', 'public', 'lavagna-20250702.html')
REL_VUE = os.path.join('frontend', 'src', 'features', 'allenamenti', 'Allenamenti.vue')
REL_PYD = os.path.join('backend', 'app', 'routers', 'allenamenti.py')

html0 = open(os.path.join(REPO, REL_HTML), encoding='utf-8').read()
vue0 = open(os.path.join(REPO, REL_VUE), encoding='utf-8').read()
pyd0 = open(os.path.join(REPO, REL_PYD), encoding='utf-8').read()


def corpo(testo, inizio, fine):
    i = testo.index(inizio)
    return i, testo.index(fine, i + len(inizio))


def sostituisci(testo, vecchio, nuovo, nome, volte=None):
    n = testo.count(vecchio)
    assert n > 0, f'mutazione {nome}: pattern non trovato ({vecchio[:60]!r})'
    if volte is not None:
        assert n == volte, f'mutazione {nome}: attese {volte} occorrenze, trovate {n}'
    return testo.replace(vecchio, nuovo)


def lancia(html, vue, etichetta, pyd=None):
    """Esegue la misura su una copia dell'albero con i sorgenti sostituiti.

    Il modello Pydantic va copiato ANCHE LUI, perche' il controllo 6 legge `backend/app/routers/
    allenamenti.py`: senza, la copia temporanea non ce l'avrebbe e ogni giro sarebbe rosso per colpa
    dell'arness (un file che la misura non trova non e' un buchi dell'app, e' un verdetto sull'arnese)
    """
    d = tempfile.mkdtemp(prefix='lav_neg_')
    try:
        for rel, txt in ((REL_HTML, html), (REL_VUE, vue), (REL_PYD, pyd0 if pyd is None else pyd)):
            f = os.path.join(d, rel)
            os.makedirs(os.path.dirname(f), exist_ok=True)
            open(f, 'w', encoding='utf-8').write(txt)
        r = subprocess.run([sys.executable, MISURA, d], capture_output=True, text=True)
        if 'Traceback' in r.stderr:
            raise SystemExit(f'  la misura e\' andata in eccezione su "{etichetta}":\n{r.stderr[-900:]}')
        return 'BUCHI' in r.stdout, r.stdout
    finally:
        shutil.rmtree(d, ignore_errors=True)


def corro(k, trio):
    """Esegue una manomissione dichiarata con due o tre sorgenti (il terzo e' il modello Pydantic)."""
    if len(trio) == 3:
        return lancia(trio[0], trio[1], k, trio[2])
    return lancia(trio[0], trio[1], k)


MUTAZIONI = {}

# a) uno strumento nuovo in palette, senza nessun ramo scritto da nessuna parte
MUTAZIONI['a strumento nuovo in palette'] = (
    sostituisci(html0, "{type:'player-bib',label:'Fratinato',icon:",
                "{type:'paletta',label:'Paletta',icon:'X'},\n      {type:'player-bib',label:'Fratinato',icon:",
                'a', 1), vue0)

# b) tipo ball tolto da TUTTI i rami di getElements
i, j = corpo(html0, 'function getElements(', 'function loadElement(')
blocco = html0[i:j]
n = len(re.findall(r"tipo==='ball'", blocco))
assert n >= 1, 'mutazione b: nessun ramo ball in getElements'
MUTAZIONI[f'b tutti i {n} rami ball di getElements'] = (
    html0[:i] + blocco.replace("tipo==='ball'", "tipo==='ball_NON_PIU_USATO'") + html0[j:], vue0)

# c) un campo tolto dalla lista bianca del payload. `points` e non `wavy`: wavy la lavagna non lo
#    produce nemmeno, quindi toglierlo non toglie niente e la misura farebbe bene a restare verde
i, j = corpo(vue0, 'const payload = {', '\n  saveAllenamenti(')
blocco = vue0[i:j]
assert re.search(r'^\s*points:\s+el\.points', blocco, re.M), 'mutazione c: points non e\' nel payload'
MUTAZIONI['c campo points dal payload'] = (
    html0, vue0[:i] + re.sub(r'^\s*points:\s+el\.points[^\n]*\n', '\n', blocco, flags=re.M) + vue0[j:])

# d) movement tolto dalla LISTA .includes della miniatura: il tipo resta nominato dal ramo annidato,
#    quindi solo la regola sulla catena principale lo vede
v = sostituisci(vue0, "['pass', 'dribble', 'wallpass', 'shot', 'movement'].includes(tipo)",
                "['pass', 'dribble', 'wallpass', 'shot'].includes(tipo)", 'd', 1)
MUTAZIONI['d movement dalla lista .includes'] = (html0, v)

# e) ramo text in fondo a drawElementsCanvas
i, j = corpo(vue0, 'function drawElementsCanvas(', 'function saveEsercizio(')
blocco = vue0[i:j]
assert "tipo === 'text'" in blocco, "mutazione e: il ramo text non e' nel blocco (bound sbagliato)"
MUTAZIONI['e ramo text in fondo alla miniatura'] = (
    html0, vue0[:i] + blocco.replace("tipo === 'text'", "tipo === 'text_NON_PIU_USATO'") + vue0[j:])

# f) ramo line della miniatura
assert "tipo === 'line'" in blocco, "mutazione f: il ramo line non e' nel blocco"
MUTAZIONI['f ramo line nella miniatura'] = (
    html0, vue0[:i] + blocco.replace("tipo === 'line'", "tipo === 'line_NON_PIU_USATO'") + vue0[j:])

# g) un sesto strumento LINEA in palette e sulla lavagna, dimenticato nella miniatura
h = sostituisci(html0, "{type:'line',label:'Linea',icon:",
                "{type:'calcio',label:'Calcio',icon:'>'},\n      {type:'line',label:'Linea',icon:", 'g1', 1)
i, j = corpo(h, 'function createLineElement(', 'function resizeStage(')
blocco = h[i:j]
assert "if(currentTool==='pass')" in blocco, "mutazione g: la catena delle linee non c'e'"
h = h[:i] + blocco.replace("if(currentTool==='pass')",
                           "if(currentTool==='calcio')el=createArrow(x1,y1,x2,y2);\n      "
                           "else if(currentTool==='pass')", 1) + h[j:]
MUTAZIONI['g linea nuova dimenticata in miniatura'] = (h, vue0)

# h) un campo nuovo sull'elemento, dimenticato nella lista bianca del salvataggio: e' il buco silenzioso
#    per eccellenza (lo vedi a schermo, non arriva al DB, nessun errore da nessuna parte)
i, j = corpo(html0, 'function getElements(', 'function loadElement(')
blocco = html0[i:j]
m = re.search(r'var el=\{([^}]*)\}', blocco)
assert m, 'mutazione h: var el={...} non trovato in getElements'
h2 = html0[:i] + blocco[:m.start(1)] + m.group(1) + ',spin:0' + blocco[m.end(1):] + html0[j:]
MUTAZIONI['h campo nuovo dimenticato nel payload'] = (h2, vue0)

# i) la mappa legacy diverge fra i due file: chiave tolta dalla SOLA miniatura. E' il difetto reale di
#    questi 132 elementi -- un player-red che si dipinge in campo e non in miniatura (ne' nel PDF), e
#    nessun errore da nessuna parte perche' sono due copie della stessa regola in due file che non si
#    possono importare fra loro
v = sostituisci(vue0, "'disk-orange': 'disc',", "", 'i', 1)
MUTAZIONI['i chiave legacy tolta dalla miniatura'] = (html0, v)

# l) la mappa diverge per VALORE, non per chiave: nella sola lavagna disk-orange diventa cone. Il tipo
#    esiste, viene disegnato, ma e' un altro oggetto: la misura deve nominare la coppia
h = sostituisci(html0, "'disk-orange':'disc'", "'disk-orange':'cone'", 'l', 1)
MUTAZIONI['l valore legacy cambiato nella lavagna'] = (h, vue0)

# m) la mappa cancellata del tutto dalla miniatura (const + il suo ramo): i cinque tipi tornano invisibili
v = sostituisci(vue0, "  const legacyTipi = { 'player-red': 'player', 'player-blue': 'player', "
                      "'player-yellow': 'player', 'disk-orange': 'disc', 'disk-yellow': 'disc' }\n", "", 'm1', 1)
v = sostituisci(v, "    else if (Object.prototype.hasOwnProperty.call(legacyTipi, tipo)) tipo = legacyTipi[tipo]\n",
                "", 'm2', 1)
MUTAZIONI['m mappa legacy cancellata dalla miniatura'] = (html0, v)

# ── n/o/p/q: la PENNA A MANO LIBERA (`free`), il tipo nuovo del 2026-12-03 ──────────────────────────
# Sono quattro mutazioni per un tipo solo perche' quel tipo vive in quattro punti scritti a mano, e' la
# regola della lavagna. Le prime due esistono solo da quando `getElements` viene misurato nelle sue DUE
# catene separate: finche' il blocco era un testo unico, `trovati` era l'unione delle due e la guardia
# ancora intatta copriva il buco -- l'oggetto partiva senza `colore` (la lista bianca metteva il default
# '#3b82f6' e nessuno lo vedeva) o senza `points` (il tratto diventava un segmento tra i due capi).
# Le àncore portano la riga di corpo accanto alla guardia proprio per questo: `}else if(tipo==='line'||
# tipo==='free'){` da sola compare TRE volte (le due catene di getElements + repositionElements), e una
# mutazione che colpisce il ramo sbagliato e' un giro che parla dell'arness e non della lavagna.
_ANCORA_CATENA = "}else if(tipo==='line'||tipo==='free'){"
MUTAZIONI['n free dalla sola catena colore di getElements'] = (
    sostituisci(html0, _ANCORA_CATENA + "\n          if(child.stroke())elColor=child.stroke();",
                "}else if(tipo==='line'){\n          if(child.stroke())elColor=child.stroke();", 'n', 1), vue0)

MUTAZIONI['o free dalla sola catena geometria di getElements'] = (
    sostituisci(html0, _ANCORA_CATENA + "\n          var fpts=child.getAttr('fieldPoints');",
                "}else if(tipo==='line'){\n          var fpts=child.getAttr('fieldPoints');", 'o', 1), vue0)

# p) il ramo della miniatura: a schermo il tratto c'e', nel PDF del mister no. E' la prova regina delle
#    quattro serializzazioni, e nessun test col browser la vede perche' il PDF non viene aperto
MUTAZIONI['p ramo free nella miniatura'] = (
    html0, sostituisci(vue0, "} else if (tipo === 'free') {",
                       "} else if (tipo === 'free_NON_PIU_USATO') {", 'p', 1))

# q) la nascita al gesto: `free` tolto dalla catena di createLineElement. L'elemento non nasce piu', ma
#    le altre tre serializzazioni restano scritte: e' il tipo che "esiste ma non si puo' disegnare"
MUTAZIONI['q free dalla catena di nascita'] = (
    sostituisci(html0, "else if(currentTool==='free')el=createFreeEl(",
                "else if(currentTool==='free_NON_PIU_USATO')el=createFreeEl(", 'q', 1), vue0)

# s) il nome Konva che SEMBRA giusto: `strokeLineCap` nei costruttori del tratto. Sul pristino e' un
#    no-op silenzioso (imposta due attributi che il contesto di Konva 9.3.22 non legge), quindi a schermo
#    il tratto esce con gli spigoli a `butt` mentre il codice racconta "round": nessun test col browser
#    lo vede perche' nessuno misura il cap, e nessun confronto campo-per-campo lo vede perche' il cap non
#    viene serializzato. E' il difetto che ho scritto io il 3/12/2026
MUTAZIONI['s strokeLineCap nei costruttori del tratto'] = (
    sostituisci(html0, "lineCap:'round',lineJoin:'round',tension:FREE_TENSIONE});",
                "strokeLineCap:'round',strokeLineJoin:'round',tension:FREE_TENSIONE});", 's', 2), vue0)

# t) lo stesso nome, ma chiamato come METODO dentro loadElement: qui non e' piu' cosmetico, perche'
#    `line.strokeLineCap` non esiste e la chiamata fa VOLARE loadElement. E' il modo in cui il tratto
#    spariva alla riapertura in silenzio, ed e' il difetto che il guard-rail col browser ha beccato
MUTAZIONI['t loadElement chiama l\'accessore inesistente'] = (
    sostituisci(html0, "line.lineCap('round');line.lineJoin('round');",
                "line.strokeLineCap('round');line.strokeLineJoin('round');", 't', 1), vue0)

# u) un campo tolto dal MODELLO Pydantic, lasciando intatto il payload. Il controllo 3 resta verde -- la
#    lista bianca di `saveDataToServer` e' perfetta -- e il campo cade in silenzio in POST e in GET:
#    e' la quinta serializzazione, e prima di oggi nessun controllo la guardava
MUTAZIONI['u campo points dal modello Pydantic'] = (
    html0, vue0,
    sostituisci(pyd0, "    points: Optional[List] = None\n", "", 'u', 1))

# v) lo stesso difetto con la forma che sfugge ai grep: il campo non e' tolto, e' RINOMINATO. Il payload
#    continua a mandare `colore`, il modello si aspetta `coloreServe`, e l'elemento arriva a terra senza
#    colore senza che nessuno dei due lati dica niente
MUTAZIONI['v campo colore rinominato nel modello'] = (
    html0, vue0,
    sostituisci(pyd0, "    colore: Optional[str] = None", "    coloreServe: Optional[str] = None", 'v', 1))

# w) la classe non c'e' piu' (rinominata da un refactoring): il controllo NON deve diventare verde per
#    assenza. E' la guardia sul controllo stesso -- un filtro che non viene letto non e' un filtro
MUTAZIONI['w classe EsercizioElemento sparita'] = (
    html0, vue0,
    sostituisci(pyd0, "class EsercizioElemento(BaseModel):", "class EsercizioElementoVecchio(BaseModel):", 'w', 1))

# ── le manomissioni che DEVONO restare verdi ────────────────────────────────────────────────────────
# Perche' un giro "deve restare verde" sta in un negative test: la regola della lavagna e' «si toglie il
# pulsante, NON il tipo» (il tipo `player` senza pulsante sta in tutte le serializzazioni perche' gli
# esercizi gia' salvati del mister ne sono pieni, e cancellarne i rami li cancellerebbe dalla vista IN
# SILENZIO). Una misura che grida al buco anche quando il pulsante va via non e' una misura: e' rumore,
# e il rumore e' il posto dove un buco vero si nasconde. Questa e' la coppia discriminatoria di `a`:
# stesso tipo, due manomissioni, due verdetti opposti
VERDI = {}

# r) il pulsante della penna tolto dalla palette, i quattro rami lasciati al loro posto: legittimo
VERDI['r pulsante free tolto (rami lasciati)'] = (
    sostituisci(html0, ",\n      {type:'free',label:'Penna',icon:'\u270e'}", "", 'r', 1), vue0)

print('=== il file vero, come controllo di partenza (deve restare verde) ===')
rosso, _ = lancia(html0, vue0, 'pristino')
assert not rosso, 'LA MISURA DA BUCHI SUL FILE VERO: non e\' una misura, e\' rumore'
print('  pristino                             verde')

print()
print(f'=== le {len(MUTAZIONI)} mutazioni (tutte DEVONO essere viste rosse) ===')
mancanti = []
for k, trio in MUTAZIONI.items():
    rosso, output = corro(k, trio)
    print(f'  {"ok    " if rosso else "MANCA "} {k}')
    if not rosso:
        mancanti.append(k)
    for riga in output.splitlines():
        if ('senza ramo' in riga or 'NON diramati' in riga or 'NON nel payload' in riga
                or 'NON nel modello' in riga or 'quinta serializzazione' in riga
                or 'legacyTipi' in riga or 'chiavi diverse' in riga or '(atteso ' in riga
                or 'non invoca MAI' in riga):
            print(f'            {riga.strip()}')

print()
print(f'  {len(MUTAZIONI) - len(mancanti)}/{len(MUTAZIONI)} mutazioni viste rosse' +
      ('' if not mancanti else '  -> NON affidabile: ' + ', '.join(mancanti)))

# Le manomissioni che DEVONO restare verdi. Un negative che verifica solo "diventa rosso" non distingue
# una misura da un allarme sempre acceso: se gridasse al buco anche sul togliere un pulsante (operazione
# legittima, e' cosi' che `player` e' uscito dalla palette restando disegnabile) sarebbe rumore, e il
# rumore e' cio' che rende ignorabili i rossi veri
print()
print(f'=== le {len(VERDI)} manomissioni legittime (DEVONO restare verdi) ===')
falsi_allarmi = []
for k, trio in VERDI.items():
    rosso, output = corro(k, trio)
    print(f'  {"ok    " if not rosso else "GRIDO "} {k}')
    if rosso:
        falsi_allarmi.append(k)
        for riga in output.splitlines():
            if 'senza ramo' in riga or 'NON diramati' in riga or 'NON nel payload' in riga \
                    or 'NON nel modello' in riga or 'quinta serializzazione' in riga \
                    or 'non invoca MAI' in riga:
                print(f'            {riga.strip()}')

print()
print(f'  {len(VERDI) - len(falsi_allarmi)}/{len(VERDI)} legittime riconosciute tali' +
      ('' if not falsi_allarmi else '  -> rumore: ' + ', '.join(falsi_allarmi)))
sys.exit(1 if (mancanti or falsi_allarmi) else 0)
