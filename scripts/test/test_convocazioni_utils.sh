#!/bin/bash
# Guard-rail sulla logica delle convocazioni (core/utils/convocazioni.js).
#
# Perche' esiste. L'avviso "2P · 1A" accanto a un giocatore e' quello che il mister guarda per
# decidere se convocarlo: se il conteggio sbaglia, la decisione e' presa su dati falsi e nessuno
# se ne accorge finche' non conta a mano. Le asserzioni qui sotto sono le regole del registro:
#   - X (presente), P (allen. portieri), R (recupero altra cat) = PRESENZE;
#   - I (infortunato), AI (assente ingiustificato), AG (assente giustificato) = ASSENZE;
#   - qualunque altra riga conta come "c'e' dato" ma non come ne' presenza ne' assenza;
#   - la settimana contata e' lunedi'-venerdi' che CONTIENE la data della gara (per una gara di
#     weekend sono i giorni che la precedono), e senza data non si inventa nessun range;
#   - la severita' legge prima le ASSENZE: un giocatore 2P/2A e' a rischio, non in forma;
#   - il badge "G1·G3" nomina solo le gare DIVERSA da quella corrente, numerate da 1.
#
# Si lancia da solo: non tocca ne' DEV ne' il DB. Vuole solo node. Il modulo e' ESM e importa
# './date.js' (parseLocalDate, getLocalDateStr), quindi l'harness copia ENTRAMBI in .mjs e
# riscrive l'import -- stesso trucco di test_spogliatoi_utils.sh.
set -u
DIR="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$DIR" || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL non riesco a entrare nella root"; exit 1; }
UTIL=frontend/src/core/utils/convocazioni.js
DATE=frontend/src/core/utils/date.js

[ -f "$UTIL" ] || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL manca $UTIL"; exit 1; }
[ -f "$DATE" ] || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL manca $DATE"; exit 1; }
command -v node >/dev/null 2>&1 || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL node non disponibile"; exit 1; }

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
cp "$UTIL" "$TMP/convocazioni.mjs"
cp "$DATE" "$TMP/date.mjs"
sed -i "s|from './date.js'|from './date.mjs'|" "$TMP/convocazioni.mjs"
grep -q "from './date.mjs'" "$TMP/convocazioni.mjs" || {
  echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL riscrittura import non riuscita"; exit 1
}

cat > "$TMP/harness.mjs" <<'NODE'
import { pathToFileURL } from 'node:url'

const U = await import(pathToFileURL(process.env.TMP + '/convocazioni.mjs'))
let pass = 0, fail = 0
function ck(nome, reale, atteso) {
  const ok = String(reale) === String(atteso)
  if (ok) { pass++; console.log(`  ok   ${nome}`) }
  else { fail++; console.log(`  FAIL ${nome} -> '${reale}' (atteso '${atteso}')`) }
}
const riga = codice => ({ codice })

console.log('--- contaPresenzeAssenze: quali codici contano, e come ---')
ck('X, P, R sono tutte presenze',
   JSON.stringify(U.contaPresenzeAssenze([riga('X'), riga('P'), riga('R')])),
   JSON.stringify({ presenze: 3, assenze: 0, hasData: true }))
ck('I, AI, AG sono tutte assenze',
   JSON.stringify(U.contaPresenzeAssenze([riga('I'), riga('AI'), riga('AG')])),
   JSON.stringify({ presenze: 0, assenze: 3, hasData: true }))
ck('una riga con codice estraneo conta come "c\'e\' dato" ma non come ne\' P ne\' A',
   JSON.stringify(U.contaPresenzeAssenze([riga('Z'), riga('')])),
   JSON.stringify({ presenze: 0, assenze: 0, hasData: true }))
ck('nessuna riga -> zeros e nessun dato',
   JSON.stringify(U.contaPresenzeAssenze([])),
   JSON.stringify({ presenze: 0, assenze: 0, hasData: false }))
