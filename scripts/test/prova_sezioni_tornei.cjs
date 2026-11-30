#!/usr/bin/env node
/**
 * prova_sezioni_tornei.cjs — le sezioni della pagina Tornei non sconfinano dalle categorie di chi guarda.
 *
 * Perche' esiste. Il 25/11/2026 il mister dei 2016 - Pulcini (utente 8 di PROD) segnala: «vedo i tornei
 * 2016 ma poi posso aprire il menu a tendina e vedere tutto il resto dei tornei, che secondo me non devo
 * vedere da mister dei 2016». Il backend rispondeva gia' giusto (**5 tornei su 10**, misurato eseguendo
 * `lista_tornei` nel container con il suo `Utente` reale). Il difetto era tutto nella pagina: i 5 tornei
 * legittimi sono iscritti a 6 categorie, e quando il filtro a tendina e' attivo i tornei non vengono piu'
 * piazzati nel ramo principale di `costruisciSezioni` ma cadono nel ramo `extra`, che prendeva `cats` cosi'
 * com'era e li duplicava **sotto tutte le categorie iscritte**. Misurato, prima della toppa:
 *
 *     menu su "2015 - Esordienti" (26), che lui NON segue -> 6 sezioni, 15 card,
 *     comprese "2018 - Primi Calci" e "2019 - Primi Calci", etichettate "(non operativa)"
 *     -- etichetta che per giunta e' falsa: quelle categorie sono operative, sono solo NON sue.
 *
 * Perche' un test node e non solo il browser. `ui_tornei.cjs` gira come **responsabile** (dove le sezioni
 * sono tutte legittime) e `test_tornei_scope.sh` e' tutto lato API, dove questo buco non esiste per
 * costruzione: li' il filtro lo passa a mano chi scrive il test. Le due cose che coprono la riga difettosa
 * erano quindi due cose che non la guardavano. Questo file esegue LA FUNZIONE VERA, estratta dal .vue, su
 * una sagoma di dati pari a quella misurata su PROD: un secondo, senza Chrome ne' DEV ne' login.
 *
 * L'estrazione e' per nome e non per numero di riga, e le ancore sono asserite: un refactoring che sposta
 * la funzione deve far fallire QUESTO test dicendo quale àncora e' sparita, non fargli valutare in silenzio
 * una funzione che non c'e' piu'.
 *
 * Uso:
 *   node scripts/test/prova_sezioni_tornei.cjs                 -> le asserzioni sul codice attuale
 *   node scripts/test/prova_sezioni_tornei.cjs --prova-arnese  -> le stesse sul codice GUASTO: deve essere rosso
 */
const fs = require('fs')
const path = require('path')

const VUE = path.join(__dirname, '..', '..', 'frontend', 'src', 'features', 'partite', 'Tornei.vue')
const UTILS = path.join(__dirname, '..', '..', 'frontend', 'src', 'core', 'utils', 'categorie.js')

let pass = 0, fail = 0
const ck = (nome, atteso, reale) => {
  if (atteso === reale) { pass++; console.log(`  ok   ${nome}`) }
  else { fail++; console.log(`  FAIL ${nome}\n         atteso: ${JSON.stringify(atteso)}\n         reale:  ${JSON.stringify(reale)}`) }
}
const ckVero = (nome, cond, perche) => {
  if (cond) { pass++; console.log(`  ok   ${nome}`) }
  else { fail++; console.log(`  FAIL ${nome}${perche ? ' -- ' + perche : ''}`) }
}

// Guardia contro la collisione di nomi, che a questo file e' costata mezza ora: avevo scritto una SECONDA
// `estraiFunzione` (firma diversa) e JS non si lamenta -- per l'hoisting vince l'ultima, cosi' l'estrazione
// di `costruisciSezioni` eseguiva il corpo di un'altra funzione e diceva "non compila". Un estrattore che
// si rompe senza che il .vue sia cambiato e' questo. Si legge il PROPRIO file: `__filename`, non una copia.
const _dich = (fs.readFileSync(__filename, 'utf8').match(/^(?:function|const|let)\s+([A-Za-z_$][\w$]*)/gm) || [])
  .map(s => s.replace(/^(?:function|const|let)\s+/, ''))
const _dup = _dich.filter((n, i) => _dich.indexOf(n) !== i)
ckVero('nessun nome dichiarato due volte in questo file (l\'hoisting cancellerebbe il primo)',
  _dup.length === 0, _dup.join(', '))

// ---------------------------------------------------------------- estrazione della funzione vera
function estraiFunzione(testo, nome, ancore) {
  const inizio = testo.indexOf(`function ${nome}(`)
  if (inizio < 0) { console.log(`  FAIL estrazione: \`function ${nome}(\` non c'e' piu' in ${path.basename(VUE)}`); fail++; return null }
  const fine = testo.indexOf('\n}', inizio)
  if (fine < 0) { console.log(`  FAIL estrazione: \`function ${nome}(\` non si chiude a colonna 0`); fail++; return null }
  const corpo = testo.slice(inizio, fine + 2)
  for (const a of (ancore || [])) {
    if (!corpo.includes(a)) { console.log(`  FAIL estrazione: \`function ${nome}(\` non contiene piu' l'àncora \`${a}\``); fail++ }
  }
  return corpo
}

const sorgenteVue = fs.readFileSync(VUE, 'utf8')
const sorgenteUtils = fs.readFileSync(UTILS, 'utf8')

