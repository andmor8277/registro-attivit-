// ── SchedaGiocatore: campi sovrapposti sul telefono + modifiche perse ───────────────────
// Nasce da due lamentele del titolare del 2026-12-03 sulla stessa pagina:
//   1. «quando apro modifica alcuni campi si sovrappongono e diventano illeggibili»
//   2. la DATA USCITA di una ragazza trasferita messa e mai salvata: «Fine Modifica» (la matita
//      in testata) NON salva, esce dalla modifica e basta, e non dice niente. Misurato: zero PUT
//      su /persone/ in 6 ore, campo ancora NULL nel DB.
// Sono due classi di difetto che nessun altro arnese vede: il build Vite e' verde, il template e'
// risolto, i dati sono giusti. A 390px la colonna destra era larga 182px, la label 140 e l'input
// 30px: testo sopra testo.
//
// DUE misure perche' sono due difetti distinti, e una terza guardia contro i falsi verdi:
//   USCITA  un elemento esce dal bordo della propria riga (e finisce sopra quella accanto)
//   STRETTI un input sotto i 70px: "non sovrapposto" non basta, un campo da 30px e' inutilizzabile
//   CONTROFATTUALE rimette il CSS di PRIMA della toppa e chiede che i problemi TORNANO. Un arnese
//     che dice "0 problemi" senza saper vedere il difetto quando c'e' non sta misurando niente.
//
// Il contenimento NON e' sovrapposizione: si decide per DISCENDENZA DOM, non geometrica. Con il
// confronto dei rettangoli ogni riga risultava rotta (div.field-val x input, div.cf-wrap x button)
// e una misura che sul pristino dice "rotto" e' rumore, e' il posto dove un buco vero si nasconde.
//
// Uso: node ui_scheda_css.cjs <utente> <password> [id_persona]
//   THOF_UI_BASE    default http://192.168.178.133:3000
//   THOF_UI_WIDTHS  default 390,360 (i telefoni su cui il difetto e' stato visto)
'use strict'
const { spawn } = require('child_process')
const fs = require('fs')

const BASE = process.env.THOF_UI_BASE || 'http://192.168.178.133:3000'
const [,, UTENTE, PASS, ID_PERSONA_ARG] = process.argv
const CHROME = process.env.CHROME || '/usr/bin/google-chrome-stable'
const PORT = Number(process.env.THOF_UI_PORT || '9251')
const OUT = process.env.THOF_UI_OUT || '/tmp/opencode/ui-scheda'
// Due larghezze perche' il difetto e' responsivo: a 768px (tablet) non c'e', a 390px (telefono)
// si`. Misurare a una sola larghezza o non vede il difetto o ne inventa uno.
const LARGHEZZE = (process.env.THOF_UI_WIDTHS || '390,360').split(',').map(Number)
const MIN_INPUT = 70

if (!UTENTE || !PASS) {
  console.log('  uso: node ui_scheda_css.cjs <utente> <password> [id_persona]')
  process.exit(2)
}
fs.mkdirSync(OUT, { recursive: true })

let pass = 0, fail = 0
function ck(nome, reale, atteso) {
  const ok = String(reale) === String(atteso)
  if (ok) { pass++; console.log('  ok   ' + nome) }
  else { fail++; console.log('  FAIL ' + nome + " -> '" + reale + "' (atteso '" + atteso + "')") }
}
function ckVero(nome, condizione, dettaglio) {
  if (condizione) { pass++; console.log('  ok   ' + nome) }
  else { fail++; console.log('  FAIL ' + nome + (dettaglio ? ' -> ' + dettaglio : '')) }
  return condizione
}

let ws, nextId = 1
const pending = new Map()
const send = (method, params) => new Promise((res, rej) => {
  const id = nextId++
  pending.set(id, { res, rej })
  ws.send(JSON.stringify({ id, method, params: params || {} }))
  // Una chiamata CDP che non risponde deve dire QUALE, non appendere lo script nel vuoto.
  setTimeout(() => {
    if (pending.has(id)) { pending.delete(id); rej(new Error('CDP ' + method + ' senza risposta in 30s')) }
  }, 30000)
})
const sleep = ms => new Promise(r => setTimeout(r, ms))
async function evalJS(expression, awaitPromise) {
  const r = await send('Runtime.evaluate', { expression, awaitPromise: !!awaitPromise, returnByValue: true })
  if (r.exceptionDetails) throw new Error('ECCEZIONE: ' + (r.exceptionDetails.exception?.description || r.exceptionDetails.text))
  return r.result.value
}
async function goto(url) {
  await send('Page.navigate', { url })
  await sleep(1600)
}

