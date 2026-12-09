// Guard-rail della LAVAGNA TATTICA (frontend/public/lavagna-20250702.html + il wrapper
// components/TacticalBoard.vue + il renderizzatore PDF in features/allenamenti/Allenamenti.vue).
//
// Perche' esiste. La lavagna era l'unica superficie dell'app con ZERO asserzioni sopra: nessun
// verifica_ui_*.sh la guardava. Il risultato, raccontato dal titolare: "ogni volta che tentiamo le
// modifiche la lavagna si rompe". Non e' sfortuna, e' una struttura:
//
//   un tipo nuovo va scritto in TRE catene if/else chiaviste sulla STESSA stringa el.tipo, in DUE
//   file diversi, per ~860 righe di codice diramato per tipo:
//     - getElements()        in lavagna-20250702.html   (serializza per il salvataggio)   ~107 righe
//     - loadElement()        in lavagna-20250702.html   (ridisegna alla riapertura)        ~128 righe
//     - drawElementsCanvas() in Allenamenti.vue         (disegna in PDF e anteprime)       ~621 righe
//   Dimenticarne una NON da' un errore:
//     - senza getElements   l'elemento si vede a schermo ma viene salvato a meta';
//     - senza loadElement   `newEl` resta null e doLoadElements fa `if(newEl) add(newEl)`: l'elemento
//       SPARISCE alla riapertura in silenzio, perche' il console.error scatta solo sulle eccezioni;
//     - senza drawElementsCanvas a schermo c'e', nel PDF no.
//   La Parte A becca esattamente questo, dal solo sorgente, prima ancora di aprire il browser.
//
// Le parti B/C/D/E/F aggiungono il resto, che la statica non puo' vedere: che il pulsante esista
// davvero, che il gesto giusto lo faccia nascere (le linee nascono solo con un trascinamento sopra
// i 15 px, riga 994: un click singolo non crea niente e un test ingenuo le darebbe per rotte), e che
// il lavoro dell'allenatore faccia il giro VERO: piazza -> getElements -> POST /allenamenti/ -> riga
// in `allenamenti.esercizi` -> GET -> loadElement -> ridipinto a schermo.
//
// TRE cose non ovvie scoperte scrivendo questo test, e tutte e tre erano falsi verdi:
//  1) GLI ESERCIZI NON STANNO IN TABELLE RELAZIONALI. `allenamenti_giorno/esercizio/elemento` (e le
//     loro versioni al singolare) esistono nei modelli ma sono VUOTE: la fonte reale e' la tabella
//     `allenamenti`, una riga per (categoria, data), con gli esercizi dentro la colonna JSONB
//     `esercizi` (routers/allenamenti.py:74-83). Un'asserzione sul DB fatta sulle tabelle
//     relazionali e' verde per sempre senza misurare niente.
//  2) C'E' UN IFRAME PER OGNI CARD. `.board-area` (Allenamenti.vue:160) non ha nessun v-if: ogni
//     esercizio renderizza la SUA TacticalBoard. Prendere il primo iframe della pagina vuol dire
//     leggere la lavagna dell'esercizio sbagliato (e' successo: il test leggeva 22 elementi che non
//     erano sulla card attiva). Qui si legge SOLO l'iframe della card `.active`, e i postMessage
//     vengono filtrati per `e.source`, perche' le altre lavagne montate rispondono altrettanto bene.
//  3) LA LAVAGNA RIFIUTA IN SILENZIO un loadElements quando ha modifiche locali non salvate (riga
//     640, `if(canvasModifiedAt>canvasLoadedAt)return`). E' il guardiano che protegge il lavoro non
//     salvato, ma e' anche il motivo per cui un confronto "carica e rileggi" fatto a caso resta verde
//     per inerzia: qui viene prima DIMOSTRATO che il caricamento avviene (set dimostrativo con un
//     conteggio DIVERSO da quello a schermo) e poi misurato, e il guardiano ha una asserzione sua.
//
// Il test scrive nel DB, e lo dichiara: `addEsercizio` fa `markDirty(); debouncedSave()` (800 ms),
// quindi l'esercizio arriva a terra da solo. Per questo lavora su un MESE DEDICATO (default 2027-02,
// sovrascrivibile con THOF_LAVAGNA_MESE) e sul primo giorno di allenamento LIBERO di quel mese -- il
// calendario, poi, mostra solo i giorni che stanno in `categorie.giorni`. Il wrapper mette in
// snapshot l'intera categoria prima e la rimette esattamente com'era dopo, e l'ultima asserzione
// verifica che lo stato finale coincida con quello di partenza.
//
// NON e' nella suite di run_suite_dev.sh (che scopre i test_*.sh): vuole Google Chrome. Si lancia:
//   bash scripts/test/verifica_ui_lavagna.sh
const fs = require('fs')
const path = require('path')
const { spawn } = require('child_process')

const BASE = process.env.THOF_UI_BASE || 'http://192.168.178.133:3000'
const PW = process.argv[2]
const UTENTE = process.argv[3] || 'demo_tornei_mister1'
const CAT = process.argv[4] || '19'
const TARGET_MESE = process.env.THOF_LAVAGNA_MESE || '2027-02'
const OUT = process.env.THOF_UI_OUT || '/tmp/opencode/ui-lavagna'
const PORT = 9226   // porta sua: i test UI girano in sequenza, non in parallelo

const REPO = path.resolve(__dirname, '..', '..')
const F_LAVAGNA = path.join(REPO, 'frontend/public/lavagna-20250702.html')
const F_ALLEN = path.join(REPO, 'frontend/src/features/allenamenti/Allenamenti.vue')

let ws, nextId = 1
const pending = new Map()
const erroriConsole = []
const dialoghi = []
// Il tipo di ogni dialog nativo (`alert`/`confirm`/`prompt`): serve per distinguere "la lavagna ha chiesto
// una conferma" da "la lavagna ha chiesto un testo", che nel log si somigliano
const dialoghiTipo = []
// Il default con cui la lavagna precompila l'editor in campo, LETTO dal suo sorgente. Scritto a mano
// qui, sarebbe verde anche il giorno che la lavagna cambia il proprio default o smette di precompilare
// il campo -- e "precompilato col testo attuale" e' esattamente la proprieta' che il mister tocca con
// mano: modificare una scritta non deve farla perdere
function leggiDefaultLavagna() {
  const src = fs.readFileSync(F_LAVAGNA, 'utf8')
  const m = /var TESTO_DEFAULT='([^']*)'/.exec(src)
  if (!m) { console.error('ARNENSE DIFETTOSO: TESTO_DEFAULT non trovato in lavagna-20250702.html: il test non puo\' confrontare il campo precompilato alla cieca'); process.exit(2) }
  if (!/ta\.value=[^;]*n\.text\(\)[^;]*TESTO_DEFAULT/.test(src)) {
    console.error('ARNENSE DIFETTOSO: l\'editor della lavagna non precompila il campo col testo attuale del nodo');
    process.exit(2)
  }
  return m[1]
}
const TESTO_DEFAULT = leggiDefaultLavagna()
const risultati = []

function ck(nome, reale, atteso) {
  const ok = String(reale) === String(atteso)
  risultati.push({ nome, ok })
  console.log(`  ${ok ? 'ok  ' : 'FAIL'} ${nome}${ok ? '' : ` -> '${reale}' (atteso '${atteso}')`}`)
}
function ckVero(nome, condizione, dettaglio) {
  risultati.push({ nome, ok: !!condizione })
  console.log(`  ${condizione ? 'ok  ' : 'FAIL'} ${nome}${condizione ? '' : ` -> ${dettaglio}`}`)
}
const sleep = ms => new Promise(r => setTimeout(r, ms))

function send(method, params = {}) {
  const id = nextId++
  return new Promise((resolve, reject) => {
    pending.set(id, { resolve, reject })
    ws.send(JSON.stringify({ id, method, params }))
  })
}
async function evalJS(expression, { awaitPromise = false } = {}) {
  const r = await send('Runtime.evaluate', { expression, awaitPromise, returnByValue: true })
  if (r.exceptionDetails) {
    throw new Error('ECCEZIONE IN PAGINA: ' + (r.exceptionDetails.exception?.description || r.exceptionDetails.text))
  }
  return r.result.value
}
async function goto(url) { await send('Page.navigate', { url }); await sleep(1700) }

// Click e trascinamento VERI dalla pipeline input: el.click() non e' un gesto utente per Chrome, e
// la lavagna ascolta Konva, che vuole mousedown/mousemove/mouseup reali
async function mouse(type, x, y) {
  await send('Input.dispatchMouseEvent', { type, x: Math.round(x), y: Math.round(y), button: 'left', clickCount: 1, buttons: type === 'mouseReleased' ? 0 : 1 })
}
async function clickReale(x, y) {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: Math.round(x), y: Math.round(y) })
  await mouse('mousePressed', x, y); await sleep(60); await mouse('mouseReleased', x, y)
  await sleep(320)
}
async function trascinaReale(x1, y1, x2, y2) {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: Math.round(x1), y: Math.round(y1) })
  await mouse('mousePressed', x1, y1)
  for (let i = 1; i <= 6; i++) {
    await mouse('mouseMoved', x1 + (x2 - x1) * i / 6, y1 + (y2 - y1) * i / 6)
    await sleep(35)
  }
  await mouse('mouseReleased', x2, y2)
  await sleep(320)
}
// Il DOPPIO click vero. Due `clickReale` di fila non bastano: ognuna riparte da clickCount 1 e Chrome
// sintetizza il `dblclick` nativo solo alla release con clickCount 2, che e' l'evento da cui Konva fa
// nascere `dblclick` (e `dbltap` per il touch). `el.click()` poi non e' un gesto utente reale
async function doppioClickReale(x, y) {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: Math.round(x), y: Math.round(y) })
  for (const cc of [1, 2]) {
    await send('Input.dispatchMouseEvent', { type: 'mousePressed', x: Math.round(x), y: Math.round(y),
      button: 'left', clickCount: cc, buttons: 1 })
    await sleep(45)
    await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: Math.round(x), y: Math.round(y),
      button: 'left', clickCount: cc, buttons: 0 })
    await sleep(45)
  }
  await sleep(320)
}

// ───────────────────────── PARTE A ─────────────────────────
// Le TRE catene a confronto, dal solo sorgente. E' l'asserzione che manca quando "la lavagna si
// rompe": un tipo scritto nella palette e dimenticato in una delle tre catene diventa qui rosso,
// prima ancora di aprire Chrome e senza dipendere da nessun dato di DEV
function analizzaStatica() {
  const lav = fs.readFileSync(F_LAVAGNA, 'utf8')
  const all = fs.readFileSync(F_ALLEN, 'utf8')

  // la palette reale: e' LEI cio' che il mister vede, non un elenco scritto a mano nel test
  const i0 = lav.indexOf('var toolSections=[')
  const i1 = lav.indexOf('\n  ];', i0)
  const palette = [...lav.slice(i0, i1 > i0 ? i1 : i0 + 6000)
    .matchAll(/\{type:'([a-z0-9-]+)',label:'([^']*)',icon:'([^']*)'\}/g)]
    .map(m => ({ type: m[1], label: m[2], icon: m[3] }))
    .filter(t => t.type !== 'select')

  function corpo(src, firma, fine) {
    const a = src.indexOf(firma); if (a < 0) return ''
    const b = src.indexOf(fine, a + firma.length); return src.slice(a, b > a ? b : a + 20000)
  }
  const ge = corpo(lav, 'function getElements(', '\n  function ')
  const le = corpo(lav, 'function loadElement(', '\n  function ')
  const dc = corpo(all, 'function drawElementsCanvas(', '\n}\n')

  const insieme = t => new Set([...t.matchAll(/tipo\s*===?\s*'([a-z0-9-]+)'/g)].map(m => m[1]))
  const S = { getElements: insieme(ge), loadElement: insieme(le), pdf: insieme(dc) }

  console.log('--- A. le tre catene dello stesso tipo, a confronto (dal solo sorgente) ---')
  ckVero('la palette della lavagna e\' stata trovata', palette.length >= 20, `${palette.length} strumenti`)
  // 23 dal 3/12/2026: aggiunto il pulsante "Penna" (tratto a mano libera). Prima 22 dal 25/11/2026, quando
  // fu tolto il pulsante "Giocatore" su richiesta del titolare («sostituisci Giocatore con Fratinato,
  // Fratinato lo puo anche togliere»). Il TIPO `player` resta nelle quattro serializzazioni -- sono gli
  // strumenti della palette a essere 23, non i tipi disegnabili (che sono 24: player senza pulsante + free)
  ck('la palette ha gli strumenti attesi', palette.length, 23)
  for (const [nome, k] of Object.entries(S)) {
    ckVero(`righe di codice diramato per tipo in ${nome}`, k.size > 15, `${k.size} tipi`)
  }
  for (const [nome, k] of Object.entries(S)) {
    const manc = palette.map(t => t.type).filter(t => !k.has(t))
    ck(`ogni strumento della palette esiste in ${nome}`, manc.length, 0)
    if (manc.length) console.log(`       dimenticati in ${nome}: ${manc.join(', ')}`)
  }

  const etichette = palette.map(t => t.label)
  ck('ogni strumento ha un\'etichetta', etichette.filter(l => l && l.trim()).length, palette.length)
  ck('le etichette sono univoche (il test le clicca per titolo)', new Set(etichette).size, palette.length)
  ck('ogni strumento ha una sua icona', palette.filter(t => t.icon && t.icon.trim()).length, palette.length)

  // la QUARTA serializzazione, quella che nessuno chiama in causa: il payload del salvataggio e' una
  // LISTA BIANCA di campi (Allenamenti.vue ~1415). Un campo che un tipo futuro dovesse portare viene
  // buttato via in silenzio a meta' strada tra lo schermo e il DB: l'elemento torna indietro monco,
  // a schermo c'era, e nessun errore compare da nessuna parte
  const payload = corpo(all, 'const payload = {', '\n  saveAllenamenti(')
  const campi = [...payload.matchAll(/(\w+):\s+el\./g)].map(m => m[1])
  ckVero('il payload di salvataggio dichiara i campi degli elementi', campi.length >= 18, `${campi.length} campi`)
  for (const c of ['tipo', 'x', 'y', 'rotazione', 'colore', 'numero', 'size', 'points', 'text', 'x1', 'y1', 'x2', 'y2', 'w', 'h', 'scaleX', 'scaleY']) {
    ck(`il campo ${c} sopravvive al payload del salvataggio`, campi.includes(c), 'true')
  }

  return palette
}

