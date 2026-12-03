#!/usr/bin/env node
/**
 * Esegue LA FUNZIONE VERA della miniatura (`drawElementsCanvas`, estratta da Allenamenti.vue) sul tratto
 * a mano libera, e chiede cosa esce dal pennello.
 *
 * Perche' esiste. La lavagna dipinge lo stesso elemento in QUATTRO posti che non si chiamano fra loro
 * (AGENTS.md, voce "La lavagna tattica ha QUATTRO serializzazioni"): `getElements`, `loadElement`,
 * `createLineElement` e `drawElementsCanvas` in Allenamenti.vue, che e' la miniatura del catalogo E il
 * corpo del PDF degli allenamenti. Il quarto e' l'unico che NESSUN test col browser apre: Chrome guarda
 * il campo, il PDF nessuno lo guarda dal test. Quindi il ramo `free` della miniatura poteva essere
 * scritto in qualsiasi modo -- anche leggendo punti `{x,y}` invece dell'array piatto `[x,y,x,y,...]` che
 * `getElements` serializza davvero -- e tutto sarebbe rimasto verde. Non era teoria: il ramo `free` che
 * c'era PRIMA della penna leggeva `el.points[0].x`, una forma che, misurato il 3/12/2026 su DEV e PROD
 * (`jsonb_typeof` su ogni elemento di `allenamenti.esercizi`), non esiste in nessun esercizio. Un ramo
 * che disegna una forma inesistente e' codice morto che si racconta vivo.
 *
 * Perche' esegue e non confronta testo. Un grep direbbe "la stringa 'free' c'e' nel chunk", che e' la
 * forma piu' antica di falso verde di questo progetto: il testo distribuito non e' il disegno. Qui la
 * funzione viene ESTRATTA dal .vue (stessa `estrai()` di `misura_pdf_lavagna.cjs`, con l'àncora asserita
 * e la verifica che compili) e chiamata con un contesto canvas finto che registra le chiamate. Se il
 * ramo sbaglia la mappa delle coordinate, il `moveTo` esce NaN e questo file lo vede.
 *
 * Le manomissioni sono nel file, non in un secondo arnese: ognuna riscrive UN pezzo del corpo estratto
 * e nomina l'asserzione che DEVE diventare rossa. Una misura che non e' mai diventata rossa davanti al
 * difetto che dice di vedere non e' una misura, e qui la prova costa mezzo secondo invece di venti minuti
 * di Chrome.
 *
 *   node scripts/test/prova_miniatura_lavagna.cjs
 */
'use strict'
const fs = require('fs')
const path = require('path')

const HERE = __dirname
const REPO = process.env.THOF_REPO || path.normalize(path.join(HERE, '..', '..'))
const F_ALLEN = path.join(REPO, 'frontend', 'src', 'features', 'allenamenti', 'Allenamenti.vue')

let pass = 0, fail = 0
function ck(nome, reale, atteso) {
  const ok = String(reale) === String(atteso)
  if (ok) pass++; else fail++
  console.log(`  ${ok ? 'ok  ' : 'FAIL'} ${nome}${ok ? '' : ` -> '${reale}' (atteso '${atteso}')`}`)
}
function ckVero(nome, condizione, dettaglio) {
  const ok = !!condizione
  if (ok) pass++; else fail++
  console.log(`  ${ok ? 'ok  ' : 'FAIL'} ${nome}${ok ? '' : ` -> ${dettaglio}`}`)
}

// ── estrazione: la funzione VERA, non una sua copia ────────────────────────────────────────────────
// Stessa `estrai()` di misura_pdf_lavagna.cjs. L'àncora che non si trova DEVE far morire lo script
// nominandola: un refactoring che sposta la funzione e' il momento esatto in cui questo file smetterebbe
// di misurare qualcosa, e deve dirlo invece di valutare una funzione che non c'e' piu'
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
  // deve chiudere con le GRAFFE e compitare: un corpo tagliato a meta' darebbe un "Unexpected token" che
  // sembra un difetto dell'app, e il modo in cui lo si distingue e' compilarlo ADESSO
  new Function(corpo + `; return ${nome}`)
  return corpo
}