// ---------------------------------------------------------------- la sagoma dei dati (misurata su PROD il 25/11/2026)
// Stesse id, stessi anni e stesse iscrizioni dei 5 tornei che `lista_tornei` restituisce all'utente 8
// (mister della sola categoria 19). I nomi sono quelli veri perche' il punto e' la forma, non il contenuto.
const CATEGORIE = [
  { id: 17, nome: 'Scuola Calcio', anno: null, parent_id: null, is_portieri: 0 },  // gruppo
  { id: 18, nome: 'Agonistica', anno: null, parent_id: null, is_portieri: 0 },      // gruppo
  { id: 25, nome: 'Esordienti', anno: 2014, parent_id: 17, is_portieri: 0 },
  { id: 26, nome: 'Esordienti', anno: 2015, parent_id: 17, is_portieri: 0 },
  { id: 19, nome: 'Pulcini', anno: 2016, parent_id: 17, is_portieri: 0 },
  { id: 20, nome: 'Pulcini', anno: 2017, parent_id: 17, is_portieri: 0 },
  { id: 27, nome: 'Primi Calci', anno: 2018, parent_id: 17, is_portieri: 0 },
  { id: 28, nome: 'Primi Calci', anno: 2019, parent_id: 17, is_portieri: 0 },
  { id: 34, nome: 'UNDER 14 NEXT GEN', anno: 2013, parent_id: 18, is_portieri: 0 }
]
const TORNEI = [
  { id: 2, nome: 'WINTER CUP', categoria_id: 19, categorie: [25, 26, 19, 20] },
  { id: 3, nome: 'RADIO ROCK CHRISTMAS CUP', categoria_id: 26, categorie: [26, 19, 20, 27, 28] },
  { id: 4, nome: 'FM 10', categoria_id: 25, categorie: [25, 26, 19, 20, 27, 28] },
  { id: 5, nome: 'THE MAJOR LEAGUE', categoria_id: 19, categorie: [19] },
  { id: 6, nome: 'GIORGIO CASTELLI WINTER', categoria_id: 19, categorie: [19] }
]
// Un torneo iscritto solo a una categoria ARCHIVIATA (7 non e' in CATEGORIE: /categorie/all la esclude).
// E' il perche' il ramo `extra` esiste, e la toppa non deve cancellarlo.
const TORNEO_ARCHIVIATA = { id: 99, nome: 'TORNEO FANTASMA', categoria_id: 7, categorie: [7] }

const conCategorie = (t) => ({
  ...t,
  categorie: t.categorie.map(id => CATEGORIE.find(c => c.id === id) || { id, nome: 'Pulcini', anno: 2016 })
})
const listaMister = TORNEI.map(conCategorie)
const listaConArchiviata = listaMister.concat([conCategorie(TORNEO_ARCHIVIATA)])

// ---------------------------------------------------------------- costruiamo il modulo con la funzione vera
function caricaCostruttore(sorgente) {
  const corpo = estraiFunzione(sorgente, 'costruisciSezioni', ['okSezione', 'piazzati', 'extra', 'consentite'])
  const etichetta = estraiFunzione(sorgente, 'etichettaCategoria', ['c.anno'])
  const catDel = estraiFunzione(sorgente, 'categorieDel', ['t.categorie', 'categoria_id'])
  let isParent = estraiFunzione(sorgenteUtils, 'isParentCategory', ['agonistica', 'parent_id'])
  if (isParent) isParent = isParent.replace(/^export\s+/, '')
  if (!corpo || !etichetta || !catDel || !isParent) return null
  // `categorieOperative` e' il computed della pagina: qui e' lo stesso filtro, con le stesse categorie
  const codice = `
    ${isParent}
    ${etichetta}
    ${catDel}
    const categorieOperative = { value: CATEGORIE.filter(c => !isParentCategory(c, CATEGORIE)) };
    ${corpo}
    return costruisciSezioni;
  `
  try { return new Function('CATEGORIE', codice)(CATEGORIE) }
  catch (e) { console.log(`  FAIL la funzione estratta non compila: ${e.message}`); fail++; return null }
}

// ---------------------------------------------------------------- le asserzioni
const MIA = ['19']
const riepilogo = (sezioni) => `${sezioni.length} sezioni [${sezioni.map(s => s.catId).join(',')}] `
  + `${sezioni.reduce((n, s) => n + s.tornei.length, 0)} card`

function prova(f, etichetta) {
  console.log(`\n--- ${etichetta} ---`)

  // A) pagina aperta cosi' com'e': una sola sezione, la sua
  const A = f(listaMister, null, MIA)
  ck(`${etichetta}: A) senza filtro -> solo la SUA sezione`, '1 sezioni [19] 5 card', riepilogo(A))

  // B) IL CASO DEL BUG: tendino su una categoria che NON segue. Prima della toppa: 6 sezioni, 15 card.
  const B = f(listaMister, 26, MIA)
  ck(`${etichetta}: B) tendino su 2015 (non sua) -> nessuna sezione altrui`, '1 sezioni [19] 3 card', riepilogo(B))
  const strani = B.filter(s => !['19'].includes(String(s.catId))).map(s => s.titolo)
  ckVero(`${etichetta}: B) nessun "2018/2019 - Primi Calci" al mister dei 2016`, strani.length === 0,
    `sconfinano: ${strani.join(' | ')}`)
  // L'etichetta "(non operativa)" e' falsa per le categorie operative: non deve comparire qui
  ckVero(`${etichetta}: B) nessuna sezione etichettata "(non operativa)"`,
    !B.some(s => /non operativa/.test(s.titolo)),
    B.filter(s => /non operativa/.test(s.titolo)).map(s => s.titolo).join(' | '))

  // C) tendino su una SUA categoria: filtra, non raddoppia
  const C = f(listaMister, 19, MIA)
  ck(`${etichetta}: C) tendino sulla sua 2016 -> la sua sezione`, '1 sezioni [19] 5 card', riepilogo(C))

  // D) chi NON e' filtrato (admin/segreteria) non deve perdere niente: erano 6 sezioni e 17 card.
  //    L'ordine e' quello di `categorieOperative`, cioe' per ANNO crescente (25=2014, 26=2015, 19=2016,
  //    20=2017, 27=2018, 28=2019): non e' pignoleria, e' l'ordine che `ui_tornei.cjs` legge per agganciare
  //    le sezioni dal titolo invece che dall'indice.
  const D = f(listaMister, null, null)
  ck(`${etichetta}: D) admin senza whitelist -> le sue 6 sezioni restano, in ordine di anno`,
    '6 sezioni [25,26,19,20,27,28] 17 card', riepilogo(D))

  // E) admin col tendino su 2015: il filtro governa, una sola sezione
  const E = f(listaMister, 26, null)
  ck(`${etichetta}: E) admin tendino su 2015 -> solo quella`, '1 sezioni [26] 3 card', riepilogo(E))

  // F) lo SCOPO del ramo extra sopravvive alla toppa: un torneo iscritto solo a una categoria archiviata
  //    non deve sparire dalla pagina ("e' il modo peggiore di perdere un torneo", dice la nota del file)
  const F = f(listaConArchiviata, null, null)
  const fantasma = F.flatMap(s => s.tornei).filter(t => t.id === 99)
  ckVero(`${etichetta}: F) il torneo nella categoria archiviata NON sparisce`, fantasma.length === 1,
    `comparso ${fantasma.length} volte`)
  // ...e il suffisso resta DOVE E' GIUSTO: toglierlo dappertutto avrebbe "corretto" il bug nel modo sbagliato
  const sezFantasma = F.filter(s => s.tornei.some(t => t.id === 99)).map(s => s.titolo)
  ckVero(`${etichetta}: F) la categoria davvero non operativa LO DICE ancora`,
    sezFantasma.length === 1 && /non operativa/.test(sezFantasma[0]),
    `titoli: ${sezFantasma.join(' | ') || 'nessuna sezione'}`)
  const G = f(listaConArchiviata, null, MIA)
  const fantasmaG = G.flatMap(s => s.tornei).filter(t => t.id === 99)
  ckVero(`${etichetta}: G) per il mister quel torneo resta fuori (non e' una sua categoria)`, fantasmaG.length === 0,
    `e' comparso lo stesso`)
}

