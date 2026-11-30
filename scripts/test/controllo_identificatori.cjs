// Verifica statica che un'identificatore usato in un file esista DAVVERO nello scope.
//
// Perche' esiste, e perche' non basta `npm run build`: il 30/11/2026 la copia degli allenamenti e'
// stata scritta chiamando `normalizzaEsercizi(dayData.esercizi, { generaId })` in `Allenamenti.vue`,
// mentre la funzione si chiama `generateId`. `{ generaId }` e' **sintassi perfettamente valida**
// (shorthand per `generaId: generaId`), quindi Vite compila, il chunk viene pubblicato e l'errore
// esplode solo nel browser come `ReferenceError: generaId is not defined`. Il peggio era il resto:
// la chiamata stava dentro `loadEsercizi`, il cui `.catch` muto trasformava l'eccezione in
// "giorno senza esercizi" — pagina vuota, console pulita, 175 asserzioni verdi. L'ha trovato il
// guard-rail sul browser, ma dopo un deploy e un giro da sei minuti: qui si vede in mezzo secondo.
//
// Cosa fa: parsesce il `<script setup>` (o il .js) con Babel e chiede allo SCOPE reale di Babel se
// il nome e' legato a qualcosa. Non e' un grep: `const { a } = x` e `function f({ a })` sono shorthand
// legittimi perche' `a` lo dichiara proprio quella riga, e un controllo testuale li sosterrebbe
// dichiarandoli rotti — e "una misura che sul pristino dice rotto non e' una misura, e' rumore".
//
// Due controlli, perche' sono due modi diversi di scrivere un nome che non esiste:
//   1. SHORTHAND  `{ generaId }`            -> il nome deve essere un binding dello scope
//   2. RIFERIMENTO `salva(generaId)`         -> idem (e' il `no-undef` di eslint, senza eslint)
//
// Uso: node scripts/test/controllo_identificatori.cjs <file.vue|.js> [altro...]
//      node scripts/test/controllo_identificatori.cjs --tutti      (tutto frontend/src)
// Esce 2 se trova nomi non risolti, 1 se un file non si parseggia (un file che non si parseggia non
// e' "nessun difetto": e' il controllo che non ha misurato niente), 0 altrimenti.
'use strict'
const fs = require('fs')
const path = require('path')

const REPO = path.resolve(__dirname, '..', '..')
const FRONT = path.join(REPO, 'frontend')
const REQ = p => require(path.join(FRONT, 'node_modules', p))
const { parse: parseSfc } = REQ('@vue/compiler-sfc')
const babel = REQ('@babel/parser')
const traverse = REQ('@babel/traverse').default || REQ('@babel/traverse')

// Cio' che esiste fuori dal modulo: i globali del browser/JS che nessuno importa. Se un nome e' qui
// non e' un difetto; se un nome NON e' qui e non e' un binding, o e' un difetto o manca una riga di
// questo elenco (e la riga va aggiunta a ragion veduta, perche' un elenco che cresce "perche' altrimenti
// e' rosso" e' il modo in cui un controllo diventa decorativo)
const GLOBALI = new Set(('window document console localStorage sessionStorage navigator location history ' +
  'fetch alert confirm prompt open setTimeout setInterval clearTimeout clearInterval requestAnimationFrame ' +
  'JSON Math Object Array Number String Boolean Promise RegExp Set Map WeakMap WeakSet Symbol Error ' +
  'TypeError RangeError Date parseInt parseFloat isNaN isFinite encodeURIComponent decodeURIComponent ' +
  'URL URLSearchParams Blob File FileReader FormData Image Audio XMLHttpRequest Intl BigInt globalThis ' +
  'structuredClone queueMicrotask atob btoa performance crypto screen innerWidth innerHeight ' +
  'matchMedia getComputedStyle CustomEvent Event WebSocket IntersectionObserver MutationObserver ' +
  'ResizeObserver TextEncoder TextDecoder setTimeout undefined NaN Infinity arguments ' +
  // il resto del DOM/canvas: sono globali veri, non importazioni dimenticate. Li elenco perche' il
  // controllo deve dire zero sul codice giusto -- il primo run dava 11 "difetti" su Allenamenti.vue,
  // tutti globali legittimi o `?.`, e un controllo che urla su codice giusto diventa rumore da ignorare
  'Path2D OffscreenCanvas ImageData ImageBitmap createImageBitmap CanvasRenderingContext2D DOMParser ' +
  'XMLSerializer Node Element HTMLElement SVGElement KeyboardEvent MouseEvent ' +
  'PointerEvent TouchEvent WheelEvent InputEvent FocusEvent ClipboardEvent DragEvent AnimationEvent ' +
  'DOMException CSS DocumentFragment HTMLCanvasElement HTMLInputElement HTMLFormElement ClipboardItem ' +
  'IDBKeyRange indexedDB BroadcastChannel Selection Range Text NodeFilter self top parent ' +
  'devicePixelRatio screenX screenY scrollX scrollY pageX pageY innerWidth innerHeight onload ' +
  // misurati sul primo --tutti: sono globali veri (AbortController / Uint8Array / Function / caches) o
  // un `define` di Vite (__APP_VERSION__, sostituito al build). Nominarli qui e' onesto: allargare
  // questo elenco per far sparire un rosso VERO e' il modo in cui il controllo diventa decorativo
  'AbortController AbortSignal Uint8Array Int8Array Uint8ClampedArray Uint16Array Int16Array Uint32Array ' +
  'Int32Array Float32Array Float64Array DataView ArrayBuffer Function caches __APP_VERSION__').split(/\s+/))

