#!/bin/bash
# Guard-rail sulla logica pura degli spogliatoi (core/utils/spogliatoi.js).
#
# Perche' esiste. La regola dei 90 minuti decide chi ha diritto allo spogliatoio quando due
# partite in casa si accavallano: se sbaglia, due squadre si trovano lo stesso spogliatoio lo
# stesso pomeriggio e lo scoprono al campo, quando non c'e' piu' nulla da decidere. Le
# asserzioni qui sotto sono le regole promesse:
#   - stessa partita = sempre conflitto; date diverse = mai;
#   - orari a meno di 90 minuti = conflitto, a 90 esatti = no (il limite e' stretto);
#   - una partita SENZA ora e' in conflitto con tutte quelle del giorno: e' la scelta prudente,
#     "data da definire" non puo' mai dichiarare uno spogliatoio libero;
#   - le date canoniche riportano qualsiasi giorno reale al suo posto lunedi'-venerdi' del 2000,
#     e il weekend torna al lunedi' (le assegnazioni settimanali non riguardano il weekend).
#
# Si lancia da solo: non tocca ne' DEV ne' il DB. Vuole solo node. Il modulo e' ESM e importa
# './date.js' (per getLunesdiCorrente), quindi l'harness copia ENTRAMBI in .mjs e riscrive
# l'import -- stesso trucco di test_bilanciamento.sh.
set -u
DIR="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$DIR" || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL non riesco a entrare nella root"; exit 1; }
UTIL=frontend/src/core/utils/spogliatoi.js
DATE=frontend/src/core/utils/date.js

[ -f "$UTIL" ] || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL manca $UTIL"; exit 1; }
[ -f "$DATE" ] || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL manca $DATE"; exit 1; }
command -v node >/dev/null 2>&1 || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL node non disponibile"; exit 1; }

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
cp "$UTIL" "$TMP/spogliatoi.mjs"
cp "$DATE" "$TMP/date.mjs"
# l'import relativo segue la copia
sed -i "s|from './date.js'|from './date.mjs'|" "$TMP/spogliatoi.mjs"
grep -q "from './date.mjs'" "$TMP/spogliatoi.mjs" || {
  echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL riscrittura import non riuscita"; exit 1
}

cat > "$TMP/harness.mjs" <<'NODE'
import { pathToFileURL } from 'node:url'

const U = await import(pathToFileURL(process.env.TMP + '/spogliatoi.mjs'))
let pass = 0, fail = 0
function ck(nome, reale, atteso) {
  const ok = String(reale) === String(atteso)
  if (ok) { pass++; console.log(`  ok   ${nome}`) }
  else { fail++; console.log(`  FAIL ${nome} -> '${reale}' (atteso '${atteso}')`) }
}

console.log('--- partiteSovrapposte: la regola dei 90 minuti ---')
const p = (id, data, ora) => ({ id, data_partite: data, ora })
ck('stessa partita (stesso id) e\' sempre conflitto',
   U.partiteSovrapposte(p(1, '2026-12-06', '15:00'), p(1, '2026-12-06', '15:00')), true)
ck('date diverse non si accavallano, qualunque sia l\'ora',
   U.partiteSovrapposte(p(1, '2026-12-06', '15:00'), p(2, '2026-12-13', '15:00')), false)
ck('stessa data a 60 minuti -> conflitto',
   U.partiteSovrapposte(p(1, '2026-12-06', '15:00'), p(2, '2026-12-06', '16:00')), true)
ck('stessa data a 89 minuti -> conflitto (il limite e\' stretto)',
   U.partiteSovrapposte(p(1, '2026-12-06', '15:00'), p(2, '2026-12-06', '16:29')), true)
ck('stessa data a 90 minuti esatti -> NESSUN conflitto',
   U.partiteSovrapposte(p(1, '2026-12-06', '15:00'), p(2, '2026-12-06', '16:30')), false)
