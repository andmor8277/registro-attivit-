// Logica pura delle convocazioni: presenze della settimana, avvisi e badge "gia' convocato".
//
// Perche' esiste: l'avviso "2P · 1A" accanto a un giocatore e' quello che il mister guarda per
// decidere se convocarlo -- se il conteggio sbaglia (un codice contato come presenza che non e'
// una presenza) la decisione e' presa su dati falsi, e nessuno se ne accorge finche' non conta
// a mano. Le regole che qui si asseriscono sono quelle del registro:
//   - X (presente), P (allen. portieri), R (recupero altra cat) = PRESENZE;
//   - I (infortunato), AI (assente ingiustificato), AG (assente giustificato) = ASSENZE;
//   - qualunque altra riga (anche con codice vuoto) conta come "c'e' dato" ma non come ne'
//     presenza ne' assenza -- e' la semantica esatta che il componente ha sempre usato.
// Le funzioni che leggono i refs del componente (registro, convocazione, picker) restano lì:
// qui va solo cio' che risponde dai soli argomenti.

import { getLocalDateStr, parseLocalDate } from './date.js'

const CODICI_PRESENZA = ['X', 'P', 'R']
const CODICI_ASSENZA = ['I', 'AI', 'AG']

// righe: le righe di registro di UN giocatore nella settimana della gara [{codice}]
export function contaPresenzeAssenze(righe) {
  let presenze = 0
  let assenze = 0
  let hasData = false
  ;(righe || []).forEach(r => {
    hasData = true
    if (CODICI_PRESENZA.includes(r.codice)) presenze += 1
    if (CODICI_ASSENZA.includes(r.codice)) assenze += 1
  })
  return { presenze, assenze, hasData }
}

export function etichettaSettimana(stats) {
  return `${stats.presenze}P · ${stats.assenze}A`
}

export function titoloSettimana(stats) {
  return `Settimana precedente: ${stats.presenze} presenze, ${stats.assenze} assenze`
}

// Il colore dell'avviso: due assenze nella settimana = pericolo (prima delle presenze, perche'
// un giocatore 2P/2A deve essere letto come a rischio, non come in forma); due presenze = in
// forma; il resto (incluso nessun dato) = attenzione
export function severitaSettimana(stats) {
  if (stats.assenze >= 2) return 'danger'
  if (stats.presenze >= 2) return 'good'
  return 'warning'
}

// La settimana lunedi'-venerdi' che CONTIENE la data della gara: per una gara di weekend sono
// i giorni che la precedono, ed e' li' che si leggono le presenze. Senza data, nessun range
// (l'avviso non viene mostrato invece di inventare una settimana).
export function rangeSettimanaGara(dataGara) {
  if (!dataGara) return null
  const data = parseLocalDate(dataGara)
  const dow = data.getDay()
  const daysSinceMonday = dow === 0 ? 6 : dow - 1
  const monday = new Date(data)
  monday.setDate(data.getDate() - daysSinceMonday)
  const friday = new Date(monday)
  friday.setDate(monday.getDate() + 4)
  return {
    monday: getLocalDateStr(monday),
    friday: getLocalDateStr(friday),
    mondayLabel: monday.toLocaleDateString('it-IT', { day: '2-digit', month: '2-digit' }),
    fridayLabel: friday.toLocaleDateString('it-IT', { day: '2-digit', month: '2-digit' })
  }
}

// I numeri (1-based) delle gare DELLA STESSA convocazione in cui il giocatore e' gia' stato
// convocato, escludendo quella corrente. gare: [{giocatori: [persona_id]}]
export function garePrecedenti(gare, playerId, idxCorrente) {
  if (!Array.isArray(gare)) return []
  return gare
    .map((g, idx) => ({ g, idx }))
    .filter(({ g, idx }) => idx !== idxCorrente && (g.giocatori || []).includes(playerId))
    .map(({ idx }) => idx + 1)
}

// Il badge "G1·G3" sul giocatore: null se non e' convocato in altre gare della convocazione
export function badgeGiaConvocato(gare, playerId, idxCorrente) {
  if (!playerId) return null
  const numeri = garePrecedenti(gare, playerId, idxCorrente)
  if (!numeri.length) return null
  return {
    label: `G${numeri.join('·G')}`,
    title: `Già convocato in: ${numeri.map(n => 'Gara ' + n).join(', ')}`
  }
}
