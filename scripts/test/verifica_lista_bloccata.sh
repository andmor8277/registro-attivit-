#!/usr/bin/env bash
# verifica_lista_bloccata.sh — compila il modulo "LISTA BLOCCATA" dell'organizzatore con il roster
# che l'app ha esportato, e lo riverifica PRIMA di dartelo in mano.
#
# Perche' esiste un wrapper e non basta il generatore: il pezzo che un umano non rifà a mano due volte
# e' la CATENA (export dell'app -> parsing -> riempimento -> verifica). Ognuno dei quattro passi da solo
# sembra a posto; e' fra uno e l'altro che il foglio che parte in chat all'organizzatore diventa
# plausibile e falso (un roster stantio, un cognome perso, un campo fuori dalla colonna).
#
# NON e' nella suite DEV: vuole pdftotext/pdftoppm, PIL, pdf-lib e il PDF dell'organizzatore, e non
# parla nemmeno con DEV. run_suite_dev.sh scopre solo test_*.sh, quindi questo file non ci finisce.
#
# Uso:
#   scripts/test/verifica_lista_bloccata.sh [pdf-esportato-dall-app]
# Variabili (tutte opzionali, i default sono dove stanno oggi):
#   THOF_LISTA_MODULO    il modulo VUOTO dell'organizzatore   (default ~/Scaricati/Lista_Bloccata_The_Major_League.pdf)
#   THOF_LISTA_USCITA    dove scrivere il compilato           (default ~/Scaricati/Lista_Bloccata_The_Major_League_compilata.pdf)
#   THOF_LISTA_SOCIETA   la societa' da scrivere nel foglio   (default RedTigers 1957)
#   THOF_LISTA_ESPORT    l'export dell'app da leggere         (default: il piu' recente ~/Scaricati/lista_torneo_*.pdf)
#   THOF_LISTA_MAX_GIORNI quanti giorni al massimo puo' avere quell'export (default 7)
set -u
DIRETTORE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR="$DIRETTORE/lista_bloccata"          # i tool stanno qui accanto, non nella cartella dei wrapper
CASA="${HOME:-}"
MODULO="${THOF_LISTA_MODULO:-$CASA/Scaricati/Lista_Bloccata_The_Major_League.pdf}"
USCITA="${THOF_LISTA_USCITA:-$CASA/Scaricati/Lista_Bloccata_The_Major_League_compilata.pdf}"
SOCIETA="${THOF_LISTA_SOCIETA:-RedTigers 1957}"
MAX_GIORNI="${THOF_LISTA_MAX_GIORNI:-7}"
LAVORO=$(mktemp -d "${TMPDIR:-/tmp}/lista_bloccata_run.XXXXXX")
ROSTER="$LAVORO/roster.json"          # PII: vive qui, cancellato a fine run, mai nel repo
trap 'rm -rf "$LAVORO"' EXIT INT TERM

pass=0; fail=0
ck() { if [ "$1" = "0" ]; then pass=$((pass+1)); echo "  ok   $2"; else fail=$((fail+1)); echo "  FAIL $2${3:+  -> }${3:-}"; fi; }
muori() { echo "$1"; echo; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }

echo "--- prerequisiti ---"
# le premesse del wrapper vanno ASSERTITE: se un tool non c'e', i "ok" sotto non misurerebbero niente
# (e' il modo in cui una sonda ha mentito due volte, il 30/11)
for f in leggi_roster_lista_bloccata.cjs compila_lista_bloccata.cjs verifica_lista_bloccata.cjs verifica_inchiostro_lista_bloccata.py; do
  [ -f "$DIR/$f" ] || ck 1 "$f presente" "atteso in $DIR"
done
[ -d "$DIR/node_modules/pdf-lib" ] || ck 1 "pdf-lib installata" "manca: (cd $DIR && npm ci)"
for bin in pdftotext pdftoppm node python3; do
  command -v "$bin" >/dev/null || ck 1 "$bin disponibile" "non trovato nel PATH"
done
python3 -c 'import PIL' 2>/dev/null || ck 1 "PIL disponibile" "manca (pip install pillow)"
ck "$([ -f "$MODULO" ] && echo 0 || echo 1)" "il modulo dell'organizzatore c'e'" "$MODULO"
[ "$fail" = "0" ] || muori ""

# --- 1) l'export dell'app da cui leggere i ragazzi ---
ESPORT="${1:-${THOF_LISTA_ESPORT:-}}"
if [ -z "$ESPORT" ]; then
  ESPORT=$(ls -t "$CASA"/Scaricati/lista_torneo_*.pdf 2>/dev/null | head -1)
  [ -n "$ESPORT" ] && echo "  (nessun export indicato: preso il piu' recente) $ESPORT"
fi
[ -n "$ESPORT" ] || muori "  FAIL nessun export dell'app: esportare la Lista Tornei da ListeTornei.vue e passarla come argomento (o THOF_LISTA_ESPORT)"
ck "$([ -f "$ESPORT" ] && echo 0 || echo 1)" "l'export dell'app c'e'" "$ESPORT"
[ "$fail" = "0" ] || muori ""

