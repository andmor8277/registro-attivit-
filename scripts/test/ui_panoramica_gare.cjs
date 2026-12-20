// Verifica UI reale della sezione "Prossima gara" della PANORAMICA (Home).
//
// Perche' esiste. Il 20/12/2026 il titolare segnala: «nella panoramica non fa vedere tutte le
// partite in programma, anzi ne mette una del torneo fuori casa addirittura in casa». Due difetti
// in uno, e nessuno dei due si vede dal codice da solo:
//   1. le gare dei fogli entravano nella Panoramica SENZA filtro per data: una gara gia' giocata
//      dentro un foglio ancora aperto diventava la prima della lista, e la finestra "giornata o
//      weekend della prima gara" collassava su quel giorno — a schermo restava UNA gara sola e
//      tutto il programma (partite di campionato comprese) spariva;
//   2. le gare di torneo non hanno casa_fuori da nessuna parte (tornei_gare non ha la colonna, la
//      riga del foglio nemmeno): il fallback guardava solo il titolo, e un titolo senza " vs "
//      ("ROCCA DI PAPA (FM 10)") finiva sempre "In casa" — anche quando il campo era di qualcun
//      altro. La classificazione adesso guarda il campo contro gli impianti della societa'.
//
// Quel che solo la pagina aperta dimostra: quali gare sono DIPINTE, in QUALE gruppo (In casa /
// In trasferta) finiscono, e che la sezione non e' vuota per un motivo sbagliato. Il grep sul
// bundle direbbe "il testo e' distribuito", non che il titolare vede il programma.
//
// Non si lancia a mano: lo invoca scripts/test/verifica_ui_panoramica_gare.sh, che crea e ripulisce
// i dati di prova (torneo con una gara passata, una futura in campo esterno, una futura in campo
// nostro; piu' due partite di campionato future di un'altra categoria) e passa le credenziali.
const fs = require('fs')
const { spawn } = require('child_process')

const BASE = process.env.THOF_UI_BASE || 'http://192.168.178.133:3000'
const PW = process.argv[2]
const UTENTE = process.argv[3] || 'demo_panoramica'
// Il marcatore dei dati di prova: deve coincidere con quello del wrapper (se lo cambi li', cambialo qui)
const P = '__demo_panoramica__'
const OUT = process.env.THOF_UI_OUT || '/tmp/opencode/ui-panoramica'

const PORT = 9226   // porta diversa dalle altre sonde: i test possono girare in sequenza
let ws, nextId = 1
const pending = new Map()
const erroriConsole = []

function send(method, params = {}) {
  const id = nextId++
  return new Promise((resolve, reject) => {
    pending.set(id, { resolve, reject })
    ws.send(JSON.stringify({ id, method, params }))
  })
}
const sleep = ms => new Promise(r => setTimeout(r, ms))

async function evalJS(expression, { awaitPromise = false } = {}) {
  const r = await send('Runtime.evaluate', { expression, awaitPromise, returnByValue: true })
  if (r.exceptionDetails) {
    throw new Error('ECCEZIONE IN PAGINA: ' + (r.exceptionDetails.exception?.description || r.exceptionDetails.text))
  }
  return r.result.value
}
async function goto(url) { await send('Page.navigate', { url }); await sleep(1500) }

async function shot(name) {
  const r = await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: true })
  fs.writeFileSync(`${OUT}/${name}.png`, Buffer.from(r.data, 'base64'))
}

const risultati = []
function ck(nome, reale, atteso) {
  const ok = String(reale) === String(atteso)
  risultati.push({ ok, nome, reale, atteso })
  console.log(`  ${ok ? 'ok  ' : 'FAIL'} ${nome}${ok ? '' : ` -> '${reale}' (atteso '${atteso}')`}`)

}

// ------------------------------------------------------------- cosa c'e' a schermo
// La sezione "Prossima gara" e' una .card fra le altre: la si trova per il suo h2, non per posizione,
// perche' l'ordine delle sezioni non e' un contratto. Dentro, due .match-group con badge "In casa" e
// "In trasferta"; ogni riga .match-row ha .team (l'etichetta della gara) e .match-meta (data, ora, campo).
const LEGGI_PANORAMICA = `(() => {
  const sezione = [...document.querySelectorAll('section.card')].find(s =>
    [...s.querySelectorAll('h2')].some(h => (h.innerText || '').trim() === 'Prossima gara'))
  if (!sezione) return { trovata: false }
  const gruppi = [...sezione.querySelectorAll('.match-group')].map(gr => ({
    badge: gr.querySelector('.match-group-badge')?.innerText.trim() || '',
    righe: [...gr.querySelectorAll('.match-row')].map(r => ({
      squadra: r.querySelector('.team')?.innerText.trim() || '',
      meta: [...r.querySelectorAll('.match-meta .meta-item')].map(m => m.innerText.trim())
    }))
  }))
  return {
    trovata: true,
    gruppi,
    notaVuota: sezione.querySelector('.empty-note')?.innerText.trim() || null
  }
})()`

