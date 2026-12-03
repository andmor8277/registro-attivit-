#!/usr/bin/env bash
# negative_scheda_css.sh — le asserzioni SUL PROMPT delle modifiche non salvate sanno fallire.
#
# Perche' esiste. `ui_scheda_css.cjs` asserisce che «Fine Modifica», «Annulla» e il cambiare pagina
# chiedono il permesso quando c'e` lavoro non salvato, e che il prompt NOMINA il campo. Un'asserzione
# mai vista rossa non ha testato niente: e' la regola per cui esistono `negative_registro.sh`,
# `negative_lavagna.sh`, `negative_copia_allenamenti.sh`. Lo scheletro e` quello di
# `negative_copia_allenamenti.sh`, con le sue lezioni gia' incorporate (esegue una copia di se
# stesso, guardia di mutua esclusione, pristino dimostrato, ripristino verificato sui byte SERVITI);
# qui cambiano il bersaglio e i giri.
#
# Il bersaglio fisico e` il CHUNK SERVITO dentro il container frontend: `SchedaGiocatore.vue` e` un
# SFC compilato, quindi mutare il file su disco non cambia cio' che il browser esegue.
#
# Un giro per DIFESA, perche' sono due porte diverse: il prompt di «Fine Modifica»/«Annulla» vive in
# chiediScarto, quello sull'uscita dalla pagina vive in onBeforeRouteLeave. Togliere una delle due
# lascia l'altra intatta, e un solo giro non le distinguerebbe.
#
# Uso:  bash scripts/test/negative_scheda_css.sh                     (tutti i giri)
#       bash scripts/test/negative_scheda_css.sh guardia-route-tolta (un giro solo)
#       bash scripts/test/negative_scheda_css.sh --prova-arnese      (l'arnese, in un secondo)
#
# NON nella suite: vuole Chrome, DEV libera e ~3 minuti a giro. Mai in parallelo con un'altra suite
# o con un deploy: due verdetti che si pestano il container sono due verdetti senza valore.
set -u

# DIR si calcola SOLO nel lanciatore: dopo l'exec sulla copia di se stesso `$0` e` /tmp/... e
# `dirname` darebbe /tmp, quindi ogni giro eseguirebbe un wrapper che non esiste (rc=127, che non e`
# MAI un verdetto sul test). La copia lo EREDITA e lo VALIDA, e si ferma prima di qualsiasi SSH.
if [ -z "${NEG_SCHEDA_ESCITA:-}" ]; then
  DIR="$(cd "$(dirname "$0")" && pwd)"; export DIR
  COPIA=$(mktemp /tmp/negative_scheda_XXXXXX.sh)
  cp "$0" "$COPIA"
  NEG_SCHEDA_ESCITA=1 bash "$COPIA" "$@"
  RC=$?
  rm -f "$COPIA"
  exit $RC
fi
: "${DIR:?DIR non esportato dal lanciatore: il wrapper del test non si troverebbe}"
case "$DIR" in
  */scripts/test) ;;
  *) echo "  BLOCCATO: DIR=$DIR non e' la cartella scripts/test del repo"
     echo "  0 passati, 1 falliti (prerequisiti: DIR)"; exit 1 ;;
esac
for w in verifica_ui_scheda.sh ui_scheda_css.cjs; do
  [ -f "$DIR/$w" ] || { echo "  BLOCCATO: $DIR/$w non esiste"
                        echo "  0 passati, 1 falliti (prerequisiti: file)"; exit 1; }
done
SSH="ssh -i $HOME/.ssh/id_ed25519_dev -o ConnectTimeout=15 root@192.168.178.133"
BASE="${THOF_UI_BASE:-http://192.168.178.133:3000}"
TMP=/tmp/opencode/negative-scheda
# pavimento di asserzioni eseguite per giro: il pristino ne esegue 34 (misurato il 2026-12-03).
# Sotto questa soglia vuol dire che un blocco e` stato saltato in silenzio, non che il test e` corto
MIN_ASSERZIONI="${MIN_ASSERZIONI:-25}"
mkdir -p "$TMP"