const f = caricaCostruttore(sorgenteVue)
if (!f) {
  console.log(`\n${pass} passati, ${fail} falliti (estrazione)`)
  process.exit(1)
}
prova(f, 'attuale')

// -------------------------------------------------- autoprovatura: l'arnese deve vederli rossi i difetti
// Tre mutazioni, una per riga di difesa aggiunta oggi. Ognuna asserisce che il file E' cambiato (una
// mutazione che non parte e' il falso verde gia' pagato due volte in questo repo) e che il caso giusto
// diventa rosso: un'asserzione che non si muove davanti al difetto che dovrebbe vedere non e' un'asserzione.
if (process.argv.includes('--prova-arnese')) {
  console.log('\n=== autoprovatura: rimetto i difetti che questo file esiste per impedire ===')
  const MUTAZIONI = [
    {
      nome: 'extra-non-filtrato',
      perche: 'il ramo extra duplica i tornei sotto tutte le categorie iscritte (il caso del mister dei 2016)',
      da: 'const chiavi = cats.length ? cats.filter(c => okSezione(c.id)) : [null]',
      a: 'const chiavi = cats.length ? cats : [null]',
      vista: (f2) => { const B = f2(listaMister, 26, MIA); return B.length > 1 || B.reduce((n, s) => n + s.tornei.length, 0) > 5 },
      misura: (f2) => riepilogo(f2(listaMister, 26, MIA))
    },
    {
      nome: 'etichetta-regalata',
      perche: 'il suffisso "(non operativa)" appiccicato anche a chi operativo lo e\' davvero',
      da: 'titolo: eOperativa ? etichettaCategoria(c) : etichettaCategoria(c) + \' (non operativa)\'',
      a: 'titolo: etichettaCategoria(c) + \' (non operativa)\'',
      vista: (f2) => f2(listaMister, 26, MIA).some(s => /non operativa/.test(s.titolo)),
      misura: (f2) => f2(listaMister, 26, MIA).map(s => s.titolo).join(' | ')
    },
    {
      nome: 'whitelist-null',
      perche: 'la whitelist delle sezioni non viene mai applicata (il comportamento dell\'admin dato a tutti)',
      da: 'const consentite = soloQueste && soloQueste.length ? soloQueste.map(String) : null',
      a: 'const consentite = null',
      vista: (f2) => f2(listaMister, null, MIA).length > 1,
      misura: (f2) => riepilogo(f2(listaMister, null, MIA))
    }
  ]
  for (const m of MUTAZIONI) {
    const guasto = sorgenteVue.split(m.da).join(m.a)
    if (guasto === sorgenteVue) {
      console.log(`  FAIL ${m.nome}: l'àncora non c'e' piu' -- questo arnese non prova piu' niente`)
      console.log(`         àncora cercata: ${m.da}`)
      fail++; continue
    }
    const f2 = caricaCostruttore(guasto)
    if (!f2) { console.log(`  FAIL ${m.nome}: il file mutato non compila`); fail++; continue }
    if (m.vista(f2)) {
      console.log(`  ok   ${m.nome} -> il difetto si vede (${m.misura(f2)})`)
      pass++
    } else {
      console.log(`  FAIL ${m.nome} (${m.perche}) non cambia nessun output: l'asserzione non ha testato niente`)
      console.log(`         misurato: ${m.misura(f2)}`)
      fail++
    }
  }
}

// ============================ LA CATENA DELLE DECISIONI (aggiunta 30/11/2026) ============================
// Perche' qui e non solo nel browser. Il 30/11/2026 il titolare chiude l'angolo morto lasciato dalla
// toppa del 25/11 -- «l'admin, quando cambia categoria deve vedere la categoria selezionata» -- e la
// correzione tocca TRE computed che si leggono fra loro: `filtroCategoria`, `scopeUsato`,
// `categorieInVista`. Il difetto che ne nasce non e' un dettaglio di pittura: `scopeUsato` che legge
// `filtroCategoria` che legge `categorieInVista` che legge `scopeUsato` e' una **dipendenza circolare**
// fra computed, e con Vue non e' un avvertimento -- e' ricorsione infinita alla prima renderizzazione,
// pagina bianca. Un test che riscrive la regola a mano non la vede mai, quindi qui si eseguono le
// TRE FUNZIONI VERE estratte dal .vue, con un finto `computed` che fa quello che fa Vue: pigro, con
// cache, e che MUORE se rientra su se stesso. E' lo stesso principio di `costruisciSezioni` sopra.
const NOMI_CATENA = ['puoVedereTutte', 'vediTutte', 'categoriaFiltro', 'mieCategorie',
  'scopeUsato', 'filtroCategoria', 'categorieInVista']
