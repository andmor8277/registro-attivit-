#!/bin/bash
# Verifica VISIVA della pagina Schede Valutative su DEV con Chrome headless: colonna Giocatore fissa
# durante lo scroll, filtro per gruppi, export PDF e JPEG.
#
# Perche' esiste: lo sticky e' CSS e una regola persa non rompe nessun build; il filtro e' client-side
# e puo' dire le opzioni giuste contando male; l'export e' un documento che parte in chat e un PDF
# senza i giocatori (o con TUTTI mentre a schermo c'era un filtro) e' il plausibile e falso di questa
# pagina. Il .cjs scarica DAVVERO i documenti e ne legge il testo con pdftotext.
#
# NON e' nella suite di run_suite_dev.sh (che scopre i test_*.sh): vuole Google Chrome e pdftotext.
# Si lancia a mano:
#   bash scripts/test/verifica_ui_valutazioni.sh
# Gli scaricati restano in /tmp/opencode/ui-valutazioni/{pdfs,jpegs}/: servono a guardare con i
# propri occhi i documenti che il test ha misurato.
#
# NON scrive nel DB: il .cjs non tocca nessun rating-btn, e qui sotto i conteggi di `valutazioni`,
# `persone` e `gruppi` sono confrontati prima e dopo per asserirlo.
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
CHROME="${CHROME:-/usr/bin/google-chrome-stable}"
SSH="ssh -i $HOME/.ssh/id_ed25519_dev -o ConnectTimeout=15 root@192.168.178.133"
q() { $SSH "docker exec -i \$(docker ps -qf name=db) psql -U registro_user -d registro -tA -f -" <<< "$1" 2>&1 | tr -d '\r'; }
CAT="${CAT:-19}"
FRONT="$DIR/../../frontend"

if [ ! -x "$CHROME" ]; then echo "serve Google Chrome ($CHROME). Sovrascrivibile con CHROME=/percorso/chrome"; exit 1; fi
if ! command -v node >/dev/null 2>&1; then echo "serve node"; exit 1; fi
# Il testo del PDF si legge con pdftotext: senza, il .cjs scaricherebbe i documenti e non direbbe
# niente del loro contenuto -- un verde che non misura niente
if ! command -v pdftotext >/dev/null 2>&1; then echo "serve pdftotext (poppler-utils)"; exit 1; fi

RC=0
ck() { if [ -z "$2" ] && [ -z "$3" ]; then echo "  FAIL $1 -> entrambi vuoti: non ha misurato nulla"; RC=1; return; fi
       if [ "$2" = "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1 -> '$2' (atteso '$3')"; RC=1; fi; }
ckmin() { if [ -n "$2" ] && [ "$2" -ge "$3" ] 2>/dev/null; then echo "  ok   $1 ($2 >= $3)"; else echo "  FAIL $1 -> '$2' (atteso >= $3)"; RC=1; fi; }

# ---------------------------------------------------------------- guard-rail statico
# Due secondi che ne risparmiano mezz'ora: un identificatore del template che <script setup> non
# espone e' PAGINA BIANCA, e il test sotto non troverebbe nessun pulsante -- sembrando un difetto
# dell'export quando e' il binding
echo "--- controllo statico del template ---"
(cd "$FRONT" && node "$DIR/controllo_template.cjs" src/features/segreteria/Valutazioni.vue) || {
  echo "  Valutazioni.vue: il template usa identificatori che <script setup> non espone, la pagina sarebbe bianca"
  echo "  0 passati, 1 falliti (controllo template)"
  exit 1
}

# ---------------------------------------------------------------- dati di prova
echo
echo "--- preparo l'utente di prova su DEV ---"
PREP=$(bash "$DIR/prepara_demo_tornei.sh" 2>&1)
echo "$PREP" | sed 's/^/  /'
PW=$(printf '%s' "$PREP" | sed -n 's/.*password_admin_demo=\(.*\)/\1/p' | tail -1)
if [ -z "$PW" ]; then
  echo "  gli utenti di prova non ci sono: mi fermo, perche' senza login le asserzioni non misurano niente"
  bash "$DIR/prepara_demo_tornei.sh" --pulisci >/dev/null
  echo "  0 passati, 1 falliti (prerequisiti)"
  exit 1
fi

export THOF_UI_BASE="${THOF_UI_BASE:-http://192.168.178.133:3000}"
export THOF_UI_OUT="${THOF_UI_OUT:-/tmp/opencode/ui-valutazioni}"
rm -rf "$THOF_UI_OUT"

# ---------------------------------------------------------------- baseline del database
# L'export e' una LETTURA e il filtro e' client-side: se per errore il click finisse su un
# rating-btn (o l'export chiamasse una scrittura), il danno sarebbe una valutazione scritta o
# persa. Il confronto prima/dopo e' l'asserzione che lo impedisce
VAL_PRIMA=$(q "SELECT count(*) FROM valutazioni")
PER_PRIMA=$(q "SELECT count(*) FROM persone")
GRP_PRIMA=$(q "SELECT count(*) FROM gruppi")

echo
echo "--- apro la pagina con Chrome headless ---"
node "$DIR/ui_valutazioni.cjs" "$PW" "demo_tornei" "$CAT"
RC_CJS=$?
[ "$RC_CJS" -ne 0 ] && RC=1

echo
echo "--- cosa dice il database di cio' che ho premuto ---"
ck "il giro non ha scritto ne' cancellato valutazioni" "$(q "SELECT count(*) FROM valutazioni")" "$VAL_PRIMA"
ck "il giro non ha toccato l'anagrafica" "$(q "SELECT count(*) FROM persone")" "$PER_PRIMA"
ck "il giro non ha toccato i gruppi" "$(q "SELECT count(*) FROM gruppi")" "$GRP_PRIMA"

# Gli scaricati devono essere li', altrimenti il .cjs ha "misurato" un file che non c'era
N_PDF=$(ls -1 "$THOF_UI_OUT"/pdfs/*.pdf 2>/dev/null | wc -l | tr -d ' ')
N_JPG=$(ls -1 "$THOF_UI_OUT"/jpegs/*.jpg 2>/dev/null | wc -l | tr -d ' ')
ckmin "i PDF scaricati sono piu' di zero" "${N_PDF:-0}" 1
ckmin "le JPEG scaricate sono piu' di zero" "${N_JPG:-0}" 1

echo
echo "--- ripulisco i dati di prova ---"
bash "$DIR/prepara_demo_tornei.sh" --pulisci >/dev/null
echo "  fatto"

# Il riepilogo vero e' quello stampato dal .cjs (le asserzioni sono sue). Qui sotto c'e' solo il
# verdetto del wrapper: i controlli sul database e sui file scaricati
if [ "$RC" -eq 0 ]; then
  echo
  echo "  wrapper: verde ($N_PDF PDF e $N_JPG JPEG scaricati, database invariato)"
else
  echo
  echo "  wrapper: ROSSO (vedi i FAIL sopra)"
fi
exit $RC