const srcVue = fs.readFileSync(F_ALLEN, 'utf8')
const CORPO = estrai(srcVue, 'function drawElementsCanvas(', 'drawElementsCanvas')
console.log(`  estratto drawElementsCanvas dal .vue: ${CORPO.length} char`)

// la premessa di tutto il resto: se il ramo non c'e', le asserzioni sotto girano a vuoto e il conteggio
// finale sarebbe un verde che non ha misurato niente (il "verde per assenza" gia' registrato in questo repo)
ckVero('il corpo estratto contiene il ramo free (senza questa le asserzioni sotto non misurano niente)',
  /tipo === 'free'/.test(CORPO), 'nessun `tipo === \'free\'` in drawElementsCanvas')

// ── il contesto canvas finto ───────────────────────────────────────────────────────────────────────
// Registra le chiamate e conserva le proprieta' assegnate. I metodi sono quelli che LA FUNZIONE usa (misurato
// con una scansione del corpo: arc, beginPath, closePath, ellipse, fill, fillRect, fillText, lineTo,
// moveTo, quadraticCurveTo, restore, rotate, roundRect, save, scale, setLineDash, stroke, strokeRect,
// translate) -- tenerli elencati qui e' anche una guardia: se il ramo free cominciasse a usare un metodo
// che il contesto vero del browser ha ma questo no, l'eccezione verrebbe attribuita all'app
const METODI = ['save', 'restore', 'beginPath', 'closePath', 'stroke', 'fill', 'moveTo', 'lineTo',
                'quadraticCurveTo', 'bezierCurveTo', 'arc', 'ellipse', 'rect', 'roundRect', 'fillRect',
                'strokeRect', 'translate', 'rotate', 'scale', 'fillText', 'strokeText', 'setLineDash', 'clip']
const PROPRIETA = ['fillStyle', 'strokeStyle', 'lineWidth', 'lineCap', 'lineJoin', 'font', 'globalAlpha',
                   'textAlign', 'textBaseline', 'miterLimit', 'shadowBlur', 'shadowColor', 'filter']
function ctxFinto() {
  const c = { __log: [] }
  for (const m of METODI) c[m] = (...a) => { c.__log.push([m, ...a]) }
  for (const p of PROPRIETA) c[p] = null
  return c
}
const chi = (c, n) => c.__log.filter(r => r[0] === n)

// Il campo: `toX = rect.fx + (xp/100)*rect.fw`. Numeri SCETTI a mano e non "tondi": fx/fy non zero e
// fw/fh diversi fra loro, perche' con fx=fy=0 e fw=fh=100 uno scambio x/y o una percentuale non divisa
// per 100 darebbero comunque numeri plausibili
const RECT = { fx: 10, fy: 20, fw: 400, fh: 300 }
const SCALA = 1
function dipingi(elemento, corpo) {
  const c = ctxFinto()
  let err = null
  try {
    const f = new Function((corpo || CORPO) + '; return drawElementsCanvas')()
    f(c, [elemento], RECT, SCALA, 1)
  } catch (e) { err = String((e && e.message) || e) }
  return { c, err }
}
const numFinito = a => a.every(v => typeof v === 'number' && Number.isFinite(v))

// ── il caso vero: il tratto come lo serializza getElements ──────────────────────────────────────────
// 4 vertici in PERCENTUALI (0-100), perche' e' cosi' che `getElements` scrive `points` nel JSONB
const TRATTO = {
  tipo: 'free', x: 40, y: 40, rotazione: 0, colore: '#f59e0b',
  points: [10, 20, 30, 45, 55, 25, 70, 60],
}
// cio' che deve uscire: toX(10)=10+0.1*400=50, toY(20)=20+0.2*300=80. Con 8 numeri il ciclo addolcisce
// i vertici INTERMI (i=2 e i=4) e chiude l'ultimo con lineTo: due quadraticCurveTo e una lineTo
const ATTESE = { moveTo: 1, quad: 2, lineTo: 1, stroke: 1, primo: [50, 80] }

