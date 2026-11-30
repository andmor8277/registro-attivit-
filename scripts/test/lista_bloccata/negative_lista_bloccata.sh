#!/usr/bin/env bash
# negative_lista_bloccata.sh — prova che i due verificatori della Lista Bloccata sappiano fallire.
#
# Due verificatori perche' guardano due cose diverse, e questo script lo ASSERTA:
#   verifica_lista_bloccata.cjs           -> il TESTO, riga per riga, dentro la sua colonna   (pdftotext -bbox)
#   verifica_inchiostro_lista_bloccata.py -> la GRAFICA: linee, zebra, logo, "ho scritto davvero" (poppler + PIL)
# Una linea verticale lasciata li' per errore e' invisibile al primo; un cognome cancellato e'
# invisibile al secondo. Se una mutazione non muove NESSUNO dei due, non ha testato niente.
#
# Ogni giro muta una COPIA di compila_lista_bloccata.cjs (mai il file vero), genera in un PDF temporaneo, e
# prima di fidarsi del verdetto asserisce che la mutazione ha cambiato i BYTE del sorgente:
# "ho mutato un file che il programma non legge" darebbe un giro verde senza valore.
set -u
# DIR dal file, non scritto a mano: il 30/11 due negative si sono rotti perche' $0 era una copia in
# /tmp dopo l'exec, e il wrapper non esisteva (rc=127 scambiato per un verdetto)
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ORIGINE="$DIR/compila_lista_bloccata.cjs"
MODULO="${THOF_LISTA_MODULO:-$HOME/Scaricati/Lista_Bloccata_The_Major_League.pdf}"
# il roster e' PII (nomi, date di nascita e comuni di ragazzi): vive fuori dal repo e NON va committato.
# Lo produce il parser dall'export dell'app; qui serve perche' i due verificatori confrontano con qualcosa.
# NESSUN percorso fisso di default: sta nella cartella temporanea di questo run, che la trap cancella.
# Un nome fisso in /tmp significherebbe confrontare il foglio di oggi con il roster di una sessione di
# ieri rimasta li' (plausibile e falso), e lasciare PII di minori in giro per la macchina
TMP=$(mktemp -d "${TMPDIR:-/tmp}/lista_bloccata_neg.XXXXXX")
ROSTER="${THOF_LISTA_ROSTER:-$TMP/roster.json}"
SOCIETA="${THOF_LISTA_SOCIETA:-RedTigers 1957}"
# Le copie mutate vengono eseguite DA $TMP, e require('pdf-lib') si risolve dalla cartella del FILE che
# gira, non da quella dello script: senza questo collegamento i otto giri morivano con "Cannot find module"
# e il verdetto parlava dell'ambiente invece che dell'arnese (rc=1 senza causa nominata). Il symlink, non
# NODE_PATH: non dipende da una variabile che Node tratta come deprecata
ln -s "$DIR/node_modules" "$TMP/node_modules"
PRISTINO_SHA=$(sha256sum "$ORIGINE" | cut -d' ' -f1)

ripulisci() { rm -rf "$TMP"; }
trap ripulisci EXIT INT TERM

# Le coppie àncora/sostituzione viaggiano interlacciate in UN campo, separate da caratteri di
# controllo (0x1e dentro la coppia, 0x1f fra coppie): una sostituzione contiene `||` e `|`, cosi'
# nessun separatore stampabile puo' essere usato senza spostare i campi (difetto gia' registrato).
COPPIE=$''
SEP_C=$''
SEP_A=$''

pass=0; fail=0
ck() { if [ "$1" = "0" ]; then pass=$((pass+1)); echo "  ok   $2"; else fail=$((fail+1)); echo "  FAIL $2  -> $3"; fi; }

# conta i rossi di un log. grep -c stampa gia' 0 e esce 1: niente "|| echo 0", che raddoppierebbe
quante() { local n; n=$(grep -c '^  FAIL' "$1" 2>/dev/null); echo "${n:-0}"; }

GIRI=(); M_COPPIE=(); M_ATTESO_TESTO=(); M_ATTESO_INCHIOSTRO=(); M_DESCR=()
declare -A M_ATTESO_GEN   # 'ok' (default) = il PDF deve essere prodotto; 'muore' = deve essere rifiutato
aggiungi() { GIRI+=("$1"); M_COPPIE+=("$2"); M_ATTESO_TESTO+=("$3"); M_ATTESO_INCHIOSTRO+=("$4"); M_DESCR+=("$5"); }

