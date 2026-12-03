#!/bin/bash
# Verifica VISIVA della SCHEDA GIOCATORE su telefono, con Chrome headless su DEV.
#
# Perche' esiste. Due lamentele del titolare del 2026-12-03 sulla stessa pagina:
#   1. «quando apro modifica alcuni campi si sovrappongono e diventano illeggibili»;
#   2. la DATA USCITA di una ragazza trasferita era stata messa e MAI salvata. Misurato: zero PUT
#      su /persone/ in 6 ore e campo ancora NULL nel DB. «Fine Modifica» (la matita in testata)
#      non salva, esce dalla modifica e basta, e non dice niente.
#
# Nessuna delle due e' visibile da un altro arnese: il build Vite e` verde, `controllo_template.cjs`
# e` verde (il template e` risolto), i test API sono verdi (i dati sono giusti). Il difetto stava
# tutto nella resa: a 390px la colonna destra era larga 182px, la label 140 e l'input 30px.
#
# Cosa asserisce, e perche' sono tre misure e non una (vedi ui_scheda_css.cjs):
#   USCITA   nessuna riga esce dal bordo (e il testo finisce sopra la riga accanto)
#   STRETTI  nessun input sotto i 70px: "non sovrapposto" non basta, un campo da 30px non si usa
#   CONTROFATTUALE rimette il CSS di PRIMA della toppa e chiede che i problemi TORNANO, perche' un
#     arnese che dice "0 problemi" senza saper vedere il difetto quando c'e` non misura niente
#   PROMPT   le tre porte delle modifiche non salvate: «Fine Modifica», «Annulla», cambiare pagina
#     (e' da quest'ultima che il titolare ha perso la data), piu' che il prompt NON scatti quando
#     non c'e` niente da perdere — un allarme falso e` il modo in cui viene saltato
#
# NON scrive nel DB e lo ASSERTISCE (registro le richieste con il dominio Network di CDP): si puo'
# rilanciare quante volte si vuole, e la stessa raccolta e` la prova che «Fine Modifica» non salva.
#
# NON e' nella suite di run_suite_dev.sh (che scopre i test_*.sh): vuole Google Chrome. Si lancia a mano:
#   bash scripts/test/verifica_ui_scheda.sh
#   THOF_UI_BASE=http://192.168.178.133:3000 THOF_UI_WIDTHS=390,360 bash scripts/test/verifica_ui_scheda.sh
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
CHROME="${CHROME:-/usr/bin/google-chrome-stable}"
BASE="${THOF_UI_BASE:-http://192.168.178.133:3000}"
SCHEDA="src/features/segreteria/SchedaGiocatore.vue"

if [ ! -x "$CHROME" ]; then echo "serve Google Chrome ($CHROME). Sovrascrivibile con CHROME=/percorso/chrome"; exit 1; fi
if ! command -v node >/dev/null 2>&1; then echo "serve node"; exit 1; fi

# Due secondi che ne risparmiano mezz'ora: la pagina bianca rende rosse (o verdi sul niente) tutte
# le asserzioni sotto. `controllo_identificatori.cjs` e` quello che il build NON fa: un nome scritto
# male in <script setup> compila e esplode nel browser come ReferenceError.
echo "--- controllo statico di $SCHEDA ---"
(cd "$DIR/../../frontend" && node "$DIR/controllo_template.cjs" "$SCHEDA") || {
  echo "  il template usa identificatori che <script setup> non espone: la pagina sarebbe bianca"
  echo "  0 passati, 1 falliti (controllo template)"
  exit 1
}
(cd "$DIR/../../frontend" && node "$DIR/controllo_identificatori.cjs" "$SCHEDA") || {
  echo "  <script setup> ha nomi non risolti: la pagina esploderebbe nel browser"
  echo "  0 passati, 1 falliti (controllo identificatori)"
  exit 1
}

echo "--- preparo gli utenti di prova su DEV ---"
PREP=$(bash "$DIR/prepara_demo_tornei.sh" 2>&1)
PW=$(printf '%s' "$PREP" | sed -n 's/.*password_admin_demo=\(.*\)/\1/p' | tail -1)
if [ -z "$PW" ]; then
  echo "  FAIL gli utenti di prova non ci sono: senza login le asserzioni non misurano niente"
  printf '%s\n' "$PREP" | tail -5 | sed 's/^/    /'
  echo "  0 passati, 1 falliti (prerequisiti)"
  exit 1
fi
echo "  utente demo pronto"

echo "--- scheda giocatore a ${BASE} (${THOF_UI_WIDTHS:-390,360} px) ---"
THOF_UI_BASE="$BASE" node "$DIR/ui_scheda_css.cjs" demo_tornei "$PW"
RC=$?
# Il verdetto e` il codice di uscita, non le righe lette: node bufferizza su stdout e un'estrazione
# a meta` ha gia' dato un "0 falliti" letto da un log incompleto.
[ "$RC" -eq 0 ] && echo "  ESITO: verde" || echo "  ESITO: rosso (rc=$RC)"
exit $RC