function misura(c) {
  return {
    moveTo: chi(c, 'moveTo').length,
    quad: chi(c, 'quadraticCurveTo').length,
    lineTo: chi(c, 'lineTo').length,
    stroke: chi(c, 'stroke').length,
    fill: chi(c, 'fill').length,
    primo: chi(c, 'moveTo').length ? [chi(c, 'moveTo')[0][1], chi(c, 'moveTo')[0][2]] : null,
    tuttiFin: chi(c, 'moveTo').concat(chi(c, 'lineTo'), chi(c, 'quadraticCurveTo'))
      .every(r => numFinito(r.slice(1))),
    strokeStyle: c.strokeStyle, lineWidth: c.lineWidth,
    capi: `${c.lineCap}/${c.lineJoin}`,
  }
}

console.log('\n--- 1. il tratto a mano libera nella miniatura (funzione vera dal .vue) ---')
const prima = dipingi(TRATTO)
ckVero('il ramo free esegue senza eccezioni', !prima.err, prima.err)
const m = misura(prima.c)
ck('il tratto apre UN percorso', m.moveTo, ATTESE.moveTo)
ck('il tratto inizia dal PRIMO punto, mappato sulle coordinate del campo (non x,y dell\'elemento)',
  JSON.stringify(m.primo), JSON.stringify(ATTESE.primo))
ck('i vertici intermedi passano da quadraticCurveTo (la curva che addolcisce, come sulla lavagna)',
  m.quad, ATTESE.quad)
ck('l\'ultimo capo e\' raggiunto con lineTo', m.lineTo, ATTESE.lineTo)
ck('il tratto viene TRACCIATO', m.stroke, ATTESE.stroke)
ck('il tratto non viene riempito (e\' una penna, non un cono)', m.fill, 0)
ck('tutte le coordinate passate al pennello sono numeri finiti', m.tuttiFin, 'true')
ck('il colore del tratto arriva al contesto', m.strokeStyle, '#f59e0b')
ck('lo spessore e\' FREE_W (2.5) per la scala data, non 2 di una `line`', m.lineWidth, Math.max(1.5, 2.5 * SCALA))
ck('le estremita\' sono arrotondate, come quando il tratto e\' nato dal dito', m.capi, 'round/round')

console.log('\n--- 2. le altre forme che arrivano dal DB ---')
// la forma che leggeva il ramo PRIMA della penna: punti {x,y}. NON esiste in nessun esercizio (misurato
// su DEV e PROD il 3/12/2026), ma il ramo la tollera appiattendola: "non conosco la forma e quindi non la
// dipingo" e' esattamente il modo in cui un disegno sparisce in silenzio
const TRATTO_OBJ = { tipo: 'free', x: 40, y: 40, colore: '#f59e0b',
  points: [{ x: 10, y: 20 }, { x: 30, y: 45 }, { x: 55, y: 25 }, { x: 70, y: 60 }] }
const conObj = dipingi(TRATTO_OBJ)
ckVero('un tratto con punti {x,y} (forma legacy tollerata) esegue', !conObj.err, conObj.err)
ck('anche con i punti {x,y} le coordinate restano finite (l\'appiattimento funziona)',
  misura(conObj.c).tuttiFin, 'true')
ck('anche con i punti {x,y} il primo moveTo e\' lo stesso del tratto piatto',
  JSON.stringify(misura(conObj.c).primo), JSON.stringify(ATTESE.primo))

// un solo segmento: `points` assente, i due capi soli (e' cosi' che un elemento della lavagna vecchia
// puo' arrivare a terra, e `line` ha lo stesso fallback)
const DUE_CAPI = { tipo: 'free', x: 40, y: 40, colore: '#f59e0b', x1: 10, y1: 20, x2: 70, y2: 60 }
const conCapi = dipingi(DUE_CAPI)
ckVero('un tratto con i soli x1..y2 viene comunque dipinto (il fallback c\'e\')',
  misura(conCapi.c).stroke, 1)