# 1) un atleta non viene scritto: il testo deve accorgersene
aggiungi riga-mancante \
  "roster.atleti.forEach((a, i) => {${SEP_A}roster.atleti.forEach((a, i) => { if (i === 19) return; /*__MUTATO__*/" \
  '6' '0' 'il ventesimo atleta non viene scritto'
# 2) una data sbagliata su tutte le righe
aggiungi data-sbagliata \
  "const testo = String(a[c.k]).trim();${SEP_A}const testo = c.k === 'data' ? '01/01/2016' : String(a[c.k]).trim(); /*__MUTATO__*/" \
  '20' '0' 'le date di nascita sono tutte sbagliate'
# 3) tutto il corpo scritto mezza riga piu' in basso: i dati finiscono fuori dalla banda della riga
aggiungi baseline-spostata \
  "const Y_BASELINE = k => 610.0357 - PASSO * k;${SEP_A}const Y_BASELINE = k => 610.0357 - PASSO * k + 11.5; /*__MUTATO__*/" \
  '>=20' '0' 'i dati sono scritti sulla riga sbagliata'
# 4) la vecchia linea verticale a 434 NON viene cancellata: il testo NON la vede, l'inchiostro si
aggiungi linea-lasciata \
  "const VERT_DA_CANCELLARE = [274, 434];${SEP_A}const VERT_DA_CANCELLARE = [274]; /*__MUTATO__*/" \
  '0' '1' 'la vecchia linea a x=434 resta nel foglio'
# 5) il riempimento della barra si allunga e copre titolo e loghi
aggiungi copertura-testata \
  "x: 56, y: 611, width: 545.2756 - 56 - 6.28, height: 17, color: VIOLA,${SEP_A}x: 56, y: 611, width: 545.2756 - 56 - 6.28, height: 240, color: VIOLA, /*__MUTATO__*/" \
  '0' '>=1' 'il titolo e i loghi vengono coperti dal riempimento viola'
# 6) il campo Societa' non viene compilato
aggiungi societa-mancante \
  "page.drawText(SOCIETA, {${SEP_A}if (false) page.drawText(SOCIETA, { /*__MUTATO__*/" \
  '3' '1' "il campo Societa' resta vuoto"
# 7) i campi scritti con un rientro enorme: escono dalla colonna. Il verificatore del TESTO deve
#    accorgersene, quello della GRAFICA no (le linee non si muovono): e' la coppia che dimostra che
#    i due guardano cose diverse. Richiede che il verificatore attribuisca la parola alla colonna
#    solo se ci sta INTERA -- dal centro della parola, un campo a meta' fuori restava verde.
aggiungi tracimazione \
  "const PAD = 8;${SEP_A}const PAD = 60; /*__MUTATO__*/" \
  '>=20' '>=1' 'i campi escono dalla loro colonna'
# Nota sul >=1 per l'inchiostro, misurato e non assunto: con PAD=60 anche l'etichetta "COMUNE DI
# NASCITA" esce dalla barra viola (410 px nel riquadro "bordo destro della barra"), quindi qui
# entrambi i verificatori si muovono. I giri dove invece SOLO uno dei due si muove -- e servono
# per dimostrare che guardano due cose diverse -- sono linea-lasciata (solo inchiostro) e
# data-sbagliata / riga-mancante / baseline-spostata (solo testo).
# 8) la guardia del generatore sulle larghezze deve SCATTARE: una colonna troppo stretta per il
#    testo non deve produrre un PDF plausibile e falso, deve rifiutarsi
aggiungi guardia-larghezze \
  "x0: 266, x1: 366, all: 'centro'${SEP_A}x0: 266, x1: 300, all: 'centro' /*__MUTATO__*/" \
  '-' '-' "una colonna piu' stretta del testo deve far RIFIUTARE la generazione"
M_ATTESO_GEN[guardia-larghezze]=muore

