// misura_pdf_lavagna.cjs — il PDF degli allenamenti rispecchia le dimensioni della lavagna?
//
// Il titolare (30/11/2026): «il pdf degli allenamenti non rispecchia al 100% le dimensioni, alcuni
// elementi sono piu' grandi, soprattutto quando utilizzo metà campo». Questo arnese non ragiona sul
// codice: MISURA lo STESSO elemento nei due posti dove viene dipinto e confronta quanto spazio del
// campo occupa.
//
//   SCHERMO  = la lavagna VERA (frontend/public/lavagna-20250702.html, Konva) dentro un iframe grande
//            come lo mette TacticalBoard.vue (altezza chiesta alla lavagna stessa con requestSize /
//            requestHeight). Si legge il Rect del campo e il getClientRect() dei nodi Konva.
//   PDF      = LE FUNZIONI VERE di Allenamenti.vue (`drawFieldCanvas`, `drawElementsCanvas` e
//            `scalaElementiExport`, estratte dal .vue, NON riscritte) su un canvas 800x518, cioe'
//            l'immagine che finisce nel documento. Un elemento alla volta su canvas pulito, inchiostro
//            contato con soglia alpha >= 128 (senza soglia l'antialiasing regala ~0.75 px per lato e
//            un giocatore da 46.5 diventa 48: un difetto inventato dal modo di cercare).
//
// Due domande, perche' sono due difetti diversi:
//  (a) il rapporto CAMBIA con la larghezza della lavagna? Se si', il documento dipende dallo schermo
//      del mister: la colpa e' del RIFERIMENTO delle dimensioni (scalaElementiExport).
//  (b) a parita' di larghezza un tipo sta lontano dalla mediana? Se si', quel tipo ha una COSTANTE
//      sua in uno dei due renderer (fu cosi' per il `text`: 20px nell'export, 16 sulla lavagna).
//
// Le mediane si calcolano sui soli tipi "pixel", e la famiglia di ogni tipo e' DERIVATA dalla misura
// (se la sua larghezza a schermo non si muove al variare della lavagna e' definita in pixel; se segue
// il campo -- linee e frecce -- e' una percentuale e la scala non la tocca). Un elenco scritto a mano
// qui invecchierebbe il giorno che un tipo cambia modo di essere disegnato.
//
// Uscita: 0 se nessun difetto aperto, 1 se ce n'e' uno. Le righe che non misurano niente (tipo senza
// inchiostro, campo non riconosciuto, mediana sola) sono DIFETTI, non verdi.
//
// NON SCRIVE NULLA su DEV: la lavagna viene aperta in un iframe proprio, senza login e senza DB.
// NON e' nella suite: vuole Chrome e DEV raggiungibile, come verifica_ui_lavagna.sh.
'use strict'
const fs = require('fs')
const path = require('path')
const { spawn } = require('child_process')

const BASE = process.env.THOF_UI_BASE || 'http://192.168.178.133:3000'
const PORT = Number(process.env.THOF_UI_PORT || 9237)   // sua: mai in parallelo con gli altri test UI
const OUT = process.env.THOF_UI_OUT || '/tmp/opencode/misura-pdf-lavagna'
const REPO = process.env.THOF_REPO || path.resolve(__dirname, '..', '..')
const F_ALLEN = path.join(REPO, 'frontend/src/features/allenamenti/Allenamenti.vue')
const LARGHEZZE = (process.env.THOF_LARGHEZZE || '1200,1000,800,650,390').split(',').map(Number)

const sleep = ms => new Promise(r => setTimeout(r, ms))
let ws, nextId = 1
const pending = new Map()
function send(method, params = {}) {
  const id = nextId++
  return new Promise((resolve, reject) => { pending.set(id, { resolve, reject }); ws.send(JSON.stringify({ id, method, params })) })
}
async function evalJS(expression, { awaitPromise = false } = {}) {
  const r = await send('Runtime.evaluate', { expression, awaitPromise, returnByValue: true })
  if (r.exceptionDetails) throw new Error('ECCEZIONE IN PAGINA: ' + (r.exceptionDetails.exception?.description || r.exceptionDetails.text))
  return r.result.value
}

