#!/usr/bin/env bash
# Prova del SOLO parser di VERDETTO di scripts/test/negative_pdf_lavagna.sh, senza rifare le due
# misure (~20 min di Chrome + DEV): prende i DUE LOG REALI dell'ultimo giro e li da' in pasto al
# blocco python estratto DAL WRAPPER STESSO, piu' nove manomissioni del log.
#
# Perche' esiste: il 30/11/2026 la negativa e' finita rossa con "la mutazione non e' arrivata alla
# misura" mentre la misura era andata rossa COME DOVEVA (rc 0 -> 1, con la riga giusta). Il difetto
# era del wrapper: chiedeva "mediana \d+px=" e leggeva cosi' SOLO la prima delle cinque larghezze
# (le altre non ripetono la parola "mediana"), e max/min di una lista da un elemento e' 1.000.
# Un'asserzione numerica che puo' leggere un elemento solo non e' un'asserzione.
#
# Perche' estratto e non copiato: se copiassi il parser qui, proverei una copia del parser.
#
# Vuole i log dell'ultimo giro: se mancano dice BLOCCATO (rc 3), non verde.
#   bash scripts/test/prova_parser_negative_pdf.sh
set -u
REPO="${THOF_REPO:-$(cd "$(dirname "$0")/../.." && pwd)}"
NEG="$REPO/scripts/test/negative_pdf_lavagna.sh"
TMP="${THOF_NEG_OUT:-/tmp/opencode/negative-pdf-lavagna}"
LAVORO="${THOF_PARSER_OUT:-/tmp/opencode/parser-verdetto}"
mkdir -p "$LAVORO"

[ -f "$NEG" ] || { echo "BLOCCATO: non trovo $NEG"; exit 3; }
awk 'f && /^PY$/ {exit} f {print} /^python3 - "\$TMP\/mutato\.log"/ {f=1}' "$NEG" > "$LAVORO/parser.py"
righe=$(wc -l < "$LAVORO/parser.py")
if [ "$righe" -lt 20 ]; then
  echo "BLOCCATO: parser estratto in $righe righe, l'àncora di estrazione non torna"; exit 3
fi
echo "parser estratto da $(basename "$NEG"): $righe righe"
echo "log reali: $TMP/pristino.log  $TMP/mutato.log"
if [ ! -s "$TMP/pristino.log" ] || [ ! -s "$TMP/mutato.log" ]; then
  echo "BLOCCATO: mancano i log dell'ultimo giro (lancia prima negative_pdf_lavagna.sh)"; exit 3
fi

visti=0; falliti=0
# caso atteso-verde: rc 0 con la sua riga ok; casi rossi: rc 1 con àncora regex OBBLIGATORIA,
# perche' un rosso per una ragione qualsiasi non e' una prova
caso() {
  local nome="$1" atteso_rc="$2" ancora="$3"; shift 3
  out=$(python3 "$LAVORO/parser.py" "$@" 2>&1); rc=$?
  if [ "$rc" != "$atteso_rc" ]; then
    echo "  MANCATO: $nome -> rc=$rc, atteso $atteso_rc"; echo "$out" | sed 's/^/       /'
    falliti=$((falliti+1)); return
  fi
  if [ "$atteso_rc" = "0" ]; then
    if ! grep -qE "ok: [0-9]+ celle lette" <<<"$out"; then
      echo "  MANCATO: $nome -> rc=0 ma senza la riga ok"; falliti=$((falliti+1)); return
    fi
    echo "  ok       $nome"; visti=$((visti+1)); return
  fi
  if ! grep -qE "$ancora" <<<"$out"; then
    echo "  MANCATO: $nome -> rc=$rc ma non per la ragione giusta (ancora '$ancora' assente)"
    echo "$out" | sed 's/^/       /'; falliti=$((falliti+1)); return
  fi
  echo "  ok       $nome  [$(grep -oE 'DIFETTO: .*' <<<"$out" | head -1 | cut -c1-70)...]"
  visti=$((visti+1))
}

