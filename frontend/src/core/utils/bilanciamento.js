// Il bilanciamento delle squadre per il torneo interno generato dalle presenze del giorno.
//
// E' un modulo PURO: nessun import, nessuna chiamata API, nessun DOM. Il motivo e' che l'algoritmo
// e' la parte della feature che puo' essere ingiusta senza che nessuno se ne accorga (due squadre
// con 20 punti di differenza si vedono solo giocando), quindi gira nei test di node da solo
// (scripts/test/test_bilanciamento.sh lo copia in .mjs e lo importa) e nel componente come semplice
// funzione. Le valutazioni sono su scala 1-3 (dieci skill, ognuna nullable): il punteggio di un
// giocatore e' la media delle skill compilate, e chi non ha nessuna valutazione prende la media
// dei valutati della categoria, perche' un 0 lo manderebbe sempre in ultima squadra anche se e'
// solo "non ancora visto".

const SKILL = ['tecnica', 'velocita', 'resistenza', 'attitudine', 'posizione',
  'gioco_di_testa', 'tiro', 'passaggio', 'dribbling', 'disciplina']

/** La media delle skill compilate (1-3), o null se non ne ha nessuna. */
export function punteggioValutazione(val) {
  if (!val) return null
  const piene = SKILL.map(k => val[k]).filter(v => v != null && Number.isFinite(Number(v)))
  if (!piene.length) return null
  return piene.reduce((a, b) => a + Number(b), 0) / piene.length
}

/** Il punteggio che sta a chi non ha valutazioni: la media dei valutati. Nessun valutato -> 0. */
export function punteggioNeutro(valutazioni) {
  const p = (valutazioni || []).map(punteggioValutazione).filter(v => v != null)
  if (!p.length) return 0
  return p.reduce((a, b) => a + b, 0) / p.length
}

/** Il numero di squadre che l'app propone: quante ne riempiono i presenti, mai meno di due.
 *  `avviso` dice quando i presenti non bastano nemmeno per due squadre complete. */
export function propostaSquadre(nPresenti, perSquadra) {
  if (!perSquadra || perSquadra < 1) return { n: 2, avviso: '' }
  const n = Math.max(2, Math.floor(nPresenti / perSquadra))
  let avviso = ''
  if (nPresenti < 2 * perSquadra) {
    avviso = `Con ${nPresenti} presenti le squadre da ${perSquadra} non si riempiono: ` +
      `giocano squadre incomplete (${Math.floor(nPresenti / n)} contro ${Math.ceil(nPresenti / n)} circa)`
  }
  return { n, avviso }
}

/** "Squadra A", "Squadra B", ... oltre la Z riparte con i numeri. */
export function nomiSquadreDefault(n) {
  const nomi = []
  for (let i = 0; i < n; i++) {
    nomi.push(i < 26 ? `Squadra ${String.fromCharCode(65 + i)}` : `Squadra ${i + 1}`)
  }
  return nomi
}

/**
 * Riparte i presenti in `nSquadre` equilibrate.
 *
 * Regole, nell'ordine:
 *  1. i PORTIERI (id in `portieriIds`, il gruppo "Portieri" della categoria) vanno uno per squadra:
 *     i migliori per punteggio. Se non bastano, l'avviso dice quali squadre ne restano senza; se
 *     avanzano, tornano nel pool come giocatori normali.
 *  2. il resto, ordinato per punteggio decrescente, va con il greedy "al piu' debole": ogni
 *     giocatore finisce nella squadra con la somma punteggi piu' bassa fra quelle che hanno ancora
 *     posti da titolare. E' la stessa idea del draft a serpentina ma regge meglio le riserve.
 *  3. i presenti che avanzano oltre i posti da titolare sono RISERVE: distribuite a rotazione in
 *     ordine di punteggio, cosi' ogni squadra ne ha lo stesso numero (o uno di differenza).
 *
 * `punteggi` e' una mappa persona_id -> { valore: numero, neutro: bool }. Ritorna
 * { squadre: [{ nome, giocatori: [{ persona_id, riserva, punteggio, neutro, portiere }] }], avvisi: [] }.
 */
export function bilanciaSquadre({ persone, punteggi, portieriIds = [], nSquadre, perSquadra, nomi }) {
  const avvisi = []
  const n = Math.max(2, nSquadre || 2)
  const squadre = nomiSquadreDefault(n).map((nome, i) => ({
    nome: (nomi && nomi[i]) || nome,
    titolari: [],
    riserve: [],
    somma: 0,
  }))

  const info = id => {
    const p = (punteggi && punteggi[id]) || { valore: 0, neutro: true }
    return { valore: Number(p.valore) || 0, neutro: !!p.neutro }
  }

  // ---- 1. i portieri, uno per squadra, i migliori per punteggio
  const sonoPortiere = new Set(portieriIds || [])
  const portieri = persone.filter(p => sonoPortiere.has(p.id))
    .sort((a, b) => info(b.id).valore - info(a.id).valore)
  const nelPool = []
  portieri.forEach((p, i) => {
    if (i < n) {
      squadre[i].titolari.push({ persona_id: p.id, portiere: true })
      squadre[i].somma += info(p.id).valore
    } else {
      nelPool.push(p)
    }
  })
  if (portieri.length && portieri.length < n) {
    const senza = squadre.slice(portieri.length).map(s => s.nome).join(', ')
    avvisi.push(`Portieri presenti: ${portieri.length} per ${n} squadre — senza portiere: ${senza}`)
  }

  // ---- 2. il pool, greedy "al piu' debole" sui posti da titolare
  const assegnati = new Set([...portieri.filter((_, i) => i < n).map(p => p.id)])
  const pool = persone.filter(p => !assegnati.has(p.id) && !nelPool.includes(p))
    .concat(nelPool)
    .sort((a, b) => info(b.id).valore - info(a.id).valore)
  const cap = Math.max(1, perSquadra || 1)
  for (const p of pool) {
    const candidata = squadre
      .map((s, i) => ({ s, i }))
      .filter(({ s }) => s.titolari.length < cap)
      .sort((a, b) => (a.s.somma - b.s.somma) || (a.s.titolari.length - b.s.titolari.length) || (a.i - b.i))[0]
    if (!candidata) break // nessun posto da titolare libero: il resto e' riserve
    candidata.s.titolari.push({ persona_id: p.id, portiere: false })
    candidata.s.somma += info(p.id).valore
  }

  // ---- 3. le riserve, a rotazione in ordine di punteggio
  const rimasti = pool.filter(p => !squadre.some(s => s.titolari.some(g => g.persona_id === p.id)))
  rimasti.forEach((p, i) => {
    squadre[i % n].riserve.push({ persona_id: p.id, portiere: false })
  })

  if (squadre.some(s => s.titolari.length < cap)) {
    const incomplete = squadre.filter(s => s.titolari.length < cap)
      .map(s => `${s.nome} (${s.titolari.length}/${cap})`).join(', ')
    avvisi.push(`Squadre incomplete: ${incomplete}`)
  }

  return {
    squadre: squadre.map(s => ({
      nome: s.nome,
      giocatori: [
        ...s.titolari.map(g => ({ persona_id: g.persona_id, riserva: false, portiere: !!g.portiere, ...info(g.persona_id) })),
        ...s.riserve.map(g => ({ persona_id: g.persona_id, riserva: true, portiere: false, ...info(g.persona_id) })),
      ],
    })),
    avvisi,
  }
}