const CATENA_ANCORE = {
  filtroCategoria: ['categoriaFiltro.value', 'puoVedereTutte.value', 'mieCategorie.value'],
  scopeUsato: ['puoVedereTutte.value', 'vediTutte.value', 'filtroCategoria.value',
    'tutte_categorie', 'mie_categorie'],
  categorieInVista: ['scopeUsato.value', 'mieCategorie.value'],
}

// estrazione con parentesi bilanciate: `computed(` puo' chiudersi su righe diverse e un indexOf(')')
// secco si fermerebbe alla prima parentesi interna, consegnando un brandello che non compila
function estraiComputed(testo, nome, asserisciAncore) {
  const marcatore = `const ${nome} = computed(`
  const i = testo.indexOf(marcatore)
  if (i < 0) { console.log(`  FAIL estrazione: \`${marcatore}\` non c'e' piu'`); fail++; return null }
  let j = i + marcatore.length - 1, depth = 0, q = null
  for (let k = j; k < testo.length; k++) {
    const ch = testo[k]
    if (q) { if (ch === '\\') k++; else if (ch === q) q = null; continue }
    // come in estraiCorpo: un commento dentro il computed, con un apostrofo o una parentesi sola,
    // deve essere saltato PRIMA di leggere le virgolette, altrimenti l'estrazione si perde
    if (ch === '/' && (testo[k + 1] === '/' || testo[k + 1] === '*')) {
      const fine = testo.indexOf('\n', k)
      if (fine < 0) { console.log(`  FAIL estrazione: \`${marcatore}\` finisce dentro un commento`); fail++; return null }
      k = fine
      continue
    }
    if (ch === "'" || ch === '"' || ch === '`') { q = ch; continue }
    if (ch === '(') depth++
    else if (ch === ')') { depth--; if (depth === 0) {
      const corpo = testo.slice(j + 1, k)
      // le àncore si asseriscono sul PRISTINO. Sulle copie mutate no, e non e' una distrazione: la
      // mutazione serve proprio a togliere quella riga, e gridare "àncora sparita" su un manomesso
      // voluto gonfierebbe il conteggio dei falliti di un errore che non e' un verdetto
      if (asserisciAncore) for (const a of (CATENA_ANCORE[nome] || [])) {
        if (!corpo.includes(a)) {
          console.log(`  FAIL estrazione: \`${nome}\` non contiene piu' l'àncora \`${a}\``); fail++
        }
      }
      return corpo
    } }
  }
  console.log(`  FAIL estrazione: \`${marcatore}\` non si chiude`); fail++; return null
}

// Il finto computed. Il ciclo NON e' un'ipotesi: e' quello che ho introdotto io scrivendo la toppa, e
// senza questo controllo il guard-rail diceva verde su una pagina che nel browser sarebbe stata bianca.
function computed(f, nome, inCorso) {
  let cache, pronto = false
  return { get value() {
    if (inCorso.has(nome)) throw new Error(`dipendenza circolare su \`${nome}\``)
    if (!pronto) {
      inCorso.add(nome)
      try { cache = f() } finally { inCorso.delete(nome) }
      pronto = true
    }
    return cache
  } }
}

function catenaCon(sorgente, asserisciAncore) {
  const estratti = {}
  for (const n of NOMI_CATENA.slice(4)) {
    estratti[n] = estraiComputed(sorgente, n, asserisciAncore)
    if (!estratti[n]) return null
  }
  // Il GRAFO delle dipendenze, letto staticamente dai corpi estratti. Perche' statico e non basta
  // eseguirle: un cerchio fra computed puo' essere coperto da uno short-circuit -- `a && b` non
  // valuta `b` se `a` e' falso -- e girare verde per mesi finche' qualcuno non tocca quella
  // condizione. L'esecuzione (caso L) prende i cicli RAGGIUNGIBILI; il grafo prende anche quelli
  // LATENTI, che sono quelli che si aprono addosso al refactoring successivo.
  const archi = {}
  for (const n of Object.keys(estratti)) {
    archi[n] = NOMI_CATENA.filter(k => k !== n && estratti[n].includes(k + '.value'))
  }
  const compilati = {}
  for (const n of Object.keys(estratti)) {
    try { compilati[n] = new Function(...NOMI_CATENA, 'return (' + estratti[n] + ')()') }
    catch (e) { console.log(`  FAIL \`${n}\` estratto non compila: ${e.message}`); fail++; return null }
  }
  return {
    archi,
    catena: function (stato) {
      const inCorso = new Set()
      const t = {
        puoVedereTutte: { value: !!stato.puoVedereTutte },
        vediTutte: { value: !!stato.vediTutte },
        categoriaFiltro: { value: stato.categoriaFiltro },
        mieCategorie: { value: (stato.mieCategorie || []).slice() },
      }
      for (const n of Object.keys(compilati)) {
        t[n] = computed(() => compilati[n](...NOMI_CATENA.map(k => t[k])), n, inCorso)
      }
      return { filtro: t.filtroCategoria.value, scope: t.scopeUsato.value, whitelist: t.categorieInVista.value }
    },
  }
}

// DFS con colori: trova il PRIMO ciclo e lo nomina. Un "c'e' un ciclo" senza il percorso sarebbe la
// stessa classe del "2" senza dove gia' registrato in questo repo: non dice cosa correggere.
function trovaCiclo(archi) {
  const inCorso = new Set(), fatti = new Set(), pila = []
  function dfs(n) {
    if (fatti.has(n)) return null
    if (inCorso.has(n)) return pila.slice(pila.indexOf(n)).concat(n).join(' -> ')
    inCorso.add(n); pila.push(n)
    for (const m of (archi[n] || [])) { const c = dfs(m); if (c) return c }
    pila.pop(); inCorso.delete(n); fatti.add(n); return null
  }
  for (const n of Object.keys(archi)) { const c = dfs(n); if (c) return c }
  return null
}

