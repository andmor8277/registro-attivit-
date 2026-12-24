// Sonda E2E: export PDF e JPEG della SINGOLA gara nel foglio delle convocazioni, con Chrome
// headless su DEV. Il wrapper e' verifica_ui_export_gara.sh (crea weekend e partita di prova,
// pulisce dopo); questa sonda non tocca dati via API.
//
// Perche' esiste, accanto a verifica_ui_export_jpeg.sh (che prova che la JPEG sia l'immagine del
// PDF per i TRE documenti del titolare): da che' il foglio del weekend ha DUE livelli di export --
// il foglio INTERO (bottoni in alto) e la SINGOLA gara (bottoni PDF/JPG nel pannello della gara).
// Un grep sul chunk dimostra che il testo e' distribuito, non che il bottone esporti davvero:
// qui si clicca e si conta cosa finisce nella cartella download (Browser.setDownloadBehavior) e
// che blob passa da URL.createObjectURL, che e' la strada di ENTRAMBI gli export (PDF via doc.save,
// JPEG via scaricaBlob). Il nome del file scaricato e' esso stesso un'asserzione: deve dire QUALE
// gara (Convocazione_<categoria>_<data gara>), altrimenti due export dello stesso weekend finiscono
// in cartella con un (1) appeso.
//
// La pagina AUTO-APRE la prima convocazione attiva al mount: la sonda aspetta la tab che porta
// l'avversario del weekend di prova, perche' "tabs > 0" vede le tab del foglio auto-aperto mentre
// creaConvocazioneDaWeekend ancora lavora, e esporterebbe il foglio sbagliato (succeso davvero:
// il PDF usciva con la data del foglio demo invece che di quello di prova).
// Sonda E2E: export PDF e JPEG della SINGOLA gara nel foglio delle convocazioni.
// Flusso: login mister -> /convocazioni/19 -> click sulla chip del weekend di prova -> il foglio
// si apre -> i due bottoni PDF/JPG ci sono nel pannello della gara -> click PDF -> click JPG.
// La verifica NON e' "il bottone e' dipinto": spia URL.createObjectURL (entrambi gli export
// passano da li') e conta i file che finiscono nella cartella download di Chrome.
const { spawn } = require('child_process')
const fs = require('fs')
const PORT = 9435
const BASE = process.argv[6] || 'http://192.168.178.133:3000'
const USER = process.argv[3] || 'demo_tornei_mister1'
const PW = process.argv[2]
const CAT = process.argv[4] || '19'
const NOME_WEEKEND = process.argv[5] || 'PROBE export gara'
const DLDIR = '/tmp/opencode/ui-export-gara'
fs.rmSync(DLDIR, { recursive: true, force: true })
fs.mkdirSync(DLDIR, { recursive: true })
const chrome = spawn('/usr/bin/google-chrome-stable', [
  '--headless=new', '--no-sandbox', '--disable-gpu', '--disable-dev-shm-usage',
  `--remote-debugging-port=${PORT}`, '--window-size=1280,900',
  `--user-data-dir=/tmp/opencode/chrome-sonda-export-gara-${process.pid}`,
  '--no-first-run', '--no-default-browser-check',
  `${BASE}/login`
])
const sleep = ms => new Promise(r => setTimeout(r, ms))
let ws = null, wsB = null, mid = 0
const send = (sock, id, method, params={}) => new Promise((res, rej) => {
  sock.send(JSON.stringify({id, method, params}))
  const h = ev => { const d = JSON.parse(ev.data); if (d.id === id) { sock.removeEventListener('message', h); d.error ? rej(new Error(JSON.stringify(d.error))) : res(d.result) } }
  sock.addEventListener('message', h)
})
async function attacca() {
  let page = null
  for (let i = 0; i < 30 && !page; i++) {
    await sleep(500)
    try {
      const list = await fetch(`http://127.0.0.1:${PORT}/json/list`).then(r => r.json())
      page = list.find(t => t.type === 'page' && (t.url || '').startsWith(BASE))
        || list.find(t => t.type === 'page' && /^https?:/.test(t.url || ''))
    } catch {}
  }
  if (!page) throw new Error('nessun target http vivo')
  if (ws) { try { ws.close() } catch {} }
  ws = new WebSocket(page.webSocketDebuggerUrl)
  await new Promise(r => ws.onopen = r)
  if (!wsB) {
    const ver = await fetch(`http://127.0.0.1:${PORT}/json/version`).then(r => r.json())
    wsB = new WebSocket(ver.webSocketDebuggerUrl)
    await new Promise(r => wsB.onopen = r)
    // I download vanno in DLDIR: senza questo, headless li butta nel profilo o li rifiuta
    await send(wsB, 9001, 'Browser.setDownloadBehavior', { behavior: 'allow', downloadPath: DLDIR, eventsEnabled: true })
  }
  mid = 0
  await send(ws, ++mid, 'Page.enable'); await send(ws, ++mid, 'Runtime.enable')
}
const evalSicuro = async (expr, awaitPromise=false) => {
  try {
    return (await send(ws, ++mid, 'Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise })).result.value
  } catch (e) {
    if (!/navigated or closed/i.test(e.message)) throw e
    console.log('  [cdp] target ricaricato: riattacco e riprovo')
    await attacca()
    await sleep(1500)
    return (await send(ws, ++mid, 'Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise })).result.value
  }
}
let pass = 0, fail = 0
const ck = (nome, ok) => { if (ok) { pass++; console.log(`  ok ${nome}`) } else { fail++; console.log(`  FAIL ${nome}`) } }
const aspettaFile = async (suffisso, timeoutMs = 25000) => {
  const t0 = Date.now()
  while (Date.now() - t0 < timeoutMs) {
    const f = fs.readdirSync(DLDIR).filter(x => x.endsWith(suffisso) && !x.endsWith('.crdownload'))
    if (f.length) return f
    await sleep(500)
  }
  return []
}
;(async () => {
  await attacca()
  const consoleErrs = []
  ws.addEventListener('message', ev => { const d = JSON.parse(ev.data)
    if (d.method === 'Runtime.consoleAPICalled' && d.params.type === 'error') consoleErrs.push(d.params.args.map(a => a.value || a.description || '').join(' '))
  })

  // 1. login col form (toggle credenziali -> submit del form, MAI il bottone Google)
  await sleep(2000)
  const path1 = await evalSicuro(`(async () => {
    const u = document.querySelector('#username')
    const p = document.querySelector('#password')
    if (!u || !p) return 'FORM MANCA: ' + location.pathname
    const toggle = document.querySelector('.btn-credenziali')
    if (toggle && toggle.getAttribute('aria-expanded') !== 'true') { toggle.click(); await new Promise(r => setTimeout(r, 400)) }
    const set = (el, v) => { const s = Object.getOwnPropertyDescriptor(window.HTMLInputElement.prototype, 'value').set; s.call(el, v); el.dispatchEvent(new Event('input', { bubbles: true })) }
    set(u, ${JSON.stringify(USER)}); set(p, ${JSON.stringify(PW)})
    const btn = document.querySelector('form.login-form button[type="submit"]')
    if (!btn) return 'SUBMIT MANCA'
    btn.click(); await new Promise(r => setTimeout(r, 3000))
    return location.pathname
  })()`, true)
  ck('login mister col form riuscito (path: ' + path1 + ')', !/FORM MANCA|SUBMIT MANCA/.test(path1) && path1 !== '/login')

  // 2. pagina Convocazioni della categoria + click sulla chip del weekend di prova.
  //    La lista weekend carica una getWeekendPartite PER weekend in sequenza: la chip arriva
  //    dopo secondi, e la pagina nel frattempo AUTO-APRE la prima convocazione attiva
  //    (onMounted -> caricaConvocazione(convocazioniAttive[0])): per questo l'attesa e' con
  //    retry e non un colpo solo.
  await evalSicuro(`location.href = '${BASE}/convocazioni/${CAT}'`)
  await sleep(4000)
  const foglioAperto = await evalSicuro(`(async () => {
    let trovata = false
    for (let i = 0; i < 30 && !trovata; i++) {
      const chip = [...document.querySelectorAll('.wk-new')].find(c => c.textContent.includes(${JSON.stringify(NOME_WEEKEND)}))
      if (chip) { chip.click(); trovata = true; break }
      await new Promise(r => setTimeout(r, 500))
    }
    if (!trovata) return 'CHIP MANCA'
    // Le tab del foglio AUTO-APERTO (onMounted -> prima convocazione attiva) sono gia' montate
    // mentre creaConvocazioneDaWeekend ancora lavora: aspettare "tabs > 0" vede QUELLE e la
    // sonda esporta il foglio sbagliato. La tab giusta porta l'avversario del weekend di prova.
    for (let i = 0; i < 30; i++) {
      const tabs = [...document.querySelectorAll('.gtab')].map(t => t.textContent.trim())
      if (tabs.some(t => t.includes('PROBE AVVERSARIO'))) return { gare: tabs.length, tabs }
      await new Promise(r => setTimeout(r, 500))
    }
    return 'TAB MANCANO'
  })()`, true)
  ck('la chip del weekend apre il foglio (' + (foglioAperto && foglioAperto.gare) + ' gare)', foglioAperto && typeof foglioAperto === 'object' && foglioAperto.gare >= 1)

  // 3. i due bottoni PDF/JPG ci sono nel pannello della gara
  const bottoni = await evalSicuro(`(() => {
    const b = [...document.querySelectorAll('.btn-export-gara')]
    return { n: b.length, testi: b.map(x => x.textContent.trim()) }
  })()`)
  ck('i bottoni PDF e JPG della singola gara ci sono (' + (bottoni && bottoni.testi.join(' | ')) + ')', bottoni && bottoni.n === 2)

  // 4. spia createObjectURL: entrambi gli export passano da li' (PDF via doc.save, JPEG via
  //    scaricaBlob). Senza questo verificherei solo che il bottone e' dipinto.
  await evalSicuro(`(() => {
    window.__scaricati = []
    const orig = URL.createObjectURL.bind(URL)
    URL.createObjectURL = function(blob) { window.__scaricati.push({ size: blob.size, type: blob.type }); return orig(blob) }
    return 'spia installata'
  })()`)

  // 5. click PDF -> blob application/pdf + file .pdf nella cartella download
  await evalSicuro(`(async () => {
    const b = [...document.querySelectorAll('.btn-export-gara')].find(x => x.textContent.trim() === 'PDF')
    b.click(); await new Promise(r => setTimeout(r, 2500))
    return 'click pdf'
  })()`, true)
  const blobPdf = await evalSicuro(`window.__scaricati[0] || null`)
  const filePdf = await aspettaFile('.pdf')
  ck('export PDF della gara: blob ' + (blobPdf ? blobPdf.type + ' ' + blobPdf.size + 'B' : 'ASSENTE'),
     blobPdf && blobPdf.type === 'application/pdf' && blobPdf.size > 1000)
  ck('il PDF e\' davvero scaricato (' + (filePdf[0] || 'nessuno') + ')', filePdf.length >= 1 && /^Convocazione_Pulcini_09-01-2027\.pdf$/.test(filePdf[0]))

  // 6. click JPG -> blob image/jpeg + file .jpg
  await evalSicuro(`(async () => {
    const b = [...document.querySelectorAll('.btn-export-gara')].find(x => x.textContent.trim() === 'JPG')
    b.click(); await new Promise(r => setTimeout(r, 2500))
    return 'click jpg'
  })()`, true)
  const blobJpg = await evalSicuro(`window.__scaricati[1] || null`)
  const fileJpg = await aspettaFile('.jpg')
  ck('export JPG della gara: blob ' + (blobJpg ? blobJpg.type + ' ' + blobJpg.size + 'B' : 'ASSENTE'),
     blobJpg && blobJpg.type === 'image/jpeg' && blobJpg.size > 1000)
  ck('la JPG e\' davvero scaricata (' + (fileJpg[0] || 'nessuno') + ')', fileJpg.length >= 1 && /^Convocazione_Pulcini_09-01-2027\.jpg$/.test(fileJpg[0]))

  // 7. nessun errore console
  ck('nessun errore JS nella pagina', consoleErrs.length === 0)
  if (consoleErrs.length) consoleErrs.slice(0, 5).forEach(e => console.log('    [console] ' + e.slice(0, 140)))

  console.log(`\n  ${pass} passati, ${fail} falliti`)
  chrome.kill()
  process.exit(fail === 0 ? 0 : 1)
})().catch(e => { console.error('SONDA FALLITA:', e.message); chrome.kill(); process.exit(1) })