// il guard: meno di quattro numeri NON e' un tratto, e inventarselo sarebbe peggio di non dipingerlo
const TRONCO = { tipo: 'free', x: 40, y: 40, colore: '#f59e0b', points: [10, 20] }
const troncato = dipingi(TRONCO)
ck('un tratto con un punto solo NON viene dipinto (niente segmento inventato)', misura(troncato.c).stroke, 0)
const SENZA = { tipo: 'free', x: 40, y: 40, colore: '#f59e0b' }
ck('un tratto senza punti e senza capi NON viene dipinto', dipingi(SENZA).c.__log.filter(r => r[0] === 'stroke').length, 0)

// la miniatura deve ridipingere ANCHE il tipo `line` come prima: il ramo nuovo sta accanto, non in mezzo
const LINEA = { tipo: 'line', x: 40, y: 40, colore: '#22c55e', points: [10, 20, 70, 60] }
const conLinea = dipingi(LINEA)
ck('il tipo `line` continua a tracciare (il ramo free non gli ha rubato la catena)',
  misura(conLinea.c).stroke, 1)

console.log('\n--- 2b. il testo nella miniatura (3/12/2026: «lo strumento Testo non permette di modificare il testo») ---')
// Perche' sta qui e non solo nel browser: la miniatura E' il corpo del PDF degli allenamenti, e il PDF
// nessuno lo apre dal test. Se il ramo scrivesse la stringa fissa -- `ctx.fillText('Testo', 0, 0)` --
// il mister modificherebbe il testo, lo vedrebbe giusto a schermo, e il documento che parte in chat
// direbbe ancora "Testo". E' la stessa classe del "plausibile e falso" che questo file combatte
const SCRITTO = { tipo: 'text', x: 40, y: 40, rotazione: 0, colore: '#f59e0b', text: 'Pressing alto',
  scaleX: 1, scaleY: 1 }
const conTesto = dipingi(SCRITTO)
ckVero('il ramo text esegue senza eccezioni', !conTesto.err, conTesto.err)
const ft = chi(conTesto.c, 'fillText')
ck('il testo viene SCRITTO sul contesto', ft.length, 1)
ck('e scrive LA STRINGA dell\'elemento, non quella fissa', ft.length ? ft[0][1] : null, 'Pressing alto')
ck('con il colore dell\'elemento', conTesto.c.fillStyle, '#f59e0b')
ck('alla stessa scala della lavagna (16px Arial, misurato 30/11/2026)', conTesto.c.font, '16px Arial')
// il fallback: un testo vuoto nel JSONB (possibile perche' gli esercizi vecchi non hanno `text`, e perche'
// `getElements` scrive '' quando il nodo non risponde) non deve produrre un'etichetta invisibile nel PDF
const SENZA_TESTO = { tipo: 'text', x: 40, y: 40, colore: '#f59e0b', scaleX: 1, scaleY: 1 }
const ftVuoto = chi(dipingi(SENZA_TESTO).c, 'fillText')
ck('un testo assente viene dipinto con il default, non lasciato vuoto (niente etichetta invisibile)',
  ftVuoto.length ? ftVuoto[0][1] : null, 'Testo')

