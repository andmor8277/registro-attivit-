// Verifica UI della pagina Schede Valutative (Valutazioni.vue): colonna Giocatore FISSA durante lo
// scroll (sticky su entrambi gli assi), filtro per gruppi, export PDF e JPEG.
//
// Perche' esiste: sono tre cose che il build non dice e nessun test API vede. Lo sticky e' CSS: una
// regola persa in un refactoring non rompe nessun build, e "position: sticky" scritto ma coperto da
// un background trasparente si vede solo scorrendo davvero. Il filtro e' client-side: le opzioni
// possono essere giuste e il conteggio sbagliato, o il change non piu' agganciato. L'export e' un
// documento che parte in chat: un pulsante che sembra funzionare e sforna un PDF senza i giocatori
// (o con TUTTI i giocatori mentre a schermo c'era un filtro) e' il plausibile e falso di questa
// pagina. Quindi qui si scarica DAVVERO il PDF e se ne legge il testo, come fa ui_tornei.cjs.
//
// I dati sono quelli reali di DEV (cat 19, le persone e i gruppi che ci sono): il test NON scrive
// numeri a mano, legge gruppi/persone/categoria/societa' dalle API e costruisce le attese. Il gruppo
// di prova si sceglie da solo: fra quelli con nome semplice (il nome finisce nell'avviso del PDF e
// nel nome file, e un carattere speciale renderebbe il confronto pdftotext fragile) il piu' popolato.
//
// NON scrive nel DB: non tocca nessun rating-btn, e il wrapper verifica i conteggi di `valutazioni`
// prima e dopo. Si lancia dal wrapper verifica_ui_valutazioni.sh (vuole Chrome e pdftotext).

const fs = require('fs')
const { execFileSync, spawn } = require('child_process')

const PW = process.argv[2]
const UTENTE = process.argv[3] || 'demo_tornei'
const CAT = parseInt(process.argv[4] || '19', 10)
const BASE = process.env.THOF_UI_BASE || 'http://192.168.178.133:3000'
const OUT = process.env.THOF_UI_OUT || '/tmp/opencode/ui-valutazioni'
const PORT = 9333

const risultati = []
function ck(nome, reale, atteso) {
  const ok = String(reale) === String(atteso)
  risultati.push({ nome, ok, reale, atteso })
  console.log(`  ${ok ? 'ok  ' : 'FAIL'} ${nome}${ok ? '' : ` -> '${reale}' (atteso '${atteso}')`}`)
}
function ckmin(nome, reale, minimo) {
  const ok = Number(reale) >= Number(minimo)
  risultati.push({ nome, ok, reale, atteso: `>= ${minimo}` })
  console.log(`  ${ok ? 'ok  ' : 'FAIL'} ${nome}${ok ? ` (${reale} >= ${minimo})` : ` -> '${reale}' (atteso >= ${minimo})`}`)
}
const sleep = ms => new Promise(r => setTimeout(r, ms))

let ws, nextId = 1
let chrome = null
const pending = new Map()
const erroriConsole = []
const dialoghi = []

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

async function goto(url) { await send('Page.navigate', { url }); await sleep(1500) }

// Click VERO dalla pipeline input: el.click() non e' un gesto utente per Chrome, e senza gesto reale
// il download viene bloccato in silenzio (nessun errore in console, nessun file)
async function clickReale(espressione) {
  const box = await evalJS(`(() => { const el = (${espressione}); if (!el) return null;
    const r = el.getBoundingClientRect(); if (!r.width || !r.height) return null;
    return {x: Math.round(r.x + r.width/2), y: Math.round(r.y + r.height/2)} })()`)
  if (!box) throw new Error('elemento non trovato o non visibile per il click: ' + espressione)
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: box.x, y: box.y })
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x: box.x, y: box.y, button: 'left', clickCount: 1 })
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: box.x, y: box.y, button: 'left', clickCount: 1 })
  await sleep(350)
}

