// Verifica UI del torneo del giorno: dal registro presenze alle squadre sul campo.
//
// Perche' esiste: sono tre cose che nessun test API vede. Il pulsante e la modale sono binding
// Vue (un identificatore perso = pagina bianca o pulsante morto); la distribuzione automatica e'
// un algoritmo che gira nel browser con i dati veri (presenti, valutazioni, gruppo portieri) e
// l'equilibrio promesso va misurato SU QUELLI; la creazione e' una scrittura a catena (torneo +
// squadre + gare) che parte da un click: se il payload e' sbagliato l'utente lo scopre al campo.
// Quindi qui si apre DAVVERO la modale, si distribuisce DAVVERO, si crea DAVVERO il torneo e se
// ne legge il calendario dalle API, come fa ui_valutazioni.cjs per i PDF.
//
// Il test NON semina le presenze: le semina il wrapper (via SQL, con ripristino) perche' il
// registro di oggi su DEV puo' essere vuoto e senza presenti la modale rifiuta giustamente di
// creare niente. Il torneo creato viene cancellato dal wrapper (l'id sta in torneo_creato.txt).
// Si lancia dal wrapper verifica_ui_torneo_interno.sh.

const fs = require('fs')
const { execFileSync, spawn } = require('child_process')

const PW = process.argv[2]
const UTENTE = process.argv[3] || 'demo_tornei'
const CAT = parseInt(process.argv[4] || '19', 10)
const BASE = process.env.THOF_UI_BASE || 'http://192.168.178.133:3000'
const OUT = process.env.THOF_UI_OUT || '/tmp/opencode/ui-torneo-interno'
const PORT = 9334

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
function ckmax(nome, reale, massimo) {
  const ok = Number(reale) <= Number(massimo)
  risultati.push({ nome, ok, reale, atteso: `<= ${massimo}` })
  console.log(`  ${ok ? 'ok  ' : 'FAIL'} ${nome}${ok ? ` (${reale} <= ${massimo})` : ` -> '${reale}' (atteso <= ${massimo})`}`)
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

async function clickReale(espressione) {
  const box = await evalJS(`(() => { const el = (${espressione}); if (!el) return null;
    // Porta l'elemento in vista PRIMA di leggere il rect: dentro una modale scrollabile il
    // pulsante puo' stare sotto la fold, e il mouse event alle sue coordinate (fuori viewport)
    // finisce su altro o su niente -- il click "perso" che sembra un handler rotto
    el.scrollIntoView({ block: 'center' })
    const r = el.getBoundingClientRect(); if (!r.width || !r.height) return null;
    return {x: Math.round(r.x + r.width/2), y: Math.round(r.y + r.height/2)} })()`)
  if (!box) throw new Error('elemento non trovato o non visibile per il click: ' + espressione)
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: box.x, y: box.y })
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x: box.x, y: box.y, button: 'left', clickCount: 1 })
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: box.x, y: box.y, button: 'left', clickCount: 1 })
  await sleep(400)
}

