#!/usr/bin/env bash
# negative_sezioni_tornei.sh — le asserzioni nuove di ui_convocazioni_torneo.cjs sanno fallire?
#
# Il 25/11/2026 il mister dei 2016 ha segnalato che dal menu a tendina vedeva "tutto il resto dei tornei".
# La toppa ha TRE pezzi, non uno, e questo file ha un giro per pezzo:
#   (1) il menu a tendina tolto a chi non vede tutte le categorie        -> giro `tendino-a-tutti`
#   (2) `filtroCategoria`, che azzera il filtro arrivato da /tornei/<id> -> giro `clamp-tolto`
#   (3) la whitelist applicata anche al ramo `extra` di costruisciSezioni-> giro `whitelist-null`
# piu' un quarto giro, `difesa-cliente-tolta`, che toglie (2) e (3) insieme.
#
# Perche' quattro giri e non due, e perche' il terzo quasi non c'entrava. La prima versione di questo file
# aveva (3) come giro da-vedere-rosso e ha detto **55 passati, 0 falliti**: verde. Non era l'arnese rotto,
# era una mia assunzione falsa. Con l'URL su /tornei/19 il ramo principale di costruisciSezioni ha gia' la
# sua guardia (`if (filtro && id !== filtro) return`), quindi la whitelist non e' l'unica difesa e toglierla
# non muove niente. La whitelist e' l'unica guardia solo quando il filtro NON c'e', e c'e' una terza porta
# per arrivarci: /tornei/:id accetta un id qualsiasi, e con un id non numerico `categoriaFiltro` resta ''
# (Number('senza-filtro') e' NaN). Da li' il ramo principale itera tutte le categorie operative -- che
# GET /categorie/all restituisce intere a chiunque abbia un login -- e senza `okSezione` il mister vede le
# sezioni degli altri. Il test ora apre anche quell'URL, e il giro (3) diventa rosso li'.
#   Un'asserzione che non si muove davanti al difetto che dovrebbe vedere non e' un'asserzione: o si trova
# lo scenario dove si muove, o si toglie. Questa l'ha trovato il negative, non la sua scrittura.
#
# Perche' si muta il chunk e non il sorgente: Tornei.vue e' un SFC compilato, il browser esegue
# `assets/Tornei-<hash>.js`. Cambiare il .vue senza rebuild non porta niente davanti al browser -- falso
# verde gia' pagato sul caso `whitelist` della lavagna. Il nome dello chunk va SCOPERTO a ogni uso (porta
# l'hash dei contenuti) e mai copiato da un ambiente all'altro.
#
# Tre difetti di una versione precedente di QUESTO file, perche' sono il tipo di cosa che si ripresenta:
#  (1) REPO va calcolato PRIMA dell'exec sulla copia di se stesso e riletto con `:=`: dopo, BASH_SOURCE e'
#      il mktemp in /tmp e REPO diventa `/`, il wrapper non esiste, bash risponde 127 e il giro dice
#      "nessun riepilogo" per colpa dell'arnese. Un rc=127 non e' mai un verdetto sul test.
#  (2) Il separatore dei campi NON puo' essere `|` quando una sostituzione contiene `||!0`: i campi si
#      spostano, la mutazione diventa JS sgrammaticato e il giro "vede rosso" per la ragione sbagliata.
#      Le sostituzioni stanno quindi in array paralleli, senza parsing.
#  (3) `ck`/`ckVero` di ui_convocazioni_torneo.cjs stampano `ok` seguito da TRE spazi e `FAIL` da uno. Il
#      check dei verdi cercava `"ok $a"` con uno spazio: non matchava MAI, quindi ogni giro accusava le
#      asserzioni da-conservare-verdi di non essere mai state eseguite, mentre i rossi (un solo spazio)
#      matchavano. Da qui `tr -s ' '` su log e ago. **Uno zero che arriva dal modo in cui cerchi non e'
#      un'assenza** (gia' scritto in AGENTS.md per i marker della lavagna).
set -u

DEV="root@192.168.178.133"
KEY="$HOME/.ssh/id_ed25519_dev"
BASE="http://192.168.178.133:3000"
# `:=` e non `=`: dopo l'exec sulla copia di se stesso BASH_SOURCE e' il mktemp in /tmp, e ricalcolare qui
# darebbe `/` -- il difetto (1). Il valore giusto arriva dall'invocazione originale, esportato sotto.
: "${REPO:=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
export REPO
LOGDIR="/tmp/opencode/neg_sezioni"
PIDFILE="/tmp/opencode/negative_sezioni_tornei.pid"

