#!/usr/bin/env node
/**
 * prova_copia_allenamenti.cjs — la copia «prendi l'allenamento di un altro giorno» fa quello che dice.
 *
 * Perche' esiste. La funzione scrive nel JSONB `allenamenti.esercizi` e la modalita' «Sostituisci» CANCELLA
 * il lavoro di un mister: un errore qui non e' un pixel storto, e' una seduta riscritta a vuoto. E la pagina
 * non e' in grado di accorgersene da sola: se gli id degli esercizi copiati sono gli stessi di un'altra
 * card, Vue ne riusa una e il guardiano di TacticalBoard (`canvasModifiedAt > canvasLoadedAt`) rifiuta il
 * `loadElements` -- l'allenamento copiato resta VUOTO a schermo senza una riga di errore in console. Il
 * 30/11/2026 e' esattamente la classe di difetto che le prove le aveva fatte il Chrome, e il Chrome qui non
 * c'e': DEV e PROD (192.168.178.133/.132) sono irraggiungibili da questa postazione.
 *
 * Perche' un file node e non il browser: `applicaCopia`, `normalizzaEsercizi` e `normalizzaElementi` stanno
 * in `copiaEsercizi.js` proprio per questo -- sono la parte che decide cosa finisce nel JSONB e non hanno
 * bisogno ne' di Vue ne' di FastAPI. Qui le si importa DIRETTE (stesso file che importa la pagina), non
 * riscritte: un test che re-implementa la funzione sotto prova puo' essere verde per sempre.
 *
 * Uso:
 *   node scripts/test/prova_copia_allenamenti.cjs                 -> asserzioni sul codice attuale
 *   node scripts/test/prova_copia_allenamenti.cjs --prova-arnese  -> idem sul codice GUASTO: deve essere rosso
 *
 * Le mutazioni sono il motivo per cui questo file vale qualcosa: un'asserzione che non e' MAI stata vista
 * rossa non ha testato niente. `--prova-arnese` manomette il sorgente vero (testo sostituito, scritto in
 * /tmp e importato da li') e pretende che almeno un'asserzione cada.
 */
const fs = require('fs')
const path = require('path')
const os = require('os')

const RADICE = path.join(__dirname, '..', '..')
const MODULO = path.join(RADICE, 'frontend', 'src', 'features', 'allenamenti', 'copiaEsercizi.js')
const VUE = path.join(RADICE, 'frontend', 'src', 'features', 'allenamenti', 'Allenamenti.vue')
const API = path.join(RADICE, 'frontend', 'src', 'core', 'api', 'allenamenti.js')
const BACKEND = path.join(RADICE, 'backend', 'app', 'routers', 'allenamenti.py')
const SCRATCH = path.join(os.tmpdir(), 'opencode', 'prova_copia')

const SORGENTE_MODULO = fs.readFileSync(MODULO, 'utf8')
const TESTO_VUE = fs.readFileSync(VUE, 'utf8')
const TESTO_API = fs.readFileSync(API, 'utf8')
const TESTO_BACKEND = fs.readFileSync(BACKEND, 'utf8')

// guardia contro i nomi dichiarati due volte: qui dentro a questo file e' costato mezza ora un'altra volta,
// per l'hoisting vince l'ultima definizione e il test esegue il corpo di un'altra funzione
const _dich = (fs.readFileSync(__filename, 'utf8').match(/^(?:function|const|let)\s+([A-Za-z_$][\w$]*)/gm) || [])
  .map(s => s.replace(/^(?:function|const|let)\s+/, ''))
const _dup = _dich.filter((n, i) => _dich.indexOf(n) !== i)
if (_dup.length) {
  console.log(`ERRORE: nomi dichiarati due volte in questo file (l'hoisting cancellerebbe il primo): ${_dup.join(', ')}`)
  process.exit(2)
}

fs.mkdirSync(SCRATCH, { recursive: true })
let _importiti = 0
async function caricaModulo(sorgente) {
  _importiti += 1
  const file = path.join(SCRATCH, `modulo_${_importiti}.mjs`)
  fs.writeFileSync(file, sorgente, 'utf8')
  return import('file://' + file + '?v=' + _importiti)
}