// ── 3. le manomissioni: ognuna nomina l'asserzione che DEVE diventare rossa ─────────────────────────
// Sono il controfattuale, e stanno qui dentro perche' la prova che questo file sa fallire deve costare
// mezzo secondo: un negative che chiede venti minuti di Chrome non viene rilanciato, e un guard-rail non
// rilanciato e' un guard-rail che nessuno sa se funziona ancora
console.log('\n--- 3. le manomissioni (ciascuna DEVE accecare l\'asserzione che dice di vedere) ---')
// Le manomissioni si applicano DENTRO IL RAMO free, non al corpo intero. Non e' una finezza: il ramo
// `line` qui accanto scrive righe IDENTICHE (`ctx.strokeStyle = color`, `ctx.lineCap = 'round'`,
// `ctx.moveTo(toX(pts[0]), toY(pts[1]))`), quindi un'àncora cercata nel corpo intero colpisce il ramo
// sbagliato e chiama "mutazione" un'altra cosa. Il guard-rail se l'e' trovato da solo: il primo giro
// diceva `ha ancora 'round/round'`, che e' il modo onesto di dire "ho manomesso il pezzo sbagliato".
// Stessa trappola gia' registrata per i negative della lavagna (`else if(tipo==='cone'){` compare due
// volte, perche' getElements ha DUE catene)
function ramoDi(corpo, tipo) {
  // la firma si ferma PRIMA della parentesi: il ramo `text` e' `else if (tipo === 'text' && fontVisible)`,
  // quindi cercare `) {` attaccato non lo troverebbe e la manomissione resterebbe senza àncora
  const firma = `else if (tipo === '${tipo}'`
  const i = corpo.indexOf(firma)
  if (i < 0) throw new Error(`ramo assente: ${firma} (la miniatura non dipinge piu' '${tipo}': aggiornare l'estrazione)`)
  const start = corpo.indexOf('{', i)
  let depth = 0, j = start
  for (; j < corpo.length; j++) {
    if (corpo[j] === '{') depth++
    else if (corpo[j] === '}') { depth--; if (depth === 0) { j++; break } }
  }
  if (depth !== 0) throw new Error(`ramo ${tipo} non chiuso: l'estrazione si e' fermata a meta'`)
  return { i, j, testo: corpo.slice(i, j) }
}
const RAMO_FREE = ramoDi(CORPO, 'free')
ckVero('il ramo free estratto e\' leggibile e non banale (senza questo le mutazioni sotto colpiscono il vuoto)',
  RAMO_FREE.testo.length > 200, `${RAMO_FREE.testo.length} char`)