# ------------------------------------------------------------------- una copia di se stesso
# bash legge lo script dal file in modo incrementale: modificarlo mentre un giro gira lo fa morire su una
# riga che `bash -n` dichiarava valida, e l'esecuzione interrotta non ripristina (lezione di
# negative_tornei_scope.sh, pagata due volte)
if [ -z "${NEG_SEZIONI_COPIA:-}" ]; then
  TMP="$(mktemp /tmp/opencode/neg_sezioni_esec_XXXXXX.sh)"
  cp "${BASH_SOURCE[0]}" "$TMP"; chmod +x "$TMP"
  NEG_SEZIONI_COPIA=1 exec bash "$TMP" "$@"
fi
[ -f "$REPO/scripts/test/verifica_ui_convocazioni_torneo.sh" ] || { echo "  FAIL wrapper non trovato in $REPO"; exit 1; }

# ------------------------------------------------------------------- mutua esclusione
if [ -f "$PIDFILE" ]; then
  OLD="$(cat "$PIDFILE" 2>/dev/null || true)"
  if [ -n "$OLD" ] && kill -0 "$OLD" 2>/dev/null; then
    echo "Un altro giro e' gia' in corso (pid $OLD). Due esecuzioni sovrapposte sono due verdetti senza"
    echo "valore, e una delle due puo' ripristinare il chunk durante l'altra."
    exit 1
  fi
  rm -f "$PIDFILE"
fi
echo $$ > "$PIDFILE"

# Non basta `pgrep -f "negative_"`: la riga di comando che HA lanciato questo script contiene il suo nome,
# quindi il guardiano bloccava se stesso (gemello del `pkill -f` gia' registrato). Si esclude la famiglia di
# processi di QUESTO negative, non tutto cio' che ha una parola nel cmdline.
# Uno snapshot SOLO, con pid/ppid/pgid/eta'/cmdline letti insieme. La versione precedente contava con una
# `pgrep` e ristampava con una `ps` PER CANDIDATO dopo: il processo poteva essere gia' morto e il blocco
# restava un pid muto (successo davvero il 30/11/2026 nel file fratello negative_copia_allenamenti.sh, dove
# "c'e' 1 processo in corso" senza dire quale ha fatto correggere l'arnese tre volte inseguendo un falso
# allarme). Il pgid in piu' copre i fork transitori: il processo che bash crea per una command substitution
# vive qualche millisecondo con la cmdline DEL PADRE e pid proprio
MIO_PGID="$(ps -o pgid= -p $$ 2>/dev/null | tr -d '[:space:]')"
SNAP="$(ps -eo pid=,ppid=,pgid=,etimes=,args= 2>/dev/null \
        | grep -E 'run_suite_dev|verifica_ui_|negative_' | grep -vE 'grep -E|ps -eo ')"
ALTRI=0; ESTERNI=""
while read -r q pp_q pgid_q et_q resto; do
  [ -n "${q:-}" ] || continue
  [ "$q" = "$$" ] && continue
  [ "${pgid_q:-}" = "$MIO_PGID" ] && continue
  case "$resto" in *negative_sezioni_tornei*|*neg_sezioni_esec*) continue ;; esac
  ALTRI=$((ALTRI + 1))
  ESTERNI="$ESTERNI    pid=$q ppid=$pp_q eta=${et_q}s  ${resto:0:130}"$'\n'
done <<< "$SNAP"
if [ "$ALTRI" -gt 0 ]; then
  echo "Attenzione: $ALTRI test stanno gia' girando su DEV (pgid mio=$MIO_PGID). Questo negative pesta il"
  echo "chunk servito: due esecuzioni sovrapposte non sono 'piu' lente', sono due verdetti senza valore."
  printf '%s' "$ESTERNI"
  exit 1
fi

dev()    { ssh -n -o ConnectTimeout=15 -i "$KEY" "$DEV" "$@"; }
# Senza -n qui: serve lo stdin per caricare il file. `docker cp` vuole un file regolare (non /dev/stdin) e
# `ssh -n` chiude lo stdin: le due cose insieme non funzionano.
dev_in() { ssh -o ConnectTimeout=15 -i "$KEY" "$DEV" "$@"; }
carica_chunk() {
  dev_in "cat > /tmp/chunk_mutato.js" < "$1"
  dev "f=\$(docker ps -qf name=frontend); docker cp /tmp/chunk_mutato.js \$f:/usr/share/nginx/html/assets/$CHUNK"
}

