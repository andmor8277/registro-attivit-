#!/usr/bin/env bash
# negative_copia_allenamenti.sh — le asserzioni della PARTE F2 (copia dell'allenamento completo) sanno fallire.
#
# Perche' esiste. `ui_lavagna.cjs` ora ha ~25 asserzioni sulla copia (modale, Aggiungi, Sostituisci, il
# confirm che nomina i persi, la lavagna della card copiata che dipinge). Un'asserzione che non e' MAI stata
# vista rossa non ha testato niente: e' la regola per cui esistono `negative_lavagna.sh` e
# `negative_export_jpeg.sh`. Qui il bersaglio e' la copia, e il bersaglio fisico e' il **chunk servito**
# dentro il container frontend: `Allenamenti.vue` e' un SFC compilato, quindi mutare il file su disco non
# cambia cio' che il browser esegue (l'ho gia' pagato con il caso `whitelist`, verde per motivo sbagliato).
#
# Cosa fa ogni giro:
#   1. scopre il nome del chunk SUL SERVER (mai copiato da un build locale: `VITE_API_URL` cambia l'hash);
#   2. lo copia FUORI dal container e ne verifica la coincidenza byte-a-byte DENTRO (un backup stantio
#      ripristinerebbe un file diverso da quello in esecuzione);
#   3. applica UNA sostituzione a forma di regex sul testo minificato (le ancore sono sulla FORMA, perche'
#      il minificatore rinomina le variabili a ogni build e un'àncora letterale muore in silenzio);
#   4. asserisce che la mutazione e' nei byte **serviti** con curl, non solo "l'ho copiato dentro";
#   5. esegue `verifica_ui_lavagna.sh` e legge il log: le asserzioni che DEVONO essere rosse lo sono, quelle
#      che DEVONO restare verdi compaiono come riga `ok` (non basta "non sono fra le rosse": un'asserzione
#      mai eseguita non e' un verde, e' un'assenza) e il riepilogo c'e';
#   6. ripristina e verifica per hash.
#
# Uso:  bash scripts/test/negative_copia_allenamenti.sh            (tutti i giri)
#       bash scripts/test/negative_copia_allenamenti.sh conferma-generica   (un giro solo)
#
# NON nella suite: vuole Chrome, DEV libera e ~4 minuti a giro. Mai in parallelo con un'altra suite o con
# un deploy (due verdetti che si pestano il container = due verdetti senza valore).
set -u

# --- DIR: la cartella degli script, fissa per TUTTA l'esecuzione. Va calcolata SOLO nel lanciatore, perche'
#     dopo l'exec `$0` e' /tmp/negative_copia_XXXXXX.sh e `dirname` darebbe /tmp: misurato il 30/11/2026 tutti
#     e tre i giri hanno eseguito `bash /tmp/verifica_ui_lavagna.sh` -> "File o directory non esistente"
#     (rc=127), il log del giro era di 66 byte e il negative ha detto NESSUN RIASSUNTO per tre volte. Un
#     rc=127 non e' MAI un verdetto sul test: e' l'arnese che non ha eseguito niente (gia' registrato per
#     negative_sezioni_tornei.sh, lo stesso difetto a distanza di giorni).
#     Non basta nemmeno "ricalcolarlo con ${DIR:-...}" nella copia: una riga di assegnazione eseguita anche
#     li' sovrascrive il valore giusto con /tmp e il `:?` passa lo stesso, perche' il valore e' non-vuoto ma
#     sbagliato. Per questo la copia lo EREDITA dall'ambiente e lo VALIDA, e se non torna si ferma qui --
#     prima di qualsiasi SSH, con il riepilogo, invece di fare tre giri ciechi da quattro minuti
if [ -z "${NEG_COPIA_ESCITA:-}" ]; then
  DIR="$(cd "$(dirname "$0")" && pwd)"; export DIR

  # --- esegue una COPIA di se stesso: bash legge lo script dal file in modo incrementale, quindi modificarlo
  #     mentre un giro gira lo fa morire su una riga che `bash -n` dichiarava valida (gia' successo due volte)
  COPIA=$(mktemp /tmp/negative_copia_XXXXXX.sh)
  cp "$0" "$COPIA"
  NEG_COPIA_ESCITA=1 bash "$COPIA" "$@"
  RC=$?
  rm -f "$COPIA"
  exit $RC
fi
: "${DIR:?DIR non esportato dal lanciatore: i wrapper del test non si troverebbero}"
case "$DIR" in
  */scripts/test) ;;
  *) echo "  BLOCCATO: DIR=$DIR non e' la cartella scripts/test del repo (dopo l'exec sulla copia varrebbe /tmp)"
     echo "  0 passati, 1 falliti (prerequisiti: DIR)"
     exit 1 ;;
esac
for w in verifica_ui_lavagna.sh; do
  [ -f "$DIR/$w" ] || { echo "  BLOCCATO: $DIR/$w non esiste: i giri eseguirebbero un wrapper che non c'e'"; echo "  0 passati, 1 falliti (prerequisiti: wrapper)"; exit 1; }