// La data di OGGI in forma locale (come getLocalDateStr del frontend): toISOString sarebbe UTC
function oggiLocale() {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}
const DATA = oggiLocale()
const etichettaOggi = (() => { const [a, m, g] = DATA.split('-'); return `${g}/${m}/${a}` })()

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
    '--window-size=1280,1600',
    '--allow-running-insecure-content', '--test-type',
    `--unsafely-treat-insecure-origin-as-secure=${BASE}`,
    'about:blank'
  ], { stdio: 'ignore' })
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

  // Login come fa Login.vue: token, utente E societa_data in localStorage (il titolo e i filtri
  // leggono societaAttiva dallo store, che al bootstrap la ripristina da li')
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
    return {ok:true, ruolo:u.ruolo, admin:!!u.is_admin}
  })()`, { awaitPromise: true })
  if (!login || !login.ok) throw new Error('login fallito per ' + UTENTE + ': ' + JSON.stringify(login))
  console.log(`  accesso come ${UTENTE}: ruolo=${login.ruolo} admin=${login.admin}`)

  // ---------------------------------------------------------------- i dati veri, dalle API
  const dati = await evalJS(`(async () => {
    const h = { Authorization: 'Bearer ' + localStorage.getItem('token') }
    const j = async u => { const r = await fetch(u, { headers: h }); return r.ok ? r.json() : null }
    const [anno, mese] = ${JSON.stringify(DATA)}.split('-').map(Number)
    const regRaw = await j('/api/registro/mese/${CAT}/' + anno + '/' + mese)
    const reg = Array.isArray(regRaw) ? regRaw : ((regRaw && regRaw.data) || [])
    const presentiOggi = reg.filter(r => String(r.data).startsWith('${DATA}') && r.codice === 'X').map(r => r.persona_id)
    const personeRaw = await j('/api/persone/?categoria_id=${CAT}')
    const persone = (Array.isArray(personeRaw) ? personeRaw : ((personeRaw && personeRaw.data) || []))
      .filter(p => presentiOggi.includes(p.id))
    const valutazioniRaw = await j('/api/valutazioni/categoria/${CAT}')
    const valutazioni = Array.isArray(valutazioniRaw) ? valutazioniRaw : ((valutazioniRaw && valutazioniRaw.data) || [])
    const gruppiRaw = await j('/api/gruppi/?categoria_id=${CAT}')
    const gruppi = (Array.isArray(gruppiRaw) ? gruppiRaw : ((gruppiRaw && gruppiRaw.data) || [])).filter(g => g && g.id != null)
    return { presentiOggi, persone, valutazioni, gruppi }
  })()`, { awaitPromise: true })

  const presenti = dati.persone || []
  const nPresenti = presenti.length
  const valMap = {}
  for (const v of (dati.valutazioni || [])) valMap[v.persona_id] = v
  const skill = ['tecnica','velocita','resistenza','attitudine','posizione','gioco_di_testa','tiro','passaggio','dribbling','disciplina']
  const media = v => {
    if (!v) return null
    const piene = skill.map(k => v[k]).filter(x => x != null)
    return piene.length ? piene.reduce((a, b) => a + b, 0) / piene.length : null
  }
  const valutati = presenti.map(p => media(valMap[p.id])).filter(x => x != null)
  const neutro = valutati.length ? valutati.reduce((a, b) => a + b, 0) / valutati.length : 0
  const punteggio = id => { const m = media(valMap[id]); return m == null ? neutro : m }
  const gruppiPortieri = (dati.gruppi || []).filter(g => String(g.nome || '').toLowerCase().includes('portier'))
  const idPortieri = new Set(gruppiPortieri.map(g => g.id))
  const portieri = presenti.filter(p => idPortieri.has(p.gruppo_id))
  const perSquadra = 7
  const propostaAttesa = Math.max(2, Math.floor(nPresenti / perSquadra))
  console.log(`  dati reali: ${nPresenti} presenti oggi (codice X), ${portieri.length} portieri, proposta attesa ${propostaAttesa} squadre`)

  ck('ci sono presenti oggi (il wrapper li ha seminati: senza, la modale rifiuta giustamente)', nPresenti > 0, true)
  if (!nPresenti) {
    const pass = risultati.filter(r => r.ok).length, fail = risultati.filter(r => !r.ok).length
    console.log(`\n${pass} passati, ${fail} falliti`)
    await chiudiTutto()
    process.exit(1)
  }

  // ---------------------------------------------------------------- PARTE A: il pulsante e la modale
  console.log('\n--- il pulsante nel registro e la modale che si apre ---')
  await goto(`${BASE}/registro/${CAT}`)
  await sleep(1200)
  ck('il pulsante "Torneo del giorno" c\'e\' nel registro',
     await evalJS(`!![...document.querySelectorAll('button')].find(b => b.innerText.includes('Torneo del giorno'))`), true)
  ck('il banner di conferma prima della creazione non c\'e\'',
     await evalJS(`!!document.querySelector('.banner-torneo-creato')`), false)
  await clickReale(`[...document.querySelectorAll('button')].find(b => b.innerText.includes('Torneo del giorno'))`)
  let modale = null
  for (let i = 0; i < 30; i++) {
    modale = await evalJS(`(() => {
      const m = document.querySelector('.modal-torneo-interno')
      if (!m) return null
      const pill = m.querySelector('.pill-riepilogo')
      // Visibilita' VERA, non sola presenza nel DOM: la modale e' Teleportata fuori dall'albero
      // del registro, e se le sue regole overlay/box restano nel CSS scoped di Registro non la
      // raggiungono -- il div si rende in fondo al body e all'utente "non succede niente"
      const o = document.querySelector('.modal-overlay')
      const pos = o ? getComputedStyle(o).position : ''
      const r = m.getBoundingClientRect()
      const nelViewport = r.top < innerHeight && r.bottom > 0 && r.width > 0
      return { aperta: !!m, pill: pill ? pill.innerText.trim() : '',
               overlayFisso: pos === 'fixed', nelViewport }
    })()`)
    if (modale && modale.pill) break
    await sleep(500)
  }
  ck('la modale si e\' aperta', modale && modale.aperta, true)
  ck('l\'overlay e\' fisso a schermo (position:fixed, non un blocco in fondo alla pagina)',
     modale && modale.overlayFisso, true)
  ck('la modale e\' dentro il viewport (l\'utente la Vede senza scrollare)',
     modale && modale.nelViewport, true)
  ck(`il pill dice i presenti veri (${nPresenti})`, modale && /\b\d+\b/.test(modale.pill) &&
     parseInt(modale.pill.match(/\d+/)[0], 10) === nPresenti, true)

  // ---------------------------------------------------------------- PARTE B: la proposta
  console.log('\n--- la proposta del numero di squadre ---')
  const selSquadre = await evalJS(`(() => {
    const s = document.querySelector('#ti-squadre'); if (!s) return null
    return { valore: s.value, opzioni: [...s.options].map(o => o.value),
             consigliata: [...s.options].find(o => o.innerText.includes('consigliate'))?.value || null }
  })()`)
  ck(`la proposta consigliata e' ${propostaAttesa} squadre (floor(${nPresenti}/7))`,
     selSquadre && selSquadre.consigliata, String(propostaAttesa))
  ck('il select e\' gia\' sulla proposta', selSquadre && selSquadre.valore, String(propostaAttesa))
  ck('il nome di default porta la data di oggi',
     await evalJS(`document.querySelector('#ti-nome')?.value`), `Torneo interno ${etichettaOggi}`)
  ck('la modalita\' 7 contro 7 e\' attiva di default',
     await evalJS(`[...document.querySelectorAll('.modalita-toggle button')].find(b => b.innerText.includes('7 contro 7'))?.classList.contains('attiva')`), true)

  // La proposta adattiva: passando a 11, con pochi presenti le squadre non si riempiono e
  // l'avviso lo dice invece di proporre un numero che non regge
  await evalJS(`(() => { const b = [...document.querySelectorAll('.modalita-toggle button')].find(x => x.innerText.includes('11 contro 11'))
    b.dispatchEvent(new MouseEvent('click', { bubbles: true })) })()`)
  await sleep(400)
  const avviso11 = await evalJS(`document.querySelector('.pill-avviso')?.innerText || ''`)
  // L'avviso segue la regola "i presenti non bastano per DUE squadre complete" (bilanciamento.js:
  // nPresenti < 2*perSquadra). Con le presenze vere del giorno puo' non verificarsi: oggi 28
  // presenti a 11 riempiono 2 squadre da 11, e l'assenza dell'avviso e' il comportamento GIUSTO.
  // L'asserzione misura la regola, non la data: se il caso si verifica, l'avviso ci deve essere.
  const avviso11Atteso = nPresenti < 2 * 11
  ck(`con ${nPresenti} presenti a 11 l'avviso ${avviso11Atteso ? 'dice che le squadre non si riempiono' : 'non c\'e\' (i presenti bastano: comportamento atteso)'}`,
     avviso11.includes('non si riempiono'), avviso11Atteso)
  // e torno a 7 per il resto del giro
  await evalJS(`(() => { const b = [...document.querySelectorAll('.modalita-toggle button')].find(x => x.innerText.includes('7 contro 7'))
    b.dispatchEvent(new MouseEvent('click', { bubbles: true })) })()`)
  await sleep(400)

  // ---------------------------------------------------------------- PARTE C: la distribuzione
  console.log('\n--- la distribuzione automatica bilancia con le valutazioni ---')
  // Diagnostica del punto cliccato: se il click "perso" torna a succedere, il log dice cosa c'era
  // davvero sotto il cursore invece di una cascata di FAIL senza causa
  const diagClick = await evalJS(`(() => {
    const b = document.querySelector('.btn-distribuisci')
    if (!b) return null
    const r = b.getBoundingClientRect()
    const el = document.elementFromPoint(Math.round(r.x + r.width/2), Math.round(r.y + r.height/2))
    return { x: Math.round(r.x + r.width/2), y: Math.round(r.y + r.height/2),
             sotto: el ? String(el.className || el.tagName) : 'null', disabled: b.disabled }
  })()`)
  console.log(`   prima del click: ${JSON.stringify(diagClick)}`)
  await clickReale(`document.querySelector('.btn-distribuisci')`)
  await sleep(600)
  const dist = await evalJS(`(() => {
    const cards = [...document.querySelectorAll('.card-squadra')]
    const squadre = cards.map(c => ({
      nome: c.querySelector('.input-nome-squadra')?.value || '',
      giocatori: [...c.querySelectorAll('.giocatore')].map(g => ({
        nome: g.querySelector('.g-nome')?.innerText || '',
        riserva: g.classList.contains('riserva'),
        portiere: !!g.querySelector('.badge-portiere'),
      })),
      media: parseFloat(c.querySelector('.media')?.innerText || '0'),
    }))
    const selettori = [...document.querySelectorAll('.riga-presente .sel-squadra')]
      .map(s => parseInt(s.value, 10))
    // La diagnosi serve QUANDO le righe mancano: senza, i FAIL a cascata non dicono dove guardare
    const diag = {
      righe: document.querySelectorAll('.riga-presente').length,
      listaPresenti: !!document.querySelector('.lista-presenti'),
      overlay: !!document.querySelector('.modal-overlay'),
      errore: document.querySelector('.modal-torneo-interno .pill-errore')?.innerText || '',
    }
    return { squadre, selettori, nCards: cards.length, diag }
  })()`)
  if (!dist.selettori.length) {
    console.log(`   diagnosi: righe=${dist.diag.righe} listaPresenti=${dist.diag.listaPresenti} overlay=${dist.diag.overlay} errore="${dist.diag.errore}"`)
  }
  ck(`l'anteprima mostra ${propostaAttesa} squadre`, dist.nCards, propostaAttesa)
  const assegnati = dist.selettori.filter(v => v >= 0)
  ck('tutti i presenti sono stati assegnati (nessuno resta "Fuori")', assegnati.length, nPresenti)
  // una persona in UNA squadra sola: i selettori sono unici per persona, ma l'anteprima potrebbe
  // duplicare: conto i nomi nell'anteprima
  const nomiAnteprima = dist.squadre.flatMap(s => s.giocatori.map(g => g.nome))
  ck('l\'anteprima non duplica nessuno', nomiAnteprima.length, nPresenti)
  const titolariPerSquadra = dist.squadre.map(s => s.giocatori.filter(g => !g.riserva).length)
  ck(`i titolari sono al massimo ${perSquadra} per squadra`,
     titolariPerSquadra.every(n => n <= perSquadra), true)
  const attesiTitolari = Math.min(perSquadra, Math.floor(nPresenti / propostaAttesa))
  ck(`i titolari sono distribuiti (${attesiTitolari} ciascuno o meno)`,
     titolariPerSquadra.every(n => n === attesiTitolari), true)
  // l'equilibrio promesso: le medie delle squadre vicine. Con i dati reali la soglia e' generosa
  // (le valutazioni sono poche e a scalini), ma un bilanciamento rotto la sfora comunque
  const medie = dist.squadre.filter(s => s.giocatori.length).map(s => s.media)
  const deltaMedie = medie.length > 1 ? Math.max(...medie) - Math.min(...medie) : 0
  ckmax('le medie delle squadre sono vicine (equilibrio promesso)', deltaMedie.toFixed(2), 1.0)
  // i portieri: se ne bastano, uno per squadra; se no, l'avviso lo dice
  if (portieri.length >= propostaAttesa) {
    const portieriPerSquadra = dist.squadre.map(s => s.giocatori.filter(g => g.portiere).length)
    ck(`i ${portieri.length} portieri presenti: uno per squadra`,
       portieriPerSquadra.every(n => n === 1), true)
  } else if (portieri.length > 0) {
    const avvisi = await evalJS(`[...document.querySelectorAll('.avvisi .pill-avviso')].map(x => x.innerText)`)
    ck(`con ${portieri.length} portieri per ${propostaAttesa} squadre l'avviso lo dice`,
       avvisi.some(a => a.includes('senza portiere')), true)
  } else {
    console.log('   (nessun portiere presente oggi: la regola dei portieri la copre il test unitario)')
  }

  // ---------------------------------------------------------------- PARTE D: la mano dell'utente
  console.log('\n--- l\'assegnazione manuale sovrascrive l\'algoritmo ---')
  // Sposto il primo presente in una squadra DIVERSA da quella in cui e' (il bilanciamento puo'
  // averlo gia' messo in squadra 1: spostarlo in squadra 1 non sarebbe un cambio)
  const spostato = await evalJS(`(() => {
    const riga = document.querySelector('.riga-presente .sel-squadra')
    if (!riga) return null
    const prima = riga.value
    const target = prima === '0' ? '1' : '0'
    riga.value = target
    riga.dispatchEvent(new Event('change', { bubbles: true }))
    return { prima, target, nome: riga.closest('.riga-presente').querySelector('.nome').innerText.trim() }
  })()`)
  await sleep(400)
  ck('il cambio squadra a mano e\' stato accettato', spostato && spostato.prima !== spostato.target, true)
  const dopoSpostamento = await evalJS(`(() => {
    const cards = [...document.querySelectorAll('.card-squadra')]
    const target = ${spostato ? spostato.target : 0}
    const inTarget = cards[target] ? [...cards[target].querySelectorAll('.g-nome')].map(g => g.innerText) : []
    return { inTarget }
  })()`)
  ck('e l\'anteprima si e\' aggiornata (il giocatore e\' nella squadra scelta)',
     spostato && dopoSpostamento.inTarget.some(n => n.includes(spostato.nome.split(' ')[0])), true)
  // Lo rimetto a posto con la ridistribuzione: lo stato di partenza della creazione e' quello bilanciato
  await clickReale(`document.querySelector('.btn-distribuisci')`)
  await sleep(500)

  // ---------------------------------------------------------------- PARTE E: la creazione
  console.log('\n--- la creazione: torneo, squadre e calendario in una chiamata ---')
  await clickReale(`document.querySelector('.btn-crea')`)
  let banner = null
  for (let i = 0; i < 30; i++) {
    banner = await evalJS(`(() => {
      const b = document.querySelector('.banner-torneo-creato')
      // textContent e non innerText: il banner e' un flex e innerText rende i break di riga
      // del layout, che a volte mangiano una lettera al bordo della parola spezzata
      // \\s e non \s: dentro un template literal di Node il backslash singolo viene consumato
      // dall'escape e al browser arriva la regex /s+/g, che sostituisce le "s" con gli spazi
      return b ? b.textContent.replace(/\\s+/g, ' ').trim() : null
    })()`)
    if (banner) break
    await sleep(500)
  }
  const gareAttese = propostaAttesa * (propostaAttesa - 1) / 2
  ck('il banner di conferma e\' comparso', !!banner, true)
  ck('il banner nomina il torneo', banner && banner.includes(`"${nomeTorneo()}"`), true)
  // I numeri si estraggono, non si cerca la stringa: se il banner dicesse "1 squadre" il FAIL
  // direbbe il numero sbagliato invece di un includes falso
  const squadreBanner = banner ? parseInt((banner.match(/(\d+) squadre/) || [])[1], 10) : NaN
  ck(`il banner dice ${propostaAttesa} squadre`, squadreBanner, propostaAttesa)
  const gareBanner = banner ? parseInt((banner.match(/(\d+) gare/) || [])[1], 10) : NaN
  ck(`il banner dice ${gareAttese} gare`, gareBanner, gareAttese)

  // Il torneo creato, dalle API: il calendario e' la regola del gioco.
  // Dalla fase C (09/12) gli interni sono FUORI da GET /tornei/ di proposito (la pagina Tornei e'
  // dei tornei esterni): l'elenco loro e' GET /tornei/interni. Il dettaglio completo (squadre,
  // gare, classifica) resta su GET /tornei/{id}. Tra gli omonimi (il nome di default e' la data,
  // e il titolare puo' averne creato uno oggi come il test) vale il PIU' RECENTE: e' sempre
  // quello del test, e la pulizia mirata del wrapper non tocca mai quello del titolare.
  const torneo = await evalJS(`(async () => {
    const h = { Authorization: 'Bearer ' + localStorage.getItem('token') }
    const r = await fetch('/api/tornei/interni?categoria_id=${CAT}', { headers: h })
    if (!r.ok) return null
    const lista = await r.json()
    const omonimi = (Array.isArray(lista) ? lista : (lista.data || [])).filter(t => t.nome === ${JSON.stringify(nomeTorneo())})
    if (!omonimi.length) return null
    const trovato = omonimi.reduce((a, b) => (b.id > a.id ? b : a))
    const d = await (await fetch('/api/tornei/' + trovato.id, { headers: h })).json()
    return d
  })()`, { awaitPromise: true })
  ck('il torneo creato si trova dalle API', !!torneo, true)
  if (torneo) {
    // l'id al wrapper per la pulizia mirata: SOLO questo torneo va cancellato
    fs.writeFileSync(`${OUT}/torneo_creato.txt`, String(torneo.id))
    console.log(`  torneo creato id=${torneo.id} (scritto in torneo_creato.txt per la pulizia del wrapper)`)
    ck('la data del torneo e\' oggi', torneo.data_inizio, DATA)
    ck(`il calendario ha ${gareAttese} gare`, (torneo.gare || []).length, gareAttese)
    const coppie = (torneo.gare || []).map(g => g.avversario)
    ck('ogni avversario e\' una coppia diversa (andata: ogni coppia una volta)',
       new Set(coppie).size, coppie.length)
    ck('gli avversari nominano due squadre', coppie.every(a => / vs /.test(a || '')), true)
    const orari = (torneo.gare || []).map(g => g.ora).filter(Boolean)
    if (orari.length === gareAttese) {
      ck('gli orari sono scaglionati di 40 minuti',
         orari.every((o, i) => i === 0 || minuti(o) - minuti(orari[i - 1]) === 40), true)
    }
    ck('la descrizione ricorda la modalita\'', (torneo.descrizione || '').includes(`a ${perSquadra}`), true)
  }

  // ---------------------------------------------------------------- console e dialoghi
  const rumore = erroriConsole.filter(e => !/favicon|DevTools|Vue devtools/i.test(e))
  ck('nessun errore in console della pagina', rumore.length, 0)
  if (rumore.length) rumore.slice(0, 5).forEach(e => console.log('   console: ' + e.slice(0, 220)))
  ck('nessun alert di errore dall\'app', dialoghi.length, 0)
  if (dialoghi.length) dialoghi.forEach(d => console.log('   alert: ' + d.slice(0, 220)))

  const pass = risultati.filter(r => r.ok).length
  const fail = risultati.filter(r => !r.ok).length
  console.log(`\n${pass} passati, ${fail} falliti`)
  await chiudiTutto()
  process.exit(fail ? 1 : 0)
})().catch(async e => {
  console.error('ERRORE DEL TEST:', e)
  console.log('  0 passati, 1 falliti (eccezione del test)')
  await chiudiTutto()
  process.exit(1)
})

// Il nome che la modale da' di default al torneo: "Torneo interno g/m/a" (stessa forma di
// dataLabel nel componente). Se il nome cambia qui e li', il test lo vede rosso
function nomeTorneo() { return `Torneo interno ${etichettaOggi}` }
function minuti(ora) { const [h, m] = String(ora).split(':').map(Number); return h * 60 + m }

async function chiudiTutto() {
  try { await Promise.race([send('Browser.close'), sleep(3000)]) } catch (e) {}
  try { ws && ws.close() } catch (e) {}
  try { chrome.kill('SIGKILL') } catch (e) {}
}