CHUNK="$(dev 'f=$(docker ps -qf name=frontend); docker exec $f sh -c "ls /usr/share/nginx/html/assets/ | grep ^Tornei- | grep \.js\$"' | tr -d '\r\n')"
if ! printf '%s' "$CHUNK" | grep -qE '^Tornei-[A-Za-z0-9_-]+\.js$'; then
  echo "  FAIL non trovo lo chunk dei tornei nel container (scoperto: '$CHUNK')"; exit 1
fi
echo "chunk servito: $CHUNK   (nome scoperto ora, mai copiato da un altro ambiente)"

mkdir -p "$LOGDIR"
PREISTINO="$LOGDIR/pristino-$CHUNK"
# Il backup si fa SEMPRE da zero: `[ -f bk ] || cp` riusa un pristino stantio e ogni ripristino riporta
# quello dicendo "verificato per hash"
dev "f=\$(docker ps -qf name=frontend); docker exec \$f cat /usr/share/nginx/html/assets/$CHUNK" > "$PREISTINO"
PRISTINO_SHA="$(sha256sum "$PREISTINO" | cut -d' ' -f1)"
[ -s "$PREISTINO" ] || { echo "  FAIL chunk pristino vuoto"; exit 1; }
echo "pristino: $PRISTINO_SHA  ($(wc -c < "$PREISTINO") byte)"

# Se questo script viene ucciso a meta' -- SIGTERM, terminale chiuso, il timeout di chi lo lancia -- la
# mutazione RESTA nel container. E' successo davvero il 25/11/2026: interrotto a 60 secondi, i byte serviti
# erano 51670 contro i 51666 del pristino. Il trap ripristina, in silenzio per non sporcare il verdetto.
MUTATO_IN_CORSO=0
ripristina_in_uscita() {
  if [ "$MUTATO_IN_CORSO" = "1" ]; then
    echo "  (interruzione rilevata: riporto il pristino nel container)" >&2
    carica_chunk "$PREISTINO" >/dev/null 2>&1
  fi
  rm -f "$PIDFILE"
}
trap 'ripristina_in_uscita' EXIT INT TERM