done
SSH="ssh -i $HOME/.ssh/id_ed25519_dev -o ConnectTimeout=15 root@192.168.178.133"
BASE="${THOF_UI_BASE:-http://192.168.178.133:3000}"
TMP=/tmp/opencode/negative-copia
# pavimento di asserzioni eseguite per giro (il pristino ne esegue 232, misurato il 30/11/2026): serve perche'
# la sola presenza del riepilogo non esclude che un blocco sia stato saltato in silenzio
MIN_ASSERZIONI="${MIN_ASSERZIONI:-180}"
mkdir -p "$TMP"

# guardia di mutua esclusione. "Processo mio" NON si decide dal cmdline (tutta la catena che mi ha lanciato ha
# il nome di questo file li', perche' e' li' che e' stato invocato) e non si decide nemmeno risalendo i padri.
# Tre falsi allarmi diversi, tutti il 30/11/2026, e ciascuno ha insegnato una cosa:
#   (a) la catena degli avi e' piu' lunga del genitore (harness `bash -c` -> subshell -> lanciatore -> copia di
#       se stesso) e ognuno ha il nome del negative nel cmdline: escludere solo $$ e $PPID non basta;
#   (b) un fork TRANSITORIO, il processo che bash crea per la command substitution `$(pgrep ...)`, vive qualche
#       millisecondo con la CMDLINE DEL PADRE (quindi contiene "negative_") e pid proprio, e pgrep lo conta
#       prima che diventi pgrep (che invece si esclude da solo). Gemello del `pgrep -f "http.server 8899"` che
#       matchava la propria riga; il segno era "1 processo" con la FOTO VUOTA, perche' una `ps` PER CANDIDATO e'
#       una gara contro la sua morte;
#   (c) con `setsid` (necessario per non farsi portare via dal gruppo di processi dell'harness a meta' giro) il
#       negative ha SESSIONE e PGID NUOVI, quindi i suoi avi non condividono piu' il pgid: la sola esclusione
#       sul pgid li' contava come "test in corso di un altro" e bloccava il lancio stesso.
# Come si decide adesso, e perche' cosi':
#   - UN SOLO snapshot atomico (`ps -eo` una volta sola: pid, ppid, pgid, eta' e cmdline letti insieme), cosi'
#     il candidato che nominiamo non puo' essere gia' morto quando lo stampiamo;
#   - escludo chi condivide il MIO PGID: figli, sottogusci e i fork delle command substitution della mia
#     invocazione (il caso (b));
#   - escludo i miei AVI, ma SOLO quelli che NOMINANO questo negative. E' il discriminatorio che risolve il
#     dilemma fra (a) e il suo opposto: escludere tutti gli avi avrebbe incluso il daemon dell'harness, che e'
#     avo di qualunque test lanciato da questa sessione, e la guardia non avrebbe piu' beccato proprio niente di
#     quello che deve beccare. Un `run_suite_dev.sh` parallelo e un altro negative non contengono
#     "negative_copia" nel cmdline e restano beccati.
# Apertura nota e accettata: due test lanciati DALLO STESSO comando (`a.sh; b.sh`) condividono il pgid e non si
# vedrebbero -- e' il caso che AGENTS.md vieta a parole ("uno per comando"), e chiuderlo con gli avi avrebbe
# rotto il caso importante.
MIO_PGID="$(ps -o pgid= -p $$ 2>/dev/null | tr -d '[:space:]')"
MIA_FAMIGLIA=" $$ "
p_avo="$PPID"
while [ -n "$p_avo" ] && [ "$p_avo" != "0" ] && [ "$p_avo" != "1" ]; do
  case "$MIA_FAMIGLIA" in *" $p_avo "*) break ;; esac    # guardia contro i cicli di ppid
  cmd_avo="$(ps -o args= -p "$p_avo" 2>/dev/null)"
  case "$cmd_avo" in *negative_copia*) MIA_FAMIGLIA="$MIA_FAMIGLIA$p_avo " ;; esac
  p_avo="$(ps -o ppid= -p "$p_avo" 2>/dev/null | tr -d '[:space:]')"
done
SNAP="$(ps -eo pid=,ppid=,pgid=,etimes=,args= 2>/dev/null \
        | grep -E 'run_suite_dev\.sh|verifica_ui_|negative_' | grep -vE 'grep -E|ps -eo ')"