// ───────────────────────── estrazione delle FUNZIONI VERE dal .vue ─────────────────────────
// Non le riscrivo: "aggiornare il PDF" con una copia a mente e' il modo in cui il test misura la copia.
// Le àncore sono asserite: un refactoring che sposta la funzione deve far fallire QUESTO script, non
// misurare in silenzio una funzione che non c'e' piu'.
function estrai(src, firma, nome) {
  const i = src.indexOf(firma)
  if (i < 0) throw new Error(`àncora assente: ${firma} (la funzione ${nome} non e' piu' nel .vue: aggiornare l'estrazione)`)
  const start = src.indexOf('{', i)
  let depth = 0, j = start
  for (; j < src.length; j++) {
    if (src[j] === '{') depth++
    else if (src[j] === '}') { depth--; if (depth === 0) { j++; break } }
  }
  const corpo = src.slice(i, j)
  // la funzione deve chiudere con le GRAFFE e compitare: il corpo tagliato a meta' darebbe un
  // "Unexpected token" che sembra un difetto dell'app
  new Function(corpo + `; return ${nome}`)
  return corpo
}
const srcVue = fs.readFileSync(F_ALLEN, 'utf8')
const COST_MANNEQUIN = (() => {
  // il punto e virgola FINALE non c'e' (misurato: la riga finisce con `Z'`): l'àncora deve reggere
  // entrambi, perche' un'àncora piu' stretta del file dice "àncora assente" su un file giusto
  const m = srcVue.match(/const MANNEQUIN_SVG_PATH = ('[^']*')\s*;?/m)
  if (!m) throw new Error('àncora assente: const MANNEQUIN_SVG_PATH')
  return m[1]
})()
const F_DRAW_FIELD = estrai(srcVue, 'function drawFieldCanvas(', 'drawFieldCanvas')
const F_DRAW_EL = estrai(srcVue, 'function drawElementsCanvas(', 'drawElementsCanvas')
// LA REGOLA DELLE DIMENSIONI, non una sua copia: se qualcuno rimette un 800 fisso nell'export,
// qui deve sparire il nome e questo script deve morire nominando l'àncora. Misurare con una scala
// riscritta a mano sarebbe il falso verde di sempre: verde anche con la regola sbagliata nel .vue
const F_SCALA = estrai(srcVue, 'function scalaElementiExport(', 'scalaElementiExport')
// la funzione legge REF_BOARD_W dal modulo: iniettata da sola andrebbe a vuoto sul fallback
// (ReferenceError solo quando la larghezza reale manca, cioe' nel caso in cui serve di piu')
const COST_REF_BOARD = (() => {
  const m = srcVue.match(/^const REF_BOARD_W = \d+\s*;?/m)
  if (!m) throw new Error("àncora assente: const REF_BOARD_W")
  return m[0]
})()
console.log(`  estratte dal .vue: drawFieldCanvas (${F_DRAW_FIELD.length} char), drawElementsCanvas (${F_DRAW_EL.length} char), scalaElementiExport (${F_SCALA.length} char), MANNEQUIN_SVG_PATH`)

// Un elemento per tipo, tutti allo stesso centro: cio' che si misura e' quanto GRANDE, non dove sta
const TIPI = ['player', 'player-bib', 'player-jolly', 'gk', 'ball', 'cone', 'disc', 'flag', 'ring',
              'ladder', 'hurdle', 'mannequin', 'zone', 'coord', 'pole', 'goal', 'text',
              'line', 'pass', 'dribble', 'wallpass', 'shot', 'movement']
function elemento(tipo) {
  const base = { tipo, x: 50, y: 50, colore: '#e11d48', rotazione: 0, scaleX: 1, scaleY: 1 }
  if (['line', 'pass', 'dribble', 'wallpass', 'shot', 'movement'].includes(tipo))
    return { ...base, x1: 40, y1: 50, x2: 60, y2: 50 }
  if (tipo === 'text') return { ...base, text: 'Testo' }
  if (['player', 'player-bib'].includes(tipo)) return { ...base, numero: 7 }
  return base
}

;(async () => {
  fs.rmSync(OUT, { recursive: true, force: true })
  fs.mkdirSync(OUT + '/profile', { recursive: true })
  const chrome = spawn('/usr/bin/google-chrome-stable', [
    '--headless=new', `--remote-debugging-port=${PORT}`, '--no-sandbox', '--disable-gpu',
    '--disable-dev-shm-usage', '--hide-scrollbars', `--user-data-dir=${OUT}/profile`,
    '--window-size=1600,1200', `--unsafely-treat-insecure-origin-as-secure=${BASE}`, 'about:blank',
  ], { stdio: 'ignore' })
  process.on('exit', () => { try { chrome.kill('SIGKILL') } catch (e) {} })

  let lista = null
  for (let i = 0; i < 40 && !lista; i++) {
    await sleep(300)
    try { lista = await (await fetch(`http://127.0.0.1:${PORT}/json`)).json() } catch (e) {}
  }
  if (!lista) { console.log('  Chrome non risponde: il verdetto sotto non esiste'); process.exit(1) }
  const target = lista.find(t => t.type === 'page')
  ws = new WebSocket(target.webSocketDebuggerUrl)
  ws.onmessage = e => {
    const m = JSON.parse(e.data)
    if (m.id && pending.has(m.id)) { const p = pending.get(m.id); pending.delete(m.id); m.error ? p.reject(new Error(JSON.stringify(m.error))) : p.resolve(m.result) }
  }
  await new Promise(r => { ws.onopen = r })
  await send('Runtime.enable'); await send('Page.enable')

  async function pagina(url) { await send('Page.navigate', { url }); await sleep(1500) }

  // ── 1) LA LAVAGNA VERA, allargata come la mette il mister ──
  // L'iframe viene creato da noi con la STESSA regola di TacticalBoard.vue: altezza = quella che la
  // lavagna chiede (requestHeight), minimo 240. Cosi' il campo a schermo e' quello reale, non uno ipotizzato
  async function misuraSchermo(W, modo) {
    await pagina(`${BASE}/login`)          // una pagina qualsiasi della stessa origine, per l'iframe same-origin
    const h = await evalJS(`(async () => {
      const W = ${W}
      const f = document.createElement('iframe')
      f.style.cssText = 'width:' + W + 'px;height:60vh;border:0;position:fixed;left:0;top:0'
      f.src = '${BASE}/lavagna-20250702.html?fieldMode=${modo}'
      document.body.appendChild(f)
      const w = f.contentWindow
      // LA STESSA sequenza di TacticalBoard.vue: a iframe caricato si chiede requestSize. Senza, la
      // lavagna non dice l'altezza ideale e il campo resterebbe alto 60vh: misurerei un'altezza inventata
      f.addEventListener('load', () => { try { w.postMessage({ type: 'requestSize' }, '*') } catch (e) {} })
      const risposta = new Promise(res => {
        const on = ev => {
          if (ev.source !== w || !ev.data || ev.data.type !== 'requestHeight') return
          const hh = Math.max(240, Math.round(ev.data.height || 0))
          f.style.height = hh + 'px'
          window.removeEventListener('message', on)
          res({ h: hh, widthReportata: ev.data.width })
        }
        window.addEventListener('message', on)
        setTimeout(() => res({ h: 0, widthReportata: null, tempo: true }), 6000)
      })
      const r = await risposta
      // dopo l'altezza giusta la lavagna si ridisegna (resize + setInterval a riga 350): si lascia
      // convergere, perche' leggere il campo a meta' del ridisegno darebbe numeri plausibili e falsi
      await new Promise(res => setTimeout(res, 1200))
      // LA MODALITA' CAMPO arriva dall'URL: la lavagna legge ?fieldMode (riga 86) e lo mette in
      // fieldMode (riga 115). Esiste anche un postMessage, ma si chiama updateFieldMode (riga 677):
      // inventarne il nome significa misurare il campo intero credendo di misurare meta' campo.
      // Che la modalita' sia presa DAVVERO non si crede ai bottoni: lo asserisce il controllo sul
      // rapporto d'aspetto del campo, qui sotto.
      await new Promise(res => setTimeout(res, 900))
      // gli elementi, con la stessa strada della pagina: loadElements
      w.postMessage({ type: 'loadElements', elements: ${JSON.stringify(TIPI.map(elemento))}, canvasTs: Date.now() }, '*')
      await new Promise(res => setTimeout(res, 900))
      const K = w.Konva
      if (!K || !K.stages || !K.stages.length) return { errore: 'Konva.stages non esposto' }
      const stage = K.stages[0]
      const d = w.document
      const wrap = d.getElementById('canvasWrap')
      // Il rettangolo del CAMPO, preso dalla lavagna stessa. Il campo e' l'UNICO Rect senza riempimento
      // e con il tratto bianco (riga 708); lo sfondo e' un Rect che copre tutto lo stage con fill
      // #1a2535, quindi "il Rect piu' grande con un tratto" puo' essere lo sfondo e dare numeri
      // plausibili e falsi. Dopo lo si crede comunque solo se ha il rapporto d'aspetto che la lavagna
      // stessa usa per quel campo (getFieldRect, riga 189): un picker che sbaglia rettangolo qui si
      // denuncia da solo, invece di misurare in silenzio un rettangolo che non e' il campo.
      const ratioAtteso = ${JSON.stringify(modo)} === 'half' ? (105 / 2) / 68 : 105 / 68
      const candidati = stage.find('Rect').filter(r => {
        const s = String(r.stroke() || ''), f = String(r.fill() || '')
        return /255,\s*255,\s*255/.test(s) && (!f || f === 'null' || f === 'transparent') && r.width() > 40 && r.height() > 40
      }).map(r => ({ w: r.width(), h: r.height(), x: r.x(), y: r.y(), stroke: String(r.stroke()), fill: String(r.fill()) }))
      const field = candidati.length ? candidati.reduce((a, b) => (b.w * b.h > a.w * a.h ? b : a)) : null
      const scarto = field ? Math.abs((field.w / field.h) - ratioAtteso) / ratioAtteso : 9
      // gli elementi NON sono tutti Group: linea e' un Line, testo e' un Text, tondo e quadrato sono
      // Circle/Rect con l'attributo direttamente sul nodo. Cercare solo i Group fa sparire quattro tipi
      // dalla misura, e una misura che non li vede non puo' dire se sono grandi bene o male
      const gruppi = {}
      // Il riquadro di un Group include anhe i figli INVISIBILI: la porta ha un Rect trasparente con
      // listening:true (riga 712) che serve solo a farla afferrare col mouse, e vale 82x46 contro i
      // 76x40 disegnati. Confrontarlo con l'inchiostro del PDF vuol dire dire "-9%" per un oggetto
      // giusto. Si escludono i figli senza riempimento ne' tratto, che sulla carta non esistono, e
      // lo si dice nel verbale (escludeN), perche' un riquadro "aggiustato" a mano e' peggio del suo
      const bboxDi = (nodi) => {
        let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9, n = 0
        for (const c of nodi) {
          let b = null
          try { b = c.getClientRect({ skipTransform: false, includeStroke: true }) } catch (e) {}
          if (!b || !isFinite(b.width) || !isFinite(b.height)) continue
          if (b.width <= 0 && b.height <= 0) continue
          n++
          if (b.x < x0) x0 = b.x; if (b.y < y0) y0 = b.y
          if (b.x + b.width > x1) x1 = b.x + b.width; if (b.y + b.height > y1) y1 = b.y + b.height
        }
        return n ? { w: x1 - x0, h: y1 - y0, n } : null
      }
      const invisibile = (c) => {
        // un Group non ha fill()/stroke(): non e' un disegno, ma NON va escluso, perche' il contenuto
        // sta dentro di lui. Si esclude solo una FORMA senza riempimento ne' tratto
        if (!c || typeof c.fill !== 'function' || typeof c.stroke !== 'function') return false
        const f = String(c.fill() || ''), s = String(c.stroke() || '')
        const niente = (v) => !v || v === 'null' || v === 'transparent' || v === 'undefined' || /^rgba\([^,]+,[^,]+,[^,]+,\s*0\s*\)$/.test(v)
        return niente(f) && niente(s)
      }
      stage.find(n => !!n.getAttr('dataElement')).forEach(n => {
        const t = n.getAttr('dataElement')
        if (gruppi[t]) return
        let b = null
        try { b = n.getClientRect({ skipTransform: false, includeStroke: true }) } catch (e) {}
        if (!b || !isFinite(b.width)) return
        const tutti = Array.from((typeof n.getChildren === 'function' ? n.getChildren() : []) || [])
        const figli = tutti.filter(c => !invisibile(c))
        const pulito = tutti.length ? bboxDi(figli) : null
        gruppi[t] = {
          w: pulito ? pulito.w : b.width, h: pulito ? pulito.h : b.height,
          wGrezzo: b.width, hGrezzo: b.height, x: b.x, y: b.y,
          classe: n.getClassName(), escludeN: tutti.length - figli.length,
        }
      })
      // la modalita' che la lavagna crede di avere: i chip sono div.field-chip[data-mode] (riga 75).
      // Non e' LA prova: la prova e' scarto, perche' un chip attivo dice cosa la lavagna ha in mente,
      // il rapporto d'aspetto del campo dice cosa ha disegnato davvero
      const attivo = Array.from(d.querySelectorAll('.field-chip[data-mode]'))
        .filter(b => (b.className || '').includes('active')).map(b => b.dataset.mode)
      return {
        stageW: stage.width(), stageH: stage.height(), wrapW: wrap.clientWidth, wrapH: wrap.clientHeight,
        iframeH: parseInt(f.style.height, 10), requestHeight: r.h || 0,
        // la larghezza che la lavagna DICHIARA (reportSize) e' quella che l'export usa come
        // riferimento delle dimensioni: se non coincide con stage.width(), la scala dell'export
        // starebbe su un numero che la lavagna non ha mai visto
        widthReportata: r.widthReportata === null ? null : Math.round(r.widthReportata),
        campoDichiarato: attivo.join(',') || 'nessun chip attivo',
        field, nCandidati: candidati.length,
        candidatiMax: candidati.length ? candidati.reduce((a, b) => (b.w * b.h > a.w * a.h ? b : a)) : null,
        ratioAtteso, scarto,
        gruppi, nGruppi: Object.keys(gruppi).length,
      }
    })()`, { awaitPromise: true })
    return h
  }

  // ── 2) IL PDF, con le funzioni vere e LA SCALA CHE USA L'EXPORT ──
  // La scala NON e' riscritta qui: viene da scalaElementiExport, estratta dal .vue. Se la regola
  // cambia, questa misura segue il .vue; se qualcuno la cancella, l'estrazione muore nominandola.
  // Un arnese che si rifacesse la formula per conto proprio misurerebbe la propria copia: verde
  // anche con la regola sbagliata nel file.
  // L'elemento viene disegnato su un canvas PULITO (il campo serve solo per il rettangolo), non in
  // differenza contro il campo: cosi' l'inchiostro contato e' solo suo. E la soglia e' alpha >= 128,
  // perche' l'alone dell'antialiasing aggiunge ~0.75 px per lato: senza soglia un giocatore veniva
  // fuori 48 px contro i 46.5 geometrici della lavagna, e quel 3% sembrava un difetto dell'app.
  async function misuraPdf(modo, boardW) {
    if (!(boardW > 0) || !isFinite(boardW)) throw new Error(`larghezza lavagna non valida per la scala: ${boardW}`)
    await pagina(`${BASE}/login`)
    const installate = await evalJS(`(() => {
      const MANNEQUIN_SVG_PATH = ${COST_MANNEQUIN}
      ${COST_REF_BOARD}
      ${F_DRAW_FIELD}
      ${F_DRAW_EL}
      ${F_SCALA}
      window.__pdf = { drawFieldCanvas, drawElementsCanvas, scalaElementiExport }
      return typeof drawFieldCanvas === 'function' && typeof drawElementsCanvas === 'function' &&
             typeof scalaElementiExport === 'function'
    })()`)
    if (!installate) throw new Error('le funzioni estratte non sono funzioni')
    const pdf = await evalJS(`(() => {
      const CW = 800, CH = Math.round(CW * 68 / 105)
      const c = document.createElement('canvas'); c.width = CW; c.height = CH
      const ctx = c.getContext('2d', { willReadFrequently: true })
      const TIPI = ${JSON.stringify(TIPI)}
      const scala = window.__pdf.scalaElementiExport(CW, ${boardW})
      // parentesi TONDE attorno all'oggetto: senza, la freccia apre un BLOCCO e il due punti del primo
      // campo esplode con "Unexpected token ':'" (e' la classe del difetto, non un caso)
      const elemento = (t) => (${JSON.stringify(Object.fromEntries(TIPI.map(t => [t, elemento(t)])))})[t]
      ctx.clearRect(0, 0, CW, CH)
      const rect = window.__pdf.drawFieldCanvas(ctx, CW, CH, ${JSON.stringify(modo)})
      const out = {}
      for (const t of TIPI) {
        ctx.clearRect(0, 0, CW, CH)
        let err = null
        try { window.__pdf.drawElementsCanvas(ctx, [elemento(t)], rect, scala, 1) } catch (e) { err = String((e && e.message) || e) }
        const im = ctx.getImageData(0, 0, CW, CH).data
        let n = 0, x0 = 1e9, y0 = 1e9, x1 = -1, y1 = -1
        for (let y = 0; y < CH; y++) for (let x = 0; x < CW; x++) {
          if (im[(y * CW + x) * 4 + 3] >= 128) {
            n++; if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y
          }
        }
        out[t] = (x1 < 0) ? { w: 0, h: 0, px: 0, vuoto: true, err } : { w: x1 - x0 + 1, h: y1 - y0 + 1, x0, y0, px: n, err }
      }
      return { CW, CH, rect, scala, out }
    })()`)
    if (!pdf.rect || !pdf.rect.fw || !pdf.rect.fh) throw new Error('drawFieldCanvas non ha restituito il rettangolo')
    // la STESSA regola di credibilita' usata per lo schermo, applicata al lato PDF: se il rettangolo
    // che drawFieldCanvas dichiara non ha il rapporto d'aspetto di quel campo, la misura non parte
    const ratioAtteso = modo === 'half' ? (105 / 2) / 68 : 105 / 68
    const scarto = pdf.rect ? Math.abs((pdf.rect.fw / pdf.rect.fh) - ratioAtteso) / ratioAtteso : 9
    if (scarto >= 0.02) {
      throw new Error(`drawFieldCanvas dichiara un campo ${(pdf.rect.fw / pdf.rect.fh).toFixed(3)} per '${modo}', ` +
                      `atteso ${ratioAtteso.toFixed(3)} (scarto ${(100 * scarto).toFixed(1)}%)`)
    }
    return pdf
  }

  // ── 3) il confronto, per modalita' e per larghezza della lavagna ──
  const MODI = (process.env.THOF_MODI || 'full,half').split(',')
  const larghe = LARGHEZZE
  const rapporto = {}
  const campi = {}
  for (const modo of MODI) {
    rapporto[modo] = {}
    console.log(`\n########## modalita' ${modo.toUpperCase()} ##########`)

    // Prima tutti gli SCHERMI: la larghezza reale della lavagna e' l'INPUT della scala dell'export,
    // quindi va misurata prima di chiedere al PDF quanto e' grande qualcosa
    const schermi = {}
    for (const W of larghe) {
      const s = await misuraSchermo(W, modo)
      if (s.errore) {
        console.log(`  lavagna a ${W}px ${modo}: MISURA IMPOSSIBILE (${s.errore})`)
        continue
      }
      if (!s.field || s.scarto >= 0.02) {
        console.log(`  lavagna a ${W}px ${modo}: CAMPO NON RICONOSCIUTO ` +
                    `(candidati ${s.nCandidati}, il piu' grande ${s.candidatiMax ? s.candidatiMax.w.toFixed(1) + 'x' + s.candidatiMax.h.toFixed(1) + ' stroke=' + s.candidatiMax.stroke + ' fill=' + s.candidatiMax.fill : 'nessuno'}, ` +
                    `rapporto atteso ${s.ratioAtteso.toFixed(3)}, scarto ${s.scarto.toFixed(3)} >= 0.02)`)
        continue
      }
      // la scala dell'export prende boardWidth, cioe' il `width` che la lavagna manda con
      // requestHeight (reportSize). Se quel numero non coincide con stage.width() -- che e' cio' su
      // cui la lavagna ha disegnato il campo -- la scala lavorerebbe su una larghezza mai vista
      if (!(s.widthReportata > 0)) {
        console.log(`  lavagna ${W}px ${modo}: la lavagna NON ha dichiarato la sua larghezza (requestSize/reportSize): la scala dell'export non avrebbe riferimento`)
        continue
      }
      if (Math.abs(s.widthReportata - s.stageW) > 1) {
        console.log(`  lavagna ${W}px ${modo}: la lavagna dichiara ${s.widthReportata}px ma lo stage e' ${s.stageW}px: la scala dell'export non e' la larghezza disegnata`)
        continue
      }
      schermi[W] = s
      const k = s.nGruppi
      console.log(`\n  lavagna ${W}px ${modo} [chip: ${s.campoDichiarato}; la prova e' il rapporto, non il chip]: stage ${s.stageW}x${s.stageH}, ` +
                  `dichiarata ${s.widthReportata}px, iframe ${s.iframeH}px (richiesto ${s.requestHeight}), ` +
                  `campo ${s.field.w.toFixed(1)}x${s.field.h.toFixed(1)} = ${(100 * s.field.w / s.stageW).toFixed(1)}% della larghezza, ` +
                  `rapporto ${(s.field.w / s.field.h).toFixed(3)} contro ${s.ratioAtteso.toFixed(3)} (scarto ${(100 * s.scarto).toFixed(1)}%)  [elementi ${k}/${TIPI.length}]`)
      if (k < TIPI.length) console.log(`    ATTENZIONE: letti ${k} elementi su ${TIPI.length}: il confronto sarebbe parziale`)
      // un riquadro "aggiustato" deve restare contestabile: si dice QUALI tipi sono stati ristretti
      const escl = TIPI.filter(t => s.gruppi[t] && s.gruppi[t].escludeN > 0)
      if (escl.length) console.log('    riquadri senza i figli invisibili (area acchiappa del mouse): ' +
        escl.map(t => `${t} ${s.gruppi[t].wGrezzo.toFixed(0)}x${s.gruppi[t].hGrezzo.toFixed(0)} -> ${s.gruppi[t].w.toFixed(0)}x${s.gruppi[t].h.toFixed(0)}`).join(', '))
    }

    // Poi il PDF, UNA VOLTA PER LAVAGNA: la scala dipende dalla larghezza reale, quindi "il PDF"
    // non esiste come misura unica, esiste per ogni larghezza di schermo del mister.
    // Si itera `larghe` e si scarta cio' che non ha una lavagna credibile dietro: iterare le chiavi
    // dell'oggetto misurato sembrava equivalente, ma qui la lista delle larghezze e' l'input del
    // test e deve restare una cosa sola
    for (const W of larghe) {
      const s = schermi[W]
      if (!s) continue
      let pdf = null
      try {
        pdf = await misuraPdf(modo, s.widthReportata)
      } catch (e) {
        // il lato PDF e' la premessa: senza, una tabella di lineette farebbe credere "il PDF va bene"
        console.log(`    PDF con lavagna a ${W}px: INAFFIDABILE (${e.message})`)
        continue
      }
      campi['pdf-' + modo + '-' + W] = { fw: pdf.rect.fw, fh: pdf.rect.fh, CW: pdf.CW, CH: pdf.CH, scala: pdf.scala, boardW: s.widthReportata }
      console.log(`    PDF con lavagna a ${W}px: canvas ${pdf.CW}x${pdf.CH}, scala ${pdf.scala.toFixed(4)} (= ${pdf.CW}/${s.widthReportata}), ` +
                  `campo ${pdf.rect.fw.toFixed(1)}x${pdf.rect.fh.toFixed(1)} = ${(100 * pdf.rect.fw / pdf.CW).toFixed(1)}% della larghezza dell'immagine`)
      rapporto[modo][W] = {}
      for (const t of TIPI) {
        const a = s.gruppi[t], b = pdf.out[t]
        if (!a || !b) continue
        // quanto spazio del CAMPO occupa l'elemento: e' la sola cosa confrontabile fra due sistemi di
        // pixel diversi (lo schermo del mister e il canvas dell'export)
        const fSchermo = a.w / s.field.w
        const fPdf = b.w / pdf.rect.fw
        // cosa avrebbe dato il vecchio riferimento fisso a 800: il rapporto e' proporzionale alla
        // scala, e la scala vecchia era CW/800 contro CW/boardW, quindi si moltiplica per boardW/800
        rapporto[modo][W][t] = {
          schW: a.w, pdfW: b.w, fSchermo, fPdf, rapporto: fPdf / fSchermo,
          vecchio: (fPdf / fSchermo) * s.widthReportata / 800,
          hSchermo: a.h, hPdf: b.h, px: b.px, vuoto: !!b.vuoto, err: b.err || null,
        }
      }
    }
  }

  const misurate = Object.values(rapporto).some(m => Object.keys(m).length)
  if (!misurate) { console.log('\n  NESSUNA MISURA: il verdetto sotto non esiste'); process.exit(1) }

  // CLASSIFICAZIONE MECCANICA dei tipi, non un elenco scritto a mano: un tipo e' 'pixel' se la sua
  // larghezza a schermo NON si muove al variare della larghezza della lavagna (e' la famiglia su cui
  // la scala dell'export deve agire), 'campo' se segue il campo (linee e frecce: la lunghezza e' una
  // percentuale, non un numero di pixel, e la scala non la tocca). La soglia sta in mezzo: il campo
  // qui varia di ~4x, quindi un tipo che lo segue cambia di molto; il jitter di misura e' ~1 px.
  const famiglie = {}
  for (const modo of MODI) {
    for (const t of TIPI) {
      const sw = larghe.map(W => ((rapporto[modo][W] || {})[t] || {}).schW).filter(x => x > 1)
      if (sw.length < 2) continue
      const mn = Math.min(...sw), mx = Math.max(...sw)
      famiglie[modo + '|' + t] = (mx - mn) / mx > 0.15 ? 'campo' : 'pixel'
    }
  }
  function famiglia(modo, t) { return famiglie[modo + '|' + t] || null }

  for (const modo of MODI) {
    const largheMisurate = larghe.filter(W => Object.keys(rapporto[modo][W] || {}).length)
    console.log(`\n=== ${modo.toUpperCase()}: quanto il PDF e' PIU GRANDE del campo, per tipo (rapporto pdf/campo) ===`)
    console.log('    (1.00 = identico; >1 = nel PDF lelemento occupa piu campo di quanto fa a schermo)')
    console.log('  ' + 'tipo'.padEnd(14) + largheMisurate.map(w => String(w + 'px').padStart(9)).join('') + '   famiglia')
    for (const t of TIPI) {
      const celle = largheMisurate.map(W => {
        const r = rapporto[modo][W] && rapporto[modo][W][t]
        return r ? r.rapporto.toFixed(2).padStart(9) : '        -'
      })
      console.log('  ' + t.padEnd(12) + celle.join('') + '   ' + (famiglia(modo, t) || 'non misurata'))
    }
    console.log(`\n  --- come sarebbe stato CON IL VECCHIO RIFERIMENTO FISSO a 800 px (stessi elementi, stessa lavagna) ---`)
    console.log('  ' + 'tipo'.padEnd(14) + largheMisurate.map(w => String(w + 'px').padStart(9)).join(''))
    for (const t of TIPI) {
      const celle = largheMisurate.map(W => {
        const r = rapporto[modo][W] && rapporto[modo][W][t]
        return r ? r.vecchio.toFixed(2).padStart(9) : '        -'
      })
      console.log('  ' + t.padEnd(12) + celle.join(''))
    }
    console.log(`\n  --- fattore globale, ${modo} (mediana dei soli tipi definiti in PIXEL: sono gli unici su cui la scala agisce) ---`)
    for (const W of largheMisurate) {
      const rs = Object.entries(rapporto[modo][W]).filter(([t, r]) => r.pdfW > 2 && r.schW > 2 && !r.vuoto && famiglia(modo, t) === 'pixel').map(([, r]) => r.rapporto).sort((a, b) => a - b)
      if (!rs.length) continue
      const med = rs[Math.floor(rs.length / 2)]
      console.log(`    lavagna ${String(W).padStart(4)}px -> mediana ${med.toFixed(3)}  ` +
                  `(min ${rs[0].toFixed(2)} = ${(rs[0] / med).toFixed(2)}x la mediana, max ${rs[rs.length - 1].toFixed(2)} = ${(rs[rs.length - 1] / med).toFixed(2)}x, ${rs.length} tipi)`)
    }
  }

  // ── 4) il verdetto, in due domande diverse ──
  console.log('\n================ VERDETTO ================')
  let rossi = 0
  for (const modo of MODI) {
    const largheMisurate = larghe.filter(W => Object.keys(rapporto[modo][W] || {}).length)
    // (a) LA SCALA SEGUE LA LAVAGNA? Le mediane dei tipi in pixel devono restare vicili fra loro:
    //     se la mediana si muove con la larghezza, il documento dipende da quanto e' largo lo schermo
    const medie = []
    for (const W of largheMisurate) {
      const rs = Object.entries(rapporto[modo][W]).filter(([t, r]) => r.pdfW > 2 && r.schW > 2 && !r.vuoto && famiglia(modo, t) === 'pixel').map(([, r]) => r.rapporto)
      if (rs.length >= 3) { rs.sort((a, b) => a - b); medie.push({ W, med: rs[Math.floor(rs.length / 2)] }) }
    }
    if (medie.length < 2) {
      console.log(`  ${modo}: NON abbastanza mediane (${medie.length}) per dire se la scala segue la larghezza: verdetto sospeso, non verde`)
      rossi++
      continue
    }
    const min = Math.min(...medie.map(m => m.med)), max = Math.max(...medie.map(m => m.med))
    const deriva = max / min
    console.log(`  ${modo}: mediana ${medie.map(m => `${m.W}px=${m.med.toFixed(3)}`).join('  ')}  -> deriva ${deriva.toFixed(3)} (max/min)`)
    if (deriva > 1.10) {
      console.log(`    DIFETTO: la scala cambia con la larghezza della lavagna: il documento dipende dallo schermo del mister`)
      rossi++
    } else {
      console.log(`    ok: la scala non dipende piu' dalla larghezza dello schermo`)
    }
    // (b) CI SONO TIPI CON COSTANTI LORO? Ogni tipo in pixel va confrontato con la mediana del
    //     proprio schermo: uno scarto grande dice che i due renderer non usano la stessa misura
    for (const W of largheMisurate) {
      const righe = Object.entries(rapporto[modo][W]).filter(([t, r]) => r.pdfW > 2 && r.schW > 2 && !r.vuoto && famiglia(modo, t) === 'pixel')
      if (righe.length < 3) continue
      const rs = righe.map(([, r]) => r.rapporto).sort((a, b) => a - b)
      const med = rs[Math.floor(rs.length / 2)]
      const fuori = righe.filter(([, r]) => Math.abs(r.rapporto / med - 1) > 0.05)
      if (fuori.length) {
        console.log(`    ${modo} a ${W}px: ${fuori.length} tipi fuori di piu' del 5% dalla mediana ${med.toFixed(3)}: ` +
                    fuori.map(([t, r]) => `${t} ${r.rapporto.toFixed(2)} (${(100 * (r.rapporto / med - 1)).toFixed(0)}%)`).join(', '))
      }
    }
    // (c) TIPI MAI MISURATI: un tipo che non lascia inchiostro o che la lavagna non dipinge non e'
    //     "a posto", e' una riga che non misura niente
    for (const t of TIPI) {
      const visti = largheMisurate.filter(W => rapporto[modo][W][t] && !rapporto[modo][W][t].vuoto && rapporto[modo][W][t].pdfW > 1)
      if (visti.length !== largheMisurate.length) {
        console.log(`    ${modo}: tipo '${t}' misurato su ${visti.length}/${largheMisurate.length} lavagne (inchiostro o nodo assente): riga che non misura`)
        rossi++
      }
    }
  }
  console.log(`\n  lettura: (a) la mediana non deve muoversi con la larghezza, (b) un tipo fuori mediana ha una`)
  console.log('  costante sua in uno dei due renderer, (c) una riga senza inchiostro non e un verde.')
  console.log(`  verdetto: ${rossi === 0 ? 'NESSUN DIFETTO APERTO' : rossi + ' PROBLEMI APERTI'}`)

  await send('Browser.close').catch(() => {})
  chrome.kill('SIGKILL')
  fs.writeFileSync(OUT + '/misura.json', JSON.stringify({ campi, rapporto }, null, 1))
  console.log('\n  verbale completo: ' + OUT + '/misura.json')
  process.exit(rossi === 0 ? 0 : 1)
})().catch(e => { console.log('  ERRORE: ' + e.message); console.log((e.stack || '').split('\n').slice(0, 6).join('\n')); try { ws && ws.close() } catch (x) {} process.exit(1) })
