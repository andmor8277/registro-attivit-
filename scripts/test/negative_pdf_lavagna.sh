#!/usr/bin/env bash
# negative_pdf_lavagna.sh — prova che scripts/test/misura_pdf_lavagna.cjs SA vedere il difetto.
#
# Rimette nell'export la regola di prima (riferimento FISSO a 800 px, ignorando la larghezza reale
# che la lavagna dichiara) e chiede che la misura diventi ROSSA. Due cose diverse, e servono entrambe:
#   - la misura deve muoversi (altrimenti non sta misurando la regola: sta misurando se stessa);
#   - deve muoversi NEL VERSO GIUSTO, cioe' con la riga "la scala cambia con la larghezza".
#     Un rc != 0 per una ragione qualsiasi non e' una prova: e' un numero.
#
# Perche' questa prova esiste: l'arnese estrae `scalaElementiExport` DAL .vue. Se qualcuno si
# riscrivesse la formula dentro il .cjs, la mutazione qui passerebbe verde e l'arnese continuerebbe
# a dichiararsi verde. E' il falso verde che questa prova serve a escludere.
#
# NON e' nella suite: vuole Chrome, DEV raggiungibile, e ~20 minuti (due misure complete).
# Il file viene ripristinato con la trap su EXIT/INT/TERM e la prova e' `cmp` + `sha256sum`, non
# "ho eseguito il cp": un ripristino verificato confrontando un hash con se stessi nello stesso posto
# sbagliato dice "pristino verificato" mentre la mutazione e' ancora li'.
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
REPO="${THOF_REPO:-$(cd "$DIR/../.." && pwd)}"
VUE="$REPO/frontend/src/features/allenamenti/Allenamenti.vue"
MIS="$DIR/misura_pdf_lavagna.cjs"
TMP="${THOF_NEG_OUT:-/tmp/opencode/negative-pdf-lavagna}"
mkdir -p "$TMP"
COP="$TMP/Allenamenti.vue.pristino"

[ -f "$VUE" ] || { echo "BLOCCATO: $VUE non esiste (THOF_REPO sbagliato?)"; exit 3; }
[ -f "$MIS" ] || { echo "BLOCCATO: $MIS non esiste"; exit 3; }
pgrep -f "verifica_ui_lavagna|ui_lavagna.cjs|misura_pdf_lavagna" > /dev/null && {
  echo "BLOCCATO: un altro test della lavagna sta girando (due verdetti che si pestano il sorgente = due verdetti senza valore)"
  exit 3; }

PRIMA=$(sha256sum "$VUE" | awk '{print $1}')
cp -f "$VUE" "$COP"

ripristina() {
  cp -f "$COP" "$VUE"
  local adesso
  adesso=$(sha256sum "$VUE" | awk '{print $1}')
  if [ "$adesso" != "$PRIMA" ] || ! cmp -s "$COP" "$VUE"; then
    echo "  !! RIPRISTINO NON RIUSCITO: $VUE sha $adesso, atteso $PRIMA"
    echo "     rimettere a mano la funzione scalaElementiExport (copia buona in $COP)"
    exit 4
  fi
  echo "  ripristino verificato (sha256 + cmp): $PRIMA"
}
trap ripristina EXIT INT TERM

echo "=== 1) stato PRISTINO: la misura deve essere verde ==="
node --check "$MIS" || { echo "BLOCCATO: l'arnese non compila"; exit 3; }
timeout 1200 node "$MIS" > "$TMP/pristino.log" 2>&1; RC0=$?
grep -E "verdetto:|deriva" "$TMP/pristino.log" | sed 's/^/  /'
echo "  rc pristino = $RC0"

echo
echo "=== 2) MUTAZIONE: la scala torna fissa a 800 (il codice di prima del 30/11/2026) ==="
python3 - "$VUE" <<'PY'
import sys, re
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
anc = re.compile(r"const W = \(boardWidth && boardWidth > 0\) \? boardWidth : REF_BOARD_W\n  return canvasWidth / W")
n, k = anc.subn("return canvasWidth / REF_BOARD_W", s)
assert k == 1, f"ancora della mutazione trovata {k} volte (atteso 1): il .vue e' cambiato, aggiornare questa prova"
assert n != s, "la sostituzione non ha cambiato i byte"
open(p, 'w', encoding='utf-8').write(n)
print("  mutazione applicata (1 occorrenza, byte cambiati)")
PY
if [ $? -ne 0 ]; then echo "BLOCCATO: mutazione non applicata, il verdetto sotto non esiste"; exit 3; fi
echo "  nel .vue ora compare: $(grep -n 'return canvasWidth / REF_BOARD_W' "$VUE" | head -1)"
if [ "$(grep -c 'return canvasWidth / REF_BOARD_W' "$VUE")" != "1" ]; then
  echo "  DIFETTO: la mutazione non e' nei byte del file"; exit 3
fi

echo
echo "=== 3) la misura DEVE accorgersene ==="
timeout 1200 node "$MIS" > "$TMP/mutato.log" 2>&1; RC1=$?
grep -E "verdetto:|deriva|DIFETTO" "$TMP/mutato.log" | sed 's/^/  /'
echo "  rc mutato = $RC1"

echo
echo "=== VERDETTO DELLA PROVA ==="
falli=0
if [ "$RC0" != "0" ]; then echo "  DIFETTO: sul pristino era atteso rc=0, rc=$RC0 (un arnese che piange sempre non discrimina)"; falli=1; fi
if [ "$RC1" = "0" ]; then
  echo "  DIFETTO: con la regola fissa a 800 la misura dice verde (rc=0): non misura la regola, misura se stessa"; falli=1