# ------------------------------------------------------------------- i giri, in array paralleli
US=$'\x1f'   # separatore fra le coppie della stessa mutazione (le sostituzioni contengono `|`, `?`, `&&`)
NOMI=( "tendino-a-tutti" "clamp-tolto" "whitelist-null" "difesa-cliente-tolta" "scope-senza-filtro" "scope-a-tutti" )
# NIENTE backtick dentro le doppie virgolette: `filtroCategoria` qui dentro e' una SOSTITUZIONE DI COMANDO,
# bash ha eseguito "filtroCategoria" (=> "comando non trovato") e la riga stampata perdeva il pezzo.
MOTIVI=(
  "il menu a tendina offerto anche a chi non vede tutte le categorie (la segnalazione del mister dei 2016)"
  "il filtro dall'URL applicato anche quando non e' una categoria di chi guarda (filtroCategoria deve azzerarlo)"
  "la whitelist delle sezioni mai applicata (il comportamento dell'amministratore dato a tutti)"
  "tolte INSIEME la guardia sull'URL e la whitelist: e' lo stato in cui le sezioni non sono protette da nulla"
  "scopeUsato che ignora il tendino (il codice di prima del 30/11): con il menu su una categoria la pagina chiede mie_categorie, e per un admin con una categoria assegnata il server interseca {27} con 19 -> lista vuota, pagina bianca"
  "la guardia su puoVedereTutte saltata nello scope: lo scope del responsabile chiesto anche da chi non lo ha (il backend lo ignora, ma il client che lo chiede e' l'altra meta' del 'sembra che possa tutto' segnalato il 25/11)"
)
ANCORE=(
    # LE ANCORE SONO REGEX SULLA FORMA, NON LETTERALI MINIFICATI. La prima versione le aveva letterali
    # ("const e=G.value;return e&&e.includes(String(o))?o:null", i nomi del build del 25/11) e sul chunk
    # servito il 30/11 sono risultate ZERO occorrenze: il minificatore aveva rinominato G->we, e->a, o->a,
    # e la condizione era anche cresciuta (oggi e' `a&&(Ce.value||ee.value.length&&ee.value.map(String)
    # .includes(String(a)))`). Un'ancora letterale che muore al rebuild non avvisa: i giri falliscono per
    # colpa dell'arnese e il verdetto non dice piu' nulla sul test. Qui gli identificatori si CATTURANO
    # con ([\w$]+) e si rimettono nella sostituzione con \1/\2: il rinomino non conta piu'
    '([\w$]+)\.ruolo\)==="segreteria"'
    '([\w$]+)=([\w$]+)\.value;return \1&&\(.*?\)\?\1:null'
    '([\w$]+)=([\w$]+)&&\2\.length\?\2\.map\(String\):null'
    '([\w$]+)=([\w$]+)\.value;return \1&&\(.*?\)\?\1:null'"${US}"'([\w$]+)=([\w$]+)&&\2\.length\?\2\.map\(String\):null'
    '([\w$]+)\.value&&\(([\w$]+)\.value\|\|([\w$]+)\.value\)\?"tutte_categorie":"mie_categorie"'
    '([\w$]+)\.value&&\(([\w$]+)\.value\|\|([\w$]+)\.value\)\?"tutte_categorie":"mie_categorie"'
)
SOSTS=(
  '\1.ruolo)==="segreteria"||!0'
  '\1=\2.value;return \1'
  '\1=null'
  '\1=\2.value;return \1'"${US}"'\1=null'
  '\1.value&&\2.value?"tutte_categorie":"mie_categorie"'
  # La sostituzione del giro 6 usa "!0?" e non la stringa secca "tutte_categorie": quella esiste GIA' nel
  # pristino (sta dentro l'àncora), e il prerequisito del file rifiuta una sostituzione gia' presente --
  # perche' sarebbe una mutazione che non cambia niente, cioe' un giro verde senza valore. NOTARE il cancelletto:
  # la prima versione di questo commento era scritta con due barre, che in bash NON e' un commento ma una
  # PAROLA dell'array; conteneva anche una sostituzione di comando, cosi' bash ha eseguito quel testo e SOSTS
  # e' uscita con un elemento invece di sei. "bash -n" non dice niente perche' la sintassi e' legale: e' il
  # giro che sarebbe partito verde senza misurare niente
  '!0?"tutte_categorie":"mie_categorie"'
)
# etichette separate da a-capo (i testi sono lunghi e non contengono mai un a-capo)
ROSSI[0]=$'il mister NON ha il menu a tendina delle categorie\nil mister NON ha l\'interruttore "tutte le categorie della società"\nnemmeno da li\' ha il menu a tendina delle categorie'
VERDI[0]=$'il mister arriva col titolo "Convocazioni Tornei"\nnessuna sezione di categorie che non segue'
ROSSI[1]=$'e al server non chiede una categoria che non segue'
VERDI[1]=$'il mister NON ha il menu a tendina delle categorie\ne non gli compare nessuna sezione di categorie che non segue'
ROSSI[2]=$'e la whitelist delle sezioni lo tiene dentro le sue categorie\ncon tutte le sue sezioni e nessuna in piu\'\ne non gli compare nessuna sezione di categorie che non segue'
VERDI[2]=$'il mister NON ha il menu a tendina delle categorie\ne al server non chiede una categoria che non segue'
# `le sue sezioni restano tutte e sole` sta fra le VERDI di questo giro, di proposito: con entrambe le difese
# tolte, su /tornei/26 le sezioni diventano UNA (quella sbagliata, 2015 - Esordienti) e il CONTEGGIO torna
# quindi giusto. E' la prova scritta che il conteggio non e' l'asserzione che lavora -- quella che lavora e'
# il confronto delle ETICHETTE con le sue categorie. Togliendo quelle, questo giro resterebbe verde su un
# difetto reale
ROSSI[3]=$'e non gli compare nessuna sezione di categorie che non segue\ne la whitelist delle sezioni lo tiene dentro le sue categorie\ncon tutte le sue sezioni e nessuna in piu\''
VERDI[3]=$'il mister NON ha il menu a tendina delle categorie\nil mister arriva col titolo "Convocazioni Tornei"\nle sue sezioni restano tutte e sole'
# Quinto giro (30/11/2026, l'angolo morto del tendino sull'admin). Con il responsabile DI PROVA, che non ha
# categorie assegnate, `mie_categorie` resta "tutto" (il backend: chi vede tutti e non ha categorie vede
# tutto), quindi questo giro fa ROSSO UNA SOLA asserzione -- quella sulla query. Le altre quattro stanno fra
# le da-conservare-verdi apposta: dimostra che e\' la richiesta cio\' che discrimina, non la vista. Su un
# admin CON una categoria (id 15 su PROD) la stessa mutazione biancherebbe anche la pagina
ROSSI[4]=$'scegliendo una categoria la richiesta chiede QUELLA categoria e scope=tutte_categorie, nella STESSA query'
VERDI[4]=$'e la scelta non viene dipinta come se fosse "tutte le categorie": una sola sezione\nla sezione dipinta e\' quella della categoria scelta\ne le card restano dipinte (non è la pagina bianca del 30/11)\nil mouse-over dell\'interruttore nomina la categoria scelta invece di dire una delle due frasi vecchie\ne non dice "Stai vedendo tutti i tornei della società" mentre ne mostra una sola'
# Sesto giro: la GUARDIA sullo scope, non il suo uso. Il backend ignora `tutte_categorie` a chi non e'
# coperto da _vede_tutti_i_tornei (lo misura test_tornei_scope.sh), quindi qui non si misura un furto di
# dati: si misura che il client NON lo chieda nemmeno -- che e' l'altra meta' del "sembra che possa tutto"
# che il mister dei 2016 ha segnalato il 25/11. Le due asserzioni del mister stanno in
# ui_convocazioni_torneo.cjs, quella del responsabile in ui_tornei.cjs: per questo il giro legge il log UNICO
# delle due pagine
ROSSI[5]=$'e non si prende lo scope dell\'amministratore\ne nemmeno qui si prende lo scope dell\'amministratore\ne non chiede scope=tutte_categorie di sua iniziativa'
VERDI[5]=$'il mister NON ha il menu a tendina delle categorie\nil mister arriva col titolo "Convocazioni Tornei"'