# il pristino va DIMOSTRATO, non assunto: se compila_lista_bloccata.cjs fosse gia' manomesso da un giro
# interrotto, ogni "ripristino" riporterebbe il manomesso dicendo "verificato per hash"
# i due .cjs vivono qui accanto e richiedono pdf-lib: senza node_modules il giro direbbe "il PDF mutato
# non e' stato generato" e il verdetto parlerebbe dell'ambiente, non dell'arnese
if [ ! -d "$DIR/node_modules/pdf-lib" ]; then
  echo "  FAIL pdf-lib non installato in $DIR: (cd $DIR && npm ci)"
  echo "  0 passati, 1 falliti (prerequisiti)"; exit 1
fi
if [ ! -f "$MODULO" ]; then
  echo "  FAIL il modulo dell'organizzatore non c'e': $MODULO (THOF_LISTA_MODULO per dirlo dove sta)"
  echo "  0 passati, 1 falliti (prerequisiti)"; exit 1
fi
if [ ! -f "$ROSTER" ]; then
  # il roster non si scrive a mano e non si lascia in giro: se manca, lo PRODUCE il parser dall'export
  # dell'app. Cosi' il negative e' ripetibile da zero, e la copia in /tmp di una sessione precedente non
  # e' un prerequisito (ne' deve diventare un residuo di PII di ragazzi)
  ESPORT="${THOF_LISTA_ESPORT:-$(ls -t "$HOME"/Scaricati/lista_torneo_*.pdf 2>/dev/null | head -1)}"
  if [ -n "$ESPORT" ] && [ -f "$ESPORT" ]; then
    echo "  (roster assente: lo genero dall'export) $ESPORT"
    mkdir -p "$(dirname "$ROSTER")"
    node "$DIR/leggi_roster_lista_bloccata.cjs" "$ESPORT" > "$ROSTER" 2>"$TMP/parser.log" \
      || { sed 's/^/     /' "$TMP/parser.log"
           echo "  FAIL il parser ha rifiutato l'export: $ESPORT"
           echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }
  fi
fi
if [ ! -f "$ROSTER" ]; then
  echo "  FAIL il roster non c'e' e non ho un export dell'app da leggere: esportare la Lista Tornei da"
  echo "       ListeTornei.vue e dirlo con THOF_LISTA_ESPORT (oppure THOF_LISTA_ROSTER per un roster gia' pronto)"
  echo "  0 passati, 1 falliti (prerequisiti)"; exit 1
fi
if [ ! -f "$ORIGINE" ]; then
  echo "  FAIL compila_lista_bloccata.cjs non trovato"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1
fi
if [ "$(grep -cF -- '__MUTATO__' "$ORIGINE")" != "0" ]; then
  echo "  FAIL compila_lista_bloccata.cjs risulta gia' mutato (__MUTATO__ presente): non parto"
  echo "  0 passati, 1 falliti (prerequisiti)"; exit 1
fi