// I macro di Vue 3 e cio' che Vite inietta: non si importano e non sono globali del browser
const MACRO = new Set(['defineProps', 'defineEmits', 'defineExpose', 'defineModel', 'defineSlots',
  'defineOptions', 'defineComponent', 'withDefaults', 'ref', 'computed', 'watch', 'watchEffect',
  'onMounted', 'onUnmounted', 'nextTick', 'markRaw', 'toRaw', 'unref', 'toValue', 'toRef', 'toRefs',
  'isRef', 'shallowRef', 'triggerRef', 'onBeforeMount', 'onBeforeUnmount', 'onUpdated', 'onBeforeUpdate',
  'onActivated', 'onDeactivated', 'onErrorCaptured', 'onRenderTracked', 'onRenderTriggered',
  'import.meta', 'process', 'require', 'module', 'exports', '__dirname', '__filename'])

function sorgenti(file) {
  const src = fs.readFileSync(file, 'utf8')
  if (!file.endsWith('.vue')) return [{ nome: file, codice: src, offsetRiga: 0 }]
  const { descriptor, errors } = parseSfc(src, { filename: file })
  if (errors.length) throw new Error('parse SFC: ' + errors.map(e => e.message).join('; '))
  const out = []
  const rigaPrima = (blk) => (blk && blk.loc && blk.loc.start ? blk.loc.start.line - 1 : 0)
  if (descriptor.script) out.push({ nome: file, codice: descriptor.script.content, offsetRiga: rigaPrima(descriptor.script) })
  if (descriptor.scriptSetup) out.push({ nome: file, codice: descriptor.scriptSetup.content, offsetRiga: rigaPrima(descriptor.scriptSetup) })
  if (!out.length) throw new Error('nessun blocco <script> trovato')
  return out
}