// Il nome del file lo DECIDE L'APP: si svuota la cartella, si clicca, si aspetta UN file con
// l'estensione chiesta. E' anche l'unico modo di misurare il nome che l'app ha scelto
async function scarica(etichetta, estensione, espressioneElemento) {
  const DL = `${OUT}/download`
  fs.mkdirSync(DL, { recursive: true })
  for (const f of fs.readdirSync(DL)) fs.rmSync(`${DL}/${f}`, { recursive: true, force: true })
  try {
    await clickReale(espressioneElemento)
  } catch (e) {
    console.log(`   click non arrivato a segno per ${etichetta}: ${e.message}`)
    return null
  }
  for (let i = 0; i < 120; i++) {
    const trovati = fs.readdirSync(DL).filter(f => f.toLowerCase().endsWith(estensione))
    if (trovati.length) {
      const percorso = `${DL}/${trovati[0]}`
      for (let k = 0; k < 40 && fs.statSync(percorso).size <= 500; k++) await sleep(250)
      await sleep(400)
      const cartella = `${OUT}/${estensione === '.pdf' ? 'pdfs' : 'jpegs'}`
      fs.mkdirSync(cartella, { recursive: true })
      const copia = `${cartella}/${etichetta}--${trovati[0]}`
      fs.copyFileSync(percorso, copia)
      return { nome: trovati[0], percorso, copia, byte: fs.statSync(percorso).size }
    }
    await sleep(250)
  }
  console.log(`   perche' nessun ${estensione} per ${etichetta}:`,
              '| dialoghi:', dialoghi.slice(-2).join(' // ') || '(nessuno)',
              '| console:', erroriConsole.filter(e => !/favicon|DevTools|Vue devtools/i.test(e)).slice(-3).join(' // ') || 'pulita')
  return null
}

// Il testo del PDF, APPPIATTITO: pdftotext -layout spezza le frasi lunghe e interlaccia le celle,
// quindi le asserzioni vanno fatte su testo a spazi singoli e senza pretendere contiguita'
function testoPdf(percorso) {
  return execFileSync('pdftotext', ['-layout', percorso, '-'],
                      { encoding: 'utf8', maxBuffer: 20 * 1024 * 1024 })
}
// E il testo in FLUSSO (senza -layout): le celle strette (skill a 16.8mm) spezzano le parole della
// testata su due righe DENTRO la cella, e con -layout le due meta' finiscono su righe diverse del
// foglio interlacciate alle altre colonne. Nel flusso le meta' di una cella sono consecutive
function testoPdfFlusso(percorso) {
  return execFileSync('pdftotext', [percorso, '-'],
                      { encoding: 'utf8', maxBuffer: 20 * 1024 * 1024 })
}
const piatto = s => String(s || '').replace(/\s+/g, ' ').trim()
// Compresso E senza accenti: la label e' "Velocita'" e pdftotext estrae l'accento, cercare
// "VELOCITA" senza normalizzare direbbe falso su una colonna perfettamente presente
const compresso = s => String(s || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '')
  .replace(/\s+/g, '').toUpperCase()

// La geometria del PDF, letta dai MediaBox: l'aspect atteso della sua immagine e' somma delle
// altezze / larghezza massima, indipendente dalla scala (stessa misura di ui_export_jpeg.cjs)
function geometriaPdf(percorso) {
  const s = fs.readFileSync(percorso).toString('latin1')
  const box = [...s.matchAll(/\/MediaBox\s*\[\s*0\s+0\s+([\d.]+)\s+([\d.]+)\s*\]/g)]
    .map(m => ({ w: parseFloat(m[1]), h: parseFloat(m[2]) }))
  const pagine = (s.match(/\/Type\s*\/Page(?![s])/g) || []).length
  const sommaAltezze = box.reduce((a, x) => a + x.h, 0)
  const larghezzaMax = box.length ? Math.max(...box.map(x => x.w)) : 0
  return { pagine, aspectAtteso: larghezzaMax ? sommaAltezze / larghezzaMax : 0 }
}
const pulito = s => String(s || '').replace(/[^\w]+/g, '_').replace(/^_+|_+$/g, '')

// La JPEG si decodifica CON IL DECODER DEL BROWSER: un file corrotto o troncato non passa
const DECODA = `async function(b64) {
  const img = new Image(); img.src = 'data:image/jpeg;base64,' + b64
  try { await img.decode() } catch (e) { return { ok: false, perche: String(e) } }
  return { ok: true, w: img.naturalWidth, h: img.naturalHeight }
}`