const catena = catenaCon(sorgenteVue, true)

// Tutti i ruoli che la pagina tratta in modo diverso. Servono TUTTI per cercare un ciclo: il ciclo
// fra computed non si apre con chiunque, e la mia prima versione dell'asserzione lo provava SOLO
// sull'admin -- che esce prima, perche' `filtroCategoria` per chi vede tutte le categorie ritorna
// subito. Verde mentre il difetto era li', pronto a diventare pagina bianca nel browser.

// L'AMMINISTRATORE CON CATEGORIE: il caso portato dal titolare. Su PROD e' l'utente 15
// (`adrianosergi4`, `admin=1`, UNA categoria = 27). Prima della toppa: tendino su "2016 - Pulcini" ->
// `scope=mie_categorie&categoria_id=19` -> il server interseca {27} con 19 -> [] -> pagina bianca.
const AMMIN = { puoVedereTutte: true, vediTutte: false, categoriaFiltro: '', mieCategorie: [27] }
const MISTER = { puoVedereTutte: false, vediTutte: false, categoriaFiltro: '', mieCategorie: ['19'] }
const SEGRETERIA = { puoVedereTutte: true, vediTutte: false, categoriaFiltro: '', mieCategorie: [] }

function provaCatena(c, etichetta) {
  console.log(`\n--- catena decisioni (${etichetta}) ---`)
  if (!c) { console.log('  FAIL catena non disponibile: vedi gli errori di estrazione sopra'); fail++; return }
  const cat = c.catena
  const cicloGrafo = trovaCiclo(c.archi)
  ckVero(`${etichetta}: M) il grafo delle dipendenze fra i tre computed e' aciclico`,
    cicloGrafo === null, cicloGrafo)
  console.log(`         archi: ${Object.keys(c.archi).map(k => k + '->[' + c.archi[k].join(',') + ']').join('  ')}`)

  // H) admin con una categoria, nessun tendino: niente cambia rispetto a prima
  const H = cat({ ...AMMIN })
  ck(`${etichetta}: H) admin senza tendino -> scope mie_categorie`, 'mie_categorie', H.scope)
  ck(`${etichetta}: H) admin senza tendino -> whitelist solo la sua`, '["27"]', JSON.stringify(H.whitelist))
  ck(`${etichetta}: H) admin senza tendino -> dipinge solo la 2018 (la sua)`,
    '1 sezioni [27] 2 card', riepilogo(f(listaMister, H.filtro, H.whitelist)))

  // I) IL CASO DEL TITOLARE: admin che dal tendino sceglie una categoria NON sua
  const I = cat({ ...AMMIN, categoriaFiltro: 19 })
  ck(`${etichetta}: I) admin tendino su 2016 (non sua) -> scope tutte_categorie`, 'tutte_categorie', I.scope)
  ck(`${etichetta}: I) admin tendino su 2016 -> nessuna whitelist sulle sezioni`, 'null', JSON.stringify(I.whitelist))
  ck(`${etichetta}: I) admin tendino su 2016 -> VEDE la categoria scelta`,
    '1 sezioni [19] 5 card', riepilogo(f(listaMister, I.filtro, I.whitelist)))

  // I2) stesso caso con l'interruttore gia' acceso: non deve fare nulla di diverso
  const I2 = cat({ ...AMMIN, categoriaFiltro: 19, vediTutte: true })
  ck(`${etichetta}: I2) admin tendino + interruttore -> stesso verdetto`, '1 sezioni [19] 5 card',
    riepilogo(f(listaMister, I2.filtro, I2.whitelist)))

  // J) LE GUARDIE DEL MISTER DEVONO RESTARE: nessun tendino a disposizione, e l'URL scritto a mano
  //    non deve poter ne' far vedere le altre categorie ne' chiedere scope=tutte_categorie
  const J = cat({ ...MISTER, categoriaFiltro: 26 })
  ck(`${etichetta}: J) mister con /tornei/26 scritto a mano -> filtro azzerato`, 'null', JSON.stringify(J.filtro))
  ck(`${etichetta}: J) mister con /tornei/26 -> scope resta mie_categorie`, 'mie_categorie', J.scope)
  ck(`${etichetta}: J) mister con /tornei/26 -> nessuna sezione altrui`,
    '1 sezioni [19] 5 card', riepilogo(f(listaMister, J.filtro, J.whitelist)))
  const J2 = cat({ ...MISTER, categoriaFiltro: 19 })
  ck(`${etichetta}: J2) mister sulla SUA categoria -> scope NON diventa tutte_categorie`,
    'mie_categorie', J2.scope)

  // K) chi vede tutti ma non ha categorie (segreteria, admin id 17 su PROD)
  const K = cat({ ...SEGRETERIA })
  ck(`${etichetta}: K) segreteria senza categorie -> nessuna whitelist`, 'null', JSON.stringify(K.whitelist))
  ck(`${etichetta}: K) segreteria senza categorie -> le 6 sezioni restano`,
    '6 sezioni [25,26,19,20,27,28] 17 card', riepilogo(f(listaMister, K.filtro, K.whitelist)))

  // L) IL CICLO: se una delle tre funzioni torna a leggere le altre in cerchio, qui si deve fermare.
  //    E' il difetto che ho introdotto io scrivendo la toppa, e nel browser sarebbe pagina bianca.
  //    Si provano TUTTI i ruoli e TUTTI gli stati di tendino/interruttore: il ramo che chiude il
  //    cerchio puo' essere raggiungibile solo da uno di loro (e infatti cosi' era).
  const STATI = [
    ['admin senza tendino', { ...AMMIN }],
    ['admin tendino su 19', { ...AMMIN, categoriaFiltro: 19 }],
    ['admin tendino su 27 (sua)', { ...AMMIN, categoriaFiltro: 27 }],
    ['admin tendino + interruttore', { ...AMMIN, categoriaFiltro: 19, vediTutte: true }],
    ['mister senza tendino', { ...MISTER }],
    ['mister con /tornei/26', { ...MISTER, categoriaFiltro: 26 }],
    ['mister con /tornei/19', { ...MISTER, categoriaFiltro: 19 }],
    ['mister senza categorie', { puoVedereTutte: false, vediTutte: false, categoriaFiltro: 26, mieCategorie: [] }],
    ['segreteria senza categorie', { ...SEGRETERIA }],
    ['segreteria tendino su 19', { ...SEGRETERIA, categoriaFiltro: 19 }],
  ]
  const cicli = []
  for (const [chi, stato] of STATI) {
    try { cat(stato) } catch (e) { cicli.push(chi + ': ' + (e.message || e)) }
  }
  ckVero(`${etichetta}: L) nessuna dipendenza circolare, su NESSUN ruolo e NESSUN filtro`,
    cicli.length === 0, cicli.join(' | '))
}