for i in "${!GIRI[@]}"; do
  nome=${GIRI[$i]}; coppie=${M_COPPIE[$i]}
  atteso_t=${M_ATTESO_TESTO[$i]}; atteso_i=${M_ATTESO_INCHIOSTRO[$i]}
  echo "== giro ${nome}: ${M_DESCR[$i]}"

  copia=$TMP/compila-$nome.cjs
  cp "$ORIGINE" "$copia"
  ok_coppie=0
  IFS="$COPPIE" read -r -a PAR <<< "$coppie"
  for coppia in "${PAR[@]}"; do
    [ -z "$coppia" ] && continue
    ancora=${coppia%%"$SEP_A"*}; sost=${coppia#*"$SEP_A"}
    n=$(grep -cF -- "$ancora" "$copia")
    if [ "$n" != "1" ]; then
      ck 1 "  àncora \"$ancora\" trovata una sola volta" "trovate $n"; ok_coppie=1; continue
    fi
    python3 - "$copia" "$ancora" "$sost" <<'PY'
import sys
p, a, b = sys.argv[1], sys.argv[2], sys.argv[3]
t = open(p, encoding='utf-8').read()
open(p, 'w', encoding='utf-8').write(t.replace(a, b, 1))
PY
  done
  [ "$ok_coppie" = "1" ] && continue
  # tutte le tappe devono coesistere nel file FINALE, non una per una
  ck "$([ "$(cmp -s "$ORIGINE" "$copia" && echo 0 || echo 1)" = "1" ] && echo 0 || echo 1)" \
     "  la mutazione ha cambiato i byte del sorgente" "il file e' identico al pristino"
  ck "$([ "$(grep -cF -- '__MUTATO__' "$copia")" = "${#PAR[@]}" ] && echo 0 || echo 1)" \
     "  tutte le tappe della mutazione coesistono" "marcatori trovati $(grep -cF -- '__MUTATO__' "$copia") su ${#PAR[@]}"

  pdf=$TMP/$nome.pdf; logt=$TMP/$nome.testo.log; logi=$TMP/$nome.inchiostro.log
  node "$copia" "$MODULO" "$ROSTER" "$pdf" "$SOCIETA" >"$TMP/$nome.gen.log" 2>&1
  rcgen=$?
  gen_atteso=${M_ATTESO_GEN[$nome]:-ok}
  if [ "$gen_atteso" = "muore" ]; then
    # qui il successo E' il rifiuto: un PDF plausibile e falso non va prodotto, va detto perche'
    ck "$([ ! -f "$pdf" ] && [ "$rcgen" != "0" ] && echo 0 || echo 1)" \
       "  il generatore ha RIFIUTATO di produrre il PDF (rc=$rcgen)" "il PDF e' stato scritto lo stesso"
    ck "$([ "$(grep -c 'PREREQUISITO' "$TMP/$nome.gen.log")" -ge 1 ] && echo 0 || echo 1)" \
       "  il rifiuto dice perche'" "nessun PREREQUISITO nel log"
    echo "     $(grep -m1 'PREREQUISITO' "$TMP/$nome.gen.log")"
    continue
  fi
  ck "$([ -f "$pdf" ] && echo 0 || echo 1)" "  il PDF mutato e' stato generato" "rc=$rcgen"
  if [ ! -f "$pdf" ]; then
    # tail -2 mostrava solo il banner "Node.js v26.13.0": un rc=1 senza la causa nominata e' il modo in cui
    # un ambiente rotto viene letto come un verdetto sul test
    echo "     (generazione fallita: $(grep -m1 -E 'Error|PREREQUISITO|Cannot find' "$TMP/$nome.gen.log" 2>/dev/null || tail -1 "$TMP/$nome.gen.log"))"
    continue
  fi

  node "$DIR/verifica_lista_bloccata.cjs" "$pdf" "$ROSTER" "$SOCIETA" >"$logt" 2>&1
  python3 "$DIR/verifica_inchiostro_lista_bloccata.py" "$pdf" "$MODULO" >"$logi" 2>&1
  rt=$(quante "$logt"); ri=$(quante "$logi")

  if [ "${atteso_t#>=}" != "$atteso_t" ]; then
    ck "$([ "$rt" -ge "${atteso_t#>=}" ] && echo 0 || echo 1)" "  TESTO rosso ${rt} (atteso >=${atteso_t#>=})" "$rt"
  else
    ck "$([ "$rt" = "$atteso_t" ] && echo 0 || echo 1)" "  TESTO rosso ${rt} (atteso ${atteso_t})" "$rt"
  fi
  if [ "${atteso_i#>=}" != "$atteso_i" ]; then
    ck "$([ "$ri" -ge "${atteso_i#>=}" ] && echo 0 || echo 1)" "  INCHIOSTRO rosso ${ri} (atteso >=${atteso_i#>=})" "$ri"
  else
    ck "$([ "$ri" = "$atteso_i" ] && echo 0 || echo 1)" "  INCHIOSTRO rosso ${ri} (atteso ${atteso_i})" "$ri"
  fi
  # una mutazione che non muove nessun verdetto non ha testato niente
  ck "$([ "$rt" != "0" ] || [ "$ri" != "0" ] && echo 0 || echo 1)" \
     "  almeno un verificatore si e' mosso" "nessuno dei due ha visto il difetto"
done

echo
ck "$([ "$(sha256sum "$ORIGINE" | cut -d' ' -f1)" = "$PRISTINO_SHA" ] && echo 0 || echo 1)" \
   "compila_lista_bloccata.cjs e' ancora il pristino verificato all'inizio" "hash cambiato"

echo
echo "  $pass passati, $fail falliti"
[ "$fail" = "0" ] || exit 1
