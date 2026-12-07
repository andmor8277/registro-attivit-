// Logica pura degli spogliatoi: regole di conflitto e date canoniche, senza Vue né API.
//
// Perche' esiste: la regola dei 90 minuti decide CHI ha diritto allo spogliatoio quando due
// partite in casa si accavallano -- se sbaglia, due squadre si trovano lo stesso spogliatoio
// lo stesso pomeriggio e lo scoprono al campo. Meritava test che girino senza browser, come
// bilanciamento.js. Le funzioni che leggono lo stato del componente (le mappe di assegnazione,
// la lista partite) restano in Spogliatoi.vue: qui va solo cio' che risponde dai soli argomenti.

import { getLocalDateStr } from './date.js'

// Due partite sono in conflitto se stesso giorno e orari a meno di 90 minuti: il tempo di
// occupare spogliatoio, campo e riscaldamento. Stessa partita (stesso id) e' sempre conflitto;
// senza ora (data da definire) si assume il conflitto, perche' e' la scelta prudente.
export function partiteSovrapposte(p1, p2) {
  if (!p1 || !p2) return false
  if (p1.id === p2.id) return true
  const d1 = p1.data_partite || ''
  const d2 = p2.data_partite || ''
  if (d1 !== d2) return false
  if (!p1.ora || !p2.ora) return true
  const [h1, m1] = p1.ora.split(':').map(Number)
  const [h2, m2] = p2.ora.split(':').map(Number)
  // Un'ora non interpretabile e' come un'ora assente: conflitto, perche' la scelta prudente
  // e' non dichiarare mai libero uno spogliatoio su dati che non si capiscono. Il check sta
  // PRIMA della coercizione: "NaN || 0" trasformerebbe il NaN in mezzanotte e lo nasconderebbe
  if (!Number.isFinite(h1) || !Number.isFinite(m1) ||
      !Number.isFinite(h2) || !Number.isFinite(m2)) return true
  const mins1 = h1 * 60 + m1
  const mins2 = h2 * 60 + m2
  return Math.abs(mins1 - mins2) < 90
}

// Le date canoniche sono cinque lunedi'-venerdi' fittizi del 2000: la griglia settimanale degli
// spogliatoi non e' legata a una settimana reale ma al giorno della settimana, e queste date
// sono i "posti" stabili su cui le assegnazioni vengono salvate. Una data reale viene riportata
// al suo posto canonico; se cade nel weekend si torna al lunedi' (le assegnazioni settimanali
// non riguardano il weekend, che ha la sua scheda).
export const CANONICAL_DEFAULT_DATES = ['2000-01-03', '2000-01-04', '2000-01-05', '2000-01-06', '2000-01-07']

export function getCanonicalDefaultDate(dataStr) {
  if (!dataStr) return CANONICAL_DEFAULT_DATES[0]
  const d = new Date(dataStr + (dataStr.length === 10 ? 'T12:00:00' : ''))
  let dow = d.getDay()
  if (dow < 1 || dow > 5) dow = 1
  return CANONICAL_DEFAULT_DATES[dow - 1]
}

// 03/01/2000 era lunedi': il calcolo dei posti canonici parte da qui.
export function getLunesdiCorrente() {
  const oggi = new Date()
  const giorno = oggi.getDay()
  const diff = giorno === 0 ? -6 : 1 - giorno
  const lunedi = new Date(oggi)
  lunedi.setDate(oggi.getDate() + diff)
  return getLocalDateStr(lunedi)
}

export function formatDate(dateStr) {
  if (!dateStr) return ''
  const [y, m, d] = dateStr.split('-')
  return `${d}/${m}/${y}`
}

export function formatDateLungo(dataStr) {
  if (!dataStr || dataStr === 'Senza data') return 'Data da definire'
  const parts = dataStr.split('-')
  if (parts.length !== 3) return dataStr
  const y = Number(parts[0])
  const m = Number(parts[1])
  const d = Number(parts[2])
  const dt = new Date(y, m - 1, d)
  const giorni = ['Domenica', 'Lunedì', 'Martedì', 'Mercoledì', 'Giovedì', 'Venerdì', 'Sabato']
  const mesi = ['Gennaio', 'Febbraio', 'Marzo', 'Aprile', 'Maggio', 'Giugno', 'Luglio', 'Agosto', 'Settembre', 'Ottobre', 'Novembre', 'Dicembre']
  const giornoNome = giorni[dt.getDay()] || ''
  const meseNome = mesi[dt.getMonth()] || ''
  return `${giornoNome} ${d} ${meseNome} ${y}`
}