provaCatena(catena, 'attuale')

// ============================ LA RICHIESTA CHE PARTE (carica) ============================
// Perche' un pezzo dedicato, quando la catena sopra gia' dice lo scope. Perche' fra la decisione e la
// richiesta c'e' di mezzo un wrapper dell'API che ha gia' cancellato una funzione: `getTornei` costruiva la
// query con una WHITELIST di chiavi e `scope` non era elencato -> il server riceveva sempre il default e
// l'interruttore "Tutte le categorie" sembrava funzionare (AGENTS.md, 25/11/2026). Le tre computed qui
// dentro sono la meta' pagina; l'altra meta' e' che QUEL VALORE arrivi nel payload. E' anche l'unica
// asserzione che esiste sul caso portato dal titolare il 30/11: «l'admin, quando cambia categoria deve
// vedere la categoria selezionata» significa, a terra, `scope=tutte_categorie&categoria_id=19`.
//
// Si esegue LA FUNZIONE VERA, non una sua riscrittura: estratta con le parentesi bilanciate e compilata
// con gli stub. Il `getTornei` finto intercetta il payload PRIMA che passi al wrapper dell'API, perche'
// il wrapper e' un file separato e la sua whitelist la sorveglia ui_tornei.cjs sul browser.
const NOMI_CARICA = ['scopeUsato', 'filtroCategoria', 'categoriaFiltro', 'daFiltro', 'aFiltro',
  'caricamento', 'errore', 'tornei', 'gareCache', 'calendarioAperto', 'getTornei']
const ANCORE_CARICA = ['params.scope = scopeUsato.value',
  'if (filtroCategoria.value) params.categoria_id = filtroCategoria.value',
  'await getTornei(params)']

// I commenti vanno saltati, e PRIMA di guardare alle virgolette: il corpo di `carica` ha commenti con
// dentro apostrofi (`pero'`, `c'e'`) e parentesi. Se la virgoleta dell'apostrofo venisse letta per prima,
// l'estrazione si metterebbe a cercare la chiusura della "stringa" per centinaia di righe e consegnerebbe
// un brandello che non compila -- o peggio un corpo troncato che compila e non chiama piu' getTornei.
// NON si chiama `estraiFunzione`: quel nome era gia' preso, in cima al file, da una funzione con un'altra
// firma (cerca `function <nome>(` e chiude a `\n}` in colonna 0). Una seconda `function` con lo stesso nome
// NON e' un errore in JS: per l'hoisting vince l'ultima, e la prima -- quella che costruisce
// `costruisciSezioni` -- ha smesso di funzionare in silenzio, dicendo "la funzione estratta non compila".
// Misurato, non ipotizzato: `grep -nE '^(function|const) ' | ... | uniq -d` e' ora la prima cosa da guardare
// quando un estrattore comincia a lamentarsi senza che il .vue sia cambiato.
function estraiCorpo(testo, marcatore) {
  // il marcatore DEVE finire con la graffa di apertura: qui si bilanciano le GRAFFE. Sembra la stessa
  // cosa che fa estraiComputed e non lo e': li' si bilanciano le parentesi perche' il marcatore finisce
  // con `computed(`. Copiare l'uno dall'altra e' il difetto che ho fatto io, e l'unico sintomo era
  // "Unexpected token '}'" su un corpo tagliato a meta'
  const i = testo.indexOf(marcatore)
  if (i < 0) { console.log(`  FAIL estrazione: \`${marcatore}\` non c'e' piu'`); fail++; return null }
  let j = i + marcatore.length - 1, depth = 0, q = null
  for (let k = j; k < testo.length; k++) {
    const ch = testo[k]
    if (q) { if (ch === '\\') k++; else if (ch === q) q = null; continue }
    if (ch === '/' && (testo[k + 1] === '/' || testo[k + 1] === '*')) {
      const fine = testo.indexOf('\n', k)
      if (fine < 0) { console.log(`  FAIL estrazione: \`${marcatore}\` finisce dentro un commento`); fail++; return null }
      k = fine
      continue
    }
    if (ch === "'" || ch === '"' || ch === '`') { q = ch; continue }
    if (ch === '{') depth++
    else if (ch === '}') { depth--; if (depth === 0) return testo.slice(j + 1, k) }
  }
  console.log(`  FAIL estrazione: \`${marcatore}\` non si chiude`); fail++; return null
}