fi
if [ "$RC1" != "0" ] && ! grep -q "DIFETTO: la scala cambia con la larghezza" "$TMP/mutato.log"; then
  echo "  DIFETTO: rc=$RC1 ma non per la ragione giusta (manca 'la scala cambia con la larghezza'): rosso casuale"; falli=1
fi
# e il difetto deve essere NUMERICO: la mediana mutata deve dipendere dalla larghezza
python3 - "$TMP/mutato.log" "$TMP/pristino.log" <<'PY'
import re, sys

# L'àncora e' sulla FORMA della riga di verdetto, con i gruppi di cattura:
#     full: mediana 1200px=0.985  1000px=1.003 ... 390px=0.997  -> deriva 1.017 (max/min)
# La prima versione cercava "mediana \d+px=" e quindi agganciava SOLO la prima delle cinque
# larghezze (le altre non ripetono la parola "mediana"): max/min di una lista da un elemento e'
# 1.000, e "la mediana mutata deve muoversi con la larghezza" era un'asserzione numerica VUOTA.
# Oggi e' finita rossa per fortuna, non perche' misurasse: da qui i due controlli in piu', (a) il
# numero che ricalco deve essere quello che l'arnese dichiara, (b) le celle lette devono essere
# abbastanza da non poter essere un sottoinsieme qualsiasi.
def leggi(p):
    txt = open(p, encoding='utf-8').read()
    celle = {}
    for modo, corpo, deriva in re.findall(
            r'^\s*(full|half):\s*mediana\s+(.*?)\s*->\s*deriva\s+([\d.]+)', txt, re.M):
        coppie = re.findall(r'(\d+)px=([\d.]+)', corpo)
        if not coppie:
            print(f"  DIFETTO: la riga '{modo}' non ha coppie <larghezza>px=<valore>: forma inattesa")
            sys.exit(1)
        for w, v in coppie:
            celle[(modo, int(w))] = float(v)
        vals = [float(v) for _, v in coppie]
        ricalc = max(vals) / min(vals)
        if abs(ricalc - float(deriva)) > 0.02:
            print(f"  DIFETTO: su '{modo}' l'arnese dichiara deriva {deriva}, io ricalcolo {ricalc:.3f}")
            print("           il wrapper non sta leggendo i numeri su cui l'arnese giudica")
            sys.exit(1)
    # secondo sorgente indipendente per lo STESSO insieme di larghezze: la sezione
    # "fattore globale" le stampa una per riga. Se leggo meta' tabella, max/min puo' restare
    # invariato (togliere un valore centrale non muove la deriva) e il controllo sopra non se ne
    # accorge: questo se ne accorge.
    if not celle:
        print("  DIFETTO: nessuna riga 'full:/half: mediana ... -> deriva' nel log:")
        print("           la prova non ha misurato niente (arnese morto prima del verdetto?)")
        sys.exit(1)
    altre = {int(w) for w in re.findall(r'lavagna\s+(\d+)px\s*->\s*mediana', txt)}
    lette = {w for _, w in celle}
    if altre and lette != altre:
        sole, extra = sorted(altre - lette), sorted(lette - altre)
        if sole and not extra:
            print(f"  DIFETTO: mancano {sole} dalla riga di verdetto, la sezione 'fattore globale'")
            print("           le ha: il parser legge una tabella parziale")
        elif extra and not sole:
            print(f"  DIFETTO: la riga di verdetto ha {extra} che la sezione 'fattore globale' non")
            print("           conosce: le due non stanno descrivendo la stessa misura")
        else:
            print(f"  DIFETTO: verdetto {sorted(lette)} contro fattore globale {sorted(altre)}:")
            print("           non e' la stessa misura")
        sys.exit(1)
    return celle

def deriva(celle, modo):
    v = [x for (m, _), x in celle.items() if m == modo]
    return max(v) / min(v)

mut, pri = leggi(sys.argv[1]), leggi(sys.argv[2])
if not mut or not pri:
    print("  DIFETTO: nessuna mediana letta nei due log: la prova non ha misurato niente"); sys.exit(1)
if set(mut) != set(pri):
    print(f"  DIFETTO: pristino e mutato non hanno misurato le stesse celle"
          f" ({len(pri)} contro {len(mut)}):")
    print("          ", sorted(set(mut) ^ set(pri))); sys.exit(1)
modi = {m for m, _ in mut}
larg = {w for _, w in mut}
if modi != {'full', 'half'} or len(larg) < 3:
    print(f"  DIFETTO: lette modalita' {sorted(modi)} su larghezze {sorted(larg)}:")
    print("           servono full e half su almeno 3 larghezze, o max/min non e' una deriva")
    sys.exit(1)
dp = max(deriva(pri, m) for m in ('full', 'half'))
dm = max(deriva(mut, m) for m in ('full', 'half'))
print("  deriva delle mediane: pristino full %.3f half %.3f  ->  mutato full %.3f half %.3f"
      % (deriva(pri, 'full'), deriva(pri, 'half'), deriva(mut, 'full'), deriva(mut, 'half')))
if dm < 1.10:
    print("  DIFETTO: con la regola fissa la mediana non si muove con la larghezza: la mutazione non e' arrivata alla misura")
    sys.exit(1)
if dp > 1.10:
    print("  DIFETTO: anche il pristino ha la mediana che dipende dalla larghezza: il difetto NON era stato corretto")
    sys.exit(1)
print(f"  ok: {len(mut)} celle lette su {len(larg)} larghezze x full/half; con la regola fissa la")
print("      mediana torna a dipendere dallo schermo del mister")
PY
[ $? -ne 0 ] && falli=1
if [ $falli -eq 0 ]; then
  echo "  ok: l'arnese vede il difetto che deve vedere, ed e' verde quando il codice e' a posto"
  echo "  log: $TMP/pristino.log  $TMP/mutato.log"
fi
exit $falli