// I dialoghi nativi (window.confirm) NON si leggono dal DOM: arrivano solo come evento CDP.
// Senza questo le asserzioni "il prompt non compare" sono VERDI PER ASSENZA: "non c'e' il prompt"
// e "il prompt non e' mai arrivato perche' non stavo ascoltando" sono lo stesso stato.
let dialoghi = []
let accettaProssimoDialogo = true
let inAscoltoDialoghi = false

;(async () => {
  const profilo = OUT + '/profile'
  fs.rmSync(profilo, { recursive: true, force: true })
  const logChrome = fs.openSync(OUT + '/chrome.log', 'w')
  const chrome = spawn(CHROME, ['--headless=new', '--disable-gpu', '--no-sandbox',
    '--remote-debugging-port=' + PORT, '--user-data-dir=' + profilo,
    '--unsafely-treat-insecure-origin-as-secure=' + BASE,
    '--window-size=' + LARGHEZZE[0] + ',844', 'about:blank'],
    { stdio: ['ignore', logChrome, logChrome] })

  let target = null
  for (let i = 0; i < 40 && !target; i++) {
    await sleep(400)
    try {
      const l = await (await fetch(`http://127.0.0.1:${PORT}/json/list`)).json()
      target = l.find(t => t.type === 'page')
    } catch (e) { /* non ancora su */ }
  }
  if (!target) {
    console.log('  FAIL Chrome non su (vedi ' + OUT + '/chrome.log)')
    chrome.kill('SIGKILL'); process.exit(1)
  }

  // Console ed errori di pagina, e le richieste HTTP. Si raccolgono qui, prima della connessione,
  // perche` il gestore e` uno solo: il WebSocket nativo di Node NON ha `.on()` (e` un EventTarget,
  // non un EventEmitter) e un secondo aggancio con `ws.on('message')` esplode con "ws.on is not a
  // function" — e' il modo in cui un collettore puo` essere muto senza dire perche`.
  // Le richieste si registrano dal lato CDP e non della pagina perche` `window.__req` verrebbe
  // azzerato a ogni navigazione, e questo test naviga sei volte.
  const consolle = []
  const richieste = []
  ws = new WebSocket(target.webSocketDebuggerUrl)
  await new Promise((res, rej) => {
    const t = setTimeout(() => rej(new Error('WebSocket non aperto in 15s')), 15000)
    ws.onopen = () => { clearTimeout(t); res() }
    ws.onerror = e => { clearTimeout(t); rej(new Error('WebSocket error: ' + (e.message || 'sconosciuto'))) }
  })
  ws.onmessage = ev => {
    let msg
    try { msg = JSON.parse(ev.data) } catch (e) { return }
    if (msg.id && pending.has(msg.id)) {
      const { res, rej } = pending.get(msg.id); pending.delete(msg.id)
      if (msg.error) rej(new Error((msg.method || 'cdp') + ': ' + JSON.stringify(msg.error)))
      else res(msg.result)
      return
    }
    if (msg.method === 'Page.javascriptDialogOpening' && inAscoltoDialoghi) {
      dialoghi.push({ tipo: msg.params.type, testo: msg.params.message })
      send('Page.handleJavaScriptDialog', { accept: accettaProssimoDialogo }).catch(() => {})
    }
    // Console ed errori di pagina: il prompt sulle modifiche non salvate chiama console.error se
    // lo snapshot e` illeggibile, e senza collettore quel fallimento sarebbe muto.
    if (msg.method === 'Runtime.consoleAPICalled' && ['error', 'warning'].includes(msg.params.type)) {
      consolle.push((msg.params.args || []).map(a => a.value ?? a.description ?? '').join(' '))
    }
    if (msg.method === 'Runtime.exceptionThrown') {
      consolle.push('eccezione: ' + (msg.params.exceptionDetails?.exception?.description || ''))
    }
    if (msg.method === 'Network.requestWillBeSent') {
      const r = msg.params.request || {}
      richieste.push((r.method || '?') + ' ' + (r.url || ''))
    }
  }

  await send('Page.enable')
  await send('Runtime.enable')
  // Registro le richieste dal lato CDP, non della pagina: `window.__req` verrebbe azzerato a ogni
  // navigazione, e questo test naviga sei volte. Serve per l'asserzione finale: il test NON deve
  // scrivere nulla nel DB, e la stessa raccolta e` la prova che «Fine Modifica» non salva — che e`
  // proprio la premessa su cui nasce questo arnese.
  await send('Network.enable')

  // ── login ────────────────────────────────────────────────────────────────────────────
  await goto(BASE + '/login')
  const login = await evalJS(`(async () => {
    const r = await fetch('/api/auth/token', {method:'POST', headers:{'Content-Type':'application/x-www-form-urlencoded'},
      body: new URLSearchParams({username: ${JSON.stringify(UTENTE)}, password: ${JSON.stringify(PASS)}})})
    if (!r.ok) return {errore: 'token http ' + r.status}
    const j = await r.json()
    const me = await (await fetch('/api/auth/me', {headers:{Authorization:'Bearer ' + j.access_token}})).json()
    localStorage.setItem('token', j.access_token)
    localStorage.setItem('utente_data', JSON.stringify(me))
    localStorage.setItem('thof_last_activity', Date.now().toString())
    if (me.is_admin) localStorage.setItem('is_admin','1')
    return {ok: true, ruolo: me.ruolo, admin: !!me.is_admin}
  })()`, true)
  if (login.errore) {
    console.log('  FAIL login: ' + login.errore)
    chrome.kill('SIGKILL'); process.exit(1)
  }
  // Il campo DATA USCITA lo scrive solo admin/super_admin/segreteria: con un altro ruolo il campo
  // non compare e la PARTE 2 girerebbe a vuoto dicendo verdi che non misurano niente.
  ckVero("il login e' un ruolo che puo' scrivere la data uscita",
    !!(login.admin || login.ruolo === 'segreteria'), 'ruolo=' + login.ruolo + ' admin=' + login.admin)

  // ── quale ragazzo aprire ─────────────────────────────────────────────────────────────
  // Non un id scritto a mano: su DEV cambia, e "la scheda non si apre" sarebbe un rosso del test.
  let idPersona = ID_PERSONA_ARG
  if (!idPersona) {
    const lista = await evalJS(`(async () => {
      const t = localStorage.getItem('token')
      const r = await fetch('/api/persone/?categoria_id=19', {headers:{Authorization:'Bearer ' + t}})
      if (!r.ok) return {errore: 'persone http ' + r.status}
      const j = await r.json()
      return {ids: (Array.isArray(j) ? j : []).map(p => p.id).slice(0, 5)}
    })()`, true)
    if (lista.errore || !lista.ids || !lista.ids.length) {
      console.log('  FAIL nessun ragazzo della categoria 19: ' + (lista.errore || 'lista vuota'))
      chrome.kill('SIGKILL'); process.exit(1)
    }
    idPersona = lista.ids[0]
  }
  console.log('  scheda giocatore: id ' + idPersona + ' su ' + BASE)

  // ── la misura ────────────────────────────────────────────────────────────────────────
  const MISURA = `(() => {
    const righe = [...document.querySelectorAll('.field-row')]
    const problemi = []
    righe.forEach((row, i) => {
      const lab = (row.querySelector('.field-label') || {}).textContent || '(senza label)'
      const rb = row.getBoundingClientRect()
      const els = [...row.querySelectorAll('*')].filter(el => {
        const r = el.getBoundingClientRect()
        return r.width > 0 && r.height > 0
      })
      const boxes = els.map(el => {
        const r = el.getBoundingClientRect()
        // il nodo resta qui dentro e non viene mai restituito: serve solo per la discendenza,
        // restituirlo romperebbe la serializzazione di returnByValue
        return { el, tag: el.tagName.toLowerCase(),
                 cls: (el.className || '').toString().slice(0, 34),
                 txt: (el.textContent || el.value || '').trim().slice(0, 26),
                 x: r.x, y: r.y, w: r.width, h: r.height }
      })
      const esciti = boxes.filter(b => b.x + b.w > rb.right + 1.5 || b.x < rb.left - 1.5)
        .map(b => b.tag + '.' + b.cls + ' "' + b.txt + '" (fine a ' + Math.round(b.x + b.w) +
                              ', riga finisce a ' + Math.round(rb.right) + ')')
      const sovrapp = []
      for (let a = 0; a < boxes.length; a++) for (let c = a + 1; c < boxes.length; c++) {
        const A = boxes[a], B = boxes[c]
        // Un figlio dentro il proprio contenitore si sovrappone SEMPRE: conta la discendenza DOM,
        // non la geometria. Con i rettangoli ogni riga risultava rotta.
        if (A.el.contains(B.el) || B.el.contains(A.el)) continue
        const ix = Math.min(A.x + A.w, B.x + B.w) - Math.max(A.x, B.x)
        const iy = Math.min(A.y + A.h, B.y + B.h) - Math.max(A.y, B.y)
        if (ix > 2 && iy > 2) sovrapp.push(A.tag + '.' + A.cls + ' "' + A.txt + '"  x  ' +
                                          B.tag + '.' + B.cls + ' "' + B.txt + '" (' +
                                          Math.round(ix) + 'x' + Math.round(iy) + 'px)')
      }
      if (esciti.length || sovrapp.length) problemi.push({ i, label: lab.trim().slice(0, 34), esciti, sovrapp })
    })
    const stretti = [...document.querySelectorAll('.field-row input, .field-row select')]
      .map(i => ({ cls: (i.className || '').toString().slice(0, 22), tipo: i.type || '',
                   w: Math.round(i.getBoundingClientRect().width) }))
      .filter(x => x.w < ${MIN_INPUT})
    return { totali: righe.length, larghezza: window.innerWidth, problemi, stretti }
  })()`

  async function misura(titolo) {
    const m = await evalJS(MISURA)
    console.log('\n  === ' + titolo + ': ' + m.totali + ' righe a ' + m.larghezza + 'px, ' +
                m.problemi.length + ' con problemi, ' + m.stretti.length + ' input sotto ' + MIN_INPUT + 'px ===')
    for (const p of m.problemi) {
      console.log('    riga #' + p.i + '  [' + p.label + ']')
      p.esciti.slice(0, 3).forEach(e => console.log('        USCITA   ' + e))
      p.sovrapp.slice(0, 2).forEach(s => console.log('        SPESSO   ' + s))
    }
    if (m.stretti.length) {
      console.log('    input stretti: ' +
        m.stretti.map(s => s.tipo + ' ' + s.cls + '=' + s.w + 'px').join(', '))
    }
    return m
  }

  async function apriSchedaInModifica() {
    await goto(BASE + '/segreteria/scheda/' + idPersona)
    for (let i = 0; i < 30; i++) {
      const n = await evalJS('document.querySelectorAll(".field-row").length')
      if (n > 5) break
      await sleep(500)
    }
    const cliccato = await evalJS(`(() => {
      const b = [...document.querySelectorAll('button')]
        .find(x => /Modifica/.test(x.textContent || '') && !/Fine/.test(x.textContent || ''))
      if (!b) return 'NESSUN PULSANTE Modifica'
      b.click(); return 'ok'
    })()`)
    ckVero("il pulsante Modifica c'e' e si clicca", cliccato === 'ok', cliccato)
    await sleep(1200)
    const n = await evalJS('document.querySelectorAll(".field-row input, .field-row select").length')
    // Premessa asserita: senza input davanti la misura sarebbe presa sulla pagina di lettura, che
    // e' a posto per definizione. Sarebbe un verde che non guarda niente.
    return ckVero('in modifica ci sono input da misurare', Number(n) > 5, 'input=' + n)
  }

  // ══ PARTE 1: i campi che si sovrappongono, alle larghezze del telefono ═══════════════
  for (const L of LARGHEZZE) {
    console.log('\n──────── larghezza ' + L + 'px ────────')
    await send('Emulation.setDeviceMetricsOverride', { width: L, height: 844, deviceScaleFactor: 3, mobile: true })
    if (!(await apriSchedaInModifica())) continue

    const reale = await misura("SERVITO (cosi' com'e')")
    ck('nessuna riga esce dal bordo o si sovrappone', reale.problemi.length, 0)
    ck("nessun input e' troppo stretto per essere usato", reale.stretti.length, 0)

    // Controfattuale: il CSS di PRIMA della toppa, iniettato a caldo. Se i problemi non tornano,
    // i due verdi sopra non hanno misurato niente. `!important` perche' lo stile scoped di Vue
    // scrive selettori con l'attributo data-v e una regola iniettata da fuori perderebbe.
    await evalJS(`(() => {
      const s = document.createElement('style')
      s.textContent = \`
        .field-val { min-width: auto !important; }
        .sheet-input, .sheet-input-small, .sheet-input-num { min-width: auto !important; }
        .grid-anagrafica { grid-template-columns: 50% 50% !important; }
        .field-row-uscita { align-items: stretch !important; }
        .field-row-uscita .field-val { flex-wrap: nowrap !important; align-items: center !important; }
        .field-hint { flex: 0 0 auto !important; min-width: max-content !important; }
      \`
      document.head.appendChild(s)
      return true
    })()`)
    await sleep(600)
    const vecchio = await misura('CONTROFATTUALE (CSS di prima della toppa)')
    ckVero('il controfattuale VEDE il difetto (>= 2 righe rotte)', vecchio.problemi.length >= 2,
      'problemi=' + vecchio.problemi.length)
    ckVero('il controfattuale VEDE gli input impraticabili (>= 1 sotto ' + MIN_INPUT + 'px)',
      vecchio.stretti.length >= 1, 'stretti=' + vecchio.stretti.length)
  }

  // ══ PARTE 2: le modifiche non salvate ════════════════════════════════════════════════
  console.log('\n──────── modifiche non salvate ────────')
  await send('Emulation.setDeviceMetricsOverride',
    { width: LARGHEZZE[0], height: 844, deviceScaleFactor: 3, mobile: true })

  const premiFineModifica = () => evalJS(`(() => {
    const b = [...document.querySelectorAll('button')]
      .find(x => /Fine Modifica/.test(x.textContent || ''))
    if (!b) return 'NESSUN PULSANTE Fine Modifica'
    b.click(); return 'ok'
  })()`)
  const inModifica = () => evalJS(
    'String([...document.querySelectorAll("button")].some(x => /Fine Modifica/.test(x.textContent || "")))')
  const scriviDataUscita = () => evalJS(`(() => {
    const riga = [...document.querySelectorAll('.field-row')]
      .find(r => /DATA USCITA/.test((r.querySelector('.field-label') || {}).textContent || ''))
    if (!riga) return 'riga DATA USCITA non trovata'
    const i = riga.querySelector('input')
    if (!i) return 'input DATA USCITA non trovato (ruolo senza permesso?)'
    i.value = '2026-12-01'
    i.dispatchEvent(new Event('input', {bubbles: true}))
    return 'ok'
  })()`)

  // 2a — nessun allarme falso: entro ed esco senza toccare niente. E` l'asserzione che impedisce
  // al prompt di diventare rumore da saltare, che e' il modo in cui smette di proteggere.
  if (await apriSchedaInModifica()) {
    dialoghi = []; inAscoltoDialoghi = true; accettaProssimoDialogo = true
    ck('il pulsante Fine Modifica si clicca', await premiFineModifica(), 'ok')
    await sleep(800)
    ck('senza modifiche il prompt NON compare (nessun allarme falso)', dialoghi.length, 0)
    ck('e la modifica finisce davvero', await inModifica(), 'false')
  }

  // 2b — c'e' una modifica: il prompt compare, nomina il campo, e se dici "no" non perdi niente
  if (await apriSchedaInModifica()) {
    ck('la DATA USCITA si puo` scrivere', await scriviDataUscita(), 'ok')
    await sleep(400)
    dialoghi = []; inAscoltoDialoghi = true; accettaProssimoDialogo = false
    ck('il pulsante Fine Modifica si clicca', await premiFineModifica(), 'ok')
    await sleep(900)
    ckVero('il prompt compare e NOMINA il campo modificato',
      dialoghi.length === 1 && /DATA USCITA/.test(dialoghi[0].testo || ''),
      dialoghi.length ? 'testo=' + String(dialoghi[0].testo).slice(0, 120) : 'nessun dialogo')
    ck("e se rispondi NO RESTI in modifica (il lavoro non e' perso)", await inModifica(), 'true')

    // ...e se rispondi "si'", esce: il prompt non deve diventare un muro
    dialoghi = []; accettaProssimoDialogo = true
    ck('il secondo Fine Modifica si clicca', await premiFineModifica(), 'ok')
    await sleep(900)
    ck('rispondendo di si la modifica esce', await inModifica(), 'false')
  }

  // 2c — terza porta: cambiare pagina mentre sei in modifica. E` da qui che il titolare ha perso
  // la data il 2026-12-03, e non ha nessun pulsante da premere: senza guardia e' silenzio.
  // Si clicca «Indietro» (fà router.back()/router.push), NON si carica un URL: la guardia di
  // onBeforeRouteLeave vive nel ROUTER, e un Page.navigate e' un documento nuovo dove nessuna
  // guardia puo' scattare. Scritta col navigate sarebbe verde o rossa perche' il test ha scelto il
  // percorso sbagliato, non perche' la difesa manchi.
  if (await apriSchedaInModifica()) {
    ck('la DATA USCITA si puo` scrivere', await scriviDataUscita(), 'ok')
    await sleep(400)
    dialoghi = []; inAscoltoDialoghi = true; accettaProssimoDialogo = false
    const cliccato = await evalJS(`(() => {
      const b = [...document.querySelectorAll('button')].find(x => /Indietro/.test(x.textContent || ''))
      if (!b) return 'NESSUN PULSANTE Indietro'
      b.click(); return 'ok'
    })()`)
    ck('il pulsante Indietro si clicca', cliccato, 'ok')
    await sleep(1500)
    ckVero('cambiare pagina con modifiche chiede il permesso', dialoghi.length >= 1,
      'dialoghi=' + dialoghi.length)
    const dove = await evalJS('location.pathname')
    ck('e dicendo "no" resti sulla scheda', dove, '/segreteria/scheda/' + idPersona)
  }

  // ══ console ═══════════════════════════════════════════════════════════════════════════
  // ══ il test non scrive niente ═════════════════════════════════════════════════════════
  // Due asserzioni in una: (a) l'arnese non tocca il DB, quindi si puo' rilanciare quante volte
  // vuole; (b) «Fine Modifica» NON salva, che e` la premessa su cui questo test esiste. Se un
  // giorno qualcuno lo facesse salvare, questa riga si accenderebbe e il prompt andrebbe ripensato
  // (perche' a quel punto "esci senza salvare" salverebbe davvero).
  const scritture = richieste.filter(r => /^(PUT|PATCH|POST|DELETE) /.test(r) && /\/persone\//.test(r))
  ckVero('nessuna scrittura su /persone/ (il test non tocca il DB, e Fine Modifica non salva)',
    scritture.length === 0, scritture.slice(0, 3).join(' | '))

  const rumori = consolle.filter(t => !/favicon|fonts\.gstatic|Download the Vue/i.test(t))
  ckVero("la console della pagina e' vuota", rumori.length === 0, rumori.slice(0, 3).join(' | '))

  const shot = await send('Page.captureScreenshot', { format: 'png' })
  fs.writeFileSync(OUT + '/scheda.png', Buffer.from(shot.data, 'base64'))

  console.log('\n  ' + pass + ' passati, ' + fail + ' falliti — ui_scheda_css')
  console.log('  screenshot: ' + OUT + '/scheda.png')

  await send('Browser.close').catch(() => {})
  chrome.kill('SIGKILL')
  // Senza process.exit il WebSocket tiene vivo l'event loop e il wrapper resta appeso (gia'
  // registrato per gli altri arnesi CDP: il verdetto non arriva mai).
  process.exit(fail ? 1 : 0)
})().catch(e => {
  console.log('  FAIL ' + e.message)
  console.log('\n  ' + pass + ' passati, ' + (fail + 1) + ' falliti — ui_scheda_css')
  try { ws && ws.close() } catch (x) {}
  process.exit(1)
})