function analizza(file) {
  const difetti = []
  for (const { nome, codice, offsetRiga } of sorgenti(file)) {
    let ast
    try {
      ast = babel.parse(codice, { sourceType: 'module', allowReturnOutsideFunction: true,
        allowSuperOutsideMethod: true, allowUndeclaredExports: true, errorRecovery: true })
    } catch (e) {
      return { file, errore: 'non si parseggia: ' + e.message, difetti: [] }
    }
    traverse(ast, {
      // 1. lo shorthand dell'oggetto: { generaId } vale generaId: generaId, e il valore deve esistere
      ObjectProperty(p) {
        const n = p.node
        if (!n.shorthand || n.key.type !== 'Identifier') return
        const nomeProp = n.key.name
        if (GLOBALI.has(nomeProp) || MACRO.has(nomeProp)) return
        if (p.scope.hasBinding(nomeProp, true)) return
        difetti.push({ tipo: 'shorthand', nome: nomeProp, riga: (n.loc ? n.loc.start.line : 0) + offsetRiga })
      },
      // 2. il riferimento nudo: copre il fratello del difetto che ha generato questo file, cioe'
      //    `salva(generaId)` scritto senza le graffe. Escluso cio' che non e' un uso (chiavi, etichette)
      Identifier(p) {
        const n = p.node
        const nome = n.name
        if (GLOBALI.has(nome) || MACRO.has(nome)) return
        if (p.parentPath.isObjectProperty({ key: n }) && !p.parent.computed) return
        if (p.parentPath.isObjectMethod({ key: n }) && !p.parent.computed) return
        // `?.` e' un OptionalMemberExpression, NON un MemberExpression: senza questa seconda forma i
        // quattro falsi positivi del primo run erano tutti li' (`categoriaAttiva.value?.nome`,
        // `r?.response?.data?.detail`, `.?.trim()`). Un controllo che urla su codice giusto e' rumore,
        // e il rumore e' il posto dove un buco vero si nasconde
        if (p.parentPath.isMemberExpression({ property: n }) && !p.parent.computed) return
        if (p.parentPath.isOptionalMemberExpression({ property: n }) && !p.parent.computed) return
        if (p.isFunctionDeclaration({ id: n }) || p.isFunctionExpression({ id: n })) return
        if (p.isLabeledStatement() || p.isBreakStatement() || p.isContinueStatement()) return
        // `import.meta.url` non e' l'uso di due nomi: e' un MetaProperty, che Babel rappresenta come
        // {object: Identifier "import", property: Identifier "meta"}. Senza questa guardia il primo
        // --tutti ha denunciato `import` e `meta` come nomi inesistenti in due file perfettamente corretti
        if (p.parentPath.isMetaProperty()) return
        // Lo SHORTHAND lo denuncia gia' il visitor sopra, con la parola giusta. Serve qui perche' Babel
        // visita lo stesso nodo DUE volte (`key` e `value`), e alla seconda `isObjectProperty({key:n})` e'
        // falso perche' il nodo sta nel posto del valore: senza questa guardia il difetto di `generaId`
        // sarebbe uscito come due rossi, e due rossi per un difetto fanno sembrare il doppio del lavoro
        if (p.parentPath.isObjectProperty({ shorthand: true })) return
        if (p.parentPath.isAssignmentPattern({ left: n })) return
        if (p.parentPath.isVariableDeclarator({ id: n })) return
        if (p.isRestElement() || p.isSpreadElement()) return
        // parametri, import, etichette di `case`, chiavi di un destructuring: sono DICHIARAZIONI, non usi
        if (p.findParent(q => q.isImportDeclaration())) return
        if (p.listKey === 'params' || p.listKey === 'id') return
        if (p.findParent(q => q.isObjectProperty({ key: n }) && q.parentPath && q.parentPath.isObjectPattern())) return
        if (p.scope.hasBinding(nome, true)) return
        // un nome usato solo come `X.y` dove X non esiste lo prende lo stesso percorso
        difetti.push({ tipo: 'riferimento', nome, riga: (n.loc ? n.loc.start.line : 0) + offsetRiga })
      }
    })
  }
  // uno stesso nome scritto male in quattro punti e' un difetto, non quattro
  const visti = new Map()
  for (const d of difetti) if (!visti.has(d.nome + d.tipo)) visti.set(d.nome + d.tipo, d)
  return { file, difetti: [...visti.values()] }
}

function trovaFile(dir, acc) {
  for (const f of fs.readdirSync(dir)) {
    const p = path.join(dir, f)
    const st = fs.statSync(p)
    if (st.isDirectory()) { if (f !== 'node_modules' && f !== 'dist') trovaFile(p, acc) }
    else if (/\.(vue|js)$/.test(f) && !/\.config\.js$/.test(f)) acc.push(p)
  }
  return acc
}

let files = process.argv.slice(2)
let tutti = false
if (files[0] === '--tutti') { tutti = true; files = trovaFile(path.join(FRONT, 'src'), []) }
if (!files.length) {
  console.log('uso: node scripts/test/controllo_identificatori.cjs <file.vue|.js ...> | --tutti')
  process.exit(1)
}

let rossi = 0, rotti = 0
for (const f of files) {
  let r
  try { r = analizza(f) } catch (e) { console.log(`  ERRORE ${path.relative(REPO, f)}: ${e.message}`); rotti++; continue }
  if (r.errore) { console.log(`  NON PARSEGGIA ${path.relative(REPO, f)}: ${r.errore}`); rotti++; continue }
  if (!r.difetti.length) continue
  rossi += r.difetti.length
  for (const d of r.difetti) {
    console.log(`  FAIL nome non risolto (${d.tipo}) in ${path.relative(REPO, f)}:${d.riga} -> ${d.nome}`)
  }
}
const rel = tutti ? 'frontend/src (--tutti)' : files.map(f => path.relative(REPO, f)).join(' ')
console.log(`  ${rossi} nomi non risolti, ${rotti} file non parseggiati (${rel})`)
if (rotti) console.log('  ATTENZIONE: un file che non si parseggia NON e\' "nessun difetto": e\' il controllo che non ha misurato niente')
process.exit(rossi || rotti ? 2 : 0)