# ------------------------------------------------------------------- guardia strutturale, a costo zero
# Prima di qualunque SSH: se gli array non sono in numero, o un giro non dichiara ne' rossi ne' verdi, il
# verdetto di quel giro non significa niente. E' qui (e non solo nel prerequisito sui byte) perche' il
# difetto vero di questi array e' banalmente umano: un commento scritto con le barre al posto del
# cancelletto ha trasformato SOSTS in un array da uno elemento, e "bash -n" non lo dice -- lo direbbe il
# giro, ma dopo venti secondi di SSH e con in mano un "nessun rosso" senza valore
STRUTTURALE=0
if [ "${#NOMI[@]}" != "${#MOTIVI[@]}" ] || [ "${#NOMI[@]}" != "${#ANCORE[@]}" ] || [ "${#NOMI[@]}" != "${#SOSTS[@]}" ]; then
  echo "  FAIL gli array dei giri non sono in numero: NOMI=${#NOMI[@]} MOTIVI=${#MOTIVI[@]} ANCORE=${#ANCORE[@]} SOSTS=${#SOSTS[@]}"
  echo "         Di solito e' una virgolette/parentesi sbagliata o un commento non commentato dentro l'array."
  STRUTTURALE=1
fi
for i in "${!NOMI[@]}"; do
  nr=$(printf '%s' "${ROSSI[$i]}" | grep -c . || true)
  nv=$(printf '%s' "${VERDI[$i]}" | grep -c . || true)
  [ "$nr" -ge 1 ] || { echo "  FAIL ${NOMI[$i]}: nessuna asserzione che DEVE diventare rossa (il giro non misurerebbe niente)"; STRUTTURALE=1; }
  [ "$nv" -ge 1 ] || { echo "  FAIL ${NOMI[$i]}: nessuna asserzione da conservare verde (non si accorgerebbe di una mutazione non discriminatoria)"; STRUTTURALE=1; }
done
if [ "$STRUTTURALE" = "1" ]; then
  echo "  0 passati, 1 falliti (struttura dei giri) — nessun giro eseguito"
  exit 1
fi

