#!/bin/bash
# Guard-rail sul bilanciamento delle squadre del torneo interno (core/utils/bilanciamento.js).
#
# Perche' esiste. L'algoritmo e' la parte della feature che puo' essere INGIUSTA senza che nessuno
# se ne accorga: due squadre con 20 punti di differenza si vedono solo giocando, e il mister che
# l'ha subita non riprova il sorteggio -- smette di usarlo. Le regole che qui si asseriscono sono
# quelle promesse al titolare:
#   - il punteggio di un giocatore e' la media delle skill compilate (scala 1-3), e chi non ha
#     valutazioni prende la media dei valutati (NON zero, che lo manderebbe sempre in coda);
#   - i portieri (gruppo "Portieri") vanno uno per squadra quando ci sono, e se non bastano
#     l'avviso lo dice invece di fingere;
#   - il greedy "al piu' debole" deve produrre squadre con somme di punteggi VICINE, non uguali
#     per costruzione: l'asserzione e' sulla differenza massima, non su un layout esatto;
#   - le riserve si distribuiscono a rotazione, e il numero di squadre proposto segue i presenti.
#
# Si lancia da solo: non tocca ne' DEV ne' il DB. Vuole solo node. Il modulo e' ESM (import/export
# per Vite), quindi l'harness lo copia in .mjs e lo importa dinamicamente -- stesso trucco di
# prova_copia_allenamenti.cjs, perche' senza "type": "module" nel package.json node tratterebbe
# il .js come CommonJS e gli export fallirebbero.
set -u
DIR="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$DIR" || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL non riesco a entrare nella root"; exit 1; }
UTIL=frontend/src/core/utils/bilanciamento.js

[ -f "$UTIL" ] || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL manca $UTIL"; exit 1; }
command -v node >/dev/null 2>&1 || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL node non disponibile"; exit 1; }

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/harness.mjs" <<'NODE'
import { readFile, writeFile, mkdir } from 'node:fs/promises'
import { pathToFileURL } from 'node:url'
import path from 'node:path'
import os from 'node:os'

const UTIL = process.env.UTIL_PATH
let pass = 0, fail = 0
function ck(nome, reale, atteso) {
  const ok = String(reale) === String(atteso)
  if (ok) { pass++; console.log(`  ok   ${nome}`) }
  else { fail++; console.log(`  FAIL ${nome} -> '${reale}' (atteso '${atteso}')`) }
}
function ckmin(nome, reale, minimo) {
  const ok = Number(reale) >= Number(minimo)
  if (ok) { pass++; console.log(`  ok   ${nome} (${reale} >= ${minimo})`) }
  else { fail++; console.log(`  FAIL ${nome} -> '${reale}' (atteso >= ${minimo})`) }
}
function ckmax(nome, reale, massimo) {
  const ok = Number(reale) <= Number(massimo)
  if (ok) { pass++; console.log(`  ok   ${nome} (${reale} <= ${massimo})`) }
  else { fail++; console.log(`  FAIL ${nome} -> '${reale}' (atteso <= ${massimo})`) }
}

// Il modulo e' scritto per Vite (ESM): copia in .mjs e import, come fa prova_copia_allenamenti.cjs
const scratch = path.join(os.tmpdir(), 'test-bilanciamento-' + process.pid)
await mkdir(scratch, { recursive: true })
const mjs = path.join(scratch, 'bilanciamento.mjs')
await writeFile(mjs, await readFile(UTIL, 'utf8'))
const B = await import(pathToFileURL(mjs).href)

// ---------------------------------------------------------------- punteggi
console.log('--- il punteggio di un giocatore ---')
ck('media delle skill compilate (2 e 4? no: scala 1-3 -> (1+3)/2)', B.punteggioValutazione({ tecnica: 1, tiro: 3 }), 2)
ck('le skill nulle non contano nella media', B.punteggioValutazione({ tecnica: 3, velocita: null, tiro: null }), 3)
ck('nessuna skill compilata -> null (non zero)', B.punteggioValutazione({}), null)
ck('valutazione assente -> null', B.punteggioValutazione(null), null)
ck('il neutro e\' la media dei valutati', B.punteggioNeutro([{ tecnica: 1 }, { tecnica: 3 }]), 2)
ck('nessun valutato -> neutro 0', B.punteggioNeutro([]), 0)