ck('stessa data a 91 minuti -> nessun conflitto',
   U.partiteSovrapposte(p(1, '2026-12-06', '15:00'), p(2, '2026-12-06', '16:31')), false)
ck('una partita senza ora e\' in conflitto (prudenza: "data da definire" non libera nulla)',
   U.partiteSovrapposte(p(1, '2026-12-06', ''), p(2, '2026-12-06', '15:00')), true)
ck('entrambe senza ora -> conflitto',
   U.partiteSovrapposte(p(1, '2026-12-06', null), p(2, '2026-12-06', null)), true)
ck('argomento mancante -> nessun conflitto (non deve lanciare)',
   U.partiteSovrapposte(p(1, '2026-12-06', '15:00'), null), false)
ck('entrambi mancanti -> nessun conflitto',
   U.partiteSovrapposte(null, null), false)
ck('ora malformata non deve lanciare (NaN -> 0, conflitto prudenziale)',
   U.partiteSovrapposte(p(1, '2026-12-06', 'xx'), p(2, '2026-12-06', '15:00')), true)

console.log('--- date canoniche: ogni giorno reale al suo posto del 2000 ---')
ck('data vuota -> primo posto canonico (lunedi\')',
   U.getCanonicalDefaultDate(''), '2000-01-03')
ck('lunedi\' reale (2026-12-07) -> posto del lunedi\'',
   U.getCanonicalDefaultDate('2026-12-07'), '2000-01-03')
ck('mercoledi\' reale (2026-12-02) -> posto del mercoledi\'',
   U.getCanonicalDefaultDate('2026-12-02'), '2000-01-05')
ck('venerdi\' reale (2026-12-04) -> posto del venerdi\'',
   U.getCanonicalDefaultDate('2026-12-04'), '2000-01-07')
ck('sabato -> torna al lunedi\' (la griglia settimanale non tocca il weekend)',
   U.getCanonicalDefaultDate('2026-12-05'), '2000-01-03')
ck('domenica -> torna al lunedi\'',
   U.getCanonicalDefaultDate('2026-12-06'), '2000-01-03')
ck('le cinque date canoniche sono lunedi\'-venerdi\' del 2000',
   U.CANONICAL_DEFAULT_DATES.join(','), '2000-01-03,2000-01-04,2000-01-05,2000-01-06,2000-01-07')

console.log('--- getLunesdiCorrente: il lunedi\' della settimana corrente ---')
const lun = U.getLunesdiCorrente()
ck('restituisce una data valida AAAA-MM-GG', /^\d{4}-\d{2}-\d{2}$/.test(lun), true)
ck('e quella data e\' davvero un lunedi\'',
   new Date(lun + 'T12:00:00').getDay(), 1)

console.log('--- formattazioni ---')
ck('formatDate: ISO -> g/m/a', U.formatDate('2026-12-07'), '07/12/2026')
ck('formatDate: vuoto -> stringa vuota', U.formatDate(''), '')
ck('formatDateLungo: "Senza data" -> etichetta esplicita',
   U.formatDateLungo('Senza data'), 'Data da definire')
ck('formatDateLungo: vuoto -> etichetta esplicita', U.formatDateLungo(''), 'Data da definire')
ck('formatDateLungo: data completa con giorno della settimana',
   U.formatDateLungo('2026-12-07'), 'Lunedì 7 Dicembre 2026')
ck('formatDateLungo: formato inatteso restituito com\'e\' (mai lanciare)',
   U.formatDateLungo('07/12/2026'), '07/12/2026')

console.log(`\n${pass} passati, ${fail} falliti`)
process.exit(fail ? 1 : 0)
NODE

TMP="$TMP" node "$TMP/harness.mjs"
RC=$?
[ $RC -ne 0 ] && echo "  il guard-rail e' ROSSO: la logica degli spogliatoi non risponde piu' come promesso"
exit $RC