// generatore di id del test: la `g` in mezzo serve a non collidere mai cogli id che produce il modulo sotto
// prova, altrimenti un'asserzione del tipo "l'id e' stato rifatto" diventa rossa per caso
const gid = (() => { let n = 0; return (p = 'id_') => `${p}g${++n}` })()

// sagoma: un esercizio con la roba che fa male se condivisa (points, array annidati) e i sinonimi legacy
function sagomaFonte() {
  return [
    { id: 'es_1', titolo: 'Rondo 4+2', descrizione: 'cerchio esterno', focus: 'possesso', campo_con_righe: 'half',
      elementi: [
        { id: 'fonte_el_a', tipo: 'circle', x: 10, y: 20, colore: '#ff0000', numero: 3, points: [{ x: 1, y: 2 }, { x: 3, y: 4 }] },
        { id: 'fonte_el_b', type: 'arrow', color: '#00ff00', num: 7, wavy: true, length: 40, x1: 1, y1: 2, x2: 5, y2: 6 },
      ] },
    { id: 'es_2', titolo: 'Partita 3v3', elementi: [{ id: 'fonte_el_c', tipo: 'ball', x: 0, y: 0, points: [{ x: 9, y: 9 }] }] },
  ]
}
function sagomaTarget() {
  return [
    { id: 'tg_1', titolo: 'Attivazione', elementi: [{ id: 'el_9', tipo: 'circle', x: 1, y: 1, points: [{ x: 0, y: 0 }] }] },
    { id: 'tg_2', titolo: 'Posseggio', elementi: [] },
  ]
}