// ---------------------------------------------------------------- proposta
console.log('--- il numero di squadre proposto ---')
ck('20 presenti a 7 -> 2 squadre', B.propostaSquadre(20, 7).n, 2)
ck('14 presenti a 7 -> 2 squadre (piene)', B.propostaSquadre(14, 7).n, 2)
ck('21 presenti a 7 -> 3 squadre', B.propostaSquadre(21, 7).n, 3)
ck('43 presenti a 7 -> 6 squadre', B.propostaSquadre(43, 7).n, 6)
ck('12 presenti a 7 -> 2 squadre comunque (mai meno di due)', B.propostaSquadre(12, 7).n, 2)
ck('e in quel caso l\'avviso lo dice', B.propostaSquadre(12, 7).avviso.includes('non si riempiono'), true)
ck('con 14 presenti a 7 l\'avviso non c\'e\'', B.propostaSquadre(14, 7).avviso, '')

// ---------------------------------------------------------------- equilibrio
console.log('--- il greedy equilibra davvero ---')
// 10 giocatori: sei forti (3) e quattro deboli (1), due squadre da 5. Serpentina perfetta: 11-11.
// L'asserzione NON e' "11-11" (dipenderebbe dai tie-break): e' che la differenza fra le somme
// resti entro il punteggio di un giocatore, che e' la promessa fatta al mister
function squadraConGiocatori(n, punteggi) {
  const persone = punteggi.map((v, i) => ({ id: i + 1, cognome: 'G' + (i + 1), nome: '' }))
  const mappa = {}
  persone.forEach((p, i) => { mappa[p.id] = { valore: punteggi[i], neutro: false } })
  return { persone, mappa }
}
{
  const { persone, mappa } = squadraConGiocatori(10, [3, 3, 3, 3, 3, 3, 1, 1, 1, 1])
  const esito = B.bilanciaSquadre({ persone, punteggi: mappa, portieriIds: [], nSquadre: 2, perSquadra: 5 })
  const somme = esito.squadre.map(s => s.giocatori.filter(g => !g.riserva).reduce((a, g) => a + mappa[g.persona_id].valore, 0))
  ck('due squadre da 5 titolari', esito.squadre.map(s => s.giocatori.filter(g => !g.riserva).length).join(','), '5,5')
  ckmax(`somme vicine (${somme[0]} contro ${somme[1]})`, Math.abs(somme[0] - somme[1]), 3)
  ck('nessun avviso con squadre piene', esito.avvisi.length, 0)
}
// Il caso che il sorteggio alla cieca sbaglia: un fuoriclasse e nove pari. Il fuoriclasse deve
// essere bilanciato dai due blocchi, non trovarsi tutti i deboli contro
{
  const { persone, mappa } = squadraConGiocatori(10, [3, 2, 2, 2, 2, 2, 2, 2, 2, 2])
  const esito = B.bilanciaSquadre({ persone, punteggi: mappa, portieriIds: [], nSquadre: 2, perSquadra: 5 })
  const somme = esito.squadre.map(s => s.giocatori.filter(g => !g.riserva).reduce((a, g) => a + mappa[g.persona_id].valore, 0))
  ckmax(`il fuoriclasse non fa la squadra imbattibile (${somme[0]} contro ${somme[1]})`, Math.abs(somme[0] - somme[1]), 1)
}