;(async () => {
  if (!PW) {
    console.log('  FAIL prerequisito: nessuna password in argomento, senza login non misura niente')
    console.log('  0 passati, 1 falliti (prerequisiti)')
    process.exit(1)
  }
  fs.rmSync(`${OUT}/profile`, { recursive: true, force: true })
  fs.mkdirSync(OUT, { recursive: true })
  chrome = spawn(process.env.CHROME || '/usr/bin/google-chrome-stable', [
    '--headless=new', `--remote-debugging-port=${PORT}`, '--no-sandbox', '--disable-gpu',
    '--disable-dev-shm-usage', '--hide-scrollbars', `--user-data-dir=${OUT}/profile`,
    '--window-size=1180,1600',
    '--allow-running-insecure-content', '--test-type', '--safebrowsing-disable-download-protection',
    `--unsafely-treat-insecure-origin-as-secure=${BASE}`,
    '--disable-features=InsecureDownloadWarnings,DownloadBubble,DownloadBubbleV2',
    'about:blank'
  ], { stdio: 'ignore' })
  // Senza SIGKILL il processo node resta appeso dopo l'ultimo verde: e' gia' costato un wrapper
  // bloccato a meta' della ripulitura dei dati di prova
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
  if (!target) throw new Error('Chrome non risponde sul porto ' + PORT)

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
      if (m.method === 'Page.javascriptDialogOpening') {
        dialoghi.push(m.params.message)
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

  const DL = `${OUT}/download`
  await send('Page.setDownloadBehavior', { behavior: 'allow', downloadPath: DL })
  await send('Browser.setDownloadBehavior', { behavior: 'allow', downloadPath: DL }).catch(() => {})

  // Login come fa Login.vue: token, utente E societa_data in localStorage, perche' il titolo del PDF
  // legge societaAttiva dallo store, che al bootstrap la ripristina da li'
  await goto(`${BASE}/login`)
  const login = await evalJS(`(async () => {
    const res = await fetch('/api/auth/token', {method:'POST',
      headers:{'Content-Type':'application/x-www-form-urlencoded'},
      body:new URLSearchParams({username:${JSON.stringify(UTENTE)}, password:${JSON.stringify(PW)}})})
    if (!res.ok) return {ok:false, codice:res.status}
    const d = await res.json()
    localStorage.setItem('token', d.access_token)
    const me = await (await fetch('/api/auth/me', {headers:{Authorization:'Bearer '+d.access_token}})).json()
    const u = me.data || me
    localStorage.setItem('utente_data', JSON.stringify(u))
    localStorage.setItem('thof_last_activity', Date.now().toString())
    if (u.is_admin) localStorage.setItem('is_admin','1')
    let soc = null
    if (u.societa_id) {
      try {
        const s = await (await fetch('/api/societa/' + u.societa_id, {headers:{Authorization:'Bearer '+d.access_token}})).json()
        soc = s.data || s
        localStorage.setItem('societa_data', JSON.stringify(soc))
      } catch (e) {}
    }
    return {ok:true, ruolo:u.ruolo, admin:!!u.is_admin, societa:(soc && soc.nome) || ''}
  })()`, { awaitPromise: true })
  if (!login || !login.ok) throw new Error('login fallito per ' + UTENTE + ': ' + JSON.stringify(login))
  console.log(`  accesso come ${UTENTE}: ruolo=${login.ruolo} admin=${login.admin} societa=${login.societa}`)

  // ---------------------------------------------------------------- i dati veri, dalle API
  const dati = await evalJS(`(async () => {
    const h = { Authorization: 'Bearer ' + localStorage.getItem('token') }
    const j = async u => { const r = await fetch(u, { headers: h }); return r.ok ? r.json() : null }
    const personeRaw = await j('/api/persone/?categoria_id=${CAT}')
    const persone = Array.isArray(personeRaw) ? personeRaw : ((personeRaw && personeRaw.data) || [])
    const gruppiRaw = await j('/api/gruppi/?categoria_id=${CAT}')
    const gruppi = Array.isArray(gruppiRaw) ? gruppiRaw : ((gruppiRaw && gruppiRaw.data) || [])
    const catsRaw = await j('/api/categorie/')
    const cats = Array.isArray(catsRaw) ? catsRaw : ((catsRaw && catsRaw.data) || [])
    const cat = cats.find(c => c.id === ${CAT}) || null
    let soc = null
    try { const s = await j('/api/societa/' + (localStorage.getItem('societa_id') || '')); soc = (s && s.data) || s } catch (e) {}
    return { persone, gruppi, cat, soc }
  })()`, { awaitPromise: true })

  const persone = dati.persone || []
  const gruppi = (dati.gruppi || []).filter(g => g && g.id != null)
  const nomeCat = dati.cat ? (dati.cat.anno ? `${dati.cat.anno} - ${dati.cat.nome}` : dati.cat.nome) : ''
  const nomeSocieta = (dati.soc && dati.soc.nome) || login.societa || ''
  console.log(`  dati reali: ${persone.length} persone, ${gruppi.length} gruppi con id, categoria="${nomeCat}", societa="${nomeSocieta}"`)

  // Premesse: senza persone il confronto del filtro e del PDF non misurerebbe niente
  ck('le persone della categoria sono state lette dalle API', persone.length > 0, true)
  ck('i gruppi con id sono stati letti dalle API (senza, il filtro non si puo\' verificare)', gruppi.length > 0, true)

  // Il gruppo di prova: fra quelli con nome semplice (lettere, cifre, spazi) il piu' popolato. Il
  // nome finisce nell'avviso del PDF e nel nome file: un carattere speciale (il grado di "1°Gruppo")
  // renderebbe fragile il confronto col testo estratto
  const contaGruppo = id => persone.filter(p => p.gruppo_id === id).length
  const semplici = gruppi.filter(g => /^[A-Za-z0-9 ]+$/.test(g.nome || '') && contaGruppo(g.id) > 0)
  const candidati = semplici.length ? semplici : gruppi.filter(g => contaGruppo(g.id) > 0)
  const gruppo = candidati.sort((a, b) => contaGruppo(b.id) - contaGruppo(a.id))[0] || null
  ck('c\'e\' un gruppo con almeno una persona (premessa del filtro e dell\'export filtrato)', !!gruppo, true)
  if (!gruppo) {
    const pass = risultati.filter(r => r.ok).length, fail = risultati.filter(r => !r.ok).length
    console.log(`\n${pass} passati, ${fail} falliti`)
    await chiudiTutto()
    process.exit(1)
  }
  const nGruppo = contaGruppo(gruppo.id)
  console.log(`  gruppo di prova: "${gruppo.nome}" (id ${gruppo.id}) con ${nGruppo} persone`)

  // ---------------------------------------------------------------- la pagina, caricata UNA volta
  // Le parti A-F girano tutte sulla stessa navigazione: il goto sta qui, non dentro una parte,
  // perche' la prima versione lo aveva solo in C e le asserzioni sticky misuravano /login
  await goto(`${BASE}/valutazioni/${CAT}`)
  let righe = 0
  for (let i = 0; i < 40; i++) {
    righe = await evalJS(`document.querySelectorAll('.val-table tbody tr').length`)
    if (righe > 0) break
    await sleep(500)
  }
  ck('la pagina si e\' caricata con le righe dei giocatori', righe, persone.length)

  // ---------------------------------------------------------------- PARTE A: sticky, computed style
  console.log('\n--- la colonna Giocatore e la testa sono sticky (computed style) ---')
  const st = await evalJS(`(() => {
    const g = sel => { const el = document.querySelector(sel); if (!el) return null
      const s = getComputedStyle(el); return { pos: s.position, left: s.left, top: s.top, z: s.zIndex } }
    const c = document.querySelector('.table-container')
    const cs = c ? getComputedStyle(c) : null
    return {
      container: cs ? { ox: cs.overflowX, oy: cs.overflowY, mh: cs.maxHeight } : null,
      collapse: document.querySelector('.val-table') ? getComputedStyle(document.querySelector('.val-table')).borderCollapse : null,
      thPlayer: g('.th-player'), tdPlayer: g('.td-player'), thSkill: g('.th-skill')
    }
  })()`)
  ck('il container ha un tetto di altezza (max-height, non none)', st.container && st.container.mh !== 'none', true)
  ck('il container scorre in ORIZZONTALE (12 colonne)', st.container && st.container.ox, 'auto')
  ck('il container scorre in VERTICALE (la testa resta fissa, scorre il corpo)', st.container && st.container.oy, 'auto')
  ck('la tabella usa border-collapse: separate (i bordi delle celle sticky reggono)',
     st.collapse, 'separate')
  ck('.th-player e\' sticky', st.thPlayer && st.thPlayer.pos, 'sticky')
  ck('.th-player e\' fissata a sinistra (left: 0)', st.thPlayer && st.thPlayer.left, '0px')
  ck('.th-player sta SOPRA tutto (z-index 3: testa + colonna fissa)', st.thPlayer && st.thPlayer.z, '3')
  ck('.td-player e\' sticky', st.tdPlayer && st.tdPlayer.pos, 'sticky')
  ck('.td-player e\' fissata a sinistra (left: 0)', st.tdPlayer && st.tdPlayer.left, '0px')
  ck('.td-player sta sopra le skill ma sotto la sua testa (z-index 2)', st.tdPlayer && st.tdPlayer.z, '2')
  ck('.th-skill e\' sticky in alto (top: 0)', st.thSkill && st.thSkill.pos === 'sticky' && st.thSkill.top, '0px')
  ck('.th-skill sta sotto la colonna fissa (z-index 1)', st.thSkill && st.thSkill.z, '1')

  // ---------------------------------------------------------------- PARTE B: sticky, funzionale
  // Il computed style dice "scritto"; qui si scorre DAVVERO e si misura che la colonna resti al suo
  // posto. Viewport stretta perche' con 1180px la tabella (min-width 1100) non ha scroll orizzontale
  console.log('\n--- e lo sticky funziona davvero, scorrendo ---')
  await send('Emulation.setDeviceMetricsOverride', { width: 900, height: 1400, deviceScaleFactor: 1, mobile: false })
  await sleep(700)
  const sc = await evalJS(`(() => {
    const c = document.querySelector('.table-container')
    if (!c) return null
    const td = c.querySelector('.td-player'), sk = c.querySelector('.td-skill')
    if (!td || !sk) return null
    const x0 = td.getBoundingClientRect().x, sx0 = sk.getBoundingClientRect().x
    c.scrollLeft = 500
    const x1 = td.getBoundingClientRect().x, sx1 = sk.getBoundingClientRect().x
    const ctop = c.getBoundingClientRect().top
    c.scrollTop = 600
    const thTop = c.querySelector('.th-skill').getBoundingClientRect().top
    const primaRiga = c.querySelector('tbody tr').getBoundingClientRect().top
    return { sl: c.scrollLeft, st: c.scrollTop, dx: x1 - x0, dsx: sx1 - sx0, thTop, ctop, primaRiga }
  })()`)
  ck('lo scroll orizzontale e\' avvenuto (premessa: la tabella trabocca davvero)',
     sc && sc.sl > 0, true)
  ck('dopo lo scroll la colonna Giocatore e\' RESTATA al suo posto', sc && Math.abs(sc.dx) <= 2, true)
  // Le celle scorrono VERSO SINISTRA: il segno e' parte della misura, il valore assoluto e' cio'
  // che dice "si sono mosse davvero" (la prima versione confrontava il segno e diceva falso)
  ck('e le celle skill sono SCELSE (il confronto rende il verde non banale)', sc && Math.abs(sc.dsx) >= 100, true)
  ck('lo scroll verticale e\' avvenuto (premessa: 43 righe traboccano il tetto)',
     sc && sc.st > 0, true)
  ck('dopo lo scroll verticale la testa e\' rimasta al bordo del container',
     sc && Math.abs(sc.thTop - sc.ctop) <= 4, true)
  ck('e la prima riga del corpo e\' SCORSA sotto la testa', sc && sc.primaRiga < sc.ctop, true)

  // La posizione da sola non basta: una colonna "fissa" coperta dalle skill che passano sopra e'
  // il difetto che lo z-index serve a impedire, e getBoundingClientRect non lo vede. elementFromPoint
  // restituisce l'elemento DAVVERO sotto il punto: se non e' la cella Giocatore, qualcuno la copre
  const cop = await evalJS(`(() => {
    const c = document.querySelector('.table-container')
    if (!c) return null
    c.scrollTop = 0; c.scrollLeft = 500
    const ct = c.getBoundingClientRect()
    const td = [...c.querySelectorAll('.td-player')].find(t => {
      const r = t.getBoundingClientRect(); return r.top >= ct.top && r.bottom <= ct.bottom && r.width > 0 })
    const th = c.querySelector('.th-player')
    if (!td || !th) return null
    const rt = th.getBoundingClientRect()
    const elTh = document.elementFromPoint(Math.round(rt.x + rt.width/2), Math.round(rt.y + rt.height/2))
    const r = td.getBoundingClientRect()
    const elTd = document.elementFromPoint(Math.round(r.x + r.width/2), Math.round(r.y + r.height/2))
    return { thOk: th === elTh || th.contains(elTh), tdOk: td === elTd || td.contains(elTd),
             elTh: elTh ? (elTh.className || elTh.tagName) : 'null',
             elTd: elTd ? (elTd.className || elTd.tagName) : 'null' }
  })()`)
  ck('dopo lo scroll la TESTATA della colonna fissa e\' visibile, non coperta dalle skill',
     cop && cop.thOk, true)
  if (cop && !cop.thOk) console.log(`   sotto il punto della th-player c'e': ${cop.elTh}`)
  ck('e il CORPO della colonna fissa e\' visibile, non coperto', cop && cop.tdOk, true)
  if (cop && !cop.tdOk) console.log(`   sotto il punto della td-player c'e': ${cop.elTd}`)
  await send('Emulation.clearDeviceMetricsOverride')
  await sleep(500)

  // ---------------------------------------------------------------- PARTE C: filtro gruppi
  console.log('\n--- il filtro per gruppi ---')
  ck('il select dei gruppi c\'e\'', await evalJS(`!!document.querySelector('#filtro-gruppo')`), true)
  // Le opzioni coincidono con le API: la prima e' "Tutti i gruppi" (value ''), le altre gli id
  // nell'ordine della risposta. Un'opzione che non c'e' nelle API e' una scelta che non filtra niente
  const opzioni = await evalJS(`[...document.querySelectorAll('#filtro-gruppo option')].map(o => o.value)`)
  ck('le opzioni del select sono "Tutti i gruppi" + i gruppi con id, nell\'ordine delle API',
     JSON.stringify(opzioni), JSON.stringify(['', ...gruppi.map(g => String(g.id))]))
  ck('la prima opzione si chiama "Tutti i gruppi"',
     await evalJS(`(document.querySelector('#filtro-gruppo option') || {}).innerText?.trim() || ''`), 'Tutti i gruppi')

  // Change VERO sul select: cambiare il v-model a mano non prova che il change sia agganciato.
  // Il select si cerca con una guardia: dove la feature non c'e' (o e' stata tolta) il rosso deve
  // dire "il filtro non filtra", non morire con un TypeError prima delle parti che seguono
  const SELEZIONA = id => `(() => { const s = document.querySelector('#filtro-gruppo')
    if (!s) return; s.value = '${id}'; s.dispatchEvent(new Event('change', { bubbles: true })) })()`
  await evalJS(SELEZIONA(gruppo.id))
  await sleep(600)
  const righeFiltrate = await evalJS(`document.querySelectorAll('.val-table tbody tr').length`)
  ck(`selezionando "${gruppo.nome}" a schermo restano solo le sue ${nGruppo} persone`,
     righeFiltrate, nGruppo)
  // E sono LE PERSONE GIUSTE, non un conteggio per caso: il primo cognome del gruppo e' a schermo,
  // il primo cognome fuori dal gruppo no
  const dentro = persone.filter(p => p.gruppo_id === gruppo.id)
  const fuori = persone.filter(p => p.gruppo_id !== gruppo.id)
    .filter(p => !dentro.some(d => String(d.cognome || '').includes(String(p.cognome || ''))))
  const primoDentro = dentro[0], primoFuori = fuori[0]
  ck('un giocatore del gruppo e\' a schermo (non un conteggio per caso)',
     primoDentro ? await evalJS(`document.querySelector('.val-table tbody').innerText.includes(${JSON.stringify(String(primoDentro.cognome || ''))})`) : null, true)
  ck('un giocatore FUORI dal gruppo non e\' piu\' a schermo',
     primoFuori ? await evalJS(`!document.querySelector('.val-table tbody').innerText.includes(${JSON.stringify(String(primoFuori.cognome || ''))})`) : null, true)

  await evalJS(SELEZIONA(''))
  await sleep(600)
  ck('tornando a "Tutti i gruppi" tornano tutte le righe',
     await evalJS(`document.querySelectorAll('.val-table tbody tr').length`), persone.length)

  // ---------------------------------------------------------------- PARTE D: export PDF, senza filtro
  console.log('\n--- export PDF senza filtro: si scarica DAVVERO e se legge il testo ---')
  const pdfTutti = await scarica('pdf-tutti',
    '.pdf',
    `[...document.querySelectorAll('button')].find(b => b.innerText.trim() === 'Schede valutative (PDF)')`)
  ck('il PDF senza filtro e\' stato scaricato', !!pdfTutti, true)
  if (pdfTutti) {
    const attesoNome = `Schede_Valutative_${pulito(nomeCat)}.pdf`
    ck('il nome file dice cosa c\'e\' dentro (categoria, senza gruppo)', pdfTutti.nome, attesoNome)
    const t1 = piatto(testoPdf(pdfTutti.copia))
    ck('il titolo chiude con la societa\' (il file parte in chat)', t1.includes(`Schede Valutative - ${nomeSocieta}`), true)
    ck('il sottotitolo dice quando e\' stato generato', t1.includes('Generato il'), true)
    ck('il sottotitolo nomina la categoria', t1.includes(nomeCat), true)
    ck('SENZA filtro l\'avviso ambra NON c\'e\' (il documento contiene tutta la categoria)',
       t1.includes('ATTENZIONE: solo il gruppo'), false)
    // I giocatori ci sono DENTRO: tre cognomi letti dalle API, non scritti a mano
    const campione = persone.slice(0, 3).map(p => `${p.cognome || ''} ${p.nome || ''}`.trim())
    for (const c of campione) {
      ck(`il giocatore "${c}" e\' nel PDF`, t1.includes(c), true)
    }
    // E le colonne: le 10 skill + Giocatore + Note sono nella testata. Le parole si cercano nel
    // testo in FLUSSO compresso: a 16.8mm per colonna pdftotext -layout spezza "Tecnica" in due
    // meta' su righe diverse, e cercare la parola intera lì direbbe falso
    const t1f = compresso(testoPdfFlusso(pdfTutti.copia))
    for (const lab of ['GIOCATORE', 'TECNICA', 'VELOCITA', 'DISCIPLINA', 'NOTE']) {
      ck(`la colonna ${lab} e\' nella testata`, t1f.includes(lab), true)
    }
  }

  // ---------------------------------------------------------------- PARTE E: export PDF, con filtro
  console.log('\n--- export PDF con filtro attivo: il documento dichiara il sottoinsieme ---')
  await evalJS(SELEZIONA(gruppo.id))
  await sleep(600)
  const pdfFiltro = await scarica('pdf-filtro',
    '.pdf',
    `[...document.querySelectorAll('button')].find(b => b.innerText.trim() === 'Schede valutative (PDF)')`)
  ck('il PDF con filtro e\' stato scaricato', !!pdfFiltro, true)
  if (pdfFiltro) {
    const attesoNome = `Schede_Valutative_${pulito(nomeCat)}_${pulito(gruppo.nome)}.pdf`
    ck('il nome file nomina anche il gruppo', pdfFiltro.nome, attesoNome)
    const t2 = piatto(testoPdf(pdfFiltro.copia))
    ck('l\'avviso ambra dichiara il filtro (chi riceve il file non ha visto lo schermo)',
       t2.includes(`ATTENZIONE: solo il gruppo ${gruppo.nome}, non tutta la categoria`), true)
    // DENTRO ci sono solo i giocatori del gruppo: un cognome del gruppo c'e', uno fuori no
    const dentroOk = dentro.slice(0, 3).every(p => t2.includes(`${p.cognome || ''} ${p.nome || ''}`.trim()))
    ck('i giocatori del gruppo ci sono nel PDF', dentroOk, true)
    const assenti = fuori.filter(p => !dentro.some(d => String(d.cognome || '').includes(String(p.cognome || ''))))
    ck('c\'e\' almeno un giocatore fuori dal gruppo da cercare (premessa dell\'assenza)', assenti.length > 0, true)
    const fuoriOk = assenti.slice(0, 3).every(p => !t2.includes(`${p.cognome || ''} ${p.nome || ''}`.trim()))
    ck('i giocatori FUORI dal gruppo NON sono nel PDF', fuoriOk, true)
  }
  // Il filtro torna giu': lo sticky funzionale e il resto del giro devono vedere la pagina intera
  await evalJS(SELEZIONA(''))
  await sleep(400)

  // ---------------------------------------------------------------- PARTE F: export JPEG
  console.log('\n--- export JPEG: l\'immagine dello stesso documento ---')
  const jpg = await scarica('jpeg',
    '.jpg',
    `[...document.querySelectorAll('button')].find(b => b.innerText.trim() === 'Schede valutative (immagine)')`)
  ck('la JPEG e\' stata scaricata', !!jpg, true)
  if (jpg) {
    ck('il nome file e\' quello del PDF con .jpg', jpg.nome, `Schede_Valutative_${pulito(nomeCat)}.jpg`)
    ckmin('pesa come un\'immagine reale', jpg.byte, 2000)
    const magic = fs.readFileSync(jpg.copia).subarray(0, 3).toString('hex')
    ck('comincia con i magic bytes di una JPEG (FF D8 FF)', magic, 'ffd8ff')
    const dec = await richiama(DECODA, fs.readFileSync(jpg.copia).toString('base64'))
    ck('il decoder del browser la decodifica (non e\' un file corrotto)', dec && dec.ok, true)
    // L'aspect della JPEG deve coincidere con quello del PDF: somma delle altezze dei MediaBox /
    // larghezza massima. Con 43 giocatori il documento esce su piu' pagine e l'immagine le impila:
    // "piu' larga che alta" sarebbe vero solo per un documento da una pagina
    const geo = geometriaPdf(pdfTutti.copia)
    ck('il PDF di riferimento ha almeno una pagina (premessa della geometria)', geo.pagine >= 1, true)
    console.log(`  il PDF senza filtro esce su ${geo.pagine} pagina/e`)
    if (dec && dec.ok && geo.aspectAtteso > 0) {
      // L'aspect si misura come ALTEZZA/LARGHEZZA, come in ui_export_jpeg.cjs (la JPEG 2526x5358
      // di un foglio a 3 pagine la' aspect 2.121): l'immagine impila le pagine in verticale
      const aspect = dec.h / dec.w
      const delta = Math.abs(aspect - geo.aspectAtteso) / geo.aspectAtteso
      ck(`l\'aspect della JPEG coincide con quello del PDF (${aspect.toFixed(3)} contro ${geo.aspectAtteso.toFixed(3)})`,
         delta <= 0.01, true)
    }
  }

  // ---------------------------------------------------------------- la console e i dialoghi
  const rumore = erroriConsole.filter(e => !/favicon|DevTools|Vue devtools|Download is starting/i.test(e))
  ck('nessun errore in console della pagina', rumore.length, 0)
  if (rumore.length) rumore.slice(0, 5).forEach(e => console.log('   console: ' + e.slice(0, 220)))
  ck('nessun alert di errore dall\'app', dialoghi.length, 0)
  if (dialoghi.length) dialoghi.forEach(d => console.log('   alert: ' + d.slice(0, 220)))

  const pass = risultati.filter(r => r.ok).length
  const fail = risultati.filter(r => !r.ok).length
  console.log(`\n${pass} passati, ${fail} falliti`)
  // Il processo NON esce da solo: il WebSocket verso Chrome tiene vivo l'event loop, il wrapper resta
  // appeso e non arriva ne' alla ripulitura ne' al verdetto
  await chiudiTutto()
  process.exit(fail ? 1 : 0)
})().catch(async e => {
  console.error('ERRORE DEL TEST:', e)
  console.log('  0 passati, 1 falliti (eccezione del test)')
  await chiudiTutto()
  process.exit(1)
})

async function chiudiTutto() {
  try { await Promise.race([send('Browser.close'), sleep(3000)]) } catch (e) {}
  try { ws && ws.close() } catch (e) {}
  try { chrome.kill('SIGKILL') } catch (e) {}
}

// richiama sta fuori dall'IIFE ma serve dentro: la dichiarazione viene issata, ok
async function richiama(functionDeclaration, ...args) {
  const w = await send('Runtime.evaluate', { expression: 'window', returnByValue: false })
  if (w.exceptionDetails || !w.result?.objectId) {
    throw new Error('nessun contesto di esecuzione disponibile: ' +
                    (w.exceptionDetails?.text || 'objectId assente'))
  }
  const r = await send('Runtime.callFunctionOn', {
    objectId: w.result.objectId,
    functionDeclaration,
    arguments: args.map(v => ({ value: v })),
    awaitPromise: true,
    returnByValue: true
  })
  if (r.exceptionDetails) {
    throw new Error('ECCEZIONE IN PAGINA: ' + (r.exceptionDetails.exception?.description || r.exceptionDetails.text))
  }
  return r.result.value
}