ALTRI=0; ESTERNI=""
while read -r q pp_q pgid_q et_q resto; do
  # i campi dello snapshot SONO pid ppid pgid etimes args: cinque, e il confronto va sul TERZO. Scriverne
  # quattro (confrontare il ppid con il mio pgid) fa tornare il falso blocco sulla propria catena
  [ -n "${q:-}" ] || continue
  [ "${pgid_q:-}" = "$MIO_PGID" ] && continue            # figlio/sottoguscio della mia invocazione
  case "$MIA_FAMIGLIA" in *" $q "*) continue ;; esac     # mio avo che nomina questo negative
  ALTRI=$((ALTRI + 1))
  FOTO="$(ps -o pid=,ppid=,etimes=,args= -p "$q" 2>/dev/null | cut -c1-160)"
  # niente apostrofi ne' parentesi nel default: dentro un ${VAR:-testo} bash fa parsing delle quote e
  # "gia' terminato (transitorio)" rompe il file con "errore di sintassi vicino al token non atteso ("
  [ -n "$FOTO" ] || FOTO="pid $q - gia terminato, processo transitorio"
  ESTERNI="$ESTERNI    $FOTO"$'\n'
done <<< "$SNAP"
if [ "${ALTRI:-0}" -gt 0 ]; then
  echo "BLOCCATO: ci sono $ALTRI processi di test in corso (pgid mio=$MIO_PGID). Due esecuzioni sovrapposte non"
  echo "sono 'piu' lente': sono due verdetti senza valore, e una delle due puo' lasciare la mutazione applicata."
  # nominarli e' la differenza fra un blocco e un mistero: un "c'e' un altro test" senza dire QUALE non e'
  # contestabile, e per tre lanci ho corretto l'arnese inseguendo un falso allarme (30/11/2026)
  printf '%s' "$ESTERNI"
  exit 1
fi

PASS=0; FAIL=0
ck() { if [ -z "$2" ] && [ -z "$3" ]; then echo "  FAIL $1 -> entrambi vuoti: non ha misurato nulla"; FAIL=$((FAIL+1)); return; fi
       if [ "$2" = "$3" ]; then echo "  ok   $1"; PASS=$((PASS+1)); else echo "  FAIL $1 -> '$2' (atteso '$3')"; FAIL=$((FAIL+1)); fi; }
ckVero() { if [ -n "$2" ]; then echo "  ok   $1"; PASS=$((PASS+1)); else echo "  FAIL $1${3:+ -> $3}"; FAIL=$((FAIL+1)); fi; }

PRISTINO="$TMP/chunk.pristino.js"
MUTATO=0
cont() { $SSH "docker ps -qf name=frontend" 2>/dev/null | head -1; }
hash_dentro() { local c="$1" f="$2"; [ -n "$c" ] && [ -n "$f" ] && $SSH "docker exec $c sha256sum '$f'" 2>/dev/null | cut -c1-16; }
h() { sha256sum "$1" 2>/dev/null | cut -c1-16; }