ck('lista mancante -> zeros, mai un lancio',
   JSON.stringify(U.contaPresenzeAssenze(null)),
   JSON.stringify({ presenze: 0, assenze: 0, hasData: false }))
ck('settimana mista: 2 presenze e 1 assenza',
   JSON.stringify(U.contaPresenzeAssenze([riga('X'), riga('AG'), riga('X')])),
   JSON.stringify({ presenze: 2, assenze: 1, hasData: true }))

console.log('--- etichetta, titolo e severita\' dell\'avviso ---')
ck('etichetta nel formato che il mister riconosce',
   U.etichettaSettimana({ presenze: 2, assenze: 1 }), '2P · 1A')
ck('titolo completo', U.titoloSettimana({ presenze: 2, assenze: 1 }),
   'Settimana precedente: 2 presenze, 1 assenze')
ck('due assenze = pericolo, ANCHE se ci sono anche presenze',
   U.severitaSettimana({ presenze: 3, assenze: 2 }), 'danger')
ck('due presenze senza assenze = in forma', U.severitaSettimana({ presenze: 2, assenze: 0 }), 'good')
ck('un po\' di tutto = attenzione', U.severitaSettimana({ presenze: 1, assenze: 1 }), 'warning')
ck('nessun dato = attenzione (non verde)', U.severitaSettimana({ presenze: 0, assenze: 0 }), 'warning')

console.log('--- rangeSettimanaGara: la settimana lun-ven della gara ---')
ck('senza data -> nessun range (non si inventa una settimana)', U.rangeSettimanaGara(null), 'null')
const mercoledi = U.rangeSettimanaGara('2026-12-09')
ck('gara di mercoledi\' 09/12: lunedi\' della stessa settimana', mercoledi.monday, '2026-12-07')
ck('  e venerdi\'', mercoledi.friday, '2026-12-11')
const domenica = U.rangeSettimanaGara('2026-12-06')
ck('gara di domenica 06/12: la settimana che la precede', domenica.monday, '2026-11-30')
ck('  e venerdi\'', domenica.friday, '2026-12-04')
const lunedi = U.rangeSettimanaGara('2026-12-07')
ck('gara di lunedi\': la settimana e\' quella stessa', lunedi.monday, '2026-12-07')
ck('le etichette sono gg/mm', /^\d{2}\/\d{2}$/.test(mercoledi.mondayLabel), true)

console.log('--- garePrecedenti e badge "gia\' convocato" ---')
const gare = [{ giocatori: [1, 2] }, { giocatori: [2] }, { giocatori: [1] }]
ck('il giocatore 2, esclusa la gara corrente (idx 0), e\' stato in G2',
   JSON.stringify(U.garePrecedenti(gare, 2, 0)), JSON.stringify([2]))
ck('il giocatore 1, esclusa la gara corrente (idx 2), e\' stato in G1',
   JSON.stringify(U.garePrecedenti(gare, 1, 2)), JSON.stringify([1]))
ck('convocazione senza gare -> lista vuota', JSON.stringify(U.garePrecedenti(null, 2, 0)), '[]')
ck('giocatore mai convocato -> lista vuota',
   JSON.stringify(U.garePrecedenti(gare, 99, 0)), '[]')
ck('nessun badge se non e\' in altre gare', U.badgeGiaConvocato(gare, 99, 0), 'null')
ck('nessun badge senza giocatore', U.badgeGiaConvocato(gare, null, 0), 'null')
const badge = U.badgeGiaConvocato([{ giocatori: [5] }, { giocatori: [5] }, { giocatori: [] }], 5, 2)
ck('badge con due gare precedenti: label compatta', badge.label, 'G1·G2')
ck('  e titolo esplicito', badge.title, 'Già convocato in: Gara 1, Gara 2')

console.log(`\n${pass} passati, ${fail} falliti`)
process.exit(fail ? 1 : 0)
NODE

TMP="$TMP" node "$TMP/harness.mjs"
RC=$?
[ $RC -ne 0 ] && echo "  il guard-rail e' ROSSO: le regole delle convocazioni non rispondono piu' come promesso"
exit $RC