function righeDi(panoramica, badge) {
  // Il badge e' reso in maiuscolo dal CSS (text-transform): il confronto con il DOM deve essere
  // case-insensitive, altrimenti il lettore trova 0 righe su una sezione piena (e' successo al
  // primo giro: lo screenshot mostrava la gara, il lettore diceva vuoto)
  const g = (panoramica.gruppi || []).find(x => (x.badge || '').toLowerCase() === badge.toLowerCase())
  return (g || {}).righe || []
}
const contiene = (righe, testo) => righe.some(r => r.squadra.includes(testo))

async function loginCome(utente) {
  await goto(`${BASE}/login`)
  const r = await evalJS(`(async () => {
    const res = await fetch('/api/auth/token', {method:'POST',
      headers:{'Content-Type':'application/x-www-form-urlencoded'},
      body: new URLSearchParams({username: ${JSON.stringify(utente)}, password: ${JSON.stringify(PW)}})})
    if (!res.ok) return {errore: 'token http ' + res.status}
    const {access_token} = await res.json()
    const me = await (await fetch('/api/auth/me', {headers:{Authorization:'Bearer '+access_token}})).json()
    // localStorage e' persistente nel profilo: residui di un utente precedente deciderebbero i
    // pulsanti col ruolo sbagliato, e sarebbe un verde per il motivo sbagliato
    localStorage.clear()
    localStorage.setItem('token', access_token)
    localStorage.setItem('utente_data', JSON.stringify(me))
    localStorage.setItem('thof_last_activity', Date.now().toString())
    if (me.is_admin) localStorage.setItem('is_admin','1')
    if (me.societa_id) {
      try {
        const s = await (await fetch('/api/societa/' + me.societa_id, {headers:{Authorization:'Bearer '+access_token}})).json()
        localStorage.setItem('societa_data', JSON.stringify(s))
      } catch (e) {}
    }
    return {ok: true, ruolo: me.ruolo, admin: !!me.is_admin}
  })()`, { awaitPromise: true })
  if (!r || !r.ok) throw new Error('login fallito per ' + utente + ': ' + JSON.stringify(r))
  console.log(`  accesso come ${utente}: ruolo=${r.ruolo} admin=${r.admin}`)
  return r
}

// La sezione si popola dopo una catena di chiamate (societa, categorie, partite, convocazioni con
// un dettaglio per foglio): si attende che compaia, con tetto, invece di dormire un numero fisso
async function attendiPanoramica() {
  await evalJS(`new Promise(res => { let n=0; const t=setInterval(() => {
    const s = [...document.querySelectorAll('section.card')].find(x =>
      [...x.querySelectorAll('h2')].some(h => (h.innerText||'').trim() === 'Prossima gara'))
    if ((s && (s.querySelector('.match-groups') || s.querySelector('.empty-note'))) || ++n > 50) {
      clearInterval(t); res(true) } }, 200) })`, { awaitPromise: true })
  await sleep(400)
}