# ── guardia di mutua esclusione ───────────────────────────────────────────────────────────
# Uno snapshot atomico di ps (pid/ppid/pgid/eta'/cmdline letti insieme, perche' un candidato letto
# dopo puo' essere gia' morto), esclusione sul MIO pgid, e avi esclusi SOLO se nominano questo
# negative: escluderli tutti avrebbe incluso il daemon dell'harness, che e` avo di qualunque test
# lanciato da questa sessione, e la guardia non avrebbe piu' beccato niente di cio' che deve.
MIO_PGID="$(ps -o pgid= -p $$ 2>/dev/null | tr -d '[:space:]')"
MIA_FAMIGLIA=" $$ "
p_avo="$PPID"
while [ -n "$p_avo" ] && [ "$p_avo" != "0" ] && [ "$p_avo" != "1" ]; do
  case "$MIA_FAMIGLIA" in *" $p_avo "*) break ;; esac
  cmd_avo="$(ps -o args= -p "$p_avo" 2>/dev/null)"
  case "$cmd_avo" in *negative_scheda*) MIA_FAMIGLIA="$MIA_FAMIGLIA$p_avo " ;; esac
  p_avo="$(ps -o ppid= -p "$p_avo" 2>/dev/null | tr -d '[:space:]')"
done
SNAP="$(ps -eo pid=,ppid=,pgid=,etimes=,args= 2>/dev/null \
        | grep -E 'run_suite_dev\.sh|verifica_ui_|negative_' | grep -vE 'grep -E|ps -eo ')"
ALTRI=0; ESTERNI=""
while read -r q pp_q pgid_q et_q resto; do
  [ -n "${q:-}" ] || continue
  [ "${pgid_q:-}" = "$MIO_PGID" ] && continue
  case "$MIA_FAMIGLIA" in *" $q "*) continue ;; esac
  ALTRI=$((ALTRI + 1))
  FOTO="$(ps -o pid=,ppid=,etimes=,args= -p "$q" 2>/dev/null | cut -c1-160)"
  # niente apostrofi ne' parentesi nel default: dentro ${VAR:-testo} bash fa il parsing delle quote
  [ -n "$FOTO" ] || FOTO="pid $q - gia terminato, processo transitorio"
  ESTERNI="$ESTERNI    $FOTO"$'\n'