ripristina() {
  [ "$MUTATO" = "1" ] || return 0
  local c ch d
  c=$(cont); ch=$(cat "$TMP/chunk.nome" 2>/dev/null)
  [ -n "$c" ] && [ -n "$ch" ] || { echo "  !! non riesco a ripristinare: container o nome del chunk sconosciuto"; return 1; }
  case "$ch" in
    /*) ;;
    *) echo "  !! BLOCCATO: il percorso del chunk non e' assoluto ($ch) -- ripristinare qui sarebbe la bugia"
       echo "     che ha lasciato la mutazione servita il 30/11/2026. CONTROLLARE A MANO"; return 1 ;;
  esac
  $SSH "cat > /tmp/_chunk_pristino.js" < "$PRISTINO"
  $SSH "docker cp /tmp/_chunk_pristino.js $c:$ch" >/dev/null
  d=$(hash_dentro "$c" "$ch")
  # la prova che conta NON e' l'hash dentro il container: e' l'hash dei byte che il SERVER serve, perche' e'
  # quelli che il browser legge. Due fonti, non una (nota AGENTS.md: il grep sul chunk dimostra che il testo
  # e' distribuito, non che sia quello giusto)
  curl -s -o "$TMP/chunk.ripristino.js" "$BASE/assets/$(basename "$ch")"
  p=$(h "$PRISTINO")
  if [ "$d" = "$p" ] && [ "$(h "$TMP/chunk.ripristino.js")" = "$p" ]; then
    echo "  ripristino      : $p  pristino verificato (dentro il container E nei byte serviti)"
    $SSH "docker exec $c sh -c 'rm -f /$(basename "$ch")'" 2>/dev/null   # l'avanzo del difetto del 30/11
    MUTATO=0
  else
    echo "  !! BLOCCATO: chunk NON ripristinato (dentro=$d servito=$(h "$TMP/chunk.ripristino.js") pristino=$p)"
    echo "     CONTROLLARE A MANO: docker cp $c:$ch e curl $BASE/assets/$(basename "$ch")"
    return 1
  fi
}
trap 'if [ "$MUTATO" = "1" ]; then echo "  !! ripristino attivato dalla trap"; ripristina; fi' EXIT INT TERM

# ------------------------------------------------------------------ i giri
# Ogni giro: nome | àncora-regex | sostituzione | asserzioni che DEVONO essere rosse | asserzioni che
# DEVONO restare verdi ed essere state eseguite. Le ancore sono regex sulla FORMA del minificato.
GIRI=(
  "copia-senza-elementi"
  "pulsanti-sempre-spenti"
  "conferma-generica"
)
ancora() { case "$1" in
  copia-senza-elementi)  printf '%s' '(id:[\w$]+\?[\w$]+\("copia_"\):`copia_[^`]*`,ordine:[^,]+,)elementi:[\w$]+\([^)]*\)' ;;
  pulsanti-sempre-spenti) printf '%s' 'disabled:![\w$]+\.value,(onClick:o\[7\]\|\|\(o\[7\]=[\w$]+=>[\w$]+\("aggiungi"\)\))' ;;
  conferma-generica)     printf '%s' 'Vengono ELIMINATI \$\{[^}]*\} esercizi: \$\{[^}]*\}\$\{[^}]*\}\.' ;;
esac; }
sostituzione() { case "$1" in
  copia-senza-elementi)  printf '%s' '\1elementi:[]' ;;
  pulsanti-sempre-spenti) printf '%s' 'disabled:!0,\1' ;;
  conferma-generica)     printf '%s' 'Sicuro? ' ;;
esac; }
# le asserzioni che DEVONO diventare rosse (etichette esatte di ui_lavagna.cjs)
devono_essere_rosse() { case "$1" in
  copia-senza-elementi)
    printf '%s\n' "la lavagna della card COPIATA dipinge davvero i suoi 2 elementi (id nuovi, il guardiano non rifiuta il carico)"
    printf '%s\n' "e sono i tipi giusti, non due contenitori vuoti"
    printf '%s\n' "l'esercizio copiato porta con se gli elementi" ;;
  pulsanti-sempre-spenti)
    # "i pulsanti si accendono dopo la scelta" e' un'asserzione che pu' essere verde perche' non guarda
    # niente: questo giro la rende spenta per sempre e dimostra che si muove
    printf '%s\n' "dopo la scelta i due pulsanti si accendono" ;;
  conferma-generica)
    printf '%s\n' "il confirm NOMINA quanti esercizi vengono eliminati"
    printf '%s\n' "e nomina i titoli di cio' che sta per essere cancellato" ;;
esac; }
# le asserzioni che DEVONO restare verdi: se una mutazione ne accende dieci a caso non e' discriminatoria
devono_restare_verdi() { case "$1" in
  copia-senza-elementi)
    printf '%s\n' "«Aggiungi» lascia il giorno e accoda i due esercizi"
    printf '%s\n' "i titoli copiati sono in coda e nell'ordine della fonte"
    printf '%s\n' "la fonte di copia e' stata seminata (POST /allenamenti/)" ;;
  pulsanti-sempre-spenti)
    printf '%s\n' "la modale della copia si apre"
    printf '%s\n' "il selettore del periodo offre le tre finestre"
    printf '%s\n' "i due pulsanti di conferma sono spenti finche' non scegli" ;;
  conferma-generica)
    printf '%s\n' "«Sostituisci» lascia solo i due della fonte"
    printf '%s\n' "nessuno ha un id di quelli eliminati" ;;
esac; }

# ------------------------------------------------------------------- il matcher delle asserzioni
# perche' NON un grep sull'etichetta: il 30/11/2026 il controllo dei verdi era
#   grep -qE "^ *ok +$v\$|^ *ok +$v "
# e l'etichetta "la fonte di copia e' stata seminata (POST /allenamenti/)" e' stata giudicata "non eseguita"
# mentre la riga `ok` c'era: in ERE le parentesi sono GRUPPI, quindi il pattern chiedeva il testo SENZA
# parentesi. Un giro perfettamente discriminatorio e' diventato "cieco" per il modo in cui cercavo -- la stessa
# classe del `grep -cE` che aveva azzerato tre marker della lavagna perche' in ERE `(` e' raggruppamento.
# Qui la FORMA della riga e' un regex (e' nostra, fissa: spazi, prefisso, spazi) e l'ETICHETTA e' DATI:
# confronto di uguaglianza o index(), mai pattern. Ritorno 0 se la riga esiste.
#   $1=log  $2=prefisso (ok | FAIL)  $3=etichetta
riga_di() {
  # le due stringhe passano DALL'AMBIENTE, non da `awk -v`: -v elabora le sequenze di escape, quindi
  # un'etichetta con un backslash (o con \2, \t, \x41) arrivava ad awk DIVERSA da quella cercata -- trovato
  # dall'autoprovatura il 30/11/2026, che su un log giusto diceva MANCATO ROSSO per un \2 nell'etichetta
  PREF="$2" LAB="$3" awk '
    BEGIN { pref = ENVIRON["PREF"]; lab = ENVIRON["LAB"] }
    { l = $0; sub(/^[ \t]+/, "", l)
      if (index(l, pref) != 1) next
      rest = substr(l, length(pref) + 1)
      if (rest !~ /^ +/) next                 # il prefisso deve essere una PAROLA, non linizio del testo:
                                              # senza questa guardia "FAILX ..." matcherebbe con prefisso FAIL
      sub(/^ +/, "", rest)
      if (rest == lab || index(rest, lab " -> ") == 1) { found = 1; exit }
    }
    END { exit !found }' "$1"
}

# le tre verifiche stanno IN UNA FUNZIONE: l'autoprovatura deve eseguire QUESTO codice, non una copia dei grep
controlla_log() {  # $1=log $2=nome_giro
  local log="$1" giro="$2" r v rc_giro=0
  while IFS= read -r r; do
    [ -n "$r" ] || continue
    if ! riga_di "$log" "FAIL" "$r"; then
      echo "  MANCATO ROSSO  [$giro] '$r' — non e' fra le rosse: o non e' stata eseguita, o la mutazione non la tocca"
      rc_giro=1
    fi
  done < <(devono_essere_rosse "$giro")
  while IFS= read -r v; do
    [ -n "$v" ] || continue
    if ! riga_di "$log" "ok" "$v"; then
      # il falso verde che AGENTS.md gia' registra per negative_lavagna.sh: "non e' fra le rosse" NON e' un verde
      echo "  DA_CONSERVARE_NON_VERDE  [$giro] '$v' — non compare come riga ok: non e' stata eseguita (o e' rossa)"
      rc_giro=1
    fi
  done < <(devono_restare_verdi "$giro")
  # il riepilogo deve essere QUELLO DEL TEST. `grep -qE "[0-9]+ passati, [0-9]+ falliti"` matchava anche la riga
  # `1 passati, 0 falliti` che verifica_ui_lavagna.sh stampa per il controllo degli identificatori (e' la SESTA
  # riga di ogni log, prima ancora che il browser parta): ui_lavagna.cjs sarebbe potuto morire a meta' e la
  # guardia sarebbe rimasta verde. Chiedo la firma del .cjs -- `errori in console` la scrive solo lui -- e una
  # soglia sulla SOMMA passati+falliti: 232 e' il totale pristino misurato il 30/11, 180 e' il pavimento sotto
  # cui un blocco saltato in silenzio diventa visibile. Non e' un conteggio fisso (non insegue la crescita:
  # aggiunge margine quando il test cresce) e se un giorno piange e' UN numero, qui accanto
  local rip
  rip="$(grep -E '[0-9]+ passati, [0-9]+ falliti, [0-9]+ errori in console' "$log" | tail -1)"
  if [ -z "$rip" ]; then
    echo "  NESSUN RIASSUNTO  [$giro]: il test e' morto, nessun verdetto (la riga degli identificatori non conta)"
    rc_giro=1
  else
    local tot
    # aritmetica con awk, non bc: bc non e' detto che ci sia, e qui serve solo sommare due numeri
    tot="$(printf '%s' "$rip" | awk '{ if (match($0, /[0-9]+ passati, [0-9]+ falliti/)) { s = substr($0, RSTART, RLENGTH); split(s, a, /[^0-9]+/); print a[1] + a[2] } }')"
    if [ -z "$tot" ]; then
      echo "  CONTROLLO ROTTO  [$giro]: non leggo i conteggi dal riepilogo '$rip'"
      rc_giro=1
    elif [ "$tot" -lt "$MIN_ASSERZIONI" ]; then
      echo "  RIASSUNTO SOSPETTO  [$giro]: $tot asserzioni eseguite, sotto il pavimento di $MIN_ASSERZIONI"
      echo "     (pristino misurato 232: un blocco saltato in silenzio finisce qui invece di passare verde)"
      rc_giro=1
    fi
  fi
  return $rc_giro
}

# ------------------------------------------------------------------ autoprovatura dell'arnese
# perche' esiste, e cosa avrebbe risparmiato: il 30/11/2026 il controllo dei verdi era un `grep -qE` con
# l'etichetta interpolata nel pattern, e un giro perfettamente discriminatorio e' stato giudicato "cieco"
# perche' l'etichetta conteneva delle parentesi (in ERE sono gruppi). Nello stesso log, la guardia del
# riepilogo matchava la riga `1 passati, 0 falliti` del wrapper degli identificatori: ui_lavagna.cjs sarebbe
# potuto morire a meta' giro e il giro sarebbe passato per verde. Nessuna delle due cose si scopre leggendo
# il codice, e i tre giri veri costano quindici minuti e vogliono DEV libera.
# Il fixture viene GENERATO dalle liste (etichette scritte a mano avrebbero provato una COPIA del log, non il
# log) e rigenerato PRIMA di ogni caso: manomettendo in sequenza, il rosso del caso dopo sarebbe del caso
# prima (difetto gia' registrato per muta_registro.py).
GIRO_FISSURA=conferma-generica

genera_fixture() {  # $1=path del log finto
  { echo "  avvio del test"
    echo "  1 passati, 0 falliti"                       # LA TRAPPOLA: e' del wrapper, non deve valere come riepilogo
    echo "    --- F2. copia l'allenamento completo di un altro giorno ---"
    while IFS= read -r r; do [ -n "$r" ] || continue
      printf '      FAIL %s\n' "$r -> '0' (atteso '2')"; done < <(devono_essere_rosse "$GIRO_FISSURA")
    while IFS= read -r v; do [ -n "$v" ] || continue
      printf '      ok   %s\n' "$v -> fatto"; done < <(devono_restare_verdi "$GIRO_FISSURA")
    echo "  232 passati, 3 falliti, 0 errori in console"
  } > "$1"
}

taglia_prima_ok() {  # cancella la riga `ok` della prima asserzione da-conservare-verde
  local lab; lab="$(devono_restare_verdi "$GIRO_FISSURA" | head -1)"
  awk -v lab="$lab" '!c && index($0, "ok   " lab) { c = 1; next } { print }' "$1" > "$1.2" && mv "$1.2" "$1"
}
taglia_primo_fail() {  # cancella la riga `FAIL` della prima asserzione-obbligatoria
  local lab; lab="$(devono_essere_rosse "$GIRO_FISSURA" | head -1)"
  awk -v lab="$lab" '!c && index($0, "FAIL " lab) { c = 1; next } { print }' "$1" > "$1.2" && mv "$1.2" "$1"
}
taglia_riepilogo() { grep -v "errori in console" "$1" > "$1.2" && mv "$1.2" "$1"; }
riepilogo_corto() { sed "s/232 passati, 3 falliti/40 passati, 1 falliti/" "$1" > "$1.2" && mv "$1.2" "$1"; }

VISTI=0; CIECHE=0
caso() {  # $1=nome  $2=rosso|verde  $3=manomissione (nome di funzione, o vuoto)
  local f="$TMP/fixture.log" vista rc
  genera_fixture "$f"
  [ -n "${3:-}" ] && "$3" "$f"
  vista="$(controlla_log "$f" "$GIRO_FISSURA" 2>&1)"; rc=$?
  if [ "$2" = rosso ]; then
    if [ "$rc" -eq 0 ]; then echo "  DIFETTO: '$1' non viene visto -- l'arnese tace proprio sul difetto che deve vedere"
      CIECHE=$((CIECHE + 1))
    else echo "  visto   : $1"; printf '%s\n' "$vista" | sed 's/^/     /'; VISTI=$((VISTI + 1)); fi
  else
    if [ "$rc" -ne 0 ]; then echo "  DIFETTO: '$1' dice rosso su un log giusto (un falso rosso e' il rumore sotto cui i buchi veri si nascondono)"
      printf '%s\n' "$vista" | sed 's/^/     /'; CIECHE=$((CIECHE + 1))
    else echo "  pulito  : $1"; VISTI=$((VISTI + 1)); fi
  fi
}

prova_arnese() {
  mkdir -p "$TMP"
  caso "log integro"                                          verde
  caso "ok di un'asserzione da-conservare cancellato"         rosso taglia_prima_ok
  caso "FAIL di un'asserzione-obbligatoria cancellato"        rosso taglia_primo_fail
  caso "riepilogo del test cancellato (resta quello del wrapper)" rosso taglia_riepilogo
  caso "riepilogo con la somma sotto il pavimento"            rosso riepilogo_corto

  # Etichette con metacaratteri ERE: E' il difetto del 30/11. Le due liste vengono ridefinite QUI, non in un
  # sottoguscio, per due motivi: i contatori VISTI/CIECHE in un sottoguscio si perderebbero (il conto tornerebbe
  # indietro e il verdetto dell'autoprovatura sarebbe una bugia), e il dispatch che chiama questa funzione esce
  # subito dopo, quindi la ridefinizione non puo' avvelenare i giri veri
  devono_essere_rosse() {
    printf '%s\n' "il confirm NOMINA (quanti) esercizi [vengono] eliminati?"
    printf '%s\n' "e nomina i titoli: cio.* che + sara? cancellato \$1 \\2"
  }
  devono_restare_verdi() { printf '%s\n' "la fonte (POST /allenamenti/) e' stata seminata"; }
  caso "etichette con ( ) [ ] ? * + \\ \$ accettate come DATI"  verde

  # Il matcher non deve accettare un PREFISSO dell'etichetta stampata: il `grep -qF "FAIL $r"` di prima l'avrebbe
  # accettato, e un'asserzione che matcha su un prefisso resta verde anche quando meta' testo e' sparito.
  # Il fixture va generato con l'etichetta LUNGA e controllato con quella CORTA: se le ridefinissi prima di
  # genera_fixture, il log verrebbe scritto con l'etichetta corta e il caso matcherebbe per costruzione
  genera_fixture "$TMP/fixture.log"
  devono_essere_rosse() { printf '%s\n' "il confirm NOMINA"; }
  if controlla_log "$TMP/fixture.log" "$GIRO_FISSURA" >/dev/null 2>&1; then
    echo "  DIFETTO: accetta un PREFISSO dell'etichetta -- sarebbe verde anche con meta' asserzione sparita"
    CIECHE=$((CIECHE + 1))
  else
    echo "  visto   : etichetta chiesta come prefisso di quella stampata, rifiutata"
    VISTI=$((VISTI + 1))
  fi

  echo "  $VISTI passati, $CIECHE falliti (autoprovatura dell'arnese)"
  [ "$CIECHE" -eq 0 ]
}

if [ "${1:-}" = "--prova-arnese" ]; then prova_arnese; exit $?; fi

# ------------------------------------------------------------------ prerequisiti: chunk e pristino
# Ogni etichetta delle due liste deve ESISTERE in ui_lavagna.cjs. Un'etichetta riscritta a mente (un apostrofo
# di troppo, una 'u' caduta da "piu'": e' gia' successo, e rese verde-per-mancanza un giro intero) direbbe
# "MANCATO ROSSO" dopo quindici minuti di Chrome, e il verdetto parlerebbe dell'arnese invece che dell'app.
# Le etichette le chiedo ALLE FUNZIONI di questo file, non a una mia riscrittura (le pre-verifiche reimplementate
# a mano hanno gia' prodotto due falsi allarmi), e le confronto con il .cjs SENZA backslash perche' li' dentro
# l'apostrofo di "e\' stata" e' escaped dentro la stringa JS
# la fonte delle etichette e' un aggancio di prova: punterlo a una copia manomessa e' come si dimostra che
# questo prerequisito SA fallire (un prerequisito che non puo' fallire e' un commento)
CJS_LAVAGNA="${THOF_LAVAGNA_CJS:-$DIR/ui_lavagna.cjs}"
echo "--- le etichette esistono nel test? ---"
ETICHETTE_BAD=0
for g in "${GIRI[@]}"; do
  while IFS= read -r et; do
    [ -n "$et" ] || continue
    if ! python3 - "$CJS_LAVAGNA" "$et" <<'PY'
import io, sys
testo = io.open(sys.argv[1], encoding="utf-8").read().replace("\\", "")
sys.exit(0 if sys.argv[2] in testo else 1)
PY
    then
      echo "  BLOCCATO: questa etichetta non compare in ui_lavagna.cjs, il giro la cercherebbe per sempre:"
      echo "            [$g] $et"
      ETICHETTE_BAD=1
    fi
  done < <( { devono_essere_rosse "$g"; devono_restare_verdi "$g"; } )
done
if [ "$ETICHETTE_BAD" != "0" ]; then
  echo "  0 passati, 1 falliti (prerequisiti: etichette)"
  exit 1
fi
echo "  ok   tutte le etichette dei ${#GIRI[@]} giri esistono in ui_lavagna.cjs"

echo "--- chunk servito, scoperto SUL SERVER (mai copiato da un build locale) ---"
C=$(cont); [ -n "$C" ] || { echo "  BLOCCATO: nessun container frontend su DEV"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }
ENTRY=$(curl -s "$BASE/" | grep -oE 'assets/index-[A-Za-z0-9_-]+\.js' | head -1)
[ -n "$ENTRY" ] || { echo "  BLOCCATO: l'entry non si legge dalla pagina (bundle vecchio o frontend giu')"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }
CH=$(curl -s "$BASE/$ENTRY" | grep -oE 'Allenamenti-[A-Za-z0-9_-]+\.js' | head -1)
[ -n "$CH" ] || { echo "  BLOCCATO: il chunk di Allenamenti non e' referenziato dall'entry"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }
echo "  chunk: $CH"

$SSH "docker exec $C cat '/usr/share/nginx/html/assets/$CH'" > "$PRISTINO" 2>/dev/null
[ -s "$PRISTINO" ] || { echo "  BLOCCATO: non riesco a leggere il chunk dal container"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }
grep -q "__MUTATO__" "$PRISTINO" && { echo "  BLOCCATO: il chunk nel container contiene gia' una mutazione: il pristino sarebbe il manomesso"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }
# PERCORSO ASSOLUTO, non il basename: `docker cp ... $c:Allenamenti-xxx.js` senza barra iniziale posa il file
# nella working dir del container (la root), e la `sha256sum` relativa lo legge li' -- hash giusto, file
# sbagliato. E' cosi' che il 30/11/2026 tre "pristino verificato" di fila hanno lasciato la mutazione in piedi
# (trovato il file a /Allenamenti-MNhcQ5yI.js dentro il container mentre il servito era ancora il manomesso)
echo "/usr/share/nginx/html/assets/$CH" > "$TMP/chunk.nome"
ck "il chunk backuppato coincide con quello in esecuzione (byte-a-byte)" "$(h "$PRISTINO")" "$(hash_dentro "$C" "/usr/share/nginx/html/assets/$CH")"
# e deve coincidere anche con cio' che nginx SERVE: se il servito fosse un altro file (cache, container
# diverso, deploy in corso) il "pristino" sarebbe un file che il browser non legge mai
curl -s -o "$TMP/chunk.pristino.servito.js" "$BASE/assets/$CH"
ck "il chunk SERVITO coincide con il pristino catturato dal container" "$(h "$TMP/chunk.pristino.servito.js")" "$(h "$PRISTINO")"

# le tre ancore devono esistere nel pristino, UNA volta sola: un'àncora che non coincide piu' (refactoring,
# minificatore diverso) il negative la scoprirebbe qui in due secondi, non dopo quattro giri da 4 minuti
for g in "${GIRI[@]}"; do
  N=$(python3 -c "import re,sys; print(len(re.findall(sys.argv[1], open(sys.argv[2], encoding='utf-8').read())))" "$(ancora "$g")" "$PRISTINO")
  ckVero "àncora del giro $g presente una volta sola nel pristino" "$([ "$N" = "1" ] && echo si)" "$N occorrenze"
done
if [ "$FAIL" -gt 0 ]; then
  echo "  0 passati, $FAIL falliti (prerequisiti: pristino o ancore) — nessun giro eseguito, perche' un giro"
  echo "  con l'àncora sbagliata sarebbe VERDE senza misurare niente"
  exit 1
fi


SELEZIONE="${1:-}"
ESEGUITE=0; CIECHE=0
for giro in "${GIRI[@]}"; do
  if [ -n "$SELEZIONE" ] && [ "$SELEZIONE" != "$giro" ]; then continue; fi
  echo
  echo "=================== giro: $giro ==================="
  python3 - "$PRISTINO" "$TMP/chunk.mutato.js" "$(ancora "$giro")" "$(sostituzione "$giro")" <<'PY'
import re, sys
src, dst, pat, rep = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
s = open(src, encoding='utf-8').read()
nuovo, n = re.subn(pat, rep, s)
if n != 1:
    print(f"  BLOCCATO: la sostituzione ha trovato {n} occorrenze (atteso 1): il giro non misurerebbe niente")
    sys.exit(3)
open(dst, 'w', encoding='utf-8').write(nuovo)
print(f"  mutato: {len(s)} -> {len(nuovo)} byte")
PY
  [ $? -eq 0 ] || { echo "  CIECO: $giro — la mutazione non e' partita"; CIECHE=$((CIECHE+1)); FAIL=$((FAIL+1)); continue; }

  $SSH "cat > /tmp/_chunk_mutato.js" < "$TMP/chunk.mutato.js"
  $SSH "docker cp /tmp/_chunk_mutato.js $C:/usr/share/nginx/html/assets/$CH" >/dev/null
  MUTATO=1
  # "l'ho copiato dentro" non basta: va misurato nei byte che il server SERVE
  curl -s -o "$TMP/chunk.servito.js" "$BASE/assets/$CH"
  ck "la mutazione e' nei byte SERVITI (curl, non solo docker cp)" "$(h "$TMP/chunk.servito.js")" "$(h "$TMP/chunk.mutato.js")"
  ck "il chunk servito e' DIVERSO dal pristino" "$( [ "$(h "$TMP/chunk.servito.js")" != "$(h "$PRISTINO")" ] && echo si )" "si"

  LOG="$TMP/node.$giro.log"
  bash "$DIR/verifica_ui_lavagna.sh" > "$LOG" 2>&1
  echo "  --- le asserzioni della copia in questo giro ---"
  # FAIL in cima al pattern: senza, un'asserzione rossa il cui testo non contiene nessuna delle parole filtro
  # spariva dall'estratto (misurato il 30/11: "e nomina i titoli di cio' che sta per essere cancellato" era
  # rossa nel log e ASSENTE dal console log, e chi leggeva quest'ultimo vedeva un giro senza rossi)
  grep -E "FAIL|^ *ok .*(F2\.|Copia|copia|conferm|Sostituisci|Aggiungi|lavagna della card)" "$LOG" | sed 's/^/    /' | head -60
  if controlla_log "$LOG" "$giro"; then echo "  ROSSO COME ATTESO: $giro"; ESEGUITE=$((ESEGUITE+1)); else echo "  VERDETTO: $giro non discriminatorio"; CIECHE=$((CIECHE+1)); fi

  ripristina || { echo "  mi fermo: il chunk non e' ripristinato, proseguire significa far girare i giri successivi su un file manomesso"; exit 1; }
done

echo
echo "$ESEGUITE/${#GIRI[@]} giri discriminatori, $CIECHE ciechi — $PASS passati, $FAIL falliti"
[ "$FAIL" -eq 0 ] && [ "$CIECHE" -eq 0 ] && echo "RISULTATO: ogni manomissione della copia e' vista rossa, e il resto della pagina resta verde"
[ "$FAIL" -eq 0 ] && [ "$CIECHE" -eq 0 ]