;(async () => {
  if (!PW) throw new Error('serve la password: node ui_panoramica_gare.cjs <password>')
  fs.rmSync(`${OUT}/profile`, { recursive: true, force: true })
  fs.mkdirSync(OUT, { recursive: true })
  const chrome = spawn('/usr/bin/google-chrome-stable', [
    '--headless=new', `--remote-debugging-port=${PORT}`, '--no-sandbox', '--disable-gpu',
    '--disable-dev-shm-usage', '--hide-scrollbars', `--user-data-dir=${OUT}/profile`,
    '--window-size=1180,1600',
    // DEV serve l'app in HTTP: senza queste Chrome blocca in silenzio le richieste miste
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
    await sleep(500)
  }
  if (!target) throw new Error('Chrome non espone un target page')

  ws = new WebSocket(target.webSocketDebuggerUrl)
  await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej })
  ws.onmessage = ev => {
    const m = JSON.parse(ev.data)
    if (m.id && pending.has(m.id)) {
      const p = pending.get(m.id); pending.delete(m.id)
      m.error ? p.reject(new Error(m.error.message)) : p.resolve(m.result)
    } else if (m.method === 'Runtime.consoleAPICalled' && m.params.type === 'error') {
      erroriConsole.push(m.params.args.map(a => a.value ?? a.description ?? a.type).join(' '))
    } else if (m.method === 'Log.entryAdded' && m.params.entry.level === 'error') {
      const e = m.params.entry
      erroriConsole.push([e.text, e.url, e.source && e.source !== 'other' ? e.source : '']
        .filter(Boolean).join(' | '))
    }
  }
  await send('Runtime.enable'); await send('Log.enable'); await send('Page.enable')

  console.log('--- apro la Panoramica come admin di prova ---')
  await loginCome(UTENTE)
  await goto(`${BASE}/`)
  await attendiPanoramica()
  const d = await evalJS(LEGGI_PANORAMICA)
  ck('la sezione "Prossima gara" c\'e\'', d.trovata, true)
  if (!d.trovata) {
    await shot('00-panoramica-senza-sezione')
    throw new Error('la sezione Prossima gara non e\' nella pagina: niente da misurare')
  }
  await shot('01-panoramica')

  const casa = righeDi(d, 'In casa')
  const fuori = righeDi(d, 'In trasferta')
  const tutte = [...casa, ...fuori]

  // --- 1. le gare in programma sono TUTTE a schermo ---
  // La gara del torneo giocata T-2 dentro un foglio ancora aperto non deve comparire PIU':
  // prima diventava la prima della lista e la finestra collassava su quel giorno
  ck('la gara gia\' giocata (T-2) non e\' in Panoramica', contiene(tutte, `${P}-RIVA PASSATA`), false)
  ck('la gara di torneo futura in campo esterno c\'e\'', contiene(tutte, `${P}-RIVA FUTURA`), true)
  ck('la gara di torneo futura in campo nostro c\'e\'', contiene(tutte, `${P}-RIVA CASA`), true)
  ck('la partita di campionato futura FUORI c\'e\'', contiene(tutte, `${P}-ELIS TEST`), true)
  ck('la partita di campionato futura IN CASA c\'e\'', contiene(tutte, `${P}-CASA TEST`), true)
  // Cinque gare in programma (2 di torneo future + 1 passata esclusa + 2 partite): il conteggio
  // acchiappa sia le gare perse (finestra che collassa) sia i doppioni
  ck('il programma mostrato e\' completo: 4 gare', tutte.length, 4)

  // --- 2. casa e trasferta sono giuste ---
  // La gara di torneo in campo esterno NON ha casa_fuori da nessuna parte: prima finiva sempre
  // "In casa" perche' il titolo senza " vs " non diceva niente. Ora il campo decide
  ck('la gara di torneo in campo esterno e\' sotto "In trasferta"', contiene(fuori, `${P}-RIVA FUTURA`), true)
  ck('la gara di torneo in campo esterno NON e\' sotto "In casa"', contiene(casa, `${P}-RIVA FUTURA`), false)
  ck('la gara di torneo nel campo nostro e\' sotto "In casa"', contiene(casa, `${P}-RIVA CASA`), true)
  ck('la partita marcata fuori e\' sotto "In trasferta"', contiene(fuori, `${P}-ELIS TEST`), true)
  ck('la partita marcata casa e\' sotto "In casa"', contiene(casa, `${P}-CASA TEST`), true)

  // --- controlli negativi ---
  // Rompono deliberatamente il DOM e verificano che il file se ne accorga: un'asserzione che non
  // puo' diventare rossa non ha testato niente
  console.log('--- controlli negativi ---')
  await evalJS(`(() => {
    const gr = [...document.querySelectorAll('section.card')]
      .find(s => [...s.querySelectorAll('h2')].some(h => (h.innerText||'').trim() === 'Prossima gara'))
    const riga = gr && [...gr.querySelectorAll('.match-row')]
      .find(r => r.querySelector('.team')?.innerText.includes('${P}-RIVA FUTURA'))
    if (riga) riga.remove()
    return null })()`)
  const dopoRottura = await evalJS(LEGGI_PANORAMICA)
  ck('CONTROLLO NEGATIVO: tolta la riga dal DOM, il file se ne accorge',
     contiene(righeDi(dopoRottura, 'In trasferta'), `${P}-RIVA FUTURA`), false)
  ck('CONTROLLO NEGATIVO: senza manomissione la riga c\'era', contiene(fuori, `${P}-RIVA FUTURA`), true)

  console.log('\n--- console della pagina ---')
  const hostSottoTest = (() => { try { return new URL(BASE).host } catch (e) { return '' } })()
  const hostDi = riga => { const u = String(riga).split(' | ')[1]; if (!u) return ''
    try { return new URL(u).host } catch (e) { return '' } }
  const esterni = erroriConsole.filter(e => /Failed to load resource/.test(e)
    && hostDi(e) && hostDi(e) !== hostSottoTest)
  const reali = erroriConsole.filter(e => !esterni.includes(e))
    .filter(e => !/favicon|DevTools|Download the Vue|Failed to load resource: the server responded with a status of 40/i.test(e))
  console.log(reali.length ? reali.slice(0, 12).join('\n') : '  nessun errore in console')
  if (esterni.length) {
    console.log(`  (${esterni.length} errori di rete NON contati, host esterni al test: `
      + [...new Set(esterni.map(hostDi))].filter(Boolean).join(', ') + ')')
  }

  const rossi = risultati.filter(r => !r.ok)
  console.log(`\n  ${risultati.length - rossi.length} passati, ${rossi.length} falliti, ${reali.length} errori in console`)
  await send('Browser.close').catch(() => {})
  chrome.kill('SIGKILL')
  process.exit(rossi.length || reali.length ? 1 : 0)
})().catch(e => {
  console.error('ERRORE:', e.message)
  try { require('child_process').execSync(`pkill -f remote-debugging-port=${PORT}`) } catch (x) {}
  process.exit(2)
})