# ------------------------------------------------------------------- le verifiche sul log
# In UNA funzione, perche' deve essere QUEL codice a essere eseguito dall'autoprovatura e dal --log, non una
# copia dei suoi grep (lezione di negative_lavagna.sh). "Non e' fra le rosse" non e' un verde: e' un'assenza.
# `tr -s ' '` perche' `ck` stampa `ok` + TRE spazi e `FAIL` + uno: senza normalizzare, il check dei verdi non
# matcha mai e accusa di "mai eseguita" un'asserzione perfettamente verde (difetto (3) in testa al file).
controlla_log() {
  local caso="$1" log="$2" rossi="$3" verdi="$4" rc="${5:-0}" problema=0 a norm
  if [ ! -s "$log" ]; then echo "    FAIL '$caso': log vuoto"; return 1; fi
  if [ "$rc" = "127" ] || [ "$rc" = "126" ]; then
    echo "    FAIL '$caso': rc=$rc, il wrapper NON e' partito. Non e' un verdetto sul test, e' l'arnese rotto."
    return 1
  fi
  norm="$(sed 's/^[[:space:]]*//' "$log" | tr -s ' ')"
  printf '%s\n' "$norm" | grep -qE "^[0-9]+ passati, [0-9]+ falliti" || {
    echo "    FAIL '$caso': nessun riepilogo nel log (test rotto), rc=$rc"; problema=1; }
  # La console DEVE essere vuota perche' il giro sia credibile, non per estetismo: nel giro
  # `difesa-cliente-tolta` del 25/11/2026 sono comparsi 14 `Failed to load resource:
  # net::ERR_ADDRESS_UNREACHABLE`. Se DEV diventa irraggiungibile a meta' giro, le asserzioni "non c'e'"
  # restano verdi perche' non c'era niente da vedere -- che e' il falso verde, non un dettaglio di rumore.
  # (Il perche' prima non si vedeva QUALE risorsa: il collettore CDP teneva solo entry.text, ora anche url)
  local riga_console err_console
  riga_console="$(printf '%s\n' "$norm" | grep -E "^[0-9]+ passati, [0-9]+ falliti, [0-9]+ errori in console" | tail -1)"
  err_console="$(printf '%s' "$riga_console" | sed -n 's/.*, \([0-9]*\) errori in console.*/\1/p')"
  if [ -n "$err_console" ] && [ "$err_console" != "0" ]; then
    echo "    FAIL '$caso': $err_console errori in console -- il giro NON e' credibile (risorse non caricate"
    echo "         = asserzioni 'non c'e'' verdi per assenza). Le righe della console sono nel log $log"
    problema=1
  fi
  while IFS= read -r a; do
    [ -z "$a" ] && continue
    printf '%s\n' "$norm" | grep -qF "FAIL $a" || {
      echo "    FAIL '$caso': '$a' NON e' diventata rossa -- l'asserzione non ha testato niente"; problema=1; }
  done <<< "$rossi"
  while IFS= read -r a; do
    [ -z "$a" ] && continue
    printf '%s\n' "$norm" | grep -qF "ok $a" || {
      echo "    FAIL '$caso': '$a' non compare come riga ok -- o e' rossa, o non e' mai stata eseguita"; problema=1; }
  done <<< "$verdi"
  return $problema
}

if [ "${1:-}" = "--log" ]; then
  shift; CASO="$1"; LOG="$2"; RC="${3:-0}"
  for i in "${!NOMI[@]}"; do
    [ "${NOMI[$i]}" = "$CASO" ] && { controlla_log "$CASO" "$LOG" "${ROSSI[$i]}" "${VERDI[$i]}" "$RC"; exit $?; }
  done
  echo "caso '$CASO' sconosciuto"; exit 2
fi

# ------------------------------------------------------------------- il pristino va DIMOSTRATO, prima dei giri
# ------------------------------------------------------------------- L'UNICO engine delle ancore
# Un solo posto dove le ancore si leggono e si applicano, perche' il PREREQUISITO e il GIRO devono eseguire
# lo stesso identico codice. Il 30/11/2026, dopo la migrazione delle ancore a REGEX sulla forma, il
# prerequisito era rimasto a `grep -oF` (letterale) e diceva "ancora trovata 0 volte" su sei ancore perfette:
# misurato con re.findall, ognuna compare UNA volta. Stessa classe del richiamo gia' scritto negli array
# ("count() le leggerebbe come testo letterale e non le troverebbe MAI, e il giro cadrebbe accusando
# l'arnese"): quando un conteggio vive in due posti, uno dei due invecchia al rebuild successivo.
#   $1 = pristino   $2 = file mutato da scrivere (`-` = convalida sola)   $3 = file dove scrivere le
#   sostituzioni RESE   $4.. = coppie interlacciate (ancora, sostituzione)
# Le sostituzioni RESE (backref gia' espansi) finiscono in un file perche' il giro deve cercare la mutazione
# nei byte SERVITI con `grep -F`: il testo da cercare e' quello che il minificatore ha davvero scritto, non
# "\1=\2.value", che come letterale non esiste in nessun file e avrebbe fatto fallire tutti i giri con un
# "queste sostituzioni non sono nei byte serviti" figlio dell'arnese.
engine_ancore() {
  python3 - "$@" <<'PY'
import re, sys
a = sys.argv[1:]
src, dst, rese_out = a[0], a[1], a[2]
coppie = a[3:]
# Zero coppie NON e' un verde: e' "non mi hai chiesto di mutare niente". Trovato il 30/11/2026 dalla sonda di
# pre-verifica, che per un eval fallito si e' ritrovata gli array vuoti e ha visto l'engine scrivere una copia
# IDENTICA del chunk uscendo 0 -- sei "DIFETTO: byte identici" inventati su un arnese giusto. Il `% 2 == 0` da
# solo lasciava passare il vuoto, perche' 0 e' pari
assert coppie, "nessuna coppia ancora/sostituzione: il giro non misurerebbe niente (array non caricati?)"
assert len(coppie) % 2 == 0, "ancore e sostituzioni non in numero pari: %d argomenti" % len(coppie)
t = open(src, encoding="utf-8").read()
rese = []
for k in range(0, len(coppie), 2):
    da, s = coppie[k], coppie[k + 1]
    try:
        m = re.search(da, t)
    except re.error as e:
        sys.stderr.write("  FAIL ancora non compilabile (%s): %s\n" % (da, e)); sys.exit(3)
    n = len(re.findall(da, t))
    assert n == 1, "ancora trovata %d volte (attesa 1): %s" % (n, da)
    assert m is not None, "re.search non trova un'ancora che re.findall conta %d: impossibile" % n
    reso = re.sub(da, s, m.group(0))          # cosa andra' davvero nel file
    prima = t
    t, kk = re.subn(da, s, t)
    assert kk == 1, "sostituzione applicata %d volte (attesa 1): %s" % (kk, da)
    # il "la sostituzione e' GIA' nel pristino" di una volta, reso per-coppia: se il testo reso coincide con
    # cio' che sostituisce, la mutazione non cambia niente e il giro sarebbe verde senza misurare nulla
    assert t != prima, "la sostituzione non cambia i byte (e' gia' nel pristino?): %s -> %s" % (da, s)
    rese.append(reso)
if dst and dst != "-":
    open(dst, "w", encoding="utf-8").write(t)
open(rese_out, "w", encoding="utf-8").write("\x1f".join(rese) + "\n")
PY
}