;(async () => {
  const palette = analizzaStatica()

  if (!PW) {
    console.log('\n  0 passati, 1 falliti (prerequisiti): nessuna password: il login e\' il prerequisito di tutto il resto')
    process.exit(1)
  }

  fs.rmSync(`${OUT}/profile`, { recursive: true, force: true })
  fs.mkdirSync(OUT, { recursive: true })
  const chrome = spawn('/usr/bin/google-chrome-stable', [
    '--headless=new', `--remote-debugging-port=${PORT}`, '--no-sandbox', '--disable-gpu',
    '--disable-dev-shm-usage', '--hide-scrollbars', `--user-data-dir=${OUT}/profile`,
    '--window-size=1500,1100',
    '--allow-running-insecure-content', '--test-type',
    `--unsafely-treat-insecure-origin-as-secure=${BASE}`,
    'about:blank'
  ], { stdio: 'ignore' })
  // senza questa chiusura il processo node resta appeso dopo l'ultimo verde, come gia' visto negli
  // altri test UI: il wrapper non arriverebbe mai alla ripulitura
  process.on('exit', () => { try { chrome.kill('SIGKILL') } catch (e) {} })

  let target = null
  for (let i = 0; i < 60; i++) {
    try {
      const list = await (await fetch(`http://127.0.0.1:${PORT}/json/list`)).json()
      target = list.find(t => t.type === 'page')
      if (target) break
    } catch (e) {}
    await sleep(250)
  }
  if (!target) throw new Error('Chrome non risponde sulla porta ' + PORT)

  await new Promise((resolve, reject) => {
    ws = new WebSocket(target.webSocketDebuggerUrl)
    ws.onopen = () => resolve()
    ws.onerror = e => reject(e)
    ws.onmessage = ev => {
      const m = JSON.parse(ev.data)
      if (m.method === 'Runtime.consoleAPICalled') {
        const t = (m.params.args || []).map(a => a.value ?? a.description ?? '').join(' ')
        if (m.params.type === 'error') erroriConsole.push(t)
      }
      if (m.method === 'Runtime.exceptionThrown') {
        erroriConsole.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text)
      }
      // I dialoghi nativi vanno RISPOSTI, non aggirati. La lavagna chiama confirm('Cancellare tutto?')
      // dentro l'IFRAME: sovrascrivere window.confirm nella pagina padre non lo tocca, e in headless
      // nessuno risponde al dialogo nativo -> Runtime.evaluate si blocca per sempre a CPU zero (e'
      // successo al secondo run di questo test). Rispondere qui permette anche di ASSERIRE il testo
      if (m.method === 'Page.javascriptDialogOpening') {
        dialoghi.push(m.params.message)
        dialoghiTipo.push(m.params.type)
        // I dialoghi nativi vanno RISPOSTI, non aggirati (vedi il commento sopra). `confirm` e' quello
        // vero della lavagna ('Cancellare tutto?'). Un `prompt` sarebbe un ritorno allo strumento Testo
        // vecchio, aperto sopra la finestra per scrivere sei lettere: la PARTE C4 asserisce che non ce
        // ne sono piu', quindi qui non serve compilare niente
        send('Page.handleJavaScriptDialog', { accept: true }).catch(() => {})
      }
      if (m.id && pending.has(m.id)) {
        const p = pending.get(m.id); pending.delete(m.id)
        m.error ? p.reject(new Error(m.error.message)) : p.resolve(m.result)
      }
    }
  })
  await send('Runtime.enable')
  await send('Page.enable')

  async function chiudiEVai(codice) {
    await send('Browser.close').catch(() => {})
    chrome.kill('SIGKILL')
    const p = risultati.filter(r => r.ok).length, f = risultati.filter(r => !r.ok).length
    console.log(`\n  ${p} passati, ${f + 1} falliti (${codice})`)
    process.exit(1)
  }
  async function screenshot(nome) {
    try {
      const r = await send('Page.captureScreenshot', { format: 'png' })
      fs.writeFileSync(`${OUT}/${nome}.png`, Buffer.from(r.data, 'base64'))
      console.log(`       screenshot: ${OUT}/${nome}.png`)
    } catch (e) {}
  }

  // ── login ──
  await goto(`${BASE}/login`)
  const login = await evalJS(`(async () => {
    const res = await fetch('/api/auth/token', {method:'POST',
      headers:{'Content-Type':'application/x-www-form-urlencoded'},
      body: new URLSearchParams({username: ${JSON.stringify(UTENTE)}, password: ${JSON.stringify(PW)}})})
    if (!res.ok) return {errore: 'token http ' + res.status}
    const {access_token} = await res.json()
    const me = await (await fetch('/api/auth/me', {headers:{Authorization:'Bearer '+access_token}})).json()
    localStorage.clear()
    localStorage.setItem('token', access_token)
    localStorage.setItem('utente_data', JSON.stringify(me))
    localStorage.setItem('thof_last_activity', Date.now().toString())
    if (me.is_admin) localStorage.setItem('is_admin','1')
    return {ok:true, ruolo: me.ruolo}
  })()`, { awaitPromise: true })
  if (!login || !login.ok) await chiudiEVai('prerequisiti: login fallito ' + (login && login.errore))

  // ───────────────────────── PARTE B ─────────────────────────
  console.log('\n--- B. si arriva alla lavagna con i gesti del mister ---')

  const MESI = { gennaio: 1, febbraio: 2, marzo: 3, aprile: 4, maggio: 5, giugno: 6, luglio: 7,
                 agosto: 8, settembre: 9, ottobre: 10, novembre: 11, dicembre: 12 }
  const [tY, tM] = TARGET_MESE.split('-').map(Number)
  let dataUsata = null
  async function meseVisualizzato() {
    const t = await evalJS(`(document.querySelector('.current-month')?.innerText || '').trim()`)
    const p = t.split(/\s+/)
    return { testo: t, anno: Number(p[1]) || 0, mese: MESI[(p[0] || '').toLowerCase()] || 0 }
  }
  // Il calendario NON mostra tutti i giorni: `weeksInMonth` (Allenamenti.vue:345) tiene solo i giorni
  // il cui giorno della settimana e' in `categorie.giorni` (cat 19 = 1,3,5 = lun/mer/ven). Un giorno
  // scritto a mano nel test sarebbe un chip che non esiste, e il rosso sarebbe del test. Si naviga al
  // MESE di prova e si prende il primo chip LIBERO; la data vera la si legge dal titolo che la pagina
  // stessa dipinge, non la si ricostruisce
  async function vaiAlMese() {
    await goto(`${BASE}/allenamenti/${CAT}`)
    await sleep(1300)
    let mv = await meseVisualizzato()
    for (let i = 0; i < 40; i++) {
      const delta = (tY * 12 + tM) - (mv.anno * 12 + mv.mese)
      if (delta === 0) break
      const b = await evalJS(`(() => { const btns = [...document.querySelectorAll('.month-nav-pill .btn-nav-mese')];
        const t = ${delta > 0 ? 'btns[btns.length-1]' : 'btns[0]'}; if (!t) return null;
        const r = t.getBoundingClientRect(); return {x: Math.round(r.x+r.width/2), y: Math.round(r.y+r.height/2)} })()`)
      if (!b) return { ok: false, perche: 'pulsante di navigazione del mese assente' }
      await clickReale(b.x, b.y); await sleep(260)
      mv = await meseVisualizzato()
    }
    if (mv.anno * 12 + mv.mese !== tY * 12 + tM) return { ok: false, perche: `il calendario si e' fermato a '${mv.testo}'` }
    return { ok: true, testo: mv.testo }
  }
  function dataDalTitolo(titolo) {
    // "Allenamento del 1 febbraio 2027" -> 2027-02-01. Se il titolo cambia forma, il test deve dirlo,
    // non lavorare su una data ipotizzata
    const m = /(\d{1,2})\s+([A-Za-zàèéìòù]+)\s+(\d{4})/.exec(titolo || '')
    if (!m) return null
    const mm = MESI[m[2].toLowerCase()]
    if (!mm) return null
    return `${m[3]}-${String(mm).padStart(2, '0')}-${String(m[1]).padStart(2, '0')}`
  }
  async function apriGiornoLibero(testoMese) {
    const n = await evalJS(`document.querySelectorAll('.day-chip:not(.other-month)').length`)
    if (!n) return { ok: false, perche: `nessun .day-chip in ${testoMese}: categorie.giorni e' vuoto o il mese non ha giorni di allenamento` }
    for (let i = 0; i < n; i++) {
      const p = await evalJS(`(() => { const c = [...document.querySelectorAll('.day-chip:not(.other-month)')][${i}]; if (!c) return null;
        const r = c.getBoundingClientRect(); return {x: Math.round(r.x + r.width/2), y: Math.round(r.y + r.height/2)} })()`)
      if (!p) continue
      await clickReale(p.x, p.y); await sleep(900)
      if (!await evalJS(`!!document.querySelector('.day-detail')`)) continue
      const titolo = await evalJS(`(document.querySelector('.day-detail h3')?.innerText || '').trim()`)
      const data = dataDalTitolo(titolo)
      if (!data) return { ok: false, perche: `titolo del giorno non interpretabile: '${titolo}'` }
      const nCard = await evalJS(`document.querySelectorAll('.esercizio-card').length`)
      if (nCard === 0) return { ok: true, data, titolo, provati: i + 1 }
    }
    return { ok: false, perche: `nessuno dei ${n} giorni di allenamento di ${testoMese} e' libero: scegli un altro mese con THOF_LAVAGNA_MESE` }
  }

  // come sopra, ma per riaprire UN giorno specifico dopo la ricarica della pagina: e' il gesto del
  // mister che torna sull'allenamento di quel giorno
  async function riapriGiorno(dataStr, testoMese) {
    const n = await evalJS(`document.querySelectorAll('.day-chip:not(.other-month)').length`)
    for (let i = 0; i < n; i++) {
      const p = await evalJS(`(() => { const c = [...document.querySelectorAll('.day-chip:not(.other-month)')][${i}]; if (!c) return null;
        const r = c.getBoundingClientRect(); return {x: Math.round(r.x + r.width/2), y: Math.round(r.y + r.height/2)} })()`)
      if (!p) continue
      await clickReale(p.x, p.y); await sleep(900)
      const titolo = await evalJS(`(document.querySelector('.day-detail h3')?.innerText || '').trim()`)
      if (dataDalTitolo(titolo) === dataStr) return { ok: true, titolo }
    }
    return { ok: false, perche: `riaprendo il calendario, il giorno ${dataStr} non c'era piu' in ${testoMese}` }
  }

  const nav = await vaiAlMese()
  ckVero('il calendario arriva al mese di prova', nav.ok, nav.perche)
  if (!nav.ok) await chiudiEVai('prerequisiti: ' + nav.perche)
  console.log(`       mese di prova: ${nav.testo}`)
  const g = await apriGiornoLibero(nav.testo)
  ckVero('si apre un giorno di allenamento senza esercizi', g.ok, g.perche)
  if (!g.ok) await chiudiEVai('prerequisiti: ' + g.perche)
  dataUsata = g.data
  ckVero('il giorno di prova parte senza esercizi (altrimenti i conti non tornano)', true, '')
  console.log(`       giorno di prova: ${g.data} ('${g.titolo}', ${g.provati} chip provati)`)
  console.log(`  DATA-USATA=${g.data}`)

  async function clickBtnAzione(txt) {
    // Due difese che qui mancavano, entrambe gia' costate rossi falsi in altre pagine: (1) `scrollIntoView`,
    // perche' la riga dei day-actions scorre e il centro di un pulsante puo' stare FUORI dal viewport --
    // a quel punto il click a coordinate non colpisce niente e il test dichiara "il pulsante non apre
    // niente" mentre e' il click a non arrivare (e' il gemello della toolbar della lavagna); (2) scartare
    // gli elementi non visibili, perche' un duplicato `display:none` dello stesso markup ha il rettangolo
    // a zero e il click partirebbe su (0,0)
    const b = await evalJS(`(() => { const xs = [...document.querySelectorAll('.day-actions .btn-action')]
        .filter(y => new RegExp(${JSON.stringify(txt)},'i').test(y.innerText) && y.offsetParent !== null);
      if (!xs.length) return null; const x = xs[0];
      x.scrollIntoView({block: 'center', inline: 'center'});
      const r = x.getBoundingClientRect();
      return {x: Math.round(r.x+r.width/2), y: Math.round(r.y+r.height/2), n: xs.length,
              w: Math.round(r.width), h: Math.round(r.height)} })()`)
    if (!b) return false
    if (!b.w || !b.h) return false   // rettangolo a zero: e' un duplicato hidden, non un pulsante da cliccare
    await clickReale(b.x, b.y); await sleep(900)
    return true
  }
  async function apriCard(i) {
    // Le stesse due difese di `clickBtnAzione`, che qui mancavano e sono costate un rosso falso il
    // 30/11/2026: senza `scrollIntoView` il centro di una card puo' stare FUORI dal viewport (la pagina
    // e' lunga e il giro della copia ha appena scrollato su un'altra card), il click a coordinate non
    // colpisce niente, la card RESTA quella di prima e la lettura sotto prende la lavagna SBAGLIATA —
    // restituendo un numero plausibile ('2', cioe' gli elementi di "Copia Alfa") invece di '6'.
    // Restituire l'id cliccato serve al chiamante per ASSERTIRE che la card attiva sia quella giusta
    const c = await evalJS(`(() => { const cs = [...document.querySelectorAll('.esercizio-card')];
      const c = cs[${i}]; if (!c) return null;
      c.scrollIntoView({block: 'center', inline: 'center'});
      const r = c.getBoundingClientRect();
      return {x: Math.round(r.x + r.width/2), y: Math.round(r.y + 24), w: Math.round(r.width),
              h: Math.round(r.height), id: c.getAttribute('data-ex-id')} })()`)
    if (!c) return false
    if (!c.w || !c.h) return false   // duplicato hidden: il click partirebbe su (0,0)
    await clickReale(c.x, c.y); await sleep(1500)
    return c.id
  }
  // COSA STA GUARDANDO la pagina adesso. `riascolta`/`leggiElementi` si agganciano all'iframe di
  // `.esercizio-card.active`: se il click non ha attivato la card voluta la lettura NON fallisce,
  // risponde la lavagna di un'altra card. Un read sull'iframe sbagliato deve diventare rosso, non un
  // numero verosimile — e lo diventa solo se l'id attivo lo si legge PRIMA di chiedere gli elementi
  async function cardAttiva() {
    return await evalJS(`(() => { const cs = document.querySelectorAll('.esercizio-card.active');
      const c = cs[0]; if (!c) return null; const i = c.querySelector('.esercizio-titolo');
      return { id: c.getAttribute('data-ex-id'), titolo: i ? i.value : null, n: cs.length } })()`)
  }

  ckVero('il pulsante "Esercizio" c\'e\'', await clickBtnAzione('Esercizio'), 'nessun .btn-action con testo Esercizio')
  const nCard = await evalJS(`document.querySelectorAll('.esercizio-card').length`)
  ck('l\'esercizio creato compare nella lista', nCard, 1)
  ckVero('la card si apre con un click', await apriCard(0), 'nessuna card da aprire')

  // QUI il difetto che ha accecato il test per un giro intero: `.board-area` (Allenamenti.vue:160) NON
  // ha un v-if, quindi OGNI card monta la SUA TacticalBoard. Il primo iframe della pagina e' la lavagna
  // del primo esercizio, non quella che stai guardando
  ck('c\'e\' un iframe per ogni card (nessun v-if su .board-area)',
    await evalJS(`document.querySelectorAll('iframe[src*="lavagna-20250702"]').length`), nCard)
  ck('una sola card e\' attiva alla volta', await evalJS(`document.querySelectorAll('.esercizio-card.active').length`), 1)
  const SEL_ATTIVA = '.esercizio-card.active iframe[src*="lavagna-20250702"]'
  if (!await evalJS(`!!document.querySelector(${JSON.stringify(SEL_ATTIVA)})`)) {
    await chiudiEVai('prerequisiti: nessuna lavagna nella card attiva')
  }
  await sleep(1300)

  // wrapper e iframe sono STESSA ORIGINE: si entra nell'iframe dal documento padre. Le funzioni della
  // lavagna NON sono raggiungibili (tutto dentro un IIFE, righe 84-1149): l'unico contratto e' il
  // postMessage, ed e' quello che questo test usa -- niente scorciatoie che il mister non puo' prendere
  // Quale lavagna leggere. Di default "la card attiva", ma quando si vuole la lavagna DI UNA CARD
  // SPECIFICA si passa il suo `data-ex-id`: `.board-area` non ha `v-if`, quindi ogni card ha il SUO iframe
  // montato e raggiungibile anche quando non e' attiva. Chiedere "gli elementi della card 0" all'iframe
  // della card ATTIVA e' il modo in cui un click che non ha attivato niente restituisce un numero
  // plausibile: e' il '2' (gli elementi di "Copia Alfa") al posto di '6' visto il 30/11/2026, e due
  // lavagne rispondono allo stesso `getElements`. La scelta della card diventa un argomento, non una
  // speranza. L'asserzione su QUALE card sia attiva resta, ma come claim sulla UI: vede il mister
  function selettoreLavagna(cardId) {
    if (cardId === undefined || cardId === null) return `document.querySelector(${JSON.stringify(SEL_ATTIVA)})`
    return "(() => { const c = [...document.querySelectorAll('.esercizio-card')]" +
      ".find(x => x.getAttribute('data-ex-id') === " + JSON.stringify(cardId) + ");" +
      " return c ? c.querySelector('iframe[src*=\"lavagna-20250702\"]') : null })()"
  }
  async function inIframe(body, cardId) {
    return await evalJS(`(() => {
      const f = ${selettoreLavagna(cardId)};
      if (!f) return {__noiframe: true};
      const w = f.contentWindow, d = f.contentDocument;
      const fr = f.getBoundingClientRect();
      ${body}
    })()`)
  }
  async function puntoNellIframe(selettore) {
    return await inIframe(`const el = d.querySelector(${JSON.stringify(selettore)});
      if (!el) return null; const r = el.getBoundingClientRect();
      if (!r.width || !r.height) return null;
      return {x: fr.x + r.x + r.width/2, y: fr.y + r.y + r.height/2};`)
  }
  async function puntoCampo(fx, fy) {
    return await inIframe(`const c = d.getElementById('canvasWrap'); if (!c) return null;
      const r = c.getBoundingClientRect();
      return {x: fr.x + r.x + r.width*${fx}, y: fr.y + r.y + r.height*${fy}};`)
  }
  // Il gesto della PENNA a mano libera. Non e' il trascinamento delle frecce (quelle hanno DUE capi, qui
  // i punti sono N) e non e' un click: la lavagna campiona i movimenti a distanza minima di 6 px e poi
  // semplifica con Ramer-Douglas-Pucker, quindi un gesto RETTILINEO verrebbe ridotto ai due capi e il
  // test misurerebbe un segmento, non un tratto -- verde su tutto mentre il mister vede una riga storta.
  // Da qui lo zig-zag a quattro vertici: sono cio' che rende `points` piu' lungo di quattro numeri, e
  // quindi rende l'asserzione sulla curva un discriminatore invece di un conteggio
  async function disegnaTrattoReale(fx, fy) {
    const VERTICI = [[0, 0], [0.075, 0.045], [0.02, 0.095], [0.1, 0.13], [0.045, 0.175]]
    const capi = []
    for (const [dx, dy] of VERTICI) {
      const p = await puntoCampo(fx + dx, fy + dy)
      if (!p) return {ok: false, perche: 'il campo non ha misura in questo punto'}
      capi.push(p)
    }
    await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: Math.round(capi[0].x), y: Math.round(capi[0].y) })
    await mouse('mousePressed', capi[0].x, capi[0].y)
    for (let s = 0; s + 1 < capi.length; s++) {
      // sotto-campioni: ogni passo deve restare SOPRA la soglia di campionamento della lavagna (6 px),
      // perche' un passo piu' corto la lavagna lo scarta come tremito del dito e il tratto non nasce
      const SUB = 3
      for (let i = 1; i <= SUB; i++) {
        const t = i / SUB
        await mouse('mouseMoved', capi[s].x + (capi[s + 1].x - capi[s].x) * t,
                    capi[s].y + (capi[s + 1].y - capi[s].y) * t)
        await sleep(22)
      }
    }
    await mouse('mouseReleased', capi[capi.length - 1].x, capi[capi.length - 1].y)
    await sleep(360)
    return {ok: true}
  }
  // Il conteggio dei messaggi elementsUpdated fa leggere SOLO la risposta a una richiesta appena
  // fatta. Il filtro su e.source e' indispensabile: con piu' lavagne montate, le altre rispondono allo
  // stesso tipo di messaggio e leggerebbero loro al posto della card attiva
  async function riascolta(cardId) {
    await evalJS(`(() => {
      const f = ${selettoreLavagna(cardId)};
      window.__lav = {els: null, n: 0, ts: 0, da: f ? f.contentWindow : null};
      window.addEventListener('message', function(e){
        if (e.data && e.data.type === 'elementsUpdated' && e.source === window.__lav.da) {
          window.__lav.els = e.data.elements; window.__lav.n++; window.__lav.ts = e.data.canvasTs || 0;
        }
      });
      return 1;
    })()`)
  }
  await riascolta()
  async function leggiElementi(cardId) {
    const prima = await evalJS('window.__lav.n')
    await inIframe(`w.postMessage({type:'getElements'},'*'); return 1`, cardId)
    for (let i = 0; i < 50; i++) {
      const s = await evalJS('({n: window.__lav.n, els: window.__lav.els})')
      if (s && s.n > prima) return s.els
      await sleep(60)
    }
    return null
  }
  const perTipo = a => (a || []).reduce((o, e) => (o[e.tipo] = (o[e.tipo] || 0) + 1, o), {})
  const diffTipo = (prima, dopo) => Object.keys(prima).filter(t => (dopo[t] || 0) !== prima[t])
    .map(t => `${t} ${prima[t]}->${dopo[t] || 0}`).join(', ')

  // ── la palette dipinta deve essere LA STESSA del sorgente, non una simile ──
  // Attenzione: il corpo passato a inIframe e' il CORPO di una freccia, quindi ogni valore letto va
  // RESTITUITO esplicitamente. Omettere il return non da' errore: restituisce undefined, e il rosso
  // che ne viene sembra un difetto della lavagna. E' successo al primo run di questo test
  const pulsanti = await inIframe(`return [...d.querySelectorAll('.tool-btn')].map(b => b.getAttribute('title'))`)
  if (!Array.isArray(pulsanti)) await chiudiEVai('prerequisiti: toolbar non leggibile ' + JSON.stringify(pulsanti))
  ckVero('la toolbar e\' dipinta', pulsanti.length > 0, `pulsanti trovati: ${pulsanti.length}`)
  const mancanti = ['Seleziona', ...palette.map(t => t.label)].filter(l => !pulsanti.includes(l))
  ck('ogni strumento del sorgente e\' un pulsante a schermo', mancanti.length, 0)
  if (mancanti.length) console.log('       pulsanti assenti a schermo: ' + mancanti.join(', '))
  ck('la palette dei colori e\' dipinta', await inIframe(`return d.querySelectorAll('.color-swatch').length`), 10)
  ck('le tre modalita\' di campo ci sono',
    await inIframe(`return [...d.querySelectorAll('.field-chip[data-mode]')].map(c => c.dataset.mode).sort().join(',')`),
    'blank,full,half')

  // ── pulisci: si parte da una lavagna vuota, o i conti non tornano ──
  const svuota = await puntoNellIframe('#clearBtn')
  ckVero('il pulsante Pulisci esiste ed e\' cliccabile', !!svuota, '#clearBtn non trovato o senza misura')
  const nDialoghiPrima = dialoghi.length
  if (svuota) { await clickReale(svuota.x, svuota.y); await sleep(700) }
  // Svuotare la lavagna cancella il lavoro di un allenatore: deve chiederglielo. Il dialogo si
  // intercetta via CDP, non si sovrascrive
  ckVero('Pulisci chiede conferma prima di azzerare tutto', dialoghi.length > nDialoghiPrima, 'nessun dialogo di conferma intercettato')
  ckVero('la conferma dice cosa sta per essere cancellato', /cancell/i.test(dialoghi.slice(nDialoghiPrima).join(' ')), `testo: '${dialoghi.slice(nDialoghiPrima).join(' ')}'`)
  const vuoto = await leggiElementi()
  ckVero('la lavagna risponde al postMessage getElements', Array.isArray(vuoto), 'nessuna risposta: il contratto postMessage non funziona')
  ck('la lavagna parte vuota', Array.isArray(vuoto) ? vuoto.length : -1, 0)

  // ───────────────────────── PARTE C ─────────────────────────
  // Ogni strumento deve produrre il SUO tipo, con il gesto giusto: sotto i 15 px nasce un elemento
  // puntale, sopra nasce una linea (riga 994). Le 6 linee HANNO BISOGNO del trascinamento, e un click
  // singolo le lascerebbe rossi per colpa del test
  console.log('\n--- C. piazza ogni strumento e leggi cosa nasce ---')
  const LINEE = ['pass', 'dribble', 'wallpass', 'shot', 'movement', 'line']
  let nTot = palette.length   // si aggiorna dopo C4: vedi il blocco "IL CONTEGGIO ATTESO DA QUI IN POI"
  for (let i = 0; i < nTot; i++) {
    const t = palette[i]
    const btn = await puntoNellIframe(`.tool-btn[title="${t.label}"]`)
    if (!btn) { ckVero(`${t.type}: il pulsante e' cliccabile`, false, 'non trovato'); continue }
    await clickReale(btn.x, btn.y); await sleep(180)

    const prima = await evalJS('window.__lav.n')
    const fx = 0.16 + (i % 6) * 0.13, fy = 0.20 + Math.floor(i / 6) * 0.16
    const p1 = await puntoCampo(fx, fy)
    if (!p1) { ckVero(`${t.type}: il campo e' cliccabile`, false, 'canvasWrap senza misura'); continue }
    if (t.type === 'free') {
      // la penna NON e' una linea a due capi: ha il suo gesto (disegnaTrattoReale). Trascinarla come una
      // freccia la farebbe nascere come un segmento, e il test sarebbe verde su un difetto. Come per
      // `piazzaUnOggetto`, se il dito cade sopra un oggetto gia' presente il mousedown non arriva al
      // campo e non nasce niente: si riprova su un altro quadrante, perche' un rosso qui deve dire
      // "la penna non disegna", non "il test ha premuto sopra un cono"
      let nati = 0, tentativi = 0
      for (const [dx, dy] of [[0, 0], [-0.22, 0.16], [0.14, -0.24]]) {
        const g = await disegnaTrattoReale(Math.max(0.06, fx + dx), Math.max(0.06, fy + dy))
        if (!g.ok) { ckVero(`${t.type}: il gesto della penna e' partito`, false, g.perche); break }
        tentativi++
        const els = await leggiElementi()
        nati = (els || []).filter(e => e.tipo === 'free').length
        if (nati >= 1) break
      }
      ckVero(`${t.type}: il gesto della penna ha disegnato un tratto`, nati >= 1,
        `${nati} elementi di tipo free, ${tentativi} tentativi`)
    } else if (LINEE.includes(t.type)) {
      const p2 = await puntoCampo(Math.min(fx + 0.11, 0.95), Math.min(fy + 0.07, 0.95))
      await trascinaReale(p1.x, p1.y, p2.x, p2.y)
    } else {
      await clickReale(p1.x, p1.y)
    }
    await sleep(260)

    const els = await leggiElementi()
    const mio = (els || []).filter(e => e.tipo === t.type).length
    ckVero(`${t.type}: nasce un elemento del suo tipo`, mio >= 1, `elementi totali ${(els||[]).length}, di tipo ${t.type}: ${mio}`)
    const uno = (els || []).find(e => e.tipo === t.type)
    if (uno) {
      ckVero(`${t.type}: le coordinate sono in campo (0-100)`,
        Number.isFinite(uno.x) && uno.x >= 0 && uno.x <= 100 && Number.isFinite(uno.y) && uno.y >= 0 && uno.y <= 100,
        `x=${uno.x} y=${uno.y}`)
    }
    ckVero(`${t.type}: la lavagna ha risposto al getElements`, (await evalJS('window.__lav.n')) > prima, 'nessuna risposta')
  }

  let raccolti = await leggiElementi()
  ckVero('la lavagna ha elementi da far viaggiare', (raccolti || []).length >= nTot, `${(raccolti || []).length} elementi`)
  let tAttesi = perTipo(raccolti)
  ck('gli elementi piazzati sono uno per strumento', (raccolti || []).length, nTot)

  // ───────────────────────── PARTE C2 ─────────────────────────
  // Jolly e Portiere: l'interno DEVE essere colorato e la lettera DEVE esserci (titolare 25/11/2026:
  // «deve avere il colore anche all'interno, adesso e' vuoto», «deve avere la P ma deve essere colorato
  // l'interno, altrimenti non si vedono bene»). `getElements` non dice niente del riempimento -- serializza
  // tipo, coordinate e numero -- quindi qui si legge il nodo Konva reale: `fill() == 'transparent'` E' il
  // difetto, non un dettaglio. Si misura anche la forma del Jolly perche' campo e miniatura non erano lo
  // stesso oggetto: `RegularPolygon({sides:4, rotation:45})` e' un QUADRATO, mentre l'icona della palette e
  // la miniatura del catalogo lo disegnano a rombo
  console.log('\n--- C2. Jolly e Portiere: interno colorato, lettera, forma ---')
  const nodi = await inIframe(`
    const K = w.Konva;
    if (!K || !K.stages || !K.stages.length) return {__nokonva: true};
    const out = [];
    K.stages[0].find('Group').forEach(function (g) {
      const tipo = g.getAttr && g.getAttr('dataElement');
      if (!tipo) return;
      let shape = null, txt = null;
      (g.getChildren ? g.getChildren() : []).forEach(function (c) {
        const cn = c.getClassName && c.getClassName();
        if (cn === 'Text') { if (!txt) txt = c } else if (c.fill && !shape) shape = c
      });
      out.push({tipo: tipo,
        forma: shape ? shape.getClassName() : null,
        fill: shape ? String(shape.fill()) : null,
        stroke: shape ? String(shape.stroke()) : null,
        rot_shape: shape ? (shape.rotation() || 0) : null,
        testo: txt ? txt.text() : null,
        testo_fill: txt ? String(txt.fill()) : null,
        testo_fisso: txt ? !!txt.getAttr('fixedFill') : null});
    });
    return out;`)
  ckVero('i nodi Konva della lavagna sono leggibili', Array.isArray(nodi),
    nodi && nodi.__nokonva ? 'Konva.stages non esposto: la misura non puo\' partire' : 'risposta non attesa')
  const nodoDi = t => (Array.isArray(nodi) ? nodi : []).find(n => n.tipo === t)
  for (const [tipo, lettera] of [['player-jolly', 'J'], ['gk', 'P'], ['player-bib', null]]) {
    const n = nodoDi(tipo)
    ckVero(`${tipo}: il nodo e' stato trovato`, !!n, 'nessun nodo con questo dataElement')
    if (!n) continue
    // il cuore della richiesta: riempimento presente e del colore del bordo. 'transparent' = vuoto
    ckVero(`${tipo}: l'interno e' colorato (fill non trasparente)`,
      !!n.fill && n.fill !== 'transparent' && n.fill !== 'null', `fill=${n.fill}`)
    ck(`${tipo}: il riempimento e' dello stesso colore del bordo`, n.fill, n.stroke)
    if (lettera) {
      ck(`${tipo}: la lettera e' '${lettera}', non il numero progressivo`, n.testo, lettera)
      // bianca perche' sta sopra il riempimento colorato; e fissa, altrimenti il selettore colore la
      // ridipingerebbe del colore dell'elemento e sparirebbe sul suo stesso riempimento
      ck(`${tipo}: la lettera e' bianca su fondo colorato`, n.testo_fill, '#ffffff')
      ck(`${tipo}: la lettera e' protetta dal ri-coloramento (fixedFill)`, n.testo_fisso, true)
    }
  }
  const nj = nodoDi('player-jolly')
  ck('il Jolly e un ROMBO come la sua icona e come la miniatura (RegularPolygon, rotazione 0)',
    nj ? `${nj.forma}/${nj.rot_shape}` : 'nodo mancante', 'RegularPolygon/0')

  // ───────────────────────── PARTE C3 ─────────────────────────
  // La penna a mano libera (3/12/2026: l'idea, rubata a TacticalPad dopo averlo analizzato senza toccare
  // il telefono -- motore Unity da 180 MB e progetti .pej2 CIFRATI, di loro si prende il gesto e non il
  // codice). Un tipo NUOVO e' esattamente cio' che le quattro serializzazioni della lavagna dimenticano,
  // e `doLoadElements` fa `if(newEl) add(newEl)`: un ramo mancato fa SPARIRE il disegno in silenzio,
  // senza eccezioni e senza una riga in console. Qui `free` e' nominato in cinque punti scritti a mano
  // (le DUE catene di getElements, loadElement, createLineElement, la miniatura di Allenamenti.vue) e
  // ognuna delle cinque mancate deve accendere almeno una asserzione di questo blocco:
  //   catena COLORE   -> `il colore del tratto e' quello della tavolozza`: senza quel ramo getElements
  //                      mette il default '#3b82f6' e nessuno si lamenta, perche' e' un CAMPO e non un
  //                      elemento -- il conteggio dei tipi resta giusto (e' il falso verde di sempre)
  //   catena GEOMETRIA-> `il tratto porta piu' di due capi`: senza `points` il PDF e la miniatura
  //                      ridisegnano un segmento tra i due estremi, a schermo e' quasi giusto
  //   nascita         -> `un solo elemento di tipo free` (gia' in C): nessun ramo = nessun tratto
  //   loadElement     -> la PARTE E, alla riapertura, chiede che i tipi ridipinti siano quelli salvati
  //   miniatura       -> NON la vede nessun test col browser (il PDF non viene aperto qui): la vede la
  //                      misura statica, `misura_serializzazioni_lavagna.py`, giro `p` della sua prova
  console.log('\n--- C3. la penna a mano libera ---')
  const freeEl = (raccolti || []).filter(e => e.tipo === 'free')
  ck('dopo il gesto c\'e\' UN solo elemento di tipo free (non due, non zero)', freeEl.length, 1)
  const free = freeEl[0]
  if (free) {
    ckVero('il tratto porta i suoi punti (points e\' una lista)', Array.isArray(free.points),
      `points=${JSON.stringify(free.points)}`)
    const pt = Array.isArray(free.points) ? free.points : []
    ck('i punti del tratto sono una lista PIATTA di coordinate (x,y,x,y...), come li serializza `line`',
      pt.length % 2, 0)
    // QUESTA e' l'asserzione che lavora: un tratto rettilineo, o una semplificazione che butta via i
    // vertici, o un ramo della geometria mancato lasciano DUE capi soli. Misurato sul pristino: 10 numeri
    ckVero('il tratto NON e\' un segmento da due capi (la curva ha tenuto i vertici del dito)',
      pt.length >= 6, `${pt.length / 2} punti: ${JSON.stringify(pt)}`)
    ckVero('il tratto non e\' esploso (il tetto e\' 120 punti, e finisce nel JSONB e nel PDF)',
      pt.length <= 240, `${pt.length / 2} punti`)
    ckVero('ogni coordinata del tratto e\' un numero finito', pt.every(Number.isFinite),
      JSON.stringify(pt.filter(v => !Number.isFinite(v)).slice(0, 4)))
    ckVero('i punti del tratto stanno tutti in campo (0-100)',
      pt.every(v => Number.isFinite(v) && v >= 0 && v <= 100),
      JSON.stringify(pt.filter(v => !(v >= 0 && v <= 100)).slice(0, 4)))
    // il colore: e' il campo che la lista bianca trasporta anche quando NON c'e', quindi il conteggio
    // degli elementi non lo vede. Ambra della tavolozza, non il '#3b82f6' di default
    ck('il colore del tratto e\' quello della tavolozza, non il default della lista bianca',
      free.colore, '#f59e0b')
    ckVero('il tratto ha una lunghezza sua (il campo del payload `length`)',
      Number.isFinite(free.length) && free.length > 0, `length=${free.length}`)
  }
  // Il nodo Konva: `nodi` della C2 legge solo i `Group`, e il tratto e' una `Line` -- stessa lezione di
  // `misura_pdf_lavagna.cjs`, che perdeva `text` e `line` perche' cercava i soli gruppi. La helper e'
  // riusata dalla PARTE E: la nascita e il caricamento sono DUE pezzi di codice diversi (createFreeEl e
  // loadElement) e la curva la rimette entrambi -- misurarla una volta sola lascerebbe meta' strada libera.
  // Gli accessori si leggono CON GUARDIA (`typeof === 'function'`), non chiamandoli e basta: il primo
  // giro di questo blocco e' morto con `TypeError: n.strokeLineCap is not a function`, che era un difetto
  // VERO della lavagna (e lo ha beccato: `strokeLineCap` non esiste in Konva 9.3.22, l'accessore e'
  // `lineCap`) ma si e' portato via anche le ~80 asserzioni che dovevano ancora girare. Un guard-rail che
  // muore non e' un guard-rail rosso: e' un `NESSUN RIASSUNTO (test rotto)`, e il rosso giusto si perde
  // sotto il rumore. Ora un accessor che non c'e' diventa `__niente_<nome>`, rosso su UNA riga che lo nomina
  const leggiNodoFree = async () => await inIframe(`
    const K = w.Konva;
    if (!K || !K.stages || !K.stages.length) return {__nokonva: true};
    const l = K.stages[0].find('Line').filter(function (x) { return x.getAttr && x.getAttr('dataElement') === 'free' });
    if (!l.length) return {__nessuno: true};
    const n = l[0];
    const acc = function (m) { return (n && typeof n[m] === 'function') ? String(n[m]()) : ('__niente_' + m) };
    // getChildren E' DI Container, non di Shape: chiamarla nuda su una Line butta su un TypeError che
    // si porta via TUTTE le asserzioni ancora da eseguire (misurato il 3/12/2026: il run moriva qui e
    // C4/D/E/F non giravano affatto, col log che sembrava un rosso di C3). Qui si misura il fatto vero,
    // che il nodo NON sia un Container, invece di contare figli che una Shape non puo' avere
    const isContainer = typeof n.getChildren === 'function';
    return {forma: n.getClassName(), stroke: acc('stroke'), tensione: (typeof n.tension === 'function' ? n.tension() : NaN),
            spessore: (typeof n.strokeWidth === 'function' ? n.strokeWidth() : NaN),
            capo: acc('lineCap'), giunto: acc('lineJoin'), container: isContainer,
            figli: isContainer ? (n.getChildren() || []).length : 0,
            npunti: (typeof n.points === 'function' && n.points() ? n.points().length : -1),
            x: n.x(), y: n.y()};`)
  const nodoFree = await leggiNodoFree()
  ckVero('il nodo Konva del tratto esiste (e\' un Line con il suo dataElement)',
    !!nodoFree && !nodoFree.__nokonva && !nodoFree.__nessuno, JSON.stringify(nodoFree))
  if (nodoFree && !nodoFree.__nokonva && !nodoFree.__nessuno) {
    ck('il tratto e\' una Line nuda (stessa geometria della `line`, non un Gruppo inventato)',
      nodoFree.forma, 'Line')
    // le due asserzioni qui sotto sono UNA COPPIA: `figli` vale 0 anche quando il nodo non e' un Container,
    // quindi da sola sarebbe una verde-per-assenza. `container` e' il fatto misurato che la regge
    ckVero('il nodo del tratto non e\' un Container (una Line nuda: nessuna testa di freccia fra i figli)',
      nodoFree.container === false, `il nodo e' un ${nodoFree.forma} Container con ${nodoFree.figli} figli`)
    ck('il nodo del tratto non ha figli', nodoFree.figli, 0)
    // la tensione e' cio' che distingue il tratto dalla linea: se il ramo di loadElement o quello di
    // nascita la dimenticano, a schermo il tratto diventa spezzato e nessuna serializzazione se ne accorge
    ckVero('il tratto e\' addolcito dalla curva (tension > 0)', nodoFree.tensione > 0, `tension=${nodoFree.tensione}`)
    ck('le estremita\' del tratto sono arrotondate', nodoFree.capo, 'round')
    // `lineJoin`, non `strokeLineJoin`: in Konva 9.3.22 i due nomi con `stroke` davanti NON esistono
    // (zero occorrenze nel build servito) e il contesto legge `attrs.lineCap`/`attrs.lineJoin`. Mettere
    // il nome sbagliato nel costruttore non da' nessun errore: imposta due attributi che nessuno legge,
    // e il tratto resta con gli spigoli a `butt` mentre il codice racconta "round". Misurato, non dedotto
    ck('gli incastri del tratto sono arrotondati (lineJoin, non il nome con stroke davanti)',
      nodoFree.giunto, 'round')
    ck('il nodo del tratto ha lo stesso colore che viene serializzato', nodoFree.stroke, free.colore)
    ck('il nodo del tratto ha tanti punti quanti ne serializza getElements', nodoFree.npunti,
      (free.points || []).length)
  }

  // ───────────────────────── PARTE C4 ─────────────────────────
  // Lo strumento Testo (titolare, 3/12/2026: «lo strumento Testo non permette di modificare il testo
  // all'interno», e poi «invece di aprire una sandbox, non possiamo scrivere direttamente sul campo
  // dentro la finestra?»). Il testo VIAGGIAVA: `getElements` serializza child.text(), `loadElement` lo
  // rimette, la miniatura lo dipinge, `text` e' nella lista bianca. Quello che non esisteva era un
  // PERCORSO per cambiarlo. Prima versione: window.prompt. Il titolare ha chiesto la scrittura IN CAMPO,
  // quindi qui si misura proprio QUELLO: un textarea dentro #canvasWrap, precompilato, col focus, che
  // scrive sul nodo. NON si conta "l'elemento text esiste" (lo fa la PARTE C, ed era verde anche col
  // difetto). Ciascun giro negative nomina la propria asserzione
  console.log('\n--- C4. lo strumento Testo (si scrive in campo, non in un dialog) ---')
  let testiAggiunti = 0
  const nTextPrima = ((raccolti || []).filter(e => e.tipo === 'text')).length
  ck('la PARTE C ha piazzato UN solo testo', nTextPrima, 1)

  async function premiStrumento(label) {
    const b = await puntoNellIframe(`.tool-btn[title="${label}"]`)
    if (!b) return false
    await clickReale(b.x, b.y); await sleep(220)
    return true
  }
  async function puntoNodoText(indice) {
    // la posizione si rilegge OGNI volta: dopo la modifica il testo e' piu' lungo, il nodo si allarga
    // verso destra e il centro di prima puo' non cadere piu' sopra il tratto di inchiostro
    return await inIframe(`const K = w.Konva; if (!K || !K.stages || !K.stages.length) return null;
      const l = K.stages[0].find('Text').filter(function (x) { return x.getAttr && x.getAttr('dataElement') === 'text' });
      const n = l[${indice}]; if (!n) return null;
      const pos = n.getAbsolutePosition();
      const cont = n.getStage().container().getBoundingClientRect();
      return {x: fr.x + cont.x + pos.x + (n.width() * n.scaleX()) / 2,
              y: fr.y + cont.y + pos.y + (n.height() * n.scaleY()) / 2,
              // sx/sy servono per confrontare il cursore con il suo nodo: il getBoundingClientRect del
              // textarea e' locale all'iframe, quindi qui fr.x/fr.y NON ci vanno. Sommarli due volte ha
              // dato "editor 497,638 vs nodo 773,903" su due numeri entrambi giusti
              sx: cont.x + pos.x, sy: cont.y + pos.y,
              testo: (typeof n.text === 'function' ? n.text() : null)};`)
  }
  const testoDi = async () => (((await leggiElementi()) || []).filter(e => e.tipo === 'text')[0] || {}).text
  const nText = async () => (((await leggiElementi()) || []).filter(e => e.tipo === 'text')).length
  async function statoEditor() {
    return await inIframe(`const t = d.querySelector('.text-editor');
      if (!t) return {__assente: true};
      const cs = w.getComputedStyle(t);
      const r = t.getBoundingClientRect();
      return {tag: t.tagName, nelWrap: !!(t.parentNode && t.parentNode.id === 'canvasWrap'),
              aperto: t.style.display !== 'none', valore: t.value, focalizzato: (d.activeElement === t),
              font: cs.fontSize + ' ' + cs.fontFamily,
              x: Math.round(r.x), y: Math.round(r.y), w: Math.round(r.width)};`)
  }
  // Input.insertText scrive NEL campo focalizzato, come una tastiera vera. Impostare t.value a mano
  // sarebbe verde anche con l'editor rotto da un'altra parte, e non proverebbe ne' che il focus c'e'
  // ne' che e' QUEL campo a ricevere i tasti
  async function digitaNelCampo(testo) {
    await send('Input.insertText', { text: testo }); await sleep(200)
  }
  async function premiTasto(k) {
    const codice = (k === 'Enter') ? 'Enter' : 'Escape'
    const vk = (k === 'Enter') ? 13 : 27
    const base = { key: k, code: codice, windowsVirtualKeyCode: vk, nativeVirtualKeyCode: vk }
    await send('Input.dispatchKeyEvent', Object.assign({ type: 'keyDown' }, base))
    await send('Input.dispatchKeyEvent', Object.assign({ type: 'keyUp' }, base))
    await sleep(300)
  }

  // ── 0) com'e' fatto l'editor, e dove sta ──
  // Qui NON si asserisce che sia chiuso: la PARTE C ha appena piazzato un testo con lo strumento Testo,
  // e da cos'è aperto per costruzione (il cursore si apre alla nascita). "Chiuso" si misura in fondo al
  // giro, dopo l'ultima chiusura, dove ha un significato
  const editor = await statoEditor()
  ckVero('l\'editor in campo ESISTE (un textarea nella lavagna, non un dialog della finestra)',
    !!editor && !editor.__assente && !editor.__noiframe && editor.tag === 'TEXTAREA', JSON.stringify(editor))
  ck('ed e\' dentro #canvasWrap, lo stesso contenitore dello stage (per questo le sue coordinate sono quelle del campo)',
    editor ? editor.nelWrap : null, true)
  ck('e scrive alla stessa misura di Konva.Text({fontSize:16}) di createTextEl',
    editor ? editor.font : null, '16px Arial')
  ck('nessun dialog nativo di tipo prompt apre piu\' sulla lavagna',
    dialoghiTipo.filter(t => t === 'prompt').length, 0)

  const nodoT = await puntoNodoText(0)
  ckVero('il nodo Konva del testo esiste e ha una posizione leggibile', !!nodoT && !nodoT.__noiframe,
    JSON.stringify(nodoT))
  if (nodoT) {
    // ── 1) LA MODIFICA: doppio tap con Seleziona, si scrive in campo ──
    if (!await premiStrumento('Seleziona')) ckVero('Seleziona e\' cliccabile', false, 'pulsante non trovato')
    // il click sulla toolbar spegne il cursore lasciato aperto dalla PARTE C: e' il gesto con cui il
    // mister conferma senza premere Invio, e serve anche perche' il doppio tap sotto non verrebbe
    // ascoltato affatto (il gestore esce se l'editor e' gia' aperto)
    const e0 = await statoEditor()
    ck('un click fuori dal campo chiude il cursore', e0 ? e0.aperto : null, false)
    const n1 = await puntoNodoText(0)
    await doppioClickReale(n1.x, n1.y)
    const e1 = await statoEditor()
    ckVero('il doppio tap con Seleziona apre l\'editor IN CAMPO sul testo', !!e1 && e1.aperto === true,
      JSON.stringify(e1))
    ck('il campo si apre PRECOMPILATO col testo attuale (non vuoto)', e1 ? e1.valore : null, TESTO_DEFAULT)
    ckVero('e il focus e\' sul campo (senza focus la tastiera non esce, e sul telefono non si scrive)',
      !!e1 && e1.focalizzato === true, JSON.stringify(e1))
    await digitaNelCampo('Pressing alto')
    await premiTasto('Enter')
    ck('il testo scritto in campo arriva nell\'elemento serializzato', await testoDi(), 'Pressing alto')
    const n1b = await puntoNodoText(0)
    ck('arriva anche al nodo Konva (quello che il mister guarda)', n1b ? n1b.testo : null, 'Pressing alto')

    // ── 2) ESCAPE = Annulla: non tocca niente, ma il gesto deve esserci stato ──
    const n2 = await puntoNodoText(0)
    await doppioClickReale(n2.x, n2.y)
    const e2 = await statoEditor()
    ck('il campo si apre PRECOMPILATO col testo attuale (non vuoto)', e2 ? e2.valore : null, 'Pressing alto')
    await digitaNelCampo('da buttare via')
    await premiTasto('Escape')
    ck('Escape lascia il testo com\'era', await testoDi(), 'Pressing alto')

    // ── 3) TESTO VUOTO: un Text senza testo e' un oggetto INVISIBILE che resta nel JSONB, nel PDF e
    //        nella miniatura. Stessa classe del "disegno che non si vede ma c'e'" ──
    const n3 = await puntoNodoText(0)
    await doppioClickReale(n3.x, n3.y)
    await digitaNelCampo('   ')
    await premiTasto('Enter')
    ck('un testo vuoto NON sostituisce quello buono', await testoDi(), 'Pressing alto')
    ck('e non aggiunge niente alla lavagna', await nText(), 1)

    // ── 4) NASCITA col cursore in campo + LA CORSA del tap ──
    //    Il pezzo che il prompt non poteva rompere: l'oggetto entra nel layer e il cursore gli si apre
    //    sopra; la pressione che spegne l'editor MENTRE IL DITO E' SUL CAMPO e' lo stesso tap che, senza
    //    la guardia in startDraw, piazzerebbe un SECONDO oggetto. Si prova con lo strumento Testo attivo
    //    (con Seleziona i gestori escono prima, e l'asserzione sarebbe verde per assenza)
    const nPrimaNascita = await nText()
    if (!await premiStrumento('Testo')) ckVero('Testo e\' cliccabile', false, 'pulsante non trovato')
    const pA = await puntoCampo(0.5, 0.9)
    if (!pA) ckVero('il campo e\' cliccabile in basso', false, 'canvasWrap senza misura')
    else {
      await clickReale(pA.x, pA.y); await sleep(320)
      const e3 = await statoEditor()
      ckVero('alla nascita l\'editor e\' APERTO sul campo', !!e3 && e3.aperto === true, JSON.stringify(e3))
      ckVero('e il focus e\' sul campo (senza focus la tastiera non esce, e sul telefono non si scrive)',
        !!e3 && e3.focalizzato === true, JSON.stringify(e3))
      ck('ed e\' precompilato col default della lavagna', e3 ? e3.valore : null, TESTO_DEFAULT)
      const nodoNuovo = await puntoNodoText(1)
      ckVero('l\'editor nasce sopra il suo nodo, non in un angolo del campo',
        !!e3 && !!nodoNuovo && Math.abs(e3.x - nodoNuovo.sx) <= 12 && Math.abs(e3.y - nodoNuovo.sy) <= 12,
        `editor ${e3 ? e3.x + ',' + e3.y : 'n/d'} vs nodo ${nodoNuovo ? nodoNuovo.sx + ',' + nodoNuovo.sy : 'n/d'}`)
      await digitaNelCampo('Rondo 4 contro 2')
      const nPrimaDelTap = await nText()
      const pB = await puntoCampo(0.72, 0.86)
      await clickReale(pB.x, pB.y); await sleep(380)
      ck('il tap che spegne l\'editor NON piazza un secondo oggetto (e\' lo stesso tap)',
        await nText(), nPrimaDelTap)
      ck('il testo digitato alla nascita crea l\'elemento', await nText(), nPrimaNascita + 1)
      if ((await nText()) === nPrimaNascita + 1) testiAggiunti = 1
      const testiOra = ((await leggiElementi()) || []).filter(e => e.tipo === 'text').map(e => e.text)
      ck('e nessuno dei due porta la stringa di default', testiOra.filter(t => t === TESTO_DEFAULT).length, 0)
      ckVero('quello digitato, non un default', testiOra.includes('Rondo 4 contro 2'), JSON.stringify(testiOra))

      // ── 5) NASCITA annullata: nessun oggetto invisibile ──
      const nPrimaAnn = await nText()
      const totPrimaAnn = ((await leggiElementi()) || []).length
      const pC = await puntoCampo(0.34, 0.9)
      if (pC) {
        await clickReale(pC.x, pC.y); await sleep(320)
        const e4 = await statoEditor()
        ckVero('anche il secondo testo apre il cursore (il gesto non si e\' rotto)',
          !!e4 && e4.aperto === true, JSON.stringify(e4))
        await premiTasto('Escape')
      }
      // i due valori si catturano PRIMA del click: confrontare il totale con se stesso sarebbe una
      // verde per costruzione, e 'non si muove' non significherebbe niente
      ck('Escape alla nascita NON lascia un oggetto invisibile', await nText(), nPrimaAnn)
      ck('e il totale degli elementi non si muove', ((await leggiElementi()) || []).length, totPrimaAnn)

      const e5 = await statoEditor()
      ck('a riposo e\' chiuso', e5 ? e5.aperto : null, false)
    }
  }
  await premiStrumento('Seleziona')

  // ───────────────────────── IL CONTEGGIO ATTESO DA QUI IN POI ─────────────────────────
  // C4 ha piazzato UN testo in piu' (per misurare che la risposta del dialog arrivi nell'elemento). Le
  // asserzioni di D ed E non possono restare ancorate a `palette.length`: non perche' il test "debba
  // tornare", ma perche' cio' che D ed E confrontano e' LO SCHERMO con LA TERRA, e lo schermo in questo
  // momento ha 24 oggetti. Rileggerlo qui vale piu' di un +1 scritto a mano: se C4 smettesse di piazzare
  // il testo il numero scende da solo, e l'asserzione qui sotto dice quando il conto non torna
  const schermoDopoC4 = (await leggiElementi()) || []
  ck('dopo C4 la lavagna ha gli elementi della palette piu\' quelli di C4',
    schermoDopoC4.length, nTot + testiAggiunti)
  if (schermoDopoC4.length) { raccolti = schermoDopoC4; tAttesi = perTipo(raccolti); nTot = schermoDopoC4.length }

  // ───────────────────────── PARTE D ─────────────────────────
  // Il salvataggio automatico: addEsercizio/updateElementi fanno markDirty + debouncedSave (800 ms),
  // quindi il disegno deve arrivare a `allenamenti.esercizi` SENZA premere niente. Si rilegge con la
  // STESSA API che usa la pagina: il browser dice cosa si vede, il server dice se e' vero
  console.log('\n--- D. il salvataggio automatico porta davvero il disegno al server ---')
  async function leggiDalServer() {
    return await evalJS(`(async () => {
      const t = localStorage.getItem('token');
      const r = await fetch('/api/allenamenti/giorno-by-data/${CAT}/${dataUsata}',
        {headers:{Authorization:'Bearer '+t}});
      if (!r.ok) return {errore: 'http ' + r.status};
      return await r.json();
    })()`, { awaitPromise: true })
  }
  ckVero('la data di prova e\' nota (letta dal titolo della pagina)', !!dataUsata, 'dataUsata e\' null')
  let server = null
  for (let i = 0; i < 40; i++) {
    server = await leggiDalServer()
    const n = server && server.esercizi ? server.esercizi.reduce((s, e) => s + ((e.elementi || []).length), 0) : -1
    if (n >= nTot) break
    await sleep(400)
  }
  ckVero('GET /allenamenti/giorno-by-data risponde', !!(server && !server.errore && server.esercizi), JSON.stringify(server && server.errore))
  ck('a terra c\'e\' un solo esercizio, quello su cui ho disegnato',
    server && server.esercizi ? server.esercizi.length : -1, 1)
  const elServer = server && server.esercizi ? (server.esercizi[0] && server.esercizi[0].elementi) || [] : []
  ck('il server ha gli stessi elementi visti a schermo', elServer.length, nTot)
  const tServer = perTipo(elServer)
  const persiInSalvataggio = Object.keys(tAttesi).filter(t => (tServer[t] || 0) !== tAttesi[t])
  ck('nessun tipo si perde nel salvataggio (la catena getElements)', persiInSalvataggio.length, 0)
  if (persiInSalvataggio.length) console.log('       tipi che NON arrivano al server: ' + diffTipo(tAttesi, tServer))
  // la lista bianca del payload: un campo valorizzato a schermo che arriva null a terra e' un elemento
  // che torna indietro monco, e a schermo c'era
  const campiCritici = ['x', 'y', 'colore']
  const monchi = elServer.filter(e => campiCritici.some(c => e[c] === null || e[c] === undefined))
  ck('nessun elemento arriva a terra con un campo chiave azzerato', monchi.length, 0)
  if (monchi.length) console.log('       esempio: ' + JSON.stringify(monchi[0]))

  // Il CAMPO, non solo il conteggio. Nel payload `elementi` e' una lista bianca di 19 nomi scritti a
  // mano (Allenamenti.vue ~1415, dentro saveDataToServer): un campo rinominato o dimenticato non da'
  // nessun errore, l'elemento parte e quel campo non c'e'. Il conteggio per tipo resta giusto, quindi
  // le asserzioni sopra non lo vedono -- e' il difetto che AGENTS.md chiama "un campo nuovo viene perso
  // in silenzio". Si confronta il valore che la lavagna ha dichiarato con quello che e' atterrato,
  // campo per campo.
  // I due `?? 0` / `?? false` della whitelist dicono che li' undefined e il default SONO la stessa
  // cosa: senza normalizzarli, l'asserzione griderebbe su `wavy` per ogni oggetto che non e' un
  // movimento (la lavagna quel campo non lo mette proprio), e un'asserzione che piange sempre diventa
  // rumore che si impara a ignorare.
  const CAMPI_PAYLOAD = ['tipo','x','y','rotazione','colore','numero','size','w','h','scaleX','scaleY',
                         'x1','y1','x2','y2','points','text','length','wavy']
  const vuotoP = v => v === null || v === undefined
  const DEFAULT_BIANCA = { rotazione: 0, wavy: false }
  const norm = (c, v) => vuotoP(v) ? (c in DEFAULT_BIANCA ? DEFAULT_BIANCA[c] : undefined) : v
  const divergenze = []
  for (let i = 0; i < Math.min(raccolti.length, elServer.length); i++) {
    const a = raccolti[i], b = elServer[i]
    if (a.tipo !== b.tipo) { divergenze.push(`#${i} tipo: schermo=${JSON.stringify(a.tipo)} terra=${JSON.stringify(b.tipo)}`); continue }
    for (const c of CAMPI_PAYLOAD) {
      const va = norm(c, a[c]), vb = norm(c, b[c])
      if (vuotoP(va) && vuotoP(vb)) continue
      if (JSON.stringify(va) !== JSON.stringify(vb)) divergenze.push(`${a.tipo}.${c}: schermo=${JSON.stringify(va)} terra=${JSON.stringify(vb)}`)
    }
  }
  ck('ogni campo della lista bianca arriva a terra identico a schermo', divergenze.length, 0)
  if (divergenze.length) console.log('       campi persi o cambiati: ' + divergenze.slice(0, 6).join(' | '))
  // la premessa che rende significativa l'asserzione qui sopra: se nessuno degli elementi avesse UN
  // solo dei campi oltre a x/y/tipo, il confronto sarebbe verde senza misurare niente
  const conUnCampoInPiu = raccolti.filter(e => CAMPI_PAYLOAD.some(c => !vuotoP(e[c]) && !['tipo','x','y'].includes(c))).length
  ckVero('gli elementi portavano davvero dei campi oltre a tipo/x/y (altrimenti il confronto e' +
    ' vuoto e sarebbe verde per niente)', conUnCampoInPiu > 0, `${conUnCampoInPiu}/${raccolti.length} elementi con un campo di geometria o testo`)

  // ───────────────────────── PARTE E ─────────────────────────
  // Il giro del mister: chiude la pagina, la riapre, riapre l'esercizio. E' qui che muore un tipo
  // dimenticato in loadElement: doLoadElements fa `if(newEl) add(newEl)` e salta IN SILENZIO, senza
  // eccezioni e senza una riga in console
  console.log('\n--- E. richiudi e riapri: gli elementi salvati devono ridipingersi ---')
  const nav2 = await vaiAlMese()
  ckVero('il mese si riapre dopo la ricarica della pagina', nav2.ok, nav2.perche)
  const g2 = await riapriGiorno(dataUsata, nav2.testo || '')
  ckVero('il giorno di prova si riapre', g2.ok, g2.perche)
  const nCard2 = await evalJS(`document.querySelectorAll('.esercizio-card').length`)
  ck('dopo la ricarica gli esercizi ci sono ancora (erano salvati)', nCard2, 1)
  ckVero('la card si riapre', await apriCard(0), 'la card non si e\' aperta')
  await riascolta()
  await sleep(900)
  const ridipinti = await leggiElementi()
  // `nTot` e' lo schermo riletto dopo C4 (blocco "IL CONTEGGIO ATTESO DA QUI IN POI"): qui si chiede che
  // il ridipinto sia tanto quanto il salvato, non un numero di palette scritto a mano
  ck('alla riapertura gli elementi ridipinti sono tanti quanti salvati', (ridipinti || []).length, nTot)
  const tRidipinti = perTipo(ridipinti)
  const persiRiaprendo = Object.keys(tAttesi).filter(t => (tRidipinti[t] || 0) !== tAttesi[t])
  ck('nessun tipo si perde alla riapertura (la catena loadElement)', persiRiaprendo.length, 0)
  if (persiRiaprendo.length) {
    console.log('       tipi che NON sopravvivono alla riapertura: ' + diffTipo(tAttesi, tRidipinti))
    await screenshot('riapertura-tipi-persi')
  }
  const fuoriRiapertura = (ridipinti || []).filter(e => !Number.isFinite(e.x) || e.x < 0 || e.x > 100 || !Number.isFinite(e.y) || e.y < 0 || e.y > 100)
  ck('le coordinate sopravvivono alla riapertura restando in campo', fuoriRiapertura.length, 0)

  // Il tratto, dopo il giro del mister. `loadElement` ha un ramo suo per `free` (riga ~622 della lavagna)
  // che rimette tensione, spessore e estremita' arrotondate: dimenticarlo NON toglie niente dalla
  // serializzazione -- i punti, il colore e il tipo restano giusti, e il conteggio degli elementi sopra
  // resta verde. A schermo pero' il tratto torna SPEZZATO, ed e' l'unica cosa che il mister guarda. Nessun
  // controllo sul sorgente lo vede: si misura sul nodo Konva reso dal browser (giro `penna-carico`)
  const freeRiaperto = (ridipinti || []).filter(e => e.tipo === 'free')
  ck('alla riapertura il tratto c\'e\' ancora (loadElement lo riconosce)', freeRiaperto.length, 1)
  const nodoFree2 = await leggiNodoFree()
  if (nodoFree2 && !nodoFree2.__nokonva && !nodoFree2.__nessuno) {
    ckVero('dopo la riapertura il tratto e\' ancora addolcito (tension > 0)', nodoFree2.tensione > 0,
      `tension=${nodoFree2.tensione}`)
    ck('dopo la riapertura le estremita\' restano arrotondate', nodoFree2.capo, 'round')
    ck('dopo la riapertura lo spessore e\' quello del tratto, non quello di una `line`',
      nodoFree2.spessore, nodoFree ? nodoFree.spessore : -1)
    ck('dopo la riapertura il nodo ha gli stessi punti di prima', nodoFree2.npunti,
      nodoFree ? nodoFree.npunti : -1)
  } else {
    ckVero('dopo la riapertura il nodo Konva del tratto e\' leggibile', false, JSON.stringify(nodoFree2))
  }

  // ───────────────────────── PARTE F ─────────────────────────
  // loadElements sintetico, sulla lavagna di un SECONDO esercizio (pulita). Serve perche' E misura il
  // giro reale ma non puo' misurare i casi limite: un set ridotto, un tipo sconosciuto, e il guardiano
  // console.log(...) e' dentro il commento perche' il testo conta, non la posizione
  console.log('\n--- F. loadElements sintetico, su una lavagna pulita ---')
  ckVero('si crea un secondo esercizio da usare pulito', await clickBtnAzione('Esercizio'), 'secondo esercizio non creato')
  const nCard3 = await evalJS(`document.querySelectorAll('.esercizio-card').length`)
  ck('il secondo esercizio compare nella lista', nCard3, 2)
  ckVero('si apre il secondo esercizio', await apriCard(nCard3 - 1), 'la seconda card non si e\' aperta')
  await riascolta(); await sleep(900)
  const pulita = await leggiElementi()
  ckVero('la lavagna del secondo esercizio e\' pulita', Array.isArray(pulita) && pulita.length === 0,
    `${Array.isArray(pulita) ? pulita.length : 'nessuna risposta'} elementi`)

  async function caricaEridividi(els) {
    await inIframe(`w.postMessage({type:'loadElements', elements: ${JSON.stringify(els)}, canvasTs: Date.now()},'*'); return 1`)
    await sleep(800)
    return await leggiElementi()
  }
  // Contare i NODI Konva, non gli elementi del payload: dopo la toppa del 3/12/2026 un tipo sconosciuto
  // compare NEL PAYLOAD (perche' va conservato) ma NON deve diventare un nodo disegnato. Confondere i
  // due significherebbe avere un'asserzione che dice il falso esattamente sul pezzo nuovo
  async function contaNodi(tipo) {
    // `w.Konva` PUO' LANCIARE: se l'iframe non ha ancora eseguito lo script (o e' su una pagina di
    // errore) la lettura della proprieta' e' cross-origin e da' SecurityError. Un helper che lancia si
    // porta via TUTTE le asserzioni ancora da eseguire -- e' gia' successo (misurato 3/12/2026: il run
    // e' morto a F con 213 verdi e il log sembrava un difetto della lavagna). Qui si nomina il fatto
    // vero: -2 = la cornice non e' leggibile, che e' un numero diverso da "zero nodi"
    return await inIframe(`let K; try { K = w.Konva } catch (e) { return -2 }
      if (!K || !K.stages || !K.stages.length) return -1;
      let n = 0;
      K.stages[0].find('*').forEach(function (x) { if (x.getAttr && x.getAttr('dataElement') === '${tipo}') n++; });
      return n;`)
  }
  // Il badge sta nella CARD (documento padre), non nell'iframe: leggerlo dal DOM -- non dal postMessage
  // -- e' cio' che prova che viene DIPINTO, che e' la stessa regola gia' scritta per i pulsanti
  async function badgeNonRiconosciuti() {
    return await evalJS(`(function(){
      const c = [...document.querySelectorAll('.esercizio-card')].find(x => x.classList.contains('active'));
      const b = c ? c.querySelector('.board-avviso') : null;
      return b ? b.textContent.trim() : null;
    })()`)
  }
  // 1) CARICAMENTO DIMOSTRATIVO. Se il conteggio non diventa ESATTAMENTE questo, il loadElements non e'
  //    partito e ogni confronto sotto sarebbe verde per inerzia (e' esattamente il falso verde che
  //    questo test ha gia' avuto: la riga 640 rifiutava i caricamenti e 23==23 era "ok")
  // `player-bib` e non `player`: dal 25/11/2026 il tipo `player` non ha piu' il pulsante in palette, quindi
  // il giro C non lo piazza piu' e il filtro sarebbe rimasto vuoto -- un `ckVero` che ferma il test per
  // colpa del test. Serve un tipo che il mister puo' ancora mettere a mano
  const dimostrativo = (raccolti || []).filter(e => e.tipo === 'player-bib').slice(0, 3)
  ckVero('il set dimostrativo ha elementi da caricare', dimostrativo.length > 0, 'nessun Fratinato raccolto: il confronto non misurerebbe niente')
  const caricati = await caricaEridividi(dimostrativo)
  ck('il caricamento avviene DAVVERO (il conteggio diventa quello che ho mandato io)',
    Array.isArray(caricati) ? caricati.length : -1, dimostrativo.length)

  // 2) GIRO COMPLETO di tutti gli strumenti della palette, su una lavagna che non li ha mai avuti
  const ricaricati = await caricaEridividi(JSON.parse(JSON.stringify(raccolti || [])))
  ck('dopo il caricamento gli elementi sono tanti quanti inviati',
    Array.isArray(ricaricati) ? ricaricati.length : -1, nTot)
  const tCaricati = perTipo(ricaricati)
  const persiSintetici = Object.keys(tAttesi).filter(t => (tCaricati[t] || 0) !== tAttesi[t])
  ck('nessun tipo si perde nel caricamento sintetico (loadElement di nuovo)', persiSintetici.length, 0)
  if (persiSintetici.length) console.log('       tipi che NON sopravvivono: ' + diffTipo(tAttesi, tCaricati))

  // 3) IL VERSO OPPOSTO, ed e' quello che serve ai 132 elementi salvati con i tipi di una versione
  //     vecchia della lavagna (misurato su PROD 25/11/2026: player-red 51, disk-orange 25, player-blue 19,
  //     player-yellow 19, disk-yellow 18). Sopra si asserisce che un tipo SCOMOSCIUTO cada; qui si asserisce
  //     che un tipo CONOSCIUTO dalla mappa `legacyTipi` NON cada: prima di quella mappa questi due oggetti
  //     sparivano in silenzio (doLoadElements fa `if(newEl) add(newEl)`, console.error solo sulle eccezioni),
  //     ne' in campo ne' in miniatura ne' nel PDF. Si misura anche la FORMA del nodo, perche' "esiste" non
  //     basta: player-red deve diventare il Cerchio di un giocatore e disk-orange l'Ellipse di un disco,
  //     non un contorno a caso. Ultima cosa, la piu' costosa se sbagliata: il tipo serializzato resta
  //     QUELLO SALVATO, cosi' nessun salvataggio riscrive il DB al primo apertura della pagina
  // I canarini si prendono da `ricaricati`, NON da `conGuasto`: questo blocco e' stato messo PRIMA di
  // quello degli elementi invisibili (perche' quello sporca `canvasModifiedAt` e il guardiano, da li' in
  // poi, rifiuta ogni carico), e `conGuasto` a questo punto non esiste ancora -- `Cannot access
  // 'conGuasto' before initialization`, misurato al run del 3/12/2026. Sono gli STESSI tre oggetti:
  // `buoni` era `ricaricati.slice(0,3)` e `conGuasto` era `buoni` piu' l'elemento sconosciuto in coda
  const canarini = (ricaricati || []).slice(0, 3)
  ckVero('c\'e\' ancora un canarino buono su cui misurare i legacy', canarini.length === 3, `${canarini.length}`)
  const LEG = [
    { tipo: 'player-red', x: 20, y: 30, rotazione: 0, colore: '#ef4444', size: 44, scaleX: 1, scaleY: 1 },
    { tipo: 'disk-orange', x: 60, y: 70, rotazione: 0, colore: '#f97316', size: 36, scaleX: 1, scaleY: 1 },
  ]
  const conLegacy = await caricaEridividi(canarini.concat(LEG))
  ck('i due tipi legacy NON spariscono (erano 132 invisibili su PROD)',
    Array.isArray(conLegacy) ? conLegacy.length : -1, 5)
  for (const L of LEG) {
    const n = (conLegacy || []).find(e => e.tipo === L.tipo)
    ckVero(`${L.tipo}: arriva a getElements`, !!n, 'il nodo e\' stato buttato via in silenzio')
    if (n) ck(`${L.tipo}: il colore sopravvive`, n.colore, L.colore)
    ck(`${L.tipo}: il tipo serializzato resta quello SALVATO (il DB non viene migrato aprendo la pagina)`,
      (conLegacy || []).filter(e => e.tipo === L.tipo).length, 1)
  }
  const nodiLegacy = await inIframe(`
    const K = w.Konva;
    if (!K || !K.stages || !K.stages.length) return {__nokonva: true};
    const out = {};
    K.stages[0].find('Group').forEach(function (g) {
      const t = g.getAttr && g.getAttr('dataElement');
      if (t !== 'player-red' && t !== 'disk-orange') return;
      const figli = (g.getChildren ? g.getChildren() : []).map(function (c) { return c.getClassName && c.getClassName() });
      out[t] = {figli: figli.join(','), n: figli.length};
    });
    return out;`)
  ckVero('i nodi legacy si leggono dal Konva', nodiLegacy && !nodiLegacy.__nokonva, 'Konva.stages non esposto')
  // il nodo si ricorda il nome SALVATO (loadElement lo rimette dopo createPlayer/createDisc): e' cio' che
  // impedisce la migrazione silenziosa, e senza di esso qui sotto non si troverebbe nulla da confrontare
  ckVero('il nodo Konva di player-red esiste (dataElement conservato)', !!(nodiLegacy && nodiLegacy['player-red']), 'nessun nodo')
  ckVero('il nodo Konva di disk-orange esiste (dataElement conservato)', !!(nodiLegacy && nodiLegacy['disk-orange']), 'nessun nodo')
  // Un giocatore e' un Cerchio + il Text del numero; un disco e' un'Ellipse (+ la cupoletta). Il Text
  // NON e' un dettaglio: `createBall` usa Konva.Circle ESATTAMENTE come createPlayer, quindi chiedere
  // solo "e' un Cerchio" resta verde anche se player-red viene mappato su un pallone -- l'ho misurato,
  // il giro legacy-forma diceva 0 rossi con l'asserzione sul solo Cerchio
  ck('player-red si disegna come un giocatore (Cerchio + il Text del numero)',
    nodiLegacy && nodiLegacy['player-red']
      ? (/Circle/.test(nodiLegacy['player-red'].figli) && /Text/.test(nodiLegacy['player-red'].figli)) : false, true)
  ck('disk-orange si disegna come un disco (Ellipse, non il Cerchio di un pallone)',
    nodiLegacy && nodiLegacy['disk-orange']
      ? (/Ellipse/.test(nodiLegacy['disk-orange'].figli) && !/Circle/.test(nodiLegacy['disk-orange'].figli)) : false, true)

  // 4) UN TIPO SCONOSCIUTO: tre affermazioni DIVERSE, perche' sono tre modi diversi di rompere il
  //    disegno di un mister. (a) non deve diventare un nodo disegnato -- un tipo che non sappiamo
  //    dipingere non deve apparire come un contorno a caso; (b) non deve portarsi via quelli buoni;
  //    (c) DEVE RESTARE nel documento. La (c) e' quella costosa: `doLoadElements` fa
  //    `if(newEl) add(newEl)` e `getElements` serializza solo cio' che sta nel layer, quindi il primo
  //    che tocca un disegno con dentro un tipo non riconosciuto LO PERDE per sempre, senza una riga in
  //    console. Misurato su PROD il 3/12/2026: 46 elementi cosi' (arrow* 17, tactic-* 13,
  //    goal-large/small 9, player-green/white/black 4, pole-single 2, ball-yellow 1), lavoro vero di
  //    aprile-giugno 2026 sulle categorie 1/7/8/16. Prima della toppa le asserzioni "resta" e "il badge"
  //    erano ROSSE: e' cosi' che si sa che misurano
  const buoni = (ricaricati || []).slice(0, 3)
  ckVero('ci sono 3 elementi buoni da usare come canarino', buoni.length === 3, `${buoni.length}`)
  const SCONOSCIUTO = { tipo: 'tipo-che-non-esiste', x: 50, y: 50, colore: '#ff0000', size: 1 }
  const conGuasto = await caricaEridividi(buoni.concat([SCONOSCIUTO]))
  // la lettura la si fa UNA volta e la premessa va asserita accanto al verdetto: "0 nodi" ottenuto da
  // una cornice non leggibile e' un verde per assenza, e -2 (SecurityError) o -1 (nessuno stage) sono
  // due numeri diversi da zero, ma direbbero lo stesso "non c'e'" senza misurare niente
  const nodiSconosciuto = await contaNodi('tipo-che-non-esiste')
  ckVero('la cornice della lavagna e\' leggibile (senza questa premessa "0 nodi" non misura niente)',
    nodiSconosciuto >= 0, `contaNodi ha risposto ${nodiSconosciuto}`)
  ck('un tipo sconosciuto NON diventa un nodo sul campo', nodiSconosciuto, 0)
  ck('un tipo sconosciuto non si porta via gli elementi buoni',
    (conGuasto || []).filter(e => e.tipo !== 'tipo-che-non-esiste').length, 3)
  const serbato = (conGuasto || []).filter(e => e.tipo === 'tipo-che-non-esiste')
  ck('ma RESTA nel payload invece di sparire', serbato.length, 1)
  ck('e resta IDENTICO a com\'era arrivato (aprire la pagina non riscrive il DB)',
    JSON.stringify(serbato[0] || null), JSON.stringify(SCONOSCIUTO))
  // Il badge si legge dal DOM della CARD, non dal postMessage: "la lavagna lo sa" non basta, deve
  // comparire a schermo. E il testo deve nominare il tipo e dire QUANTI, perche' un pallino ambra
  // senza parole non dice al mister cosa manca
  const avviso = await badgeNonRiconosciuti()
  ckVero('la card LO DICHIARA con un avviso, non lo nasconde', !!avviso, 'nessun .board-avviso nella card attiva')
  ck('l\'avviso nomina il tipo che non sappiamo dipingere',
    avviso && avviso.indexOf('tipo-che-non-esiste') >= 0 ? 1 : 0, 1)
  ck('e dice QUANTI sono, non solo che ce ne sono',
    avviso && /(^|\D)1(\D|$)/.test(avviso) ? 1 : 0, 1)

  // 4c) IL BADGE DEVE ANCHE SPEGNERSI E RIACCENDERSI. Viene PRIMA del salvataggio, perche' dopo il
  //     click del cono il guardiano (riga ~700: `if(canvasModifiedAt>canvasLoadedAt)return`) RIFIUTA
  //     ogni loadElements successivo: un carico tentato dopo una modifica non e' un carico, e le due
  //     asserzioni sotto sarebbero rosse per colpa del test. Scritto dopo, sarebbe un falso rosso
  const senzaGuasto = await caricaEridividi(buoni)
  ck('caricando un set SENZA l\'elemento sconosciuto sparisce anche dal payload',
    (senzaGuasto || []).filter(e => e.tipo === 'tipo-che-non-esiste').length, 0)
  ck('e l\'avviso della card si SPEGNE', await badgeNonRiconosciuti(), null)
  const diNuovo = await caricaEridividi(buoni.concat([SCONOSCIUTO]))
  ck('e si RIACCENDE se l\'elemento ricompare (non e\' un\'etichetta scritta una volta sola)',
    (diNuovo || []).filter(e => e.tipo === 'tipo-che-non-esiste').length, 1)
  ck('il badge torna a nominarlo',
    (await badgeNonRiconosciuti() || '').indexOf('tipo-che-non-esiste') >= 0 ? 1 : 0, 1)

  // 4b) SOPRAVVIVENZA AL SALVATAGGIO. Il payload letto sopra viene dalla lavagna in memoria: non prova
  //     che arrivi a terra. Qui si modifica DAVVERO (un click con uno strumento: il gesto del mister,
  //     non un postMessage), si lascia partire il debounce da 800 ms e si rilegge dal server con
  //     `leggiDalServer()`, la STESSA lettura della PARTE D -- due letture del server scritte separate
  //     sono due verita' che divergono. L'IDENTITA' dell'esercizio e' `ordine`, non `data-ex-id`:
  //     quest'ultimo e' un id LOCALE della card (`1796296998815_26`), il payload al server manda
  //     `ordine` e il server conia id suoi a ogni salvataggio. Il titolo non si puo' usare perche' il
  //     wrapper asserisce che il giorno di prova non ha esercizi con un titolo
  const cardF = await cardAttiva()
  ckVero('la card attiva e\' quella su cui stiamo caricando (altrimenti la lettura sotto e\' di un\'altra)',
    !!cardF && !!cardF.id, JSON.stringify(cardF))
  if (!await premiStrumento('Cono')) ckVero('Cono e\' cliccabile', false, 'pulsante non trovato')
  const pS = await puntoCampo(0.18, 0.18)
  if (!pS) ckVero('il campo e\' cliccabile', false, 'canvasWrap senza misura')
  else await clickReale(pS.x, pS.y)
  await premiStrumento('Seleziona')
  let esF = null, quantiF = -1
  for (let i = 0; i < 25; i++) {
    await sleep(400)
    const servF = await leggiDalServer()
    const listaF = (servF && servF.esercizi) || []
    quantiF = listaF.length
    esF = listaF.find(e => Number(e.ordine) === 2) || null
    if (esF && Array.isArray(esF.elementi) && esF.elementi.length >= 5) break
  }
  ck('il giorno di prova ha i due esercizi attesi (altrimenti "ordine 2" non e\' il nostro)', quantiF, 2)
  ckVero('l\'esercizio su cui ho caricato esiste sul server', !!esF, 'nessun esercizio con ordine 2')
  const elTerra = (esF && Array.isArray(esF.elementi)) ? esF.elementi : []
  ck('l\'elemento che NON sappiamo dipingere arriva a TERRA (non e\' perso)',
    elTerra.filter(e => e.tipo === 'tipo-che-non-esiste').length, 1)
  ck('e con lui ci sono anche i 3 canarini + il cono appena piazzato', elTerra.length, 5)
  // Il modello Pydantic `EsercizioElemento` (19 campi) e la lista bianca di `saveDataToServer` sono
  // due FILTRI: un valore che non passa da li' arriva a terra `null` e nessuno se ne accorge. Misurato
  // su PROD: tutti i 46 elementi sconosciuti usano solo campi dentro i 19, quindi la toppa non perde
  // nulla -- ma qui si misura, non si assume
  const serbatoTerra = elTerra.filter(e => e.tipo === 'tipo-che-non-esiste')[0] || null
  ck('e a terra porta ancora i SUOI valori (nessun campo azzerato dai due filtri del salvataggio)',
    JSON.stringify(serbatoTerra && { x: serbatoTerra.x, y: serbatoTerra.y, colore: serbatoTerra.colore, size: serbatoTerra.size }),
    JSON.stringify({ x: 50, y: 50, colore: '#ff0000', size: 1 }))
  const giornoF = await leggiDalServer()
  ck('nessun altro esercizio del giorno si e\' preso l\'elemento sconosciuto (lo cerca nel giorno intero)',
    ((giornoF && giornoF.esercizi) || [])
      .reduce((s, e) => s + ((e.elementi || []).filter(x => x.tipo === 'tipo-che-non-esiste').length), 0), 1)

  // 4d) "PULISCI" SVUOTA DAVVERO TUTTO, anche cio' che non si vede. Se il registro degli invisibili
  //     sopravvivesse al Pulisci, il mister azzererebbe il campo, vedrebbe una lavagna bianca e si
  //     ritroverebbe quei tipi nel payload e nel prossimo salvataggio, con il badge acceso sopra un
  //     campo vuoto. STA QUI, in fondo, perche' azzera la lavagna e sporca `canvasModifiedAt`: dopo di
  //     esso il guardiano rifiuta ogni `loadElements` su questa card, e metterlo prima avrebbe reso
  //     rossi i nove controlli sui tipi legacy (misurato al primo run: '0' atteso '5')
  const primaDiPulire = await caricaEridividi(buoni.concat([SCONOSCIUTO]))
  ckVero('c\'e\' un elemento non dipingibile nel disegno prima di premere Pulisci (altrimenti sotto non si misura niente)',
    (primaDiPulire || []).filter(e => e.tipo === 'tipo-che-non-esiste').length, 1)
  const pul = await puntoNellIframe('#clearBtn')
  ckVero('Pulisci esiste ed e\' cliccabile (con un elemento non dipingibile nel disegno)', !!pul, '#clearBtn non trovato o senza misura')
  if (pul) await clickReale(pul.x, pul.y)
  await sleep(900)
  const dopoPul = await leggiElementi()
  ck('Pulisci azzera il payload', (dopoPul || []).length, 0)
  ck('e spegne anche l\'avviso: il registro degli invisibili non gli e\' sopravvissuto',
    await badgeNonRiconosciuti(), null)

  // 5) IL GUARDIANO (riga 640): con modifiche locali pendenti la lavagna DEVE rifiutare il carico.
  //    E' cio' che impedisce al wrapper di cancellare quello che il mister ha appena disegnato; se
  //    qualcuno lo toglie "perche' non serve", qui si vede.
  //    La modifica si crea col gesto del mister: pulsante della palette + click sul campo, perche' e'
  //    `placeElement` (riga 924) a scrivere canvasModifiedAt, che e' ESATTAMENTE la condizione del
  //    guardiano (`canvasModifiedAt > canvasLoadedAt`). Due trappole, entrambe costate un rosso falso:
  //    (a) la toolbar e' un contenitore scorrevole -- senza scrollIntoView il click sul pulsante non va
  //        a segno, currentTool resta 'select', la lavagna resta pulita e il carico viene accettato;
  //    (b) trascinare un oggetto a caso non funziona: le coordinate del campo sono stage pixel con i
  //        margini propri della lavagna, e il primo elemento puo' essere una zona o una freccia, dove
  //        (x,y) non e' un bersaglio. Un click sul fondo del stage invece no, li' `e.target===stage` e
  //        l'oggetto nasce davvero.
  //    Nessun passaggio e' dato per scontato: che il pulsante sia a segno e che la lavagna si dichiari
  //    modificata si misurano, l'uno sul conteggio degli oggetti e l'altro su canvasTs (canvasModifiedAt)
  //    che la lavagna stessa allega a ogni elementsUpdated. Ultimo perche' sporca la lavagna.
  const primaDelClick = await leggiElementi()
  const nPrima = (primaDelClick || []).length
  const tsPrima = await evalJS('window.__lav.ts')
  async function piazzaUnOggetto(fx, fy) {
    const raggiungibile = await evalJS(`(() => { const f = document.querySelector('.esercizio-card.active iframe');
      if (!f || !f.contentDocument) return false; const b = f.contentDocument.querySelector('.tool-btn[title="Pallone"]');
      if (!b) return false; b.scrollIntoView({ inline: 'center', block: 'nearest' });
      const r = b.getBoundingClientRect(); const d = f.contentDocument.documentElement;
      return r.width > 0 && r.height > 0 && r.left >= 0 && r.top >= 0 && r.right <= d.clientWidth && r.bottom <= d.clientHeight })()`)
    if (!raggiungibile) return null
    await sleep(150)
    const btn = await puntoNellIframe('.tool-btn[title="Pallone"]')
    const campo = await puntoCampo(fx, fy)
    if (!btn || !campo) return null
    await clickReale(btn.x, btn.y); await sleep(250)
    await clickReale(campo.x, campo.y); await sleep(500)
    return await leggiElementi()
  }
  // piu' punti di prova: se il primo cade sopra un oggetto gia' presente, li il click non piazza niente
  let dopoIlClick = null, puntiProvati = 0
  for (const [fx, fy] of [[0.5, 0.5], [0.28, 0.72], [0.72, 0.28], [0.5, 0.82]]) {
    puntiProvati++
    const dopo = await piazzaUnOggetto(fx, fy)
    if (Array.isArray(dopo) && dopo.length > nPrima) { dopoIlClick = dopo; break }
  }
  ckVero('un click a schermo ha creato un oggetto (il test ha toccato la lavagna per davvero)',
    !!dopoIlClick, `${puntiProvati} punti provati, oggetti ${nPrima} -> ${dopoIlClick ? dopoIlClick.length : 'nessun aumento'}`)
  const conModifica = dopoIlClick || await leggiElementi()
  const tsDopo = await evalJS('window.__lav.ts')
  ckVero('dopo il click la lavagna si dichiara modificata (canvasTs avanza)',
    tsDopo > tsPrima, `canvasTs ${tsPrima} -> ${tsDopo}`)
  ck('il click ha aggiunto UN oggetto', (conModifica || []).length, nPrima + 1)
  const tentato = await caricaEridividi([{ tipo: 'cone', x: 12, y: 12, colore: '#22c55e' }])
  ck('con modifiche non salvate il caricamento viene RIFIUTATO (non ti cancella il lavoro)',
    Array.isArray(tentato) ? tentato.length : -1, nPrima + 1)

  // ───────────────────────── PARTE F2 ─────────────────────────
  // La copia dell'allenamento COMPLETO di un altro giorno (30/11/2026). Questo e' l'unico posto dove si
  // vede la ragione per cui gli esercizi copiati devono avere id NUOVI: la card e' il `:key` del v-for,
  // e se Vue ne riusa una la sua lavagna resta montata con `canvasModifiedAt > canvasLoadedAt` -- il
  // guardiano (riga 640 della lavagna) RIFIUTA il loadElements e l'allenamento copiato esce VUOTO a
  // schermo senza una riga in console. Nessun test sul sorgente lo vede: qui si misura il vetro.
  // La fonte si semina col POST (il wrapper ripristina l'intera categoria a fine run), perche' "il giorno
  // da cui copiare" deve esistere nel DB PRIMA di premere, e i suoi id non arrivano nemmeno salvati:
  // `save_allenamento` ha una lista bianca che li scarta, quindi l'unica prova degli id e' nel DOM.
  console.log('\n--- F2. copia l\'allenamento completo di un altro giorno ---')

  // La fonte va seminata DOVE il selettore la puo' mostrare. La modale chiede `da = oggi - N mesi` e
  // `a = oggi + 1 mese`: la prima versione di questo giro seminava due giorni dopo il giorno aperto, cioe'
  // nel 2027-02 (il mese di prova, libero per definizione) -- fuori finestra, e la modale giustamente non
  // la mostrava. Non era l'app sbagliata: **un allenamento da cui copiare sta nel PASSATO** ("ripeto la
  // seduta di venerdi'"). Quindi si cerca l'ultimo giorno di allenamento libero entro 45 giorni fa, e li'
  // si semina. I giorni validi si leggono da `categorie/all` (ritorna una lista nuda): `/categorie/{id}`
  // NON esiste, e chiamarlo con `.catch(() => ({}))` darebbe un verde che non misura niente
  const dataFonte = await evalJS(`(async () => {
    const H = {headers: {Authorization: 'Bearer ' + localStorage.getItem('token')}};
    const cats = await (await fetch('/api/categorie/all', H)).json();
    const c = (cats || []).find(function (x) { return String(x.id) === ${JSON.stringify(String(CAT))} });
    if (!c) return {errore: 'categoria ${CAT} non trovata in /categorie/all'};
    const giorni = String(c.giorni || '').split(',').map(function (x) { return parseInt(x, 10) })
      .filter(function (x) { return !isNaN(x) });
    if (!giorni.length) return {errore: 'categoria ${CAT} senza giorni di allenamento impostati'};
    const p = function (n) { return String(n).padStart(2, '0') };
    for (let k = 1; k <= 45; k++) {
      const d = new Date(); d.setDate(d.getDate() - k);
      if (giorni.indexOf(d.getDay()) === -1) continue;
      const iso = d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate());
      let n = 0;
      try { const r = await (await fetch('/api/allenamenti/giorno-by-data/${CAT}/' + iso, H)).json(); n = r && r.esercizi ? r.esercizi.length : 0 }
      catch (e) { n = 0 }
      if (n === 0) return {iso: iso, giorni: giorni, giorniFa: k};
    }
    return {errore: 'nessun giorno di allenamento libero negli ultimi 45 giorni'};
  })()`, { awaitPromise: true })
  ckVero('c\'e\' un giorno di allenamento libero entro la finestra del selettore (dove seminare la fonte)',
    !!(dataFonte && dataFonte.iso), dataFonte && dataFonte.errore)
  const fonteISO = (dataFonte && dataFonte.iso) || ''
  ckVero('la fonte e\' NEL PASSATO e il giorno aperto nel futuro (il gesto reale: copio una seduta gia\' fatta)',
    /^\d{4}-\d{2}-\d{2}$/.test(fonteISO) && fonteISO < dataUsata, `fonte ${fonteISO}, target ${dataUsata}`)
  console.log('       fonte seminata su ' + fonteISO + ' (' + (dataFonte && dataFonte.giorniFa) + ' giorni fa, giorni cat ' + JSON.stringify(dataFonte && dataFonte.giorni) + ')')

  const EL = (tipo, x, y, colore) => ({ tipo, x, y, rotazione: 0, colore, numero: null, size: 26,
    w: null, h: null, scaleX: null, scaleY: null, x1: null, y1: null, x2: null, y2: null, points: null, text: null })
  const ESERCIZI_FONTE = [
    { ordine: 1, titolo: 'Copia Alfa', descrizione: '', focus: 'tecnica', spazio: '', tempo: '',
      campo_con_righe: 'full', elementi: [EL('cone', 20, 30, '#22c55e'), EL('ball', 60, 40, '#f59e0b')] },
    { ordine: 2, titolo: 'Copia Beta', descrizione: '', focus: '', spazio: '', tempo: '',
      campo_con_righe: 'full', elementi: [] },
  ]
  const semina = await evalJS(`(async () => {
    const t = localStorage.getItem('token');
    const r = await fetch('/api/allenamenti/', {method: 'POST',
      headers: {'Content-Type': 'application/json', Authorization: 'Bearer ' + t},
      body: JSON.stringify({categoria_id: ${CAT}, data: ${JSON.stringify(fonteISO)},
                            esercizi: ${JSON.stringify(ESERCIZI_FONTE)}})});
    return {status: r.status, corpo: r.ok ? null : (await r.text()).slice(0, 140)};
  })()`, { awaitPromise: true })
  ck('la fonte di copia e\' stata seminata (POST /allenamenti/)', semina && semina.status, 200)
  if (semina && semina.corpo) console.log('       il POST ha risposto: ' + semina.corpo)

  // prima domanda nuova: l'endpoint che dice QUALI giorni hanno esercizi. E' la sua prima esecuzione
  // in assoluto (fin qui solo py_compile + il blocco estratto in prova_conta_giorni_allenamenti.py)
  const listaApi = await evalJS(`(async () => { const t = localStorage.getItem('token');
    const r = await fetch('/api/allenamenti/giorni-con-esercizi/${CAT}?da=2020-01-01&a=2035-12-31',
      {headers: {Authorization: 'Bearer ' + t}});
    if (!r.ok) return {errore: 'http ' + r.status};
    return await r.json(); })()`, { awaitPromise: true })
  ckVero('GET /allenamenti/giorni-con-esercizi risponde', !!(listaApi && !listaApi.errore && listaApi.giorni),
    JSON.stringify(listaApi && listaApi.errore))
  const voceFonte = listaApi && listaApi.giorni ? listaApi.giorni.find(g => g.data === fonteISO) : null
  ckVero('il giorno seminato e\' nell\'elenco', !!voceFonte,
    'date restituite: ' + JSON.stringify((listaApi && listaApi.giorni || []).map(g => g.data).slice(0, 6)))
  if (voceFonte) {
    ck('la voce dice quanti esercizi ha', voceFonte.n_esercizi, 2)
    ck('la voce dice quanti elementi ha', voceFonte.n_elementi, 2)
    ck('la voce nomina i titoli (il mister sceglie guardando, non provando)', voceFonte.titoli.join(','), 'Copia Alfa,Copia Beta')
  }
  ckVero('totale dice la stessa cosa che dice la lista',
    !!(listaApi && listaApi.totale === (listaApi.giorni || []).length), `${listaApi && listaApi.totale} vs ${(listaApi && listaApi.giorni || []).length}`)

  const idsPrima = await evalJS(`[...document.querySelectorAll('.esercizio-card')].map(c => c.getAttribute('data-ex-id'))`)
  const nPrimaF2 = idsPrima.length
  ckVero('ci sono esercizi da conservare sulla copia (altrimenti "aggiungi" non misura niente)', nPrimaF2 >= 2, `${nPrimaF2} card`)

  // Lo stato del giorno PRIMA della copia, da rimettere a fine giro. «Sostituisci» svuota il giorno e ci
  // lascia solo i due esercizi della fonte: le due asserzioni che il WRAPPER fa dopo il giro (il disegno
  // arrivato nel JSONB, e "il giorno non ha esercizi con un titolo") diventerebbero rosse perche' il test
  // ha cancellato il proprio lavoro — un rosso nel merito giusto, ma che accusa l'app per colpa del test.
  // Si ripristina, e il ripristino e' un'asserzione: "ho eseguito il POST" senza rilettura non e' una prova
  const snapshotF2 = await leggiDalServer()
  const eserciziPrimaF2 = snapshotF2 && Array.isArray(snapshotF2.esercizi) ? snapshotF2.esercizi : null
  const nElementiPrimaF2 = eserciziPrimaF2
    ? eserciziPrimaF2.reduce((s, e) => s + ((e.elementi || []).length), 0) : -1
  ckVero('lo stato del giorno e\' catturato prima della copia (senza di esso il ripristino sotto non misura niente)',
    !!eserciziPrimaF2 && eserciziPrimaF2.length === nPrimaF2 && nElementiPrimaF2 > 0,
    `${eserciziPrimaF2 && eserciziPrimaF2.length} esercizi / ${nElementiPrimaF2} elementi a fronte di ${nPrimaF2} card`)

  // Cosa ha la card PRIMA di toccare qualunque cosa, misurato QUI. Non si riusa `nTot`: quello e' il numero
  // degli STRUMENTI della palette (PARTE C), e a questo punto del giro il giorno ha gli esercizi sintetici
  // della PARTE F -- pretendere 22 elementi qui sarebbe un rosso fisso del test, non dell'app
  ckVero('la card che c\'era prima si apre per misurare cosa ha', await apriCard(0), 'card 0 non trovata')
  const attivaMisura = await cardAttiva()
  ckVero('la card ATTIVA e\' proprio la 0 (un click che non attiva niente leggerebbe l\'iframe di un\'altra)',
    !!attivaMisura && attivaMisura.id === idsPrima[0] && attivaMisura.n === 1,
    `attiva: ${JSON.stringify(attivaMisura)} — attesa id ${idsPrima[0]}`)
  // si legge la lavagna DI QUELLA card, non "quella attiva": se il click non avesse attivato niente,
  // la lettura sull'attiva avrebbe restituito gli elementi di un altro esercizio (plausibile e falso)
  await riascolta(idsPrima[0]); await sleep(900)
  const nTenutiPrima = ((await leggiElementi(idsPrima[0])) || []).length
  ckVero('la card 0 ha elementi da perdere (altrimenti "non ha perso niente" non misura niente)',
    nTenutiPrima > 0, `${nTenutiPrima} elementi`)

  ckVero('il pulsante "Copia da" esiste e si clicca', await clickBtnAzione('Copia da'), 'nessun .btn-action con testo "Copia da"')
  // la data della fonte scritta come la dipinge la pagina: viene dal DOM, non riformattata qui (vedi sotto)
  let dataFonteLeggibile = ''
  const modale = await evalJS(`(function () {
    const m = document.querySelector('.copia-modal'); if (!m) return null;
    const righe = [...m.querySelectorAll('.copia-giorno')].map(function (l) {
      const g = function (s) { const e = l.querySelector(s); return e ? e.innerText : '' };
      // l'iso si prende dal value del radio, NON dal testo della riga: la data a schermo e'
      // formatDate() = "1 febbraio 2027", e confrontarla con il titolo del giorno avrebbe detto
      // "il giorno aperto non c'e'" anche a confronto mai partito (verde per assenza)
      const r = l.querySelector('input[name="copia-giorno"]');
      return { iso: r ? r.value : '', data: g('.copia-giorno-data'), conta: g('.copia-giorno-conta'),
               titoli: g('.copia-giorno-titoli') };
    });
    const sel = m.querySelector('#copia-periodo-select');
    const bot = [...m.querySelectorAll('.save-dialog-actions button')].map(function (b) {
      return { t: b.innerText.trim(), spento: b.disabled } });
    return { righe: righe, opzioni: sel ? [...sel.options].map(o => o.value) : [], bot: bot };
  })()`)
  ckVero('la modale della copia si apre', !!modale, 'nessuna .copia-modal a schermo')
  if (!modale) {
    // diagnostica, non asserzione: "il pulsante c'era e l'ho cliccato" non basta, perche' il click e' a
    // COORDINATE e le coordinate possono essere coperte (la toolbar dei day-actions scorre, e il gemello
    // di questo difetto e' gia' costato due rossi falsi con la palette della lavagna). Qui si legge cosa
    // sta DAVANTI al pulsante nel punto in cui il test ha cliccato
    const diag = await evalJS(`(function () { const b = [...document.querySelectorAll('.day-actions .btn-action')]
        .find(function (y) { return /copia da/i.test(y.innerText) });
      if (!b) return { pulsante: 'non trovato in questo momento' };
      const r = b.getBoundingClientRect(); const cx = Math.round(r.x + r.width / 2), cy = Math.round(r.y + r.height / 2);
      const s = document.elementFromPoint(cx, cy);
      return { testo: b.innerText.trim(), rect: [Math.round(r.x), Math.round(r.y), Math.round(r.width), Math.round(r.height)],
        punto: [cx, cy], viewport: [innerWidth, innerHeight], scroll: [scrollX, scrollY],
        davanti: s ? (s.tagName + '.' + String(s.className).slice(0, 70)) : null,
        overlayAperto: !!document.querySelector('.catalogo-overlay'),
        disabled: !!b.disabled } })()`)
    console.log('       diagnostica click "Copia da": ' + JSON.stringify(diag))
  }
  if (modale) {
    const rigaFonte = modale.righe.find(x => /Copia Alfa/.test(x.titoli))
    ckVero('il giorno seminato e\' offerto a schermo con i suoi titoli', !!rigaFonte,
      'righe: ' + JSON.stringify(modale.righe.map(x => x.iso)))
    if (rigaFonte) {
      ck('la riga dice esercizi ed elementi', rigaFonte.conta.replace(/\s+/g, ' ').trim(), '2 esercizi · 2 elementi')
      // la data COME LA DICE LA PAGINA (formatDate, "3 febbraio 2027"): e' il testo che il confirm deve
      // ripetere. Riformattarla qui con toLocaleDateString avrebbe duplicato la regola del .vue -- se la
      // regola era sbagliata, il test l'avrebbe "confermata" invece di vederla
      dataFonteLeggibile = rigaFonte.data
    }
    // premessa asserita: senza righe "non c'e' il giorno aperto" sarebbe verde per assenza
    ckVero('l\'elenco ha delle righe (altrimenti "non c\'e\' il giorno aperto" non misura niente)',
      modale.righe.length > 0, `${modale.righe.length} righe`)
    ckVero('ogni riga porta la sua data ISO (il paragone sotto esiste davvero)',
      modale.righe.every(x => /^\d{4}-\d{2}-\d{2}$/.test(x.iso)),
      JSON.stringify(modale.righe.map(x => x.iso)))
    // NON c'e' un'asserzione "il giorno aperto non e' nell'elenco", e il perche' va letto: la modale chiede
    // `a = oggi + 1 mese` e il giorno di prova sta in un mese futuro (THOF_LAVAGNA_MESE, 2027-02), quindi
    // quella riga NON puo' comparire nemmeno con il filtro `.filter(g => g.data !== selectedDay.data)`
    // cancellato -- sarebbe un verde per assenza, e il giro negative che la chiedeva rossa sarebbe un falso
    // verde (e' stato scritto, poi tolto). Cio' che esclude il giorno aperto lo misura
    // `prova_copia_allenamenti.cjs` con la manomissione "il giorno aperto resta nell'elenco", che infatti
    // diventa rossa: la guardia e' sul codice, e qui non c'e' vetro su cui misurarla
    ck('i due pulsanti di conferma sono spenti finche\' non scegli',
      modale.bot.filter(b => /Aggiungi|Sostituisci/.test(b.t) && !b.spento).length, 0)
    ck('il selettore del periodo offre le tre finestre', modale.opzioni.join(','), '1,4,12')
  }

  async function scegliGiornoInModale(conTesto) {
    const p = await evalJS(`(function () { const l = [...document.querySelectorAll('.copia-giorno')]
        .find(function (l) { return l.innerText.indexOf(${JSON.stringify(conTesto)}) !== -1 });
      if (!l) return null; l.scrollIntoView({block: 'center'});
      const r = l.getBoundingClientRect();
      return {x: Math.round(r.x + r.width / 2), y: Math.round(r.y + r.height / 2)} })()`)
    if (!p) return false
    await clickReale(p.x, p.y); await sleep(400)
    return true
  }
  async function premiInModale(testo) {
    const p = await evalJS(`(function () { const b = [...document.querySelectorAll('.copia-modal .save-dialog-actions button')]
        .find(function (b) { return new RegExp(${JSON.stringify(testo)}, 'i').test(b.innerText) });
      if (!b || b.disabled) return null; const r = b.getBoundingClientRect();
      return {x: Math.round(r.x + r.width / 2), y: Math.round(r.y + r.height / 2)} })()`)
    if (!p) return false
    await clickReale(p.x, p.y); await sleep(2000)
    return true
  }
  function statoCard() {
    return evalJS(`(function () { return {
      n: document.querySelectorAll('.esercizio-card').length,
      ids: [...document.querySelectorAll('.esercizio-card')].map(c => c.getAttribute('data-ex-id')),
      titoli: [...document.querySelectorAll('.esercizio-card .esercizio-titolo')].map(i => i.value)
    } })()`)
  }

  ckVero('il giorno da cui copiare si seleziona', await scegliGiornoInModale('Copia Alfa'), 'riga non trovata o non cliccabile')
  const botDopo = await evalJS(`[...document.querySelectorAll('.copia-modal .save-dialog-actions button')]
    .map(b => ({t: b.innerText.trim(), spento: b.disabled}))`)
  ck('dopo la scelta i due pulsanti si accendono',
    (botDopo || []).filter(b => /Aggiungi|Sostituisci/.test(b.t) && !b.spento).length, 2)

  ckVero('«Aggiungi» e\' premuto', await premiInModale('Aggiungi'), 'pulsante assente o ancora spento')
  const dopoAgg = await statoCard()
  ck('«Aggiungi» lascia il giorno e accoda i due esercizi', dopoAgg.n, nPrimaF2 + 2)
  ck('nessuna card condivide l\'id (e\' la :key del v-for)', new Set(dopoAgg.ids).size, nPrimaF2 + 2)
  ck('i due arrivati hanno id NUOVI col prefisso della copia',
    dopoAgg.ids.slice(nPrimaF2).filter(i => /^copia_/.test(i)).length, 2)
  ck('i due che c\'erano restano gli STESSI oggetti (le lavagne montate non si clonano)',
    JSON.stringify(dopoAgg.ids.slice(0, nPrimaF2)), JSON.stringify(idsPrima))
  ck('i titoli copiati sono in coda e nell\'ordine della fonte',
    dopoAgg.titoli.slice(nPrimaF2).join(','), 'Copia Alfa,Copia Beta')

  let srvAgg = null
  for (let i = 0; i < 30; i++) {
    srvAgg = await leggiDalServer()
    if (srvAgg && srvAgg.esercizi && srvAgg.esercizi.length === nPrimaF2 + 2) break
    await sleep(400)
  }
  ck('il server ha la lista lunga come lo schermo (la copia salva subito, non col debounce)',
    srvAgg && srvAgg.esercizi ? srvAgg.esercizi.length : -1, nPrimaF2 + 2)
  const alfaServer = srvAgg && srvAgg.esercizi ? srvAgg.esercizi.find(e => e.titolo === 'Copia Alfa') : null
  ckVero('l\'esercizio copiato porta con se gli elementi',
    alfaServer && alfaServer.elementi ? alfaServer.elementi.length : -1, 2)

  async function apriCardPerTitolo(titolo) {
    const p = await evalJS(`(function () { const cs = [...document.querySelectorAll('.esercizio-card')];
      const c = cs.find(function (c) { const i = c.querySelector('.esercizio-titolo'); return i && i.value === ${JSON.stringify(titolo)} });
      if (!c) return null; c.scrollIntoView({block: 'center'});
      const r = c.getBoundingClientRect();
      return {x: Math.round(r.x + r.width / 2), y: Math.round(r.y + 24)} })()`)
    if (!p) return false
    await clickReale(p.x, p.y); await sleep(1600)
    return true
  }
  ckVero('la card copiata si apre', await apriCardPerTitolo('Copia Alfa'), 'card "Copia Alfa" non trovata')
  const idAlfa = await evalJS(`(() => { const c = [...document.querySelectorAll('.esercizio-card')]
      .find(x => { const i = x.querySelector('.esercizio-titolo'); return i && i.value === 'Copia Alfa' });
      return c ? c.getAttribute('data-ex-id') : null })()`)
  const attivaCopia = await cardAttiva()
  ckVero('la card ATTIVA e\' quella copiata (altrimenti "dipinge 2 elementi" e\' letto su un\'altra lavagna)',
    !!attivaCopia && attivaCopia.id === idAlfa && attivaCopia.n === 1,
    `attiva: ${JSON.stringify(attivaCopia)} — attesa id ${idAlfa}`)
  await riascolta(idAlfa); await sleep(900)
  const dipintiCopia = await leggiElementi(idAlfa)
  // LA prova regina: se gli id copiati fossero quelli della fonte, Vue riuserebbe una card e la sua
  // lavagna resterebbe montata con canvasModifiedAt > canvasLoadedAt -> il guardiano (riga 640 della
  // lavagna) RIFIUTA il loadElements. L'allenamento copiato uscirebbe VUOTO a schermo, senza una riga in
  // console e senza nessun errore: nessun controllo sul sorgente lo vede, solo questo
  ck('la lavagna della card COPIATA dipinge davvero i suoi 2 elementi (id nuovi, il guardiano non rifiuta il carico)',
    (dipintiCopia || []).length, 2)
  ck('e sono i tipi giusti, non due contenitori vuoti',
    [...new Set((dipintiCopia || []).map(e => e.tipo))].sort().join(','), 'ball,cone')
  const fuoriCopia = (dipintiCopia || []).filter(e => !Number.isFinite(e.x) || e.x < 0 || e.x > 100 || !Number.isFinite(e.y) || e.y < 0 || e.y > 100)
  ck('gli elementi copiati arrivano in campo (coordinate, non oggetti svuotati)', fuoriCopia.length, 0)

  // il verso opposto: in «Aggiungi» gli esercizi che c'erano già NON vanno toccati, e la loro lavagna ha
  // lo stato dentro. Clonarli (sembrerebbe piu' "pulito") fa ripartire il watch a vuoto
  ckVero('la card che c\'era prima si riapre', await apriCard(0), 'card 0 non trovata')
  const attivaTenuta = await cardAttiva()
  ckVero('la card ATTIVA e\' di nuovo quella che c\'era prima (stessa guardia della lettura sopra)',
    !!attivaTenuta && attivaTenuta.id === idsPrima[0] && attivaTenuta.n === 1,
    `attiva: ${JSON.stringify(attivaTenuta)} — attesa id ${idsPrima[0]}`)
  await riascolta(idsPrima[0]); await sleep(900)
  const dipintiTenuti = await leggiElementi(idsPrima[0])
  ck('la lavagna dell\'esercizio che c\'era prima non ha perso niente', (dipintiTenuti || []).length, nTenutiPrima)

  // ── «Sostituisci»: l'unico pulsante della pagina che cancella lavoro salvato ──
  ckVero('si riapre la modale per il secondo giro', await clickBtnAzione('Copia da'), 'pulsante Copia da non trovato')
  ckVero('il giorno si riseleziona', await scegliGiornoInModale('Copia Alfa'), 'riga non trovata')
  ckVero('«Sostituisci» e\' premuto', await premiInModale('Sostituisci'), 'pulsante assente o ancora spento')
  // La conferma non e' piu' un dialogo nativo (sarebbe auto-accettato dal gestore CDP qui sotto,
  // che resta per la lavagna nell'iframe): e' la modale condivisa dell'app, il testo si legge nel
  // DOM e si conferma col bottone pericoloso.
  const testoConferma = await evalJS(`(function () {
    const m = document.querySelector('.conferma-backdrop')
    if (!m) return ''
    return (m.querySelector('.conferma-titolo')?.innerText || '') + ' ' + (m.querySelector('.conferma-messaggio')?.innerText || '')
  })()`)
  ckVero('la modale di conferma si apre (senza, le asserzioni sotto non misurerebbero niente)', testoConferma !== '', 'modale assente: il click non ha prodotto la conferma')
  // "sicuro?" non ferma nessuno: il confirm deve NOMINARE quanti e quali, perche' e' l'unica difesa prima
  // di perdere una seduta intera
  ckVero('il confirm NOMINA quanti esercizi vengono eliminati',
    new RegExp('ELIMINATI ' + (nPrimaF2 + 2) + ' ').test(testoConferma), `testo: '${testoConferma}'`)
  ckVero('e nomina i titoli di cio\' che sta per essere cancellato', /Copia Alfa|Copia Beta/.test(testoConferma),
    `testo: '${testoConferma}'`)
  ckVero('il confirm nomina il giorno da cui arriva la fonte, con la data che mostra la pagina',
    !!dataFonteLeggibile && testoConferma.indexOf(dataFonteLeggibile) !== -1,
    `testo: '${testoConferma}' — la pagina mostra la fonte come '${dataFonteLeggibile}'`)
  await evalJS(`(function () { const b = document.querySelector('.conferma-backdrop .conferma-btn--pericolo'); if (b) b.click(); return !!b })()`)
  await sleep(1800)
  const dopoSost = await statoCard()
  ck('«Sostituisci» lascia solo i due della fonte', dopoSost.n, 2)
  ck('nessuno ha un id di quelli eliminati', dopoSost.ids.filter(i => idsPrima.includes(i)).length, 0)
  ck('tutti e due gli id sono nuovi', dopoSost.ids.filter(i => /^copia_/.test(i)).length, 2)
  ck('e nessuno condivide l\'id', new Set(dopoSost.ids).size, 2)
  let srvSost = null
  for (let i = 0; i < 30; i++) {
    srvSost = await leggiDalServer()
    if (srvSost && srvSost.esercizi && srvSost.esercizi.length === 2) break
    await sleep(400)
  }
  ck('a terra restano solo i due esercizi della fonte (il DELETE e\' arrivato, non solo lo schermo)',
    srvSost && srvSost.esercizi ? srvSost.esercizi.length : -1, 2)
  ck('nessun esercizio di prima e\' sopravvissuto a terra',
    srvSost && srvSost.esercizi ? srvSost.esercizi.filter(e => !/^Copia /.test(e.titolo || '')).length : -1, 0)

  // la modale non deve restare aperta sul nulla dopo una conferma, e cambiare giorno la chiude
  ck('dopo la conferma la modale e\' chiusa', await evalJS(`!!document.querySelector('.copia-modal')`), false)

  // ── rimetti il giorno come stava ──
  // «Sostituisci» ha cancellato il lavoro che il test stesso aveva disegnato (22 strumenti + gli esercizi
  // sintetici), e il WRAPPER, subito dopo, misura due cose su quel giorno: che gli elementi siano arrivati
  // nel JSONB e che nessun esercizio abbia un titolo. Lasciandoli a '2' e 'Copia Alfa/Beta' quelle due
  // asserzioni diventano rosse per colpa del test — ed e' esattamente il rumore sotto cui un difetto vero
  // si nasconde. Il ripristino passa dalla STESSA API della pagina (POST /allenamenti/), e vale come
  // asserzione perche' "ho eseguito il POST" senza rilettura non e' una prova
  if (eserciziPrimaF2) {
    const rip = await evalJS(`(async () => {
      const t = localStorage.getItem('token');
      const r = await fetch('/api/allenamenti/', {method: 'POST',
        headers: {'Content-Type': 'application/json', Authorization: 'Bearer ' + t},
        body: JSON.stringify({categoria_id: ${CAT}, data: ${JSON.stringify(dataUsata)},
                              esercizi: ${JSON.stringify(eserciziPrimaF2)}})});
      return {status: r.status, corpo: r.ok ? null : (await r.text()).slice(0, 140)};
    })()`, { awaitPromise: true })
    ck('il giorno e\' stato ripristinato con il POST (il giro non lascia il proprio lavoro cancellato)',
      rip && rip.status, 200)
    if (rip && rip.corpo) console.log('       il POST di ripristino ha risposto: ' + rip.corpo)
    let srvRip = null
    for (let i = 0; i < 30; i++) {
      srvRip = await leggiDalServer()
      if (srvRip && srvRip.esercizi && srvRip.esercizi.length === eserciziPrimaF2.length) break
      await sleep(400)
    }
    ck('rilettura dal server: gli esercizi di prima sono di nuovo a terra',
      srvRip && srvRip.esercizi ? srvRip.esercizi.length : -1, eserciziPrimaF2.length)
    const elRip = srvRip && srvRip.esercizi
      ? srvRip.esercizi.reduce((s, e) => s + ((e.elementi || []).length), 0) : -1
    ck('e con loro sono tornati anche gli elementi disegnati (e\' il numero che va a misurare il wrapper)',
      elRip, nElementiPrimaF2)
    ck('nessun esercizio della fonte e\' rimasto sul giorno',
      srvRip && srvRip.esercizi ? srvRip.esercizi.filter(e => /^Copia /.test(e.titolo || '')).length : -1, 0)
  } else {
    // lo snapshot mancava: il ripristino NON puo' avvenire, e le due asserzioni del wrapper saranno rosse
    // per una ragione che qui e' scritta. Meglio un rosso nominato che un verde che non ha rimesso niente
    ckVero('lo snapshot del giorno esisteva (senza di esso il ripristino non puo\' avvenire)', false,
      'GET giorno-by-data non ha restituito una lista di esercizi')
  }

  // ───────────────────────── PARTE G ─────────────────────────
  const puliti = erroriConsole.filter(e => !/favicon|DevTools|Vue devtools|WebSocket|Failed to load resource|Download the Vue/i.test(e))
  ck('nessun errore in console durante tutto il giro', puliti.length, 0)
  if (puliti.length) console.log('       errori in console: ' + puliti.slice(0, 4).join(' | '))

  const pass = risultati.filter(r => r.ok).length
  const fail = risultati.filter(r => !r.ok).length
  console.log('\n  ' + pass + ' passati, ' + fail + ' falliti, ' + puliti.length + ' errori in console')
  await send('Browser.close').catch(() => {})
  chrome.kill('SIGKILL')
  process.exit(fail ? 1 : 0)
})().catch(e => {
  console.log('  0 passati, 1 falliti (eccezione): ' + (e && e.message ? e.message : e))
  process.exit(1)
})