// ---------------------------------------------------------------- portieri
console.log('--- i portieri, uno per squadra ---')
{
  const { persone, mappa } = squadraConGiocatori(10, [3, 3, 2, 2, 2, 2, 2, 2, 2, 2])
  const esito = B.bilanciaSquadre({ persone, punteggi: mappa, portieriIds: [1, 2], nSquadre: 2, perSquadra: 5 })
  const portieriPerSquadra = esito.squadre.map(s => s.giocatori.filter(g => g.portiere).length)
  ck('un portiere per squadra', portieriPerSquadra.join(','), '1,1')
  ck('e i portieri sono titolari, non riserve',
     esito.squadre.every(s => s.giocatori.find(g => g.portiere)?.riserva === false), true)
  ck('nessun avviso quando i portieri bastano', esito.avvisi.length, 0)
}
{
  const { persone, mappa } = squadraConGiocatori(10, [3, 3, 2, 2, 2, 2, 2, 2, 2, 2])
  const esito = B.bilanciaSquadre({ persone, punteggi: mappa, portieriIds: [1], nSquadre: 2, perSquadra: 5 })
  ck('con un portiere solo, una squadra ne resta senza e l\'avviso lo dice',
     esito.avvisi.some(a => a.includes('senza portiere')), true)
  const conPortiere = esito.squadre.filter(s => s.giocatori.some(g => g.portiere)).length
  ck('e il portiere e\' in una squadra sola', conPortiere, 1)
}
{
  // Tre portieri per due squadre: il terzo torna nel pool come giocatore normale, non sparisce
  const { persone, mappa } = squadraConGiocatori(10, [3, 3, 3, 2, 2, 2, 2, 2, 2, 2])
  const esito = B.bilanciaSquadre({ persone, punteggi: mappa, portieriIds: [1, 2, 3], nSquadre: 2, perSquadra: 5 })
  const tutti = esito.squadre.flatMap(s => s.giocatori.map(g => g.persona_id))
  ck('il portiere in eccesso non sparisce (10 giocatori, 10 assegnati)', tutti.length, 10)
}

// ---------------------------------------------------------------- riserve
console.log('--- le riserve ---')
{
  // 20 presenti, 2 squadre da 7: 14 titolari e 6 riserve, 3 per squadra
  const { persone, mappa } = squadraConGiocatori(20, Array(20).fill(2))
  const esito = B.bilanciaSquadre({ persone, punteggi: mappa, portieriIds: [], nSquadre: 2, perSquadra: 7 })
  const riserve = esito.squadre.map(s => s.giocatori.filter(g => g.riserva).length)
  ck('20 presenti a 7: 6 riserve distribuite 3 e 3', riserve.join(','), '3,3')
  ck('e i titolari sono 7 per squadra',
     esito.squadre.map(s => s.giocatori.filter(g => !g.riserva).length).join(','), '7,7')
}
{
  // 12 presenti, 2 squadre da 7: squadre incomplete e l'avviso lo dice
  const { persone, mappa } = squadraConGiocatori(12, Array(12).fill(2))
  const esito = B.bilanciaSquadre({ persone, punteggi: mappa, portieriIds: [], nSquadre: 2, perSquadra: 7 })
  ck('12 presenti a 7: l\'avviso dice squadre incomplete',
     esito.avvisi.some(a => a.includes('incomplete')), true)
  const tutti = esito.squadre.flatMap(s => s.giocatori.map(g => g.persona_id))
  ck('e nessun presente resta fuori', tutti.length, 12)
}

// ---------------------------------------------------------------- senza valutazioni
console.log('--- chi non ha valutazioni ---')
{
  // Nessuno ha valutazioni: tutti neutri alla media 0. La distribuzione deve comunque riempire
  // le squadre, non buttare tutti in una
  const persone = Array.from({ length: 14 }, (_, i) => ({ id: i + 1, cognome: 'G' + (i + 1), nome: '' }))
  const mappa = {}
  persone.forEach(p => { mappa[p.id] = { valore: 0, neutro: true } })
  const esito = B.bilanciaSquadre({ persone, punteggi: mappa, portieriIds: [], nSquadre: 2, perSquadra: 7 })
  ck('tutti neutri: le squadre si riempiono lo stesso',
     esito.squadre.map(s => s.giocatori.filter(g => !g.riserva).length).join(','), '7,7')
  ck('e nessun avviso spurio', esito.avvisi.length, 0)
}

// ---------------------------------------------------------------- nomi
console.log('--- i nomi di default ---')
ck('le prime tre squadre sono A, B, C', B.nomiSquadreDefault(3).join(','), 'Squadra A,Squadra B,Squadra C')
ck('oltre la Z si va con i numeri', B.nomiSquadreDefault(27)[26], 'Squadra 27')

console.log(`  ------------------------------------------------------------------`)
console.log(`  ${pass} passati, ${fail} falliti`)
process.exit(fail === 0 ? 0 : 1)
NODE

UTIL_PATH="$DIR/$UTIL" node --no-warnings "$TMP/harness.mjs"