echo; echo "=== pristino: ogni àncora deve comparire UNA sola volta e la sostituzione non deve esserci ==="
PREREQ=0
for i in "${!NOMI[@]}"; do
  IFS="$US" read -r -a AN <<< "${ANCORE[$i]}"
  IFS="$US" read -r -a SO <<< "${SOSTS[$i]}"
  if [ "${#AN[@]}" != "${#SO[@]}" ]; then
    echo "  FAIL ${NOMI[$i]}: ${#AN[@]} ancore contro ${#SO[@]} sostituzioni"; PREREQ=1; continue
  fi
  COPPIE=()
  k=0
  while [ "$k" -lt "${#AN[@]}" ]; do COPPIE+=("${AN[$k]}" "${SO[$k]}"); k=$((k + 1)); done
  # dst="-": convalida sola, niente file mutato. Le sostituzioni RESE escono in un file e restano li' per il
  # giro, cosi' il byte-check sui byte serviti cerca la STESSA stringa che l'engine ha scritto
  if ! engine_ancore "$PREISTINO" - "$LOGDIR/rese.$i" "${COPPIE[@]}"; then
    echo "  FAIL ${NOMI[$i]}: àncora o sostituzione non valida (vedi il FAIL qui sopra)"
    echo "         Il chunk e' cambiato: aggiornare l'àncora, non il verdetto."
    PREREQ=1
  elif [ ! -s "$LOGDIR/rese.$i" ]; then
    echo "  FAIL ${NOMI[$i]}: l'engine non ha prodotto le sostituzioni rese: il byte-check del giro sarebbe verde per assenza"
    PREREQ=1
  else
    echo "  ok   ${NOMI[$i]}: ${#AN[@]} àncora/e uniche, sostituzioni che cambiano i byte"
  fi
done
if [ "$PREREQ" = "1" ]; then echo; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; fi

# ------------------------------------------------------------------- i giri
TOT_FAIL=0
ripristina() {
  carica_chunk "$PREISTINO"
  if curl -s "$BASE/assets/$CHUNK" | cmp -s - "$PREISTINO"; then
    MUTATO_IN_CORSO=0
    echo "  ripristino verificato: i byte serviti sono byte-identici al pristino"
    return 0
  fi
  echo "  FAIL ripristino: i byte serviti NON coincidono con il pristino ($PRISTINO_SHA)"
  return 1
}

