#!/usr/bin/env bash
# test_identificatori_frontend.sh — un nome scritto male NON deve arrivare nel bundle.
#
# Perche' un file dedicato, e perche' nella suite. Il 30/11/2026 `Allenamenti.vue` chiamava
# `normalizzaEsercizi(..., { generaId })` mentre la funzione si chiama `generateId`: sintassi valida,
# build verde, chunk pubblicato, e nel browser `ReferenceError` inghiottito dal `.catch` muto di
# `loadEsercizi` — pagina con zero card e console pulita. Il build non lo dice, `controllo_template.cjs`
# non lo vede (riguarda il template, non lo script) e il guard-rail sul browser lo ha visto solo DOPO
# un deploy e sei minuti di esecuzione. Questo lo vede in mezzo secondo, senza DEV ne' Chrome.
#
# E' nella suite perche' e' l'unica difesa che copre TUTTO frontend/src in un colpo solo: le 200+
# asserzioni della suite girano contro l'API e non si accorgono che una pagina, aperta quella, e' bianca.
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
REPO="$DIR/../.."
PASS=0; FAIL=0

# il modulo deve esserci: senza di esso il giro sarebbe "0 nomi non risolti" ottenuto non misurando niente
if [ ! -f "$DIR/controllo_identificatori.cjs" ]; then
  echo "  FAIL controllo_identificatori.cjs assente: il giro non puo' misurare niente"
  echo "  0 passati, 1 falliti (prerequisiti)"
  exit 1
fi

OUT=$(cd "$REPO/frontend" && node "$DIR/controllo_identificatori.cjs" --tutti 2>&1)
RC=$?
echo "$OUT" | grep -E "FAIL|NON PARSEGGIA|ERRORE" | sed 's/^/  /'
RIGA=$(echo "$OUT" | tail -1)

# il riepilogo del modulo deve esserci: "il test e' morto" non e' un verde (e' il NESSUN RIASSUNTO della suite)
if ! printf '%s' "$RIGA" | grep -qE '[0-9]+ nomi non risolti'; then
  echo "  FAIL nessun riepilogo dal controllo: il processo e' morto (rc=$RC)"
  printf '%s\n' "$OUT" | tail -5 | sed 's/^/       /'
  echo "  0 passati, 1 falliti (controllo rotto)"
  exit 1
fi

# `[0-9][0-9]*` e non `[0-9]*`: nel secondo, il `.*` avido davanti faceva matchare al gruppo il vuoto e
# il sed restituiva stringa vuota su una riga perfetta (successo: il giro diceva "controllo rotto" senza
# che fosse rotto niente). E' la stessa famiglia dello "zero che arriva dal modo in cui cerchi"
N=$(printf '%s' "$RIGA" | sed -n 's/^[[:space:]]*\([0-9][0-9]*\) nomi non risolti.*/\1/p')
M=$(printf '%s' "$RIGA" | sed -n 's/.*[^(]\([0-9][0-9]*\) file non parseggiati.*/\1/p')
if [ -z "$N" ] || [ -z "$M" ]; then
  echo "  FAIL il riepilogo non si legge come previsto: '$RIGA'"
  echo "  0 passati, 1 falliti (controllo rotto)"
  exit 1
fi

if [ "$N" = "0" ] && [ "$M" = "0" ]; then
  echo "  ok   nessun nome non risolto in frontend/src — $(printf '%s' "$RIGA" | sed 's/^[[:space:]]*//')"
  PASS=1
else
  echo "  FAIL $N nomi non risolti e $M file non parseggiati: il build NON lo dice, e nel browser sarebbe"
  echo "       ReferenceError (pagina bianca, o peggio una lista vuota se la chiamata sta in un .catch)"
  FAIL=$((N + M))
fi

echo "  $PASS passati, $FAIL falliti"
[ "$FAIL" -eq 0 ]