echo "--- 1. parsing del roster dall'export (nessuna trascrizione a mano) ---"
if ! node "$DIR/leggi_roster_lista_bloccata.cjs" "$ESPORT" > "$ROSTER" 2>"$LAVORO/parser.log"; then
  sed 's/^/     /' "$LAVORO/parser.log"
  muori "  FAIL il parsing del roster ha rifiutato l'export: il foglio NON viene compilato"
fi
n_atleti=$(python3 -c 'import json,sys;print(len(json.load(open(sys.argv[1]))["atleti"]))' "$ROSTER" 2>/dev/null)
ck "$([ -n "$n_atleti" ] && echo 0 || echo 1)" "il roster e' stato letto ($n_atleti atleti)"
# la data del piede del foglio e' l'unica prova che non stiamo copiando un roster di due mesi fa
python3 - "$ROSTER" "$MAX_GIORNI" <<'PY' || muori ""
import datetime, json, sys
d = json.load(open(sys.argv[1]))
gg, mm, aa = (int(x) for x in d["dataExport"].split("/"))
eta = (datetime.date.today() - datetime.date(aa, mm, gg)).days
limite = int(sys.argv[2])
if eta > limite:
    sys.exit("  FAIL l'export e' di %d giorni fa (limite %d): riesportare la Lista Tornei, "
             "un roster stantio in un foglio che parte in chat e' plausibile e falso" % (eta, limite))
print("  ok   l'export e' recente (%d giorni fa, limite %d)" % (eta, limite))
PY

echo "--- 2. riempimento del modulo ---"
if [ -f "$USCITA" ]; then
  PREC="$USCITA.$(date +%Y%m%d-%H%M%S).pdf"
  mv "$USCITA" "$PREC" && echo "  (il compilato precedente conservato in) $PREC"
fi
if ! node "$DIR/compila_lista_bloccata.cjs" "$MODULO" "$ROSTER" "$USCITA" "$SOCIETA" >"$LAVORO/gen.log" 2>&1; then
  sed 's/^/     /' "$LAVORO/gen.log"
  muori "  FAIL il generatore ha RIFIUTATO di produrre il foglio (una colonna troppo stretta per il testo"
fi
ck "$([ -s "$USCITA" ] && echo 0 || echo 1)" "il foglio compilato esiste" "$USCITA"
grep -q '"righe"' "$LAVORO/gen.log" && echo "     $(grep -o '"righe": [0-9]*' "$LAVORO/gen.log") righe scritte, societa' = $SOCIETA"

echo "--- 3. riverifica del TESTO (pdftotext -bbox, parola per parola col roster) ---"
node "$DIR/verifica_lista_bloccata.cjs" "$USCITA" "$ROSTER" "$SOCIETA" >"$LAVORO/testo.log" 2>&1; rc_t=$?
echo "$LAVORO/testo.log" > /dev/null
grep -E "^  (ok|FAIL)" "$LAVORO/testo.log" | tail -6 | sed 's/^/  /'
rip_t=$(grep -oE '[0-9]+ passati, [0-9]+ falliti' "$LAVORO/testo.log" | tail -1)
[ -n "$rip_t" ] || muori "  FAIL il verificatore del testo non ha stampato il riepilogo: il suo verdetto non esiste"
echo "  riepilogo testo    : $rip_t"

echo "--- 4. riverifica della GRAFICA (poppler + PIL: linee, zebra, loghi, guscio esterno) ---"
python3 "$DIR/verifica_inchiostro_lista_bloccata.py" "$USCITA" "$MODULO" >"$LAVORO/inchiostro.log" 2>&1; rc_i=$?
grep -E "^  (ok|FAIL)" "$LAVORO/inchiostro.log" | tail -6 | sed 's/^/  /'
rip_i=$(grep -oE '[0-9]+ passati, [0-9]+ falliti' "$LAVORO/inchiostro.log" | tail -1)
[ -n "$rip_i" ] || muori "  FAIL il verificatore della grafica non ha stampato il riepilogo: il suo verdetto non esiste"
echo "  riepilogo inchiostro: $rip_i"

# i due verificatori guardano due cose diverse; se uno dei due e' morto senza verdetto, il giro non vale
somma=$(python3 - "$rip_t" "$rip_i" <<'PY'
import re, sys
tot = 0
ko = 0
for r in sys.argv[1:]:
    m = re.search(r"(\d+) passati, (\d+) falliti", r)
    if not m:
        sys.exit("")
    tot += int(m.group(1)); ko += int(m.group(2))
print(tot, ko)
PY
)
[ -n "$somma" ] || muori "  FAIL non riesco a sommare i due riepiloghi ('$rip_t' / '$rip_i')"
tot=${somma% *}; ko=${somma#* }
ck "$([ "$rc_t" = "0" ] && [ "$rc_i" = "0" ] && [ "$ko" = "0" ] && echo 0 || echo 1)" \
   "il foglio e' a posto: testo e grafica verificati" "rc testo=$rc_t rc grafica=$rc_i rossi=$ko"

echo
echo "  $(($pass + $tot)) passati, $(($fail + $ko)) falliti"
echo "  foglio pronto: $USCITA"
[ "$(($fail + $ko))" = "0" ] || exit 1