for i in "${!NOMI[@]}"; do
  nome="${NOMI[$i]}"; motivo="${MOTIVI[$i]}"
  IFS="$US" read -r -a AN <<< "${ANCORE[$i]}"
  IFS="$US" read -r -a SO <<< "${SOSTS[$i]}"
  echo; echo "=== giro: $nome ==="
  echo "    difetto rimesso: $motivo"
  MUTO="$LOGDIR/$nome-$CHUNK"
  # Le coppie vanno passate INTERLACCIATE (da1 a1 da2 a2), non "tutte le àncore e poi tutte le sostituzioni":
  # con i giri ad àncora singola le due cose coincidevano e il bug non si vedeva, mentre al quarto giro python
  # riceveva (àncora1, àncora2) come prima coppia e moriva con "ancora trovata 0 volte".
  COPPIE=()
  k=0
  while [ "$k" -lt "${#AN[@]}" ]; do COPPIE+=("${AN[$k]}" "${SO[$k]}"); k=$((k + 1)); done
  # NON una copia del python: chiami l'engine del prerequisito, cosi' un'ancora che passa li' passa anche qui
  if ! engine_ancore "$PREISTINO" "$MUTO" "$LOGDIR/rese.$i" "${COPPIE[@]}"; then
    echo "  FAIL l'engine ha rifiutato il giro $nome: le àncore non valgono piu' sul chunk servito"
    TOT_FAIL=1; continue
  fi
  [ -s "$MUTO" ] || { echo "  FAIL la mutazione non e' partita"; TOT_FAIL=1; ripristina || TOT_FAIL=1; continue; }
  if cmp -s "$MUTO" "$PREISTINO"; then
    echo "  FAIL la mutazione non cambia i byte del file: non ha testato niente"; TOT_FAIL=1; continue
  fi

  carica_chunk "$MUTO"; MUTATO_IN_CORSO=1
  # la mutazione va verificata nei byte SERVITI: "ho mutato un file che il browser non legge" darebbe un
  # giro verde senza valore
  SERVITO="$(curl -s "$BASE/assets/$CHUNK")"
  IFS="$US" read -r -a RE < "$LOGDIR/rese.$i"
  k=0; mancante=""
  while [ "$k" -lt "${#RE[@]}" ]; do
    # il testo RESO, non "${SO[$k]}": quello contiene i backref \1 \2 e come letterale non esiste nel chunk
    printf '%s' "$SERVITO" | grep -qF -- "${RE[$k]}" || mancante="$mancante ${RE[$k]}"
    k=$((k + 1))
  done
  if [ -n "$mancante" ]; then
    echo "  FAIL queste sostituzioni non sono nei byte serviti:$mancante"
    TOT_FAIL=1; ripristina || TOT_FAIL=1; continue
  fi
  echo "  tutte le sostituzioni presenti nei byte serviti: verificata"

  # DUE pagine, non una: i giri sotto prendevano asserzioni solo da `ui_convocazioni_torneo.cjs` (il mister),
  # mentre il giro `scope-senza-filtro` gioca su asserzioni di `ui_tornei.cjs` (il responsabile) -- stesse
  # chunk mutata, due utenti diversi. Eseguirne uno solo avrebbe detto "non compare come riga ok" per colpa
  # dell'arnese, non dell'app. In SEQUENZA: due Chrome che si pestano i dati di prova sono due verdetti
  # senza valore (regola gia' scritta per la suite)
  bash "$REPO/scripts/test/verifica_ui_convocazioni_torneo.sh" > "$LOGDIR/$nome.mister.log" 2>&1
  RC1=$?
  bash "$REPO/scripts/test/verifica_ui_tornei.sh" > "$LOGDIR/$nome.resp.log" 2>&1
  RC2=$?
  RC=1
  if [ "$RC1" = "0" ] && [ "$RC2" = "0" ]; then RC=0; fi
  if [ "$RC1" = "127" ] || [ "$RC1" = "126" ] || [ "$RC2" = "127" ] || [ "$RC2" = "126" ]; then RC=127; fi
  cat "$LOGDIR/$nome.mister.log" "$LOGDIR/$nome.resp.log" > "$LOGDIR/$nome.log"
  grep -E "[0-9]+ passati, [0-9]+ falliti" "$LOGDIR/$nome.log" | sed 's/^/    /'
  controlla_log "$nome" "$LOGDIR/$nome.log" "${ROSSI[$i]}" "${VERDI[$i]}" "$RC" || TOT_FAIL=1

  ripristina || TOT_FAIL=1
done

echo
if [ "$TOT_FAIL" = "0" ]; then
  echo "VERDETTO: ${#NOMI[@]} giri: rosso dove doveva diventare rosso, verde (ed eseguito) dove doveva restare verde."
  echo "  0 passati, 0 falliti"; exit 0
else
  echo "VERDETTO: almeno un giro non ha misurato quello che dichiarava di misurare."
  echo "  0 passati, 1 falliti"; exit 1
fi