function richiestaCon(sorgente, asserisciAncore) {
  const corpoGrezzo = estraiCorpo(sorgente, 'async function carica() {')
  if (!corpoGrezzo) return null
  const corpo = corpoGrezzo.split('\n').filter(l => !/^\s*\/\//.test(l)).join('\n')
  if (asserisciAncore) for (const a of ANCORE_CARICA) {
    if (!corpo.includes(a)) {
      console.log(`  FAIL estrazione: \`carica()\` non contiene piu' l'àncora \`${a}\``); fail++
    }
  }
  let fn
  try {
    // `new Function` NON puo' contenere `await` ("await is only valid in async functions"), e il corpo di
    // `carica` ne ha uno. Costruttore delle funzioni asincrone preso dal prototipo di una funzione async
    // anonima: e' l'unico modo senza eval, e mantiene la firma (parametri, corpo) identica all'originale
    const FunzioneAsync = Object.getPrototypeOf(async function () {}).constructor
    fn = new FunzioneAsync(...NOMI_CARICA, corpo)
  }
  catch (e) { console.log(`  FAIL \`carica()\` estratta non compila: ${e.message}`); fail++; return null }
  return function richiesta(stato, cat) {
    const ref = v => ({ value: v })
    const chiamati = []
    const rif = {
      scopeUsato: ref(cat.scope), filtroCategoria: ref(cat.filtro),
      // `categoriaFiltro` e` lo stato grezzo della pagina (l'URL o il tendino), `filtroCategoria` e` la
      // sua versione autorizzata. Nel .vue entrambi sono in scope, quindi vanno passati entrambi: darne
      // solo uno farebbe fallire la mutazione "carica chiede quella grezza" per ReferenceError, cioe' per
      // colpa dell'arnese e non per il difetto che deve mostrare
      categoriaFiltro: ref(stato.categoriaFiltro === undefined ? '' : stato.categoriaFiltro),
      daFiltro: ref(stato.da || ''), aFiltro: ref(stato.a || ''),
      caricamento: ref(false), errore: ref('NON-PARTITA'),
      tornei: ref(['di-prima']), gareCache: ref({ una: 'gara' }), calendarioAperto: ref(7),
      getTornei: async p => { chiamati.push(JSON.parse(JSON.stringify(p))); return { data: [] } },
    }
    // nessun await: `getTornei(params)` viene CHIAMATO in modo sincrono prima della prima `await`, e il
    // corpo fino a li' e' solo assegnazioni. La promise che ne viene la si scarica, non la si aspetta
    try { Promise.resolve(fn(...NOMI_CARICA.map(k => rif[k]))).catch(() => {}) }
    catch (e) { return { params: undefined, errore: 'eccezione: ' + (e.message || e) } }
    return { params: chiamati.length ? chiamati[0] : undefined, errore: rif.errore.value }
  }
}

function provaRichiesta(r, cat, etichetta) {
  console.log(`\n--- richiesta al server (${etichetta}) ---`)
  if (!r || !cat) { console.log('  FAIL richiesta non disponibile: vedi gli errori di estrazione sopra'); fail++; return }
  const q = (stato) => {
    const c = cat(stato)
    const out = r(stato, c)
    // un payload che non parte NON e' un verde: il corpo e' morto dentro il suo try/catch e il confronto
    // sotto si ritroverebbe a dire "undefined" contro "undefined"
    if (out.params === undefined) {
      console.log(`  FAIL ${etichetta}: \`carica()\` non ha chiamato getTornei (errore: ${out.errore})`)
      fail++
      return {}
    }
    return out.params
  }
  const chiave = p => Object.keys(p).sort().map(k => `${k}=${p[k]}`).join('&')

  // M2) IL CASO DEL TITOLARE: admin, tendino su una categoria non sua
  ck(`${etichetta}: admin tendino su 2016 -> la richiesta chiede quella categoria`,
    'categoria_id=19&scope=tutte_categorie', chiave(q({ ...AMMIN, categoriaFiltro: 19 })))

  // M3) nessun tendino: non deve partire nessun categoria_id (il default del server e' gia' il suo)
  ck(`${etichetta}: admin senza tendino -> solo lo scope, nessun categoria_id`,
    'scope=mie_categorie', chiave(q({ ...AMMIN })))

  // M4) l'interruttore resta la strada per "tutte le categorie"
  ck(`${etichetta}: admin con interruttore -> scope tutte_categorie, nessun categoria_id`,
    'scope=tutte_categorie', chiave(q({ ...AMMIN, vediTutte: true })))

  // M5) LA GUARDIA DEL MISTER SUL PAYLOAD: /tornei/26 scritto a mano non deve chiedere la 26
  ck(`${etichetta}: mister con /tornei/26 scritto a mano -> NON chiede la 26`,
    'scope=mie_categorie', chiave(q({ ...MISTER, categoriaFiltro: 26 })))

  // M6) il mister sulla SUA categoria la chiede, ma senza cambiare scope
  ck(`${etichetta}: mister sulla sua 2016 -> chiede la 19 restando su mie_categorie`,
    'categoria_id=19&scope=mie_categorie', chiave(q({ ...MISTER, categoriaFiltro: 19 })))

  // M7) i filtri data non si perdono mentre si tocca il tendino (sono quattro parametri, non due)
  ck(`${etichetta}: admin tendino + date -> tutti e quattro i parametri`,
    'a=2026-12-31&categoria_id=19&da=2026-12-01&scope=tutte_categorie',
    chiave(q({ ...AMMIN, categoriaFiltro: 19, da: '2026-12-01', a: '2026-12-31' })))
}

provaRichiesta(richiestaCon(sorgenteVue, true), catena ? catena.catena : null, 'attuale')

// -------------------------------------------------- autoprovatura della CATENA
if (process.argv.includes('--prova-arnese')) {
  console.log('\n=== autoprovatura catena: rimetto i due difetti che questa parte esiste per impedire ===')
  const MUTAZIONI_CATENA = [
    {
      nome: 'scope-senza-filtro',
      perche: 'lo scope non segue il tendino: l\'admin che sceglie una categoria non sua riceve [] dal server',
      da: 'const scopeUsato = computed(() => (puoVedereTutte.value && (vediTutte.value || filtroCategoria.value))',
      a: 'const scopeUsato = computed(() => (puoVedereTutte.value && vediTutte.value)',
      vista: (c) => { const cat = c.catena; const k = cat({ ...AMMIN, categoriaFiltro: 19 })
        return k.scope !== 'tutte_categorie' || k.whitelist !== null
          || riepilogo(f(listaMister, k.filtro, k.whitelist)) !== '1 sezioni [19] 5 card' },
      misura: (c) => { const cat = c.catena; const k = cat({ ...AMMIN, categoriaFiltro: 19 })
        return `scope=${k.scope} whitelist=${JSON.stringify(k.whitelist)} ` + riepilogo(f(listaMister, k.filtro, k.whitelist)) }
    },
    {
      nome: 'filtro-legge-le-sezioni',
      perche: 'filtroCategoria torna a leggere categorieInVista: l arco chiude un cerchio con scopeUsato',
      da: '  if (!mieCategorie.value.length) return null\n  return mieCategorie.value.map(String).includes(String(f)) ? f : null',
      a: '  const mie = categorieInVista.value\n  if (!mie) return null\n  return mie.includes(String(f)) ? f : null',
      // Il ciclo cosi ottenuto NON e' eseguibile: `puoVedereTutte && filtroCategoria` fa short-circuit
      // quando puoVedereTutte e' falso, e `filtroCategoria` arriva a categorieInVista solo quando e'
      // falso. Quindi run-time resta verde -- l ho misurato, non assunto -- e cio che lo vede e' il
      // GRAFO. E il caso che rende inutile fidarsi del solo "provo a eseguirla": un cerchio latente
      // si apre il giorno che qualcuno sposta la condizione, e a quel punto la pagina e bianca.
      vista: (c) => trovaCiclo(c.archi) !== null,
      misura: (c) => trovaCiclo(c.archi) || 'nessun ciclo nel grafo'
    }
  ]
  for (const m of MUTAZIONI_CATENA) {
    const guasto = sorgenteVue.split(m.da).join(m.a)
    if (guasto === sorgenteVue) {
      console.log(`  FAIL ${m.nome}: l'àncora non c'e' piu' -- questo arnese non prova piu' niente`)
      console.log(`         àncora cercata: ${JSON.stringify(m.da)}`)
      fail++; continue
    }
    const cat2 = catenaCon(guasto)
    if (!cat2) { console.log(`  FAIL ${m.nome}: il file mutato non e' estraibile/compilabile`); fail++; continue }
    if (m.vista(cat2)) {
      console.log(`  ok   ${m.nome} -> il difetto si vede (${m.misura(cat2)})`)
      pass++
    } else {
      console.log(`  FAIL ${m.nome} (${m.perche}) non cambia nessun output: l'asserzione non ha testato niente`)
      console.log(`         misurato: ${m.misura(cat2)}`)
      fail++
    }
  }

  console.log('\n=== autoprovatura richiesta: rimetto i due difetti che \`carica()\` esiste per impedire ===')
  const MUTAZIONI_RICHIESTA = [
    {
      nome: 'richiesta-scope-fisso',
      perche: 'lo scope non arriva piu\' nel payload: e\' la classe del 25/11 in cui getTornei scartava '
        + '`scope` e l\'interruttore sembrava funzionare perche\' il default del server coincide',
      da: 'params.scope = scopeUsato.value',
      a: "params.scope = 'mie_categorie'",
      vista: (cat, req) => {
        const k = req({ ...AMMIN, categoriaFiltro: 19 }, cat({ ...AMMIN, categoriaFiltro: 19 }))
        return !k.params || k.params.scope !== 'tutte_categorie'
      },
      misura: (cat, req) => {
        const k = req({ ...AMMIN, categoriaFiltro: 19 }, cat({ ...AMMIN, categoriaFiltro: 19 }))
        return k.params ? JSON.stringify(k.params) : 'getTornei non chiamato (' + k.errore + ')'
      },
    },
    {
      nome: 'richiesta-legge-categoriaFiltro',
      perche: 'carica() chiede la categoria GREZZA invece di quella autorizzata: /tornei/26 scritto a '
        + 'mano da un mister parte verso il server, e la guardia del clamp esisterebbe solo a schermo',
      da: 'if (filtroCategoria.value) params.categoria_id = filtroCategoria.value',
      a: 'if (categoriaFiltro.value) params.categoria_id = categoriaFiltro.value',
      vista: (cat, req) => {
        const k = req({ ...MISTER, categoriaFiltro: 26 }, cat({ ...MISTER, categoriaFiltro: 26 }))
        return !!k.params && k.params.categoria_id === 26
      },
      misura: (cat, req) => {
        const k = req({ ...MISTER, categoriaFiltro: 26 }, cat({ ...MISTER, categoriaFiltro: 26 }))
        return k.params ? JSON.stringify(k.params) : 'getTornei non chiamato (' + k.errore + ')'
      },
    },
  ]
  for (const m of MUTAZIONI_RICHIESTA) {
    const guasto = sorgenteVue.split(m.da).join(m.a)
    if (guasto === sorgenteVue) {
      console.log(`  FAIL ${m.nome}: l'àncora non c'e' piu' -- questo arnese non prova piu' niente`)
      console.log(`         àncora cercata: ${JSON.stringify(m.da)}`)
      fail++; continue
    }
    const cat2 = catenaCon(guasto, false)
    const req2 = richiestaCon(guasto, false)
    if (!cat2 || !req2) {
      console.log(`  FAIL ${m.nome}: il file mutato non e' estraibile/compilabile`); fail++; continue
    }
    // si passa la FUNZIONE catena, non l'oggetto {archi, catena}: le mutazioni della richiesta hanno
    // bisogno di eseguire le decisioni per costruire lo stato della richiesta
    if (m.vista(cat2.catena, req2)) {
      console.log(`  ok   ${m.nome} -> il difetto si vede (${m.misura(cat2.catena, req2)})`)
      pass++
    } else {
      console.log(`  FAIL ${m.nome} (${m.perche}) non cambia nessun output: l'asserzione non ha testato niente`)
      console.log(`         misurato: ${m.misura(cat2.catena, req2)}`)
      fail++
    }
  }
}

console.log(`\n${pass} passati, ${fail} falliti`)

process.exit(fail ? 1 : 0)