const MANOMISSIONI = [
  { nome: 'curva-tolta',
    cerca: 'ctx.quadraticCurveTo(toX(pts[i]), toY(pts[i + 1]), toX(mx), toY(my))',
    mette: 'ctx.lineTo(toX(mx), toY(my))',
    asserzione: 'i vertici intermedi passano da quadraticCurveTo',
    perche: 'il tratto torna una poligonale spezzata: a schermo e nel PDF e\' un altro disegno' },
  { nome: 'punti-oggetto-senza-appiattimento',
    cerca: "if (pts && pts.length && typeof pts[0] === 'object') {",
    mette: "if (false) {",
    asserzione: 'anche con i punti {x,y} le coordinate restano finite',
    perche: 'e\' ESATTAMENTE il difetto del ramo che c\'era prima della penna: una forma che non esiste' },
  { nome: 'spessore-cambiato',
    cerca: 'ctx.lineWidth = Math.max(1.5, 2.5 * sb)',
    mette: 'ctx.lineWidth = Math.max(1.5, 2 * sb)',
    asserzione: 'lo spessore e\' FREE_W (2.5) per la scala data, non 2 di una `line`',
    perche: 'la miniatura e il PDF riportano uno spessore diverso da quello che il mister ha visto' },
  { nome: 'capi-non-arrotondati',
    cerca: "ctx.lineCap = 'round'\n        ctx.lineJoin = 'round'",
    mette: "ctx.lineCap = 'butt'\n        ctx.lineJoin = 'miter'",
    asserzione: 'le estremita\' sono arrotondate, come quando il tratto e\' nato dal dito',
    perche: 'il tratto si spezza agli estremi, e nessuna serializzazione se ne accorge' },
  { nome: 'colore-non-applicato',
    cerca: 'ctx.strokeStyle = color',
    mette: "ctx.strokeStyle = '#000000'",
    asserzione: 'il colore del tratto arriva al contesto',
    perche: 'il tratto esce nero sul campo verde, indipendentemente dalla fiala scelta' },
  { nome: 'mappa-percentuali-rotta',
    cerca: 'ctx.moveTo(toX(pts[0]), toY(pts[1]))',
    mette: 'ctx.moveTo(toX(pts[1]), toY(pts[0]))',
    asserzione: 'il tratto inizia dal PRIMO punto, mappato sulle coordinate del campo',
    perche: 'x e y scambiate: il disegno esce in un altro punto del campo, plausibile e falso' },
  // Questa sta nel ramo `text`, non in quello `free`: e' IL RECLAMO DEL TITOLARE a livello di documento.
  // Il mister modifica il testo, a schermo e' giusto, e il PDF che parte in chat dice ancora "Testo"
  { nome: 'testo-fisso-nella-miniatura', inRamo: 'text',
    cerca: "ctx.fillText(el.text || 'Testo', 0, 0)",
    mette: "ctx.fillText('Testo', 0, 0)",
    asserzione: 'e scrive LA STRINGA dell\'elemento, non quella fissa',
    perche: 'il documento che riceve il mister dice "Testo" al posto di quello che ha scritto lui' },
]
for (const mu of MANOMISSIONI) {
  const ramo = ramoDi(CORPO, mu.inRamo || 'free')
  const n = ramo.testo.split(mu.cerca).length - 1
  if (n !== 1) {
    ckVero(`manomissione ${mu.nome}: l'àncora deve trovare ESATTAMENTE un punto NEL RAMO ${mu.inRamo || 'free'}`, false,
      `${n} occorrenze di ${mu.cerca.slice(0, 46)}... -- l'asserzione che dovrebbe accecare resterebbe verde per colpa dell'arnese`)
    continue
  }
  const mutato = CORPO.slice(0, ramo.i) + ramo.testo.replace(mu.cerca, mu.mette) + CORPO.slice(ramo.j)
  if (mutato === CORPO) { ckVero(`manomissione ${mu.nome}: il testo deve cambiare`, false, 'sostituzione non avvenuta'); continue }
  const r = dipingi(TRATTO, mutato)
  const rm = misura(r.c)
  // quale valore guarda l'asserzione nominata: la tabella sta qui per non doverla riscrivere a mente
  const guarda = {
    'i vertici intermedi passano da quadraticCurveTo': [rm.quad, ATTESE.quad],
    'anche con i punti {x,y} le coordinate restano finite': [misura(dipingi(TRATTO_OBJ, mutato).c).tuttiFin, 'true'],
    'lo spessore e\' FREE_W (2.5) per la scala data, non 2 di una `line`': [rm.lineWidth, Math.max(1.5, 2.5 * SCALA)],
    'le estremita\' sono arrotondate, come quando il tratto e\' nato dal dito': [rm.capi, 'round/round'],
    'il colore del tratto arriva al contesto': [rm.strokeStyle, '#f59e0b'],
    'il tratto inizia dal PRIMO punto, mappato sulle coordinate del campo': [JSON.stringify(rm.primo), JSON.stringify(ATTESE.primo)],
    // la manomissione del ramo `text` si misura su un ELEMENTO DI TESTO, non sul tratto: riusare TRATTO
    // avrebbe dato `fillText` assente sia nel pristino sia nel mutato, e il confronto sarebbe stato
    // verde-per-assenza (lo zero che arriva dal modo in cui cerchi)
    'e scrive LA STRINGA dell\'elemento, non quella fissa': [(() => {
      const f = chi(dipingi(SCRITTO, mutato).c, 'fillText')
      return f.length ? f[0][1] : null
    })(), 'Pressing alto'],
  }[mu.asserzione]
  if (!guarda) { ckVero(`manomissione ${mu.nome}: l'asserzione nominata deve essere una di quelle sopra`, false, mu.asserzione); continue }
  ckVero(`manomissione ${mu.nome}: ACCECA '${mu.asserzione}' (${mu.perche})`,
    String(guarda[0]) !== String(guarda[1]),
    `ha ancora '${guarda[0]}': l'asserzione non stava misurando niente`)
}

console.log('\n  ' + pass + ' passati, ' + fail + ' falliti')
process.exit(fail ? 1 : 0)