done <<< "$SNAP"
if [ "${ALTRI:-0}" -gt 0 ]; then
  echo "BLOCCATO: ci sono $ALTRI processi di test in corso (pgid mio=$MIO_PGID). Due esecuzioni"
  echo "sovrapposte non sono piu' lente: sono due verdetti senza valore, e una delle due puo'"
  echo "lasciare la mutazione applicata nel container. Questi sono i colpevoli:"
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
  local c ch d p
  c=$(cont); ch=$(cat "$TMP/chunk.nome" 2>/dev/null)
  [ -n "$c" ] && [ -n "$ch" ] || { echo "  !! non riesco a ripristinare: container o nome del chunk sconosciuto"; return 1; }
  case "$ch" in
    /*) ;;
    *) echo "  !! BLOCCATO: il percorso del chunk non e' assoluto ($ch): un docker cp relativo poserebbe"
       echo "     il file nella root del container, e il ripristino direbbe pristino verificato mentre il"
       echo "     file servito resta manomesso (e' successo il 30/11/2026). CONTROLLARE A MANO"; return 1 ;;
  esac
  $SSH "cat > /tmp/_chunk_scheda_pristino.js" < "$PRISTINO"
  $SSH "docker cp /tmp/_chunk_scheda_pristino.js $c:$ch" >/dev/null
  d=$(hash_dentro "$c" "$ch")
  p=$(h "$PRISTINO")
  # due fonti: l'hash dentro il container NON basta, quello che conta e' l'hash dei byte che il
  # server serve, perche' sono quelli che il browser legge
  curl -s -o "$TMP/chunk.ripristino.js" "$BASE/assets/$(basename "$ch")"
  if [ "$d" = "$p" ] && [ "$(h "$TMP/chunk.ripristino.js")" = "$p" ]; then
    echo "  ripristino      : $p  pristino verificato (dentro il container E nei byte serviti)"
    MUTATO=0
  else
    echo "  !! BLOCCATO: chunk NON ripristinato (dentro=$d servito=$(h "$TMP/chunk.ripristino.js") pristino=$p)"
    echo "     CONTROLLARE A MANO: docker cp $c:$ch e curl $BASE/assets/$(basename "$ch")"
    return 1
  fi
}
trap 'if [ "$MUTATO" = "1" ]; then echo "  !! ripristino attivato dalla trap"; ripristina; fi' EXIT INT TERM

# ── i giri ────────────────────────────────────────────────────────────────────────────────
GIRI=(
  "prompt-fine-modifica-disattivato"
  "guardia-route-tolta"
)
# Le ancore sono REGEX SULLA FORMA del minificato: il minificatore rinomina sa/Sa/U a ogni build e
# un'àncora letterale muore al rebuild senza dire niente (gia' pagato tre volte in questo repo).
ancora() { case "$1" in
  # function X(o){if(!R.value)return!0;const a=Y();return a.length?window.confirm(
  prompt-fine-modifica-disattivato)
    printf '%s' 'function ([\w$]+)\((\w)\)\{if\(!([\w$]+)\.value\)return!0;const (\w)=([\w$]+)\(\);return \4\.length\?window\.confirm\(' ;;
  # X(()=>{if(U)return U=!1,!0;if(!R.value)return!0;
  guardia-route-tolta)
    printf '%s' '([\w$]+)\(\(\)=>\{if\(([\w$]+)\)return \2=!1,!0;if\(!([\w$]+)\.value\)return!0;' ;;
esac; }
sostituzione() { case "$1" in
  # Le retro-riferimenti sono \1..\5, NON $1: l'engine e` python (re.subn), e `$1` in python non e`
  # un backref — viene scritto letterale. In piu` `$1` e` un identificatore JS LEGALE, quindi il
  # chunk resta compilabile e la funzione si chiama $1 mentre il codice la chiama sa: ReferenceError
  # a runtime. Misurato il 2026-12-03: entrambi i giri erano "ciechi" per questo, non per l'app.
  # la difesa non chiede piu' niente: torna sempre "puoi uscire", che e' il codice di ieri
  prompt-fine-modifica-disattivato)
    printf '%s' 'function \1(\2){return!0;if(!\3.value)return!0;const \4=\5();return \4.length?window.confirm(' ;;
  guardia-route-tolta)
    printf '%s' '\1(()=>{return!0;if(\2)return \2=!1,!0;if(!\3.value)return!0;' ;;
esac; }
motivo() { case "$1" in
  prompt-fine-modifica-disattivato) printf '%s' 'chiediScarto torna sempre vero: esci dalla modifica senza salvare e senza essere avvisato' ;;
  guardia-route-tolta)              printf '%s' 'onBeforeRouteLeave lascia passare sempre: cambiare pagina butta via il lavoro in silenzio' ;;
esac; }
devono_essere_rosse() { case "$1" in
  prompt-fine-modifica-disattivato)
    printf '%s\n' 'il prompt compare e NOMINA il campo modificato'
    printf '%s\n' "e se rispondi NO RESTI in modifica (il lavoro non e' perso)"
    printf '%s\n' 'il secondo Fine Modifica si clicca' ;;
  guardia-route-tolta)
    printf '%s\n' 'cambiare pagina con modifiche chiede il permesso'
    printf '%s\n' 'e dicendo "no" resti sulla scheda' ;;
esac; }
# Le asserzioni che DEVONO restare verdi: se una mutazione ne accende dieci a caso non e'
# discriminatoria. Qui nominano l'ALTRA difesa, quella che il giro non tocca.
devono_restare_verdi() { case "$1" in
  prompt-fine-modifica-disattivato)
    printf '%s\n' 'cambiare pagina con modifiche chiede il permesso'
    printf '%s\n' 'senza modifiche il prompt NON compare (nessun allarme falso)'
    printf '%s\n' "nessuna riga esce dal bordo o si sovrappone" ;;
  guardia-route-tolta)
    printf '%s\n' 'il prompt compare e NOMINA il campo modificato'
    printf '%s\n' "e se rispondi NO RESTI in modifica (il lavoro non e' perso)"
    printf '%s\n' 'nessuna scrittura su /persone/ (il test non tocca il DB, e Fine Modifica non salva)' ;;
esac; }

# ── il matcher delle asserzioni ───────────────────────────────────────────────────────────
# LA FORMA della riga e` un regex (e` nostra: spazi, prefisso, spazi), l'ETICHETTA e` DATI. Con
# grep -qE "^ *ok +$v$" un'etichetta con parentesi (in ERE sono gruppi) viene giudicata "non
# eseguita" mentre la riga ok c'e`: un giro discriminatorio e` diventato cieco per il MODO in cui
# cercavo. Le due stringhe passano DALL'AMBIENTE: `awk -v` elabora le sequenze di escape.
riga_di() {
  PREF="$2" LAB="$3" awk '
    BEGIN { pref = ENVIRON["PREF"]; lab = ENVIRON["LAB"] }
    { l = $0; sub(/^[ \t]+/, "", l)
      if (index(l, pref) != 1) next
      rest = substr(l, length(pref) + 1)
      if (rest !~ /^ +/) next
      sub(/^ +/, "", rest)
      if (rest == lab || index(rest, lab " -> ") == 1) { found = 1; exit }
    }
    END { exit !found }' "$1"
}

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
      echo "  DA_CONSERVARE_NON_VERDE  [$giro] '$v' — non compare come riga ok: non e' stata eseguita (o e' rossa)"
      rc_giro=1
    fi
  done < <(devono_restare_verdi "$giro")
  # il riepilogo deve essere QUELLO DEL TEST: la riga porta la firma ui_scheda_css, scritta solo da
  # lui. Un generico "N passati, M falliti" matchava la riga del controllo degli identificatori, e
  # il test sarebbe potuto morire a meta' giro passando per verde.
  local rip tot
  rip="$(grep -E '[0-9]+ passati, [0-9]+ falliti — ui_scheda_css' "$log" | tail -1)"
  if [ -z "$rip" ]; then
    echo "  NESSUN RIASSUNTO  [$giro]: il test e' morto, nessun verdetto"
    rc_giro=1
  else
    tot="$(printf '%s' "$rip" | awk '{ if (match($0, /[0-9]+ passati, [0-9]+ falliti/)) { s = substr($0, RSTART, RLENGTH); split(s, a, /[^0-9]+/); print a[1] + a[2] } }')"
    if [ -z "$tot" ]; then
      echo "  CONTROLLO ROTTO  [$giro]: non leggo i conteggi dal riepilogo '$rip'"
      rc_giro=1
    elif [ "$tot" -lt "$MIN_ASSERZIONI" ]; then
      echo "  RIASSUNTO SOSPETTO  [$giro]: $tot asserzioni eseguite, sotto il pavimento di $MIN_ASSERZIONI"
      echo "     (pristino misurato 34: un blocco saltato in silenzio finisce qui invece di passare verde)"
      rc_giro=1
    fi
  fi
  return $rc_giro
}

# ── UN SOLO engine per le àncore ──────────────────────────────────────────────────────────
# Lo chiamano SIA il prerequisito SIA il giro: due copie sono due verità che divergono (il motore
# era passato a re.findall e il prerequisito era rimasto a grep -oF: sei giri su sette morti con
# "ancora trovata 0 volte"). Scrive anche le sostituzioni RESE, con i backref gia' espansi: quello
# e' il testo che il byte-check deve cercare, perche' cercare \1 come letterale non esiste in chunk.
engine_ancore() {
  local prima="$1" out="$2" rese="$3"; shift 3
  python3 - "$prima" "$out" "$rese" "$@" <<'PY'
import re, sys
prima, out, rese = sys.argv[1], sys.argv[2], sys.argv[3]
coppie = sys.argv[4:]
assert coppie and len(coppie) % 2 == 0, \
    'engine_ancore chiamato senza coppie: zero mutazioni applicate non e mai una richiesta legittima'
t0 = open(prima, encoding='utf-8').read()
t, rese_testo = t0, []
for i in range(0, len(coppie), 2):
    a, s = coppie[i], coppie[i + 1]
    n = len(re.findall(a, t))
    assert n == 1, f'ancora trovata {n} volte (serve esattamente 1): {a[:70]}'
    m = re.search(a, t)
    rese_testo.append(m.expand(s))          # la sostituzione con i backref gia' resi
    mutata, k = re.subn(a, s, t)
    assert k == 1, f'sostituzione applicata {k} volte (serve 1)'
    assert mutata != t, 'la sostituzione non ha cambiato niente: il giro sarebbe verde perche non ha misurato nulla'
    t = mutata
open(out, 'w', encoding='utf-8').write(t)
open(rese, 'w', encoding='utf-8').write('\n'.join(rese_testo))
print(f'    mutato: {len(t0)} -> {len(t)} byte, {len(coppie)//2} coppia/e applicata/e')
PY
}

# ── autoprovatura dell'arnese (un secondo, senza DEV ne' Chrome) ───────────────────────────
# Il fixture viene GENERATO dalle due liste (etichette scritte a mano avrebbero provato una COPIA
# del log, non il log) e rigenerato PRIMA di ogni caso: manomettendo in sequenza, il rosso del caso
# dopo sarebbe potuto arrivare dal caso prima.
if [ "${1:-}" = "--prova-arnese" ]; then
  AP=0; AF=0
  FIX="$TMP/fixture.log"
  genera_fixture() {  # $1=giro  $2=etichetta da rendere VERDE invece che rossa (il caso "la mutazione non si vede")
    # Il fixture modella una run DISCRIMINATORIA reale: le asserzioni che il giro DEVE accendere
    # sono righe FAIL, le altre sono righe ok. La prima versione generava tutto verde e il caso
    # "log integro" usciva giudicato cieco — un fixture che non assomiglia al log vero non prova
    # l'arnese, prova una copia dei suoi desideri.
    local giro="$1" verde="${2:-}"
    : > "$FIX"
    echo "  --- scheda giocatore ---" >> "$FIX"
    while IFS= read -r r; do
      [ -n "$r" ] || continue
      if [ -n "$verde" ] && [ "$r" = "$verde" ]; then
        printf '  ok   %s\n' "$r" >> "$FIX"
      else
        printf '  FAIL %s -> x (atteso y)\n' "$r" >> "$FIX"
      fi
    done < <(devono_essere_rosse "$giro")
    while IFS= read -r v; do
      [ -n "$v" ] || continue
      printf '  ok   %s\n' "$v" >> "$FIX"
    done < <(devono_restare_verdi "$giro")
    echo "  34 passati, 0 falliti — ui_scheda_css" >> "$FIX"
  }
  aspetta() {  # $1=rc atteso  $2=riga che deve comparire  $3=descrizione del caso
    local rc_atteso="$1" atteso="$2" nome="$3" out rc
    out="$(controlla_log "$FIX" "${GIRI[0]}" 2>&1)"; rc=$?
    if [ "$rc" != "$rc_atteso" ]; then
      echo "  DIFETTO [$nome]: rc=$rc, atteso $rc_atteso"; echo "$out" | sed 's/^/      /'; AF=$((AF+1))
    elif [ -n "$atteso" ] && ! printf '%s' "$out" | grep -qF "$atteso"; then
      echo "  DIFETTO [$nome]: manca la riga '$atteso'"; echo "$out" | sed 's/^/      /'; AF=$((AF+1))
    else
      echo "  ok   $nome"; AP=$((AP+1))
    fi
  }
  genera_fixture "${GIRI[0]}" ""
  aspetta 0 "" "log integro: non deve dire niente (guardia contro i falsi rossi)"
  genera_fixture "${GIRI[0]}" ""
  grep -vF 'senza modifiche il prompt NON compare (nessun allarme falso)' "$FIX" > "$FIX.2" && mv "$FIX.2" "$FIX"
  aspetta 1 "DA_CONSERVARE_NON_VERDE" "asserzione da-conservare-verde cancellata: deve essere vista"
  genera_fixture "${GIRI[0]}" ""
  grep -v "ui_scheda_css" "$FIX" > "$FIX.2" && mv "$FIX.2" "$FIX"
  aspetta 1 "NESSUN RIASSUNTO" "riepilogo cancellato: deve essere visto"
  genera_fixture "${GIRI[0]}" 'il prompt compare e NOMINA il campo modificato'
  grep -v "FAIL" "$FIX" > "$FIX.2" && mv "$FIX.2" "$FIX"
  aspetta 1 "MANCATO ROSSO" "FAIL cancellati: deve essere visto (era il falso verde del 30/11)"
  # il caso che conta, quello per cui esiste un negative: la mutazione e` partita ma il test NON
  # se n'e` accorto. Se l'arnese dichiarasse "discriminatorio" anche qui, tutto il file sarebbe una
  # bugia: un rc 0 senza rossi non e` un verde, e` un'assenza.
  genera_fixture "${GIRI[0]}" 'il prompt compare e NOMINA il campo modificato'
  aspetta 1 "MANCATO ROSSO" "una deve-essere-rossa e' rimasta verde: il giro va giudicato cieco"
  echo "  autoprovatura: $AP passati, $AF falliti"
  [ "$AF" -eq 0 ] || { echo "  ARNESE DA RIVEDERE"; exit 1; }
  exit 0
fi

# ── cattura del pristino ──────────────────────────────────────────────────────────────────
echo "--- chunk SchedaGiocatore servito da ${BASE} ---"
C=$(cont)
[ -n "$C" ] || { echo "  BLOCCATO: nessun container frontend su DEV"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }
INDEX=$(curl -s "$BASE/" | grep -o 'assets/index-[A-Za-z0-9_-]*\.js' | head -1)
[ -n "$INDEX" ] || { echo "  BLOCCATO: non leggo l'index.html"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }
CHUNK=$(curl -s "$BASE/$INDEX" | grep -o 'assets/SchedaGiocatore-[A-Za-z0-9_-]*\.js' | head -1)
[ -n "$CHUNK" ] || { echo "  BLOCCATO: il chunk SchedaGiocatore non e' referenziato dall'index"
                     echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }
PERCORSO=$($SSH "docker exec $C sh -c 'ls /usr/share/nginx/html/${CHUNK}'" 2>/dev/null | tr -d '\r')
[ -n "$PERCORSO" ] || { echo "  BLOCCATO: il chunk non esiste nel container ($CHUNK)"
                        echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }
$SSH "docker exec $C cat '$PERCORSO'" > "$PRISTINO"
curl -s -o "$TMP/chunk.servito.js" "$BASE/$CHUNK"
echo "  chunk        : $CHUNK"
echo "  percorso     : $PERCORSO"
echo "  byte         : $(wc -c < "$PRISTINO") (serviti $(wc -c < "$TMP/chunk.servito.js"))"
printf '%s' "$PERCORSO" > "$TMP/chunk.nome"
# il pristino va dimostrato PRIMA di fidarsi di qualunque verdetto: se il file del container fosse
# gia' manomesso da un giro troncato, ogni "pristino verificato" sarebbe un confronto col manomesso
if [ "$(h "$PRISTINO")" != "$(h "$TMP/chunk.servito.js")" ]; then
  echo "  BLOCCATO: il file nel container NON coincide con i byte serviti. Qualcuno ha mutato il"
  echo "  chunk e non ha ripristinato. Nessun giro parte."
  echo "  0 passati, 1 falliti (prerequisiti: pristino)"
  exit 1
fi

# ── prerequisito: le àncore devono esistere UNA volta sola sul pristino ────────────────────
# Provato qui, in un secondo, e non dopo tre minuti di Chrome per giro. Un'àncora che non coincide
# piu' (refactoring, rinomino del minificato) deve fermare tutto nominandosi.
PRERRC=0
for g in "${GIRI[@]}"; do
  if ! engine_ancore "$PRISTINO" "$TMP/pre.$g.js" "$TMP/pre.$g.rese" "$(ancora "$g")" "$(sostituzione "$g")" >/dev/null; then
    echo "  PREREQUISITO: àncora del giro '$g' non applicabile sul pristino"
    engine_ancore "$PRISTINO" "$TMP/pre.$g.js" "$TMP/pre.$g.rese" "$(ancora "$g")" "$(sostituzione "$g")" 2>&1 | tail -2 | sed 's/^/      /'
    PRERRC=1
  # il mutato deve essere JS LEGALE prima di spendere tre minuti di Chrome: un testo innestato male
  # (una retro-riferimento scritta $1 invece di \1) produce un chunk che compila male, o peggio
  # compila e esplode a runtime, e il giro verrebbe giudicato cieco per colpa dell'arnese
  elif ! node --check "$TMP/pre.$g.js" 2>"$TMP/pre.$g.err"; then
    echo "  PREREQUISITO: il file mutato del giro '$g' NON e' javascript valido"
    sed 's/^/      /' "$TMP/pre.$g.err" | head -4
    PRERRC=1
  fi
done
if [ "$PRERRC" != "0" ]; then
  echo "  0 passati, 1 falliti (prerequisiti: ancore)"
  exit 1
fi
echo "  ancore       : ${#GIRI[@]} giri verificati sul pristino"

# ── i giri ────────────────────────────────────────────────────────────────────────────────
SELEZIONE="${1:-}"
DISCRIMINATORI=0; CIECHI=0; PROBLEMI=0
for g in "${GIRI[@]}"; do
  [ -z "$SELEZIONE" ] || [ "$SELEZIONE" = "$g" ] || continue
  echo
  echo "════════ giro: $g ════════"
  echo "  difesa rimessa: $(motivo "$g")"
  if ! engine_ancore "$PRISTINO" "$TMP/chunk.mutato.js" "$TMP/chunk.rese" "$(ancora "$g")" "$(sostituzione "$g")"; then
    echo "  DIFETTO: la mutazione non e' partita"; PROBLEMI=$((PROBLEMI+1)); continue
  fi
  $SSH "cat > /tmp/_chunk_scheda_mutato.js" < "$TMP/chunk.mutato.js"
  $SSH "docker cp /tmp/_chunk_scheda_mutato.js $C:$PERCORSO" >/dev/null
  MUTATO=1
  # la prova che conta: la mutazione deve essere nei byte CHE IL SERVER SERVE. "Ho mutato un file
  # che il browser non legge" darebbe un giro verde senza valore
  curl -s -o "$TMP/chunk.verifica.js" "$BASE/$CHUNK"
  if ! cmp -s "$TMP/chunk.mutato.js" "$TMP/chunk.verifica.js"; then
    echo "  DIFETTO: i byte serviti NON coincidono con il file mutato ($(wc -c < "$TMP/chunk.verifica.js") vs $(wc -c < "$TMP/chunk.mutato.js"))"
    ripristina || PROBLEMI=$((PROBLEMI+1)); continue
  fi
  while IFS= read -r resa; do
    [ -n "$resa" ] || continue
    if ! grep -qF -- "$resa" "$TMP/chunk.verifica.js"; then
      echo "  DIFETTO: questa sostituzione non e' nei byte serviti: ${resa:0:70}"
      PROBLEMI=$((PROBLEMI+1))
    fi
  done < "$TMP/chunk.rese"

  LOG="$TMP/node.$g.log"
  ( bash "$DIR/verifica_ui_scheda.sh" > "$LOG" 2>&1; echo "RC=$?" >> "$LOG" )
  if controlla_log "$LOG" "$g"; then
    echo "  esito         : discriminatorio"
    DISCRIMINATORI=$((DISCRIMINATORI+1))
  else
    echo "  esito         : CIECO (vedi $LOG)"
    CIECHI=$((CIECHI+1))
  fi
  ripristina || PROBLEMI=$((PROBLEMI+1))
done

echo
echo "════════ riepilogo ════════"
echo "  giri discriminatori : $DISCRIMINATORI"
echo "  giri ciechi         : $CIECHI"
echo "  problemi arnese     : $PROBLEMI"
if [ "$CIECHI" -eq 0 ] && [ "$PROBLEMI" -eq 0 ] && [ "$DISCRIMINATORI" -gt 0 ]; then
  echo "  $PASS passati, $FAIL falliti"
  exit 0
fi
echo "  $PASS passati, $((FAIL + CIECHI + PROBLEMI)) falliti"
exit 1