echo
echo "--- 0) i due log REALI dell'ultimo giro ---"
caso "pristino verde, mutato rosso" 0 "NON-USATA" "$TMP/mutato.log" "$TMP/pristino.log"
python3 "$LAVORO/parser.py" "$TMP/mutato.log" "$TMP/pristino.log" | sed 's/^/       /'

echo
echo "--- le manomissioni (ognuna deve dire la SUA ragione) ---"
# A: la mutazione non arriva al file
caso "mutato identico al pristino" 1 "non e' arrivata alla misura" \
  "$TMP/pristino.log" "$TMP/pristino.log"

# B: anche il pristino dipende dalla larghezza (il difetto NON era stato corretto)
caso "pristino marcato come mutato" 1 "NON era stato corretto" \
  "$TMP/mutato.log" "$TMP/mutato.log"

# C: verdetto cancellato: l'arnese non ha misurato niente, non va confuso con una tabella parziale
sed '/deriva 1\.017/d' "$TMP/pristino.log" > "$LAVORO/senza-verdetto.log"
caso "righe di verdetto cancellate" 1 "non ha misurato niente" \
  "$TMP/mutato.log" "$LAVORO/senza-verdetto.log"

# D: via il MINIMO della riga full
sed -E 's/ ?1200px=[0-9.]+//' "$TMP/pristino.log" > "$LAVORO/senza-min.log"
caso "via il minimo della riga" 1 "mancano \[1200\]" "$TMP/mutato.log" "$LAVORO/senza-min.log"

# D2: via un valore CENTRALE: la deriva NON si muove, quindi il "ricalcolo" dorme; lo vede il
#     confronto con le larghezze della sezione "fattore globale"
sed -E 's/ ?800px=[0-9.]+//' "$TMP/pristino.log" > "$LAVORO/senza-centrale.log"
caso "via un valore centrale (deriva invariata)" 1 "mancano \[800\]" \
  "$TMP/mutato.log" "$LAVORO/senza-centrale.log"

# E: meta' campo sparita dalla misura
grep -v 'half: mediana' "$TMP/pristino.log" > "$LAVORO/solo-full.log"
grep -v 'half: mediana' "$TMP/mutato.log" > "$LAVORO/m1-solo-full.log"
caso "meta' campo sparita dalla misura" 1 "servono full e half" \
  "$LAVORO/m1-solo-full.log" "$LAVORO/solo-full.log"

# F: una larghezza RINOMINATA dentro un log (valore tenuto: qui mancano 390 E ne avanza una)
sed -E 's/(^|[^0-9])390px=([0-9.]+)/\1391px=\2/g' "$TMP/pristino.log" > "$LAVORO/label-falsa.log"
caso "una larghezza rinominata dentro un log" 1 "non e' la stessa misura" \
  "$TMP/mutato.log" "$LAVORO/label-falsa.log"

# G: un VALORE riscritto a mano, larghezze intatte: gli insiemi coincidono, deve parlare il
#    "ricalcolo contro la deriva che l'arnese dichiara"
sed -E 's/(full: mediana 1200px=)[0-9.]+/\10.80/' "$TMP/pristino.log" > "$LAVORO/valore-falso.log"
caso "un valore riscritto a mano" 1 "io ricalcolo" "$TMP/mutato.log" "$LAVORO/valore-falso.log"

# H: la sezione "fattore globale" NON c'e' (arnese morto dopo il verdetto): il controllo dentro il
#    log non puo' parlare, deve parlare quello FRA i due log
sed -E '/lavagna +[0-9]+px -> mediana/d' "$TMP/mutato.log" \
  | sed -E 's/(^|[^0-9])390px=([0-9.]+)/\1391px=\2/g' > "$LAVORO/senza-fattore-globale.log"
caso "senza sezione 'fattore globale', celle diverse" 1 "non hanno misurato le stesse celle" \
  "$LAVORO/senza-fattore-globale.log" "$TMP/pristino.log"

echo
if [ "$falliti" -eq 0 ]; then
  echo "=== $visti casi su $visti come atteso: il parser legge e discrimina ==="; exit 0
fi
echo "=== $falliti casi MANCATI su $((visti+falliti)) ==="; exit 1