// ------------------------------------------------------------------ il corpo delle asserzioni
async function corriSuite(titolo, { sorgenteModulo = SORGENTE_MODULO, vue = TESTO_VUE, api = TESTO_API, backend = TESTO_BACKEND } = {}) {
  let pass = 0, fail = 0
  const ck = (nome, atteso, reale) => {
    if (atteso === reale) { pass++; console.log(`  ok   ${nome}`) }
    else { fail++; console.log(`  FAIL ${nome}\n         atteso: ${JSON.stringify(atteso)}\n         reale:  ${JSON.stringify(reale)}`) }
  }
  const ckVero = (nome, cond, perche) => {
    if (cond) { pass++; console.log(`  ok   ${nome}`) }
    else { fail++; console.log(`  FAIL ${nome}${perche ? ' -- ' + perche : ''}`) }
  }

  console.log(`\n== ${titolo} ==`)
  const M = await caricaModulo(sorgenteModulo)
  const { normalizzaElementi, normalizzaEsercizi, applicaCopia, puoiCopiareDa } = M

  // ---- A. normalizzaElementi: la mappa che il JSONB si aspetta
  const fonte = sagomaFonte()
  const el = normalizzaElementi(fonte[0].elementi, gid)
  ck('normalizzaElementi: quanti elementi', 2, el.length)
  ckVero('normalizzaElementi: id rigenerati col prefisso', el.every(e => /^el_/.test(e.id)) && el[0].id !== 'el_1', JSON.stringify(el.map(e => e.id)))
  ckVero('normalizzaElementi: id distinti tra elementi', new Set(el.map(e => e.id)).size === el.length)
  ck('normalizzaElementi: sinonimo legacy type -> tipo', 'arrow', el[1].tipo)
  ck('normalizzaElementi: sinonimo legacy color -> colore', '#00ff00', el[1].colore)
  ck('normalizzaElementi: sinonimo legacy num -> numero', 7, el[1].numero)
  ck('normalizzaElementi: default colore', '#3b82f6', normalizzaElementi([{}], gid)[0].colore)
  ck('normalizzaElementi: default size', 28, normalizzaElementi([{}], gid)[0].size)
  ck('normalizzaElementi: default wavy', false, normalizzaElementi([{}], gid)[0].wavy)
  ck('normalizzaElementi: default rotazione', 0, normalizzaElementi([{}], gid)[0].rotazione)
  ck('normalizzaElementi: tipo sconosciuto diventa stringa vuota (i disegnatori saltano le voci senza tipo)', '', normalizzaElementi([{}], gid)[0].tipo)
  ckVero('normalizzaElementi: x1..y2 restano undefined, non null', Object.keys(el[1]).includes('x1') && el[1].x1 === 1 && normalizzaElementi([{}], gid)[0].x1 === undefined)
  ck('normalizzaElementi: lista vuota/assente non esplode', 0, normalizzaElementi(undefined, gid).length)
  ck('normalizzaElementi: il contratto col JSONB e\' 20 campi', 20, Object.keys(el[0]).length)
  ckVero('normalizzaElementi: points copiato, non condiviso con la fonte',
    el[0].points !== fonte[0].elementi[0].points && JSON.stringify(el[0].points) === JSON.stringify(fonte[0].elementi[0].points),
    'spostare una linea nel giorno copiato si vedrebbe anche nell\'altro')

  // ---- B. normalizzaEsercizi
  const nn = normalizzaEsercizi(sagomaFonte(), { generaId: gid, nuovoId: true, prefixe: 'copia_' })
  ck('normalizzaEsercizi: quanti esercizi', 2, nn.length)
  ckVero('normalizzaEsercizi: nuovoId=true rifà gli id (sono la :key del v-for)', nn.every(e => /^copia_/.test(e.id)) && nn[0].id !== 'es_1', JSON.stringify(nn.map(e => e.id)))
  ckVero('normalizzaEsercizi: id distinti', new Set(nn.map(e => e.id)).size === 2)
  ck('normalizzaEsercizi: ordine 1..n', '1,2', nn.map(e => e.ordine).join(','))
  ck('normalizzaEsercizi: id dell\'API conservati quando non sono nuovi', 'es_1', normalizzaEsercizi(sagomaFonte(), { generaId: gid })[0].id)
  ckVero('normalizzaEsercizi: id mancante generato col prefisso loaded_', /^loaded_/.test(normalizzaEsercizi([{ titolo: 'x' }], { generaId: gid })[0].id))
  ck('normalizzaEsercizi: campi testo mancanti diventano stringa vuota', '', normalizzaEsercizi([{}], { generaId: gid })[0].titolo)
  ck('normalizzaEsercizi: campo_con_righe di default', 'full', normalizzaEsercizi([{}], { generaId: gid })[0].campo_con_righe)
  ck('normalizzaEsercizi: campo_con_righe della fonte rispettato', 'half', nn[0].campo_con_righe)
  ckVero('normalizzaEsercizi: i campi extra della fonte non si perdono (...e)', normalizzaEsercizi([{ titolo: 'x', fromCatalogo: true }], { generaId: gid })[0].fromCatalogo === true)
  ckVero('normalizzaEsercizi: anche gli elementi dentro prendono id nuovi', nn[0].elementi[0].id !== 'el_1' && /^el_/.test(nn[0].elementi[0].id))
  ck('normalizzaEsercizi: lista vuota/assente non esplode', 0, normalizzaEsercizi(undefined, { generaId: gid }).length)

  // ---- C. applicaCopia 'aggiungi'
  const t0 = sagomaTarget(), f0 = sagomaFonte()
  const primaF = JSON.stringify(f0)
  const agg = applicaCopia(t0, f0, 'aggiungi', { generaId: gid })
  ck('aggiungi: gli esercizi del giorno restano in testa e la fonte va in coda', 4, agg.esercizi.length)
  ck('aggiungi: titoli nell\'ordine giusto', 'Attivazione,Posseggio,Rondo 4+2,Partita 3v3', agg.esercizi.map(e => e.titolo).join(','))
  ck('aggiungi: copiati', 2, agg.copiati)
  ck('aggiungi: persi (nessuno)', 0, agg.persi)
  ck('aggiungi: ordine ricalcato su tutta la lista', '1,2,3,4', agg.esercizi.map(e => e.ordine).join(','))
  ckVero('aggiungi: gli id copiati non sono quelli della fonte', agg.esercizi.slice(2).every(e => !['es_1', 'es_2'].includes(e.id)), JSON.stringify(agg.esercizi.map(e => e.id)))
  ckVero('aggiungi: nessun id duplicato nella lista finale', new Set(agg.esercizi.map(e => e.id)).size === 4)
  ckVero('aggiungi: gli oggetti del giorno corrente RESTANO gli stessi (le lavagne montate non si buttano)',
    agg.esercizi[0] === t0[0] && agg.esercizi[1] === t0[1], 'clonarli fa ripartire il watch di TacticalBoard a vuoto')
  ckVero('aggiungi: gli elementi copiati non sono gli stessi oggetti della fonte',
    agg.esercizi[2].elementi[0] !== f0[0].elementi[0] && agg.esercizi[2].elementi[0].points !== f0[0].elementi[0].points)
  ck('aggiungi: la fonte non viene toccata (stesso JSON di prima)', primaF, JSON.stringify(f0))
  ck('aggiungi: negli esercizi conservati l\'unica cosa scritta e\' ordine', 'elementi,id,titolo',
    Object.keys(t0[0]).filter(k => k !== 'ordine').sort().join(','))
  ck('aggiungi: il giorno non cresce ne\' si riordina (stesso numero di voci, stessi titoli)', 'Attivazione,Posseggio', t0.map(e => e.titolo).join(','))
  ckVero('aggiungi: gli elementi del giorno restano gli STESSI oggetti (nessuna riuso di lavagna)',
    agg.esercizi[0].elementi === t0[0].elementi, 'clonare l\'oggetto e\' gia\' abbastanza, clonare gli elementi fa ripartire la lavagna')
  ck('aggiungi: giorno vuoto -> arriva solo la fonte', 2, applicaCopia([], sagomaFonte(), 'aggiungi', { generaId: gid }).esercizi.length)
  ck('aggiungi: fonte vuota -> copiati 0 e il giorno resta', 2, applicaCopia(sagomaTarget(), [], 'aggiungi', { generaId: gid }).esercizi.length)

  // ---- D. applicaCopia 'sostituisci'
  const t1 = sagomaTarget(), f1 = sagomaFonte()
  const s = applicaCopia(t1, f1, 'sostituisci', { generaId: gid })
  ck('sostituisci: restano solo gli esercizi della fonte', 2, s.esercizi.length)
  ck('sostituisci: copiati', 2, s.copiati)
  ck('sostituisci: persi contato PRIMA di buttarli (e\' il numero del confirm)', 2, s.persi)
  ck('sostituisci: ordine 1..n', '1,2', s.esercizi.map(e => e.ordine).join(','))
  ckVero('sostituisci: nessun id ereditato da quelli eliminati', s.esercizi.every(e => !['tg_1', 'tg_2', 'es_1', 'es_2'].includes(e.id)))
  ck('sostituisci: giorno vuoto -> persi 0', 0, applicaCopia([], sagomaFonte(), 'sostituisci', { generaId: gid }).persi)
  ckVero('sostituisci: gli elementi sono oggetti nuovi', s.esercizi[0].elementi[0] !== f1[0].elementi[0])

  // ---- E. le guardie
  let buttato = null
  try { applicaCopia([], [], 'sostuisci', { generaId: gid }) } catch (e) { buttato = e.message }
  ckVero('modalita\' scritta male -> throw, non "aggiungi" di default', !!buttato && buttato.includes('sostuisci') && buttato.includes('sostituisci'), JSON.stringify(buttato))
  buttato = null
  try { applicaCopia([], [], undefined, { generaId: gid }) } catch (e) { buttato = e.message }
  ckVero('modalita\' mancante -> throw (il pulsante ha perso l\'argomento)', !!buttato)
  ck('puoiCopiareDa: senza giorno scelto', 'scegli il giorno da cui copiare', puoiCopiareDa({}).perche)
  ckVero('puoiCopiareDa: il giorno aperto non si puo\' copiare su se stesso', !puoiCopiareDa({ dataFonte: '2026-11-30', dataTarget: '2026-11-30', nEserciziFonte: 3 }).ok)
  ckVero('puoiCopiareDa: giorno senza esercizi si rifiuta', !puoiCopiareDa({ dataFonte: '2026-11-20', dataTarget: '2026-11-30', nEserciziFonte: 0 }).ok)
  ckVero('puoiCopiareDa: accetta il conteggio anche come stringa', puoiCopiareDa({ dataFonte: '2026-11-20', dataTarget: '2026-11-30', nEserciziFonte: '3' }).ok)
  ckVero('puoiCopiareDa: ok quando c\'e\' un altro giorno con esercizi', puoiCopiareDa({ dataFonte: '2026-11-20', dataTarget: '2026-11-30', nEserciziFonte: 3 }).ok)

  // ---- F. il filo che collega pagina, API e backend (le asserzioni che il browser avrebbe fatto)
  ckVero('la pagina importa le tre funzioni del modulo', /import \{ normalizzaEsercizi, applicaCopia, puoiCopiareDa \} from '\.\/copiaEsercizi\.js'/.test(vue))
  // FALSA VERDE GIA' COMMESSA QUI, da non ripetere: questa asserzione chiedeva la forma letterale
  // `{ generaId }`, che e' LA FORMA DEL BUG del 30/11/2026 (la funzione dichiarata e' `generateId`, quindi
  // lo shorthand non risolveva nulla e nel browser era ReferenceError). E' rimasta VERDE mentre la pagina
  // era rotta ed e' diventata ROSSA quando il codice e' stato corretto. Chiedere la forma di un nome senza
  // chiedere che il nome ESISTA non e' un'asserzione: e' la fotografia di cosa c'era quel giorno
  const chiamaCopia = (vue.match(/applicaCopia\([^)]*\)/) || [''])[0]
  ckVero('la pagina passa generaId ad applicaCopia (altrimenti gli id copiati sono quelli della fonte)',
    /applicaCopia\([^)]*generaId\s*:\s*generateId/.test(vue), `chiamata letta nel .vue: '${chiamaCopia}'`)
  ckVero('e il nome legato a generaId esiste davvero nel file (`function generateId`): lo shorthand nudo era il ReferenceError',
    /function generateId\s*\(/.test(vue), 'nessuna dichiarazione di generateId: `{ generaId }` non risolve niente')
  // la mappa con i default della pagina (colore '#3b82f6') deve stare SOLO nel modulo, una volta sola. La
  // quarta copia che esiste in Allenamenti.vue e' un'altra cosa e va lasciata stare: e' la serializzazione
  // per la tabella catalogo_esercizi, dove colore/size/x1..y2 restano null per non inventarsi un default su
  // una tabella che non e' quella degli allenamenti
  ck('la mappa degli elementi della pagina NON e\' duplicata nella pagina', 0, (vue.match(/el\.colore \?\? el\.color \?\? '#3b82f6'/g) || []).length)
  ck('...e sta una volta sola nel modulo', 1, (sorgenteModulo.match(/el\.colore \?\? el\.color \?\? '#3b82f6'/g) || []).length)
  ckVero('c\'e\' il pulsante "Copia da" che apre la modale',
    /@click="apriCopiaDa"/.test(vue) && /\n\s*Copia da\s*\n/.test(vue))
  ckVero('la modale offre aggiungi e sostituisci', /confermaCopia\('aggiungi'\)/.test(vue) && /confermaCopia\('sostituisci'\)/.test(vue))
  ckVero('il confirm di "sostituisci" NOMINA cosa si perde (numero e titoli)',
    /ELIMINATI \$\{esercizi\.value\.length\}/.test(vue) && /nomi/.test(vue), '"sicuro?" non ferma nessuno')
  ckVero('il giorno da cui copiare si rilegge dal server, non dalla fotografia della modale',
    /await getAllenamentiGiornoByData\(categoriaId, scelto\.data\)/.test(vue))
  ckVero('la copia salva subito (non solo col debounce di 800 ms)', /markDirty\(\)\s*\n\s*\/\/[^\n]*\n\s*saveDataToServer\(\)/.test(vue))
  ckVero('cambiare giorno chiude la modale (una scelta vecchia non c\'entra piu\')',
    /closeCopiaDa\(\)\s*\n\s*loadEsercizi\(day\.data\)/.test(vue))
  ckVero('il giorno aperto viene tolto dall\'elenco (copiarsi addosso raddoppia gli esercizi)',
    /\.filter\(g => g\.data !== selectedDay\.value\.data\)/.test(vue))
  ckVero('il wrapper API passa i parametri di filtro', /getGiorniConEsercizi = \(categoriaId, params = \{\}\)[\s\S]{0,120}\{ params \}/.test(api))
  // la lezione del 25/11 (getTornei scartava `scope` in silenzio): un wrapper che elenca le chiavi ammesse
  // ignora qualunque parametro nuovo, e la pagina sembra non rispondere
  ckVero('il wrapper NON filtra le chiavi con una whitelist (passa l\'oggetto intero)', !/params\.(da|a)\b/.test(api))
  ckVero('il periodo chiesto all\'API arriva dalla scelta a schermo (da/a, non un default implicito)',
    /const params = \{ da: oggiMenoMesi\(/.test(vue) && /getGiorniConEsercizi\(categoriaId, params\)/.test(vue))
  ckVero('il selettore del periodo ricarca davvero l\'elenco', /v-model="copiaPeriodo" @change="caricaGiorniCopia"/.test(vue))
  // le due asserzioni sulla data cercano nel codice SENZA i commenti su riga propria: la prima versione
  // guardava il testo intero ed era rossa per una frase che SPIEGAVA perche' toISOString non va usato, cioe'
  // il commento giusto reso verdetto (la stessa trappola di `controllo_template.cjs` con `_ctx.window`)
  const vueCodice = vue.split('\n').filter(r => !/^\s*\/\//.test(r)).join('\n')
  ckVero('la data "da" e\' formattata in locale (toISOString a mezzanotte darebbe un giorno prima)',
    /function oggiMenoMesi\(m\)[\s\S]{0,400}padStart/.test(vueCodice) && !/oggiMenoMesi[\s\S]{0,200}toISOString/.test(vueCodice))
  // il corpo del SOLO endpoint dei giorni: le asserzioni sul tenant devono guardare QUI e non il file intero,
  // perche' "Non autorizzato" compare in ogni endpoint di questo router e un indexOf sul testo completo trova
  // sempre il primo -- la mutazione che toglie il 403 di QUESTO endpoint non spostava nessun indice e le
  // due asserzioni restavano verdi. Falso verde misurato, non ipotizzato
  const inizioEp = backend.indexOf('@router.get("/giorni-con-esercizi')
  const fineEp = backend.indexOf('@router.', inizioEp + 10)
  const corpoEp = inizioEp >= 0 ? backend.slice(inizioEp, fineEp > inizioEp ? fineEp : backend.length) : ''
  ckVero('il corpo dell\'endpoint e\' stato letto (senza questo, le quattro asserzioni sotto non misurano niente)',
    corpoEp.length > 400, `estrazione fallita (${corpoEp.length} caratteri)`)
  ckVero('l\'endpoint controlla la societa\' di chi chiede (sono i titoli degli esercizi di un\'altra societa\')',
    /cat\.societa_id != current_user\.societa_id/.test(corpoEp) && /status_code=403/.test(corpoEp))
  ckVero('il 403 arriva PRIMA di leggere le righe dal database',
    corpoEp.indexOf('status_code=403') >= 0 && corpoEp.indexOf('status_code=403') < corpoEp.indexOf('db.query(models.Allenamento)'))
  ckVero('404 sulla categoria inesistente, e prima del 403 (l\'ordine dei verdetti)',
    corpoEp.indexOf('Categoria non trovata') >= 0 && corpoEp.indexOf('Categoria non trovata') < corpoEp.indexOf('status_code=403'))
  ckVero('l\'endpoint scarta le righe vuote e quelle il cui JSONB non è una lista',
    /if not isinstance\(esercizi, list\) or not esercizi:\s*\n\s*continue/.test(corpoEp))

  return { pass, fail }
}

// ------------------------------------------------------------------ le mutazioni
// Ognuna e' un guasto plausibile (non campionario): se il test non lo vede, il test non vale.
// `bersaglio` dice QUALE file viene manomesso: il modulo (la logica) ma anche la pagina, il wrapper API e
// l'endpoint, perche' le asserzioni del blocco F sono sul codice e un'asserzione mai vista rossa non ha
// testato niente -- che e' la regola per cui questo file esiste.
const MUTAZIONI = [
  { nome: 'points condiviso tra esercizio originale e copiato', bersaglio: 'modulo',
    metam: s => s.replace('el.points.slice()', 'el.points') },
  { nome: 'gli elementi copiati restano gli stessi oggetti della fonte', bersaglio: 'modulo', metam: s => s.replace(
    "    id: generaId ? generaId('copia_') : `${'copia_'}${idxDa + i}`,\n    ordine: idxDa + i + 1,\n    elementi: normalizzaElementi(e.elementi, generaId),",
    "    id: generaId ? generaId('copia_') : `${'copia_'}${idxDa + i}`,\n    ordine: idxDa + i + 1,") },
  { nome: '"sostituisci" accoda invece di sostituire', bersaglio: 'modulo', metam: s => s.replace(
    "return { esercizi: nuoviDa(f, 0), copiati: f.length, persi: t.length }",
    "return { esercizi: t.concat(nuoviDa(f, 0)), copiati: f.length, persi: t.length }") },
  { nome: 'gli esercizi copiati riusano gli id della fonte (Vue riusa una card)', bersaglio: 'modulo', metam: s => s.replace(
    "    id: generaId ? generaId('copia_') : `${'copia_'}${idxDa + i}`,",
    '    id: e.id,') },
  { nome: 'la guardia "quel giorno non ha esercizi" tolta', bersaglio: 'modulo', metam: s => s.replace('if (!Number(nEserciziFonte))', 'if (false && !Number(nEserciziFonte))') },
  { nome: "modalita' sconosciuta diventa \"aggiungi\" in silenzio", bersaglio: 'modulo', metam: s => s.replace(
    "throw new Error(`modalita' di copia sconosciuta", "return { esercizi: t.concat(f), copiati: f.length, persi: 0 }; throw new Error(`modalita' di copia sconosciuta") },
  { nome: 'ordine non ricalcolato in "aggiungi" (due esercizi allo stesso ordine)', bersaglio: 'modulo', metam: s => s.replace(
    'esercizi.forEach((e, idx) => { e.ordine = idx + 1 })', '// ammutolita') },
  { nome: 'in "aggiungi" vengono clonati anche gli esercizi del giorno corrente', bersaglio: 'modulo', metam: s => s.replace(
    'const esercizi = t.concat(nuoviDa(f, t.length))', 'const esercizi = t.map(e => ({ ...e })).concat(nuoviDa(f, t.length))') },
  { nome: 'normalizzaEsercizi non rimappa i sinonimi legacy (type/color/num)', bersaglio: 'modulo', metam: s => s.replace("tipo: el.tipo ?? el.type ?? ''", "tipo: el.tipo ?? ''") },
  { nome: 'il campo extra della fonte viene perso (...e tolto)', bersaglio: 'modulo', metam: s => s.replace('    ...e,\n    id: nuovoId', '    id: nuovoId') },
  { nome: 'il confirm di "sostituisci" torna un "Sicuro?" generico', bersaglio: 'vue', metam: s => s.replace(
    'Vengono ELIMINATI ${esercizi.value.length} ', 'Sicuro? ') },
  { nome: 'la copia non salva: resta solo il debounce da 800 ms', bersaglio: 'vue', metam: s => s.replace(
    "  markDirty()\n  // subito, non `debouncedSave()`: la copia e' un'azione singola e il mister passa al telefono dopo\n  saveDataToServer()",
    '  markDirty()') },
  { nome: 'il giorno aperto resta nell\'elenco (copiarsi addosso raddoppia gli esercizi)', bersaglio: 'vue', metam: s => s.replace(
    '.filter(g => g.data !== selectedDay.value.data)', '') },
  { nome: 'la data "da" calcolata in UTC (a mezzanotte e\' un giorno prima)', bersaglio: 'vue', metam: s => s.replace(
    "  const p = n => String(n).padStart(2, '0')\n  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`",
    '  return d.toISOString().slice(0, 10)') },
  { nome: 'cambiare periodo non ricarica l\'elenco (select decorativo)', bersaglio: 'vue', metam: s => s.replace(' @change="caricaGiorniCopia"', '') },
  // due manomissioni sulla CHIAMATA, per la lezione di sopra: un'asserzione sul codice deve diventare
  // rossa quando il codice torna quello rotto, non quando cambia forma per caso
  { nome: 'la copia non passa piu\' generaId (Vue riusa le card, il guardiano rifiuta il carico e la lavagna copiata esce vuota)', bersaglio: 'vue',
    metam: s => s.replace('applicaCopia(esercizi.value, fonte, modalita, { generaId: generateId })',
      'applicaCopia(esercizi.value, fonte, modalita)') },
  { nome: 'torna lo shorthand { generaId }: e\' IL BUG DEL 30/11/2026 (la funzione e\' generateId), il build non lo dice', bersaglio: 'vue',
    metam: s => s.replace('applicaCopia(esercizi.value, fonte, modalita, { generaId: generateId })',
      'applicaCopia(esercizi.value, fonte, modalita, { generaId })') },
  { nome: 'il wrapper API scarta i parametri (la whitelist che rese inutile l\'interruttore tornei)', bersaglio: 'api', metam: s => s.replace('{ params }', '{}') },
  { nome: 'l\'endpoint non controlla la societa\' (legge i titoli di un\'altra societa\')', bersaglio: 'backend', metam: s => s.replace(
    'raise HTTPException(status_code=403, detail="Non autorizzato")\n\n    def leggi_data', 'pass\n\n    def leggi_data') },
  { nome: 'l\'endpoint offre anche i giorni vuoti ("copiati 0 esercizi")', bersaglio: 'backend', metam: s => s.replace(
    'if not isinstance(esercizi, list) or not esercizi:\n            continue', 'if False:\n            continue') },
]
const FILE = { modulo: MODULO, vue: VUE, api: API, backend: BACKEND }
const PRISTINI = { modulo: SORGENTE_MODULO, vue: TESTO_VUE, api: TESTO_API, backend: TESTO_BACKEND }
// corriSuite chiama il modulo `sorgenteModulo` perche' e' l'unico che viene re-importato da un file finto
const CHIAVE = { modulo: 'sorgenteModulo', vue: 'vue', api: 'api', backend: 'backend' }

;(async () => {
  const provaArnese = process.argv.includes('--prova-arnese')
  const reale = await corriSuite('codice attuale')

  if (!provaArnese) {
    console.log(`\n${reale.pass} passati / ${reale.fail} falliti`)
    process.exit(reale.fail ? 1 : 0)
  }

  console.log(`\n== prova arnese: ${MUTAZIONI.length} manomissioni del sorgente vero ==`)
  let viste = 0, cieche = 0
  for (const { nome, bersaglio, metam } of MUTAZIONI) {
    const guasto = metam(PRISTINI[bersaglio])
    if (guasto === PRISTINI[bersaglio]) {
      console.log(`  MANCATA  ${nome} -- la sostituzione non ha trovato il testo in ${path.basename(FILE[bersaglio])}: l'arnese non sta guardando niente`)
      cieche++
      continue
    }
    const r = await corriSuite(`guasto (${bersaglio}): ${nome}`, { [CHIAVE[bersaglio]]: guasto })
    if (r.fail > 0) { console.log(`  ROSSO  ${nome} (${r.fail} asserzioni)`); viste++ }
    else { console.log(`  VERDE  ${nome} -- NESSUNA asserzione se n'e' accorta`); cieche++ }
  }
  console.log(`\n${viste}/${MUTAZIONI.length} manomissioni viste rosse, ${cieche} cieche`)
  const cattivo = reale.fail > 0 || cieche > 0
  console.log(cattivo ? 'RISULTATO: arnese da rivedere' : 'RISULTATO: codice attuale verde e ogni manomissione vista rossa')
  process.exit(cattivo ? 1 : 0)
})()
