#!/bin/bash
# NEGATIVE TEST di `persone.data_uscita` (le asserzioni sono in test_uscita_giocatore.sh).
# Rompe una regola alla volta, come la farebbe un programmatore distratto fra sei mesi, e asserisce
# che il test se ne accorga SUL PUNTO GIUSTO.
#
# Perche' esiste. Quel test dice oggi "un ragazzo trasferito sparisce dai roster e il suo storico
# resta". Un 30/0 che non si e' mai visto rosso davanti a queste mutazioni non e' una difesa: e' la
# stessa fiducia che, fino a due giorni fa, reggeva sull'idea che "togliere dalle liste" volesse
# dire `DELETE FROM persone` -- e quell'idea cancellava 33 presenze a una bambina di 10 anni.
#
# I cinque giri, e perche' proprio questi:
#   1. `regola-annullata`   -- la clausola diventa `1=1`: E' il comportamento di prima di questa
#      modifica. Se il test non diventa rosso qui, non ha mai visto il difetto che deve impedire.
#   2. `data-ultimo-giorno`  -- `>` diventa `>=`. Sembra la stessa cosa, e sposta il ragazzo di un
#      giorno: la data smette di essere "il giorno dell'uscita" e diventa "l'ultimo giorno in lista".
#      E' la mutazione che nessun eyeball vede, perche' su tutte le date tranne una il risultato e'
#      identico.
#   3. `guardia-foglio-tolta` -- il guard di `add_giocatore_lista` saltato: il pool della pagina e'
#      gia' filtrato, quindi a schermo non si vede niente, ma un POST arrivato da una tab vecchia
#      rimette un ragazzo nel foglio che viene consegnato all'organizzatore.
#   4. `mister-puo`          -- il gate di ruolo sulla data uscita saltato: un mister (o
#      l'infermeria) toglie un ragazzo da tutti gli elenchi della societa'.
#   5. `importa-senza-filtro` -- "tanto la data c'e' gia' sulla riga copiata": il trasferito
#      rinasce in lista a ogni nuova stagione.
#
# Due controlli per giro: un FAIL che contenga una stringa OBBLIGATORIA (il rosso deve essere
# QUELLO della regola, non un rosso generico) e un'asserzione che deve RESTARE VERDE (una mutazione
# che fa crollare tutto non e' perfetta, e' il test che e' caduto). Se una mutazione non produce
# nessun rosso, il giro e' FALLITO: una mutazione che non cambia output non ha testato niente.
#
# Non e' nella suite: run_suite_dev.sh scopre solo test_*.sh, e questo stampa rossi di proposito.
# Si lancia a mano (~10-15 minuti, un restart del backend per giro):
#   bash scripts/test/negative_uscita_giocatore.sh
#   bash scripts/test/negative_uscita_giocatore.sh data-ultimo-giorno      # uno solo
set -u
# 1) ESEGUIRE UNA COPIA DI SE STESSI. Bash legge lo script dal file in modo incrementale: modificarlo
#    mentre un giro sta girando non e' innocuo (lezione di negative_tornei_scope.sh).
if [ -z "${THOF_NEG_RUNNER:-}" ]; then
  D0="$(cd "$(dirname "$0")" && pwd)"
  THOF_NEG_RUNNER="$(mktemp -d)/$(basename "$0")"
  cp "$0" "$THOF_NEG_RUNNER" || { echo "  FAIL non riesco a copiare me stesso in un posto stabile"; exit 1; }
  export THOF_NEG_RUNNER THOF_NEG_DIR="$D0"
  exec bash "$THOF_NEG_RUNNER" "$@"
fi
DIR="$(cd "$THOF_NEG_DIR/../.." && pwd)"
cd "$DIR" || { echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }

# La FORMA della riga e' un regex (e' nostra, fissa: due spazi, prefisso, spazi), l'ETICHETTA e'
# DATI (uguaglianza, non pattern). Le asserzioni figlie passano a `ck` un'etichetta che inizia gia'
# con due spazi ("  e il ragazzo..."), quindi la riga stampata ha CINQUE spazi dopo `ok` e un match
# con tre spazi fissi non la trova mai: un giro perfettamente discriminatorio verrebbe giudicato
# cieco. Gemello del `ck`/`ckVero` di negative_lavagna.sh e del `grep -qE` con l'etichetta nel
# pattern di negative_copia_allenamenti.sh -- uno zero che arriva dal modo in cui cerchi non e'
# un'assenza. L'etichetta passa dall'ambiente, non da `awk -v`, perche' `-v` elabora le sequenze di
# escape (lezione di negative_copia_allenamenti.sh).
riga_ok() { # <output> <etichetta>
  # Le due variabili stanno sul COMANDO awk, non su printf: in una pipeline `LAB=x printf ... | awk`
  # la variabile finisce nell'ambiente di printf e awk non la vede, quindi ENVIRON["LAB"] e' vuoto,
  # `line == lab` non matcha mai, e un giro perfettamente discriminatorio viene giudicato cieco.
  # E' il difetto con cui questo file e' partito la prima volta (due giri rossi per colpa dell'arnese);
  # negative_copia_allenamenti.sh, da cui viene il matcher, la passa giusta (`PREF="$2" LAB="$3" awk`).
  printf '%s\n' "$1" | LAB="$2" awk '
    { line = $0
      if (line !~ /^  ok  */) next
      sub(/^  ok  */, "", line)
      gsub(/^[ \t]+|[ \t]+$/, "", line)
      lab = ENVIRON["LAB"]; gsub(/^[ \t]+|[ \t]+$/, "", lab)
      if (line == lab) found = 1
    }
    END { exit found ? 0 : 1 }'
}

# ---- autoprovatura dell'arnese: un secondo, senza DEV ne' Chrome -----------------------------------
# Sta PRIMA di qualunque SSH perche' l'autoprovatura non deve toccare niente. Il fixture viene
# GENERATO (etichette scritte a mano nel verdetto avrebbero provato una copia del log, non il log) e
# serve a dimostrare che `riga_ok` distingue le tre cose che le sono costate due giri falsi: la riga
# a tre spazi, la riga FIGLIA a cinque spazi (l'etichetta passa senza gli spazi che `ck` riceve gia'
# nel testo), e un'etichetta assente. L'uguaglianza, non il prefisso: "e il ragazzo" da sola NON deve
# matchare "e il ragazzo e' ANCORA in lista", perche' un prefisso accettabile direbbe verde su
# un'asserzione diversa da quella chiesta.
if [ "${1:-}" = "--prova-arnese" ]; then
  # Un secondo, senza DEV ne' Chrome, e SENZA eval: il primo tentativo usava `eval "$2"` con gli
  # apici annidati e ha rotto la sintassi del file (bash -n), che e' il modo migliore per accorgersi
  # che un'autoprovatura scritta a mano sta provando se stessa e non l'arnese.
  Fixture=$(cat <<'FIX'
  ok   persone.data_uscita esiste nel DB ed e' nullable
  ok     e il ragazzo e' ANCORA in lista (la data non e' arrivata)
  FAIL con la data uscita nel passato NON compare nel roster -> 'si' (atteso 'no')
  40 passati, 1 falliti
FIX
)
  pa_pass=0; pa_fail=0
  pa() { # <nome> <rc-atteso> <etichetta>
    local rc=0
    riga_ok "$Fixture" "$3" || rc=1
    if [ "$rc" = "$2" ]; then pa_pass=$((pa_pass+1)); echo "  ok   $1"
    else pa_fail=$((pa_fail+1)); echo "  FAIL $1 (riga_ok ha detto $rc, atteso $2)"; fi
  }
  pa "trova una riga ok a tre spazi"           0 "persone.data_uscita esiste nel DB ed e' nullable"
  pa "trova una riga ok FIGLIA a cinque spazi" 0 "e il ragazzo e' ANCORA in lista (la data non e' arrivata)"
  pa "non inventa un'etichetta assente"         1 "la segreteria invece puo' (e' una decisione)"
  pa "non accetta un PREFISSO dell'etichetta"   1 "e il ragazzo"
  pa "non legge una riga FAIL come verde"       1 "con la data uscita nel passato NON compare nel roster"
  echo "autoprovatura arnese: $pa_pass passati, $pa_fail falliti"
  [ "$pa_fail" -eq 0 ] || exit 1
  exit 0
fi

# 2) UN SOLO GIRO ALLA VOLTA. Questo script TOCCA il backend di DEV: due esecuzioni sovrapposte non
#    sono "piu' lente", sono due verdetti senza valore.
BLOCCO=/tmp/opencode/negative_uscita_giocatore.lock
if ! mkdir "$BLOCCO" 2>/dev/null; then
  ALTRO=$(cat "$BLOCCO/pid" 2>/dev/null || echo "")
  if [ -n "$ALTRO" ] && kill -0 "$ALTRO" 2>/dev/null; then
    echo "  0 passati, 1 falliti (prerequisiti)"
    echo "  FAIL un'altra esecuzione e' gia' in corso (PID $ALTRO): due negative test sullo stesso"
    echo "       backend si annullano a vicenda e nessuno dei due verdetti vale."
    exit 1
  fi
  echo "  (raccolto il blocco di un'esecuzione morta, PID ${ALTRO:-nessuno})"
  rm -rf "$BLOCCO"; mkdir "$BLOCCO" || { echo "  FAIL non riesco a creare $BLOCCO"; exit 1; }
fi
echo $$ > "$BLOCCO/pid"

# <file locale> <path nel container>. Il container non ha `--reload` (4 worker), quindi ogni giro
# fa `docker cp` + `docker restart`.
COPPIE=(
  "backend/app/core/tesseramento.py|/app/app/core/tesseramento.py"
  "backend/app/routers/liste_tornei.py|/app/app/routers/liste_tornei.py"
  "backend/app/routers/persone.py|/app/app/routers/persone.py"
  "backend/app/routers/categorie.py|/app/app/routers/categorie.py"
)
T=scripts/test/test_uscita_giocatore.sh
BE=registro_presenze-backend-1
# `-n` quando il comando remoto NON legge stdin; via il `-n` quando gli passi il file da pushare
SSH="ssh -n -i $HOME/.ssh/id_ed25519_dev -o ConnectTimeout=15 root@192.168.178.133"
SSH_IN="ssh -i $HOME/.ssh/id_ed25519_dev -o ConnectTimeout=15 root@192.168.178.133"
D=http://192.168.178.133:3000/api
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
sha() { sha256sum "$1" | cut -c1-16; }

for c in "${COPPIE[@]}"; do
  f="${c%%|*}"; cp="${c##*|}"
  [ -f "$f" ] || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL manca $f"; exit 1; }
  cp "$f" "$TMP/$(basename "$f").pristino"
  # Il pristino del CONTAINER, confrontato prima di sporcare qualunque cosa: se il backend che
  # risponde non esegue gia' questo file, i giri misurerebbero un codice che non e' quello in test.
  LC=$($SSH "docker exec $BE sha256sum $cp" 2>/dev/null | cut -c1-16)
  LL=$(sha "$f")
  if [ "$LC" != "$LL" ]; then
    echo "  FAIL $f: il container NON esegue il file locale ($LC != $LL)."
    echo "       Allinea DEV con ./deploy_dev.sh prima di lanciare questo negative test."
    echo "  0 passati, 1 falliti (prerequisiti)"; exit 1
  fi
done
PRISTINO=$(for c in "${COPPIE[@]}"; do printf '%s ' "$(sha "${c%%|*}")"; done)

push_dev() {
  local c f base
  for c in "${COPPIE[@]}"; do
    f="${c%%|*}"; cp="${c##*|}"; base=$(basename "$f")
    base64 -w0 "$f" | $SSH_IN "base64 -d > /tmp/neg_$base && docker cp /tmp/neg_$base $BE:$cp" \
      || { echo "  FAIL push di $f su DEV non riuscita"; return 1; }
  done
  $SSH "docker restart $BE >/dev/null" || { echo "  FAIL restart del backend su DEV"; return 1; }
  local i
  for i in $(seq 1 40); do
    [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$D/persone/?categoria_id=1")" = "401" ] && return 0
    sleep 2
  done
  echo "  FAIL il backend non e' tornato su (nessun 401 su GET /persone/ in 80s)"
  return 1
}
ripristina() {
  local c f
  # SOLO dalle copie in $TMP: mai `git checkout`, che in questo progetto ha gia' cancellato lavoro
  # non committato dentro un ciclo di test
  for c in "${COPPIE[@]}"; do f="${c%%|*}"; cp "$TMP/$(basename "$f").pristino" "$f"; done
  push_dev || return 1
  local adesso; adesso=$(for c in "${COPPIE[@]}"; do printf '%s ' "$(sha "${c%%|*}")"; done)
  [ "$adesso" = "$PRISTINO" ] || { echo "  FAIL il ripristino non ha riportato i sorgenti pristini ($adesso != $PRISTINO)"; return 1; }
  # L'hash dei byte DENTRO il container, non solo del file locale: e' la lezione di
  # negative_copia_allenamenti.sh -- "hash uguale, file servito mai toccato" e' peggio di non verificare
  for c in "${COPPIE[@]}"; do
    f="${c%%|*}"; cp="${c##*|}"
    local dentro; dentro=$($SSH "docker exec $BE sha256sum $cp" 2>/dev/null | cut -c1-16)
    [ "$dentro" = "$(sha "$f")" ] || { echo "  FAIL $cp nel container non e' pristine ($dentro)"; return 1; }
  done
  return 0
}
trap 'ripristina >/dev/null 2>&1; rm -rf "$TMP" "$BLOCCO"' EXIT

pass=0; fail=0
muta() { # muta <file> <vecchio> <nuovo>  -- ESATTAMENTE una occorrenza, altrimenti si ferma
  python3 - "$1" "$2" "$3" <<'PY'
import sys
p, vecchio, nuovo = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(p, encoding='utf-8').read()
n = s.count(vecchio)
if n != 1:
    print(f'       MUTAZIONE NON VALIDA: {n} occorrenze del frammento in {p}, attesa 1')
    raise SystemExit(2)
open(p, 'w', encoding='utf-8').write(s.replace(vecchio, nuovo))
PY
}

giro() { # giro <nome> <file> <vecchio> <nuovo> <rosso-obbligatorio> <min-rossi> <verde-da-conservare>
  local nome="$1" file="$2" vecchio="$3" nuovo="$4" rosso="$5" min="$6" verde="$7"
  echo
  echo "── $nome  ($file)"
  if ! muta "$file" "$vecchio" "$nuovo"; then
    echo "  FAIL la mutazione non e' applicabile: il sorgente e' cambiato, questo negative test va"
    echo "       aggiornato (non ignorato: se non sa piu' rompere, non sa piu' nemmeno difendere)"
    fail=$((fail+1)); ripristina; return
  fi
  if diff -q "$file" "$TMP/$(basename "$file").pristino" >/dev/null; then
    echo "  FAIL MUTAZIONE NON PARTITA su $file: identica al pristino, il verdetto dopo non prova niente"
    fail=$((fail+1)); ripristina; return
  fi
  if ! push_dev; then fail=$((fail+1)); ripristina; return; fi
  # La mutazione deve essere ANCHE nei byte che il backend esegue davvero
  local cp adesso_c locale_c
  for c in "${COPPIE[@]}"; do
    [ "${c%%|*}" = "$file" ] && cp="${c##*|}"
  done
  adesso_c=$($SSH "docker exec $BE sha256sum $cp" 2>/dev/null | cut -c1-16)
  locale_c=$(sha "$file")
  if [ "$adesso_c" != "$locale_c" ]; then
    echo "  FAIL il container NON esegue i byte mutati ($adesso_c != $locale_c): la mutazione non e'"
    echo "       arrivata al codice che risponde alle richieste, e il verdetto qui sotto non proverebbe niente"
    fail=$((fail+1)); ripristina; return
  fi

  local out rc n tentativi=0
  while :; do
    # `< /dev/null` e' la stessa lezione del `-n` sull'ssh: il test lancia a sua volta ssh verso DEV
    out=$(bash "$T" 2>&1 </dev/null); rc=$?
    if printf '%s\n' "$out" | grep -q 'prerequisiti' && [ "$tentativi" -lt 2 ]; then
      tentativi=$((tentativi+1)); echo "  (prerequisiti non soddisfatti -- login dal limiter: riprovo, tentativo $tentativi)"; sleep 20; continue
    fi
    break
  done
  n=$(printf '%s\n' "$out" | grep -c '^  FAIL')
  printf '%s\n' "$out" | grep '^  FAIL' | sed 's/^/       /' | head -8
  # Il verdetto si valuta su `$out` (il log COMPLETO del giro) e qui viene salvato: nel log del
  # negative finiscono solo i FAIL, e cercare un'asserzione "deve restare verde" in un estratto che
  # non contiene le righe `ok` e' il falso verdetto gia' registrato per negative_copia_allenamenti.sh
  # ("i verdetti si leggono dal log del giro, mai dall'estratto"). Copiato anche in /tmp/opencode per
  # il caso che conta, il giro giudicato cieco: $TMP se ne va con la trap su EXIT.
  printf '%s\n' "$out" > "$TMP/test.$nome.log"
  cp "$TMP/test.$nome.log" "/tmp/opencode/negative_uscita.giro.$nome.log" 2>/dev/null || true

  if ! printf '%s\n' "$out" | grep -qE '^[[:space:]]*[0-9]+ passati, [0-9]+ falliti'; then
    echo "  FAIL il test non arriva al riepilogo (rc $rc): e' morto, e un crash non e' una prova"
    fail=$((fail+1)); ripristina; return
  fi
  if [ "$rc" = "0" ] || [ "$n" = "0" ]; then
    echo "  FAIL il test non si e' accorto di \"$nome\": dice verde su un difetto che deve vedere"
    fail=$((fail+1))
  elif ! printf '%s\n' "$out" | grep '^  FAIL' | grep -q -- "$rosso"; then
    echo "  FAIL nessun rosso riguarda \"$rosso\": il test e' rosso per un altro motivo, quindi questa"
    echo "       mutazione non e' stata vista (e' il caso in cui dieci rossi non dicono niente)"
    fail=$((fail+1))
  elif [ "$n" -lt "$min" ]; then
    echo "  FAIL solo $n rossi, minimo atteso $min per \"$nome\""
    fail=$((fail+1))
  elif ! riga_ok "$out" "$verde"; then
    echo "  FAIL \"$verde\" non e' rimasto verde: la mutazione avrebbe dovuto lasciare intatta quella"
    echo "       regola, e invece il test la perde -- significa che non distingue le due cose"
    fail=$((fail+1))
  else
    echo "  ok   $n rossi, il giusto su \"$rosso\", e \"$verde\" ancora verde"
    pass=$((pass+1))
  fi
  ripristina || { echo "  !! il ripristino e' fallito a meta' giro: fermarsi qui, continuare con un";
                  echo "  !! backend mutato falserebbe tutti i giri successivi"; exit 1; }
}

# ---- i frammenti, presi dal sorgente pristine -------------------------------------------------------
TES=backend/app/core/tesseramento.py
LIS=backend/app/routers/liste_tornei.py
PER=backend/app/routers/persone.py
CAT=backend/app/routers/categorie.py

# 1. La regola cancellata: e' il comportamento di prima del 2026-12-02
REGOLA='_REGOLA = "{t}." + _GIORNO_USCITA + " IS NULL OR {t}." + _GIORNO_USCITA + " > CURRENT_DATE"'
REGOLA_ROT='_REGOLA = "1=1"  # MUTATO: come prima del 2026-12-02, nessuno e mai uscito'
# 2. `>` -> `>=`: la data smette di essere il giorno dell'uscita e diventa l'ultimo giorno in lista
UGUAGLIANZA='" > CURRENT_DATE"'
UGUAGLIANZA_ROT='" >= CURRENT_DATE"'
# 3. Il guard del foglio torneo saltato
GUARDIA='    if e_usciato(persona.data_uscita):'
GUARDIA_ROT='    if False and e_usciato(persona.data_uscita):  # MUTATO'
# 4. Il gate di ruolo sulla data uscita saltato
GATE='    if "data_uscita" in presenti and p.data_uscita != persona.data_uscita:'
GATE_ROT='    if False and "data_uscita" in presenti and p.data_uscita != persona.data_uscita:  # MUTATO'
# 5. L'importazione dell\'anno scorso senza filtro
IMPORTA='        models.Persona.categoria_id == vecchia_cat.id,
        text(FRAMMENTO_ORM)'
IMPORTA_ROT='        models.Persona.categoria_id == vecchia_cat.id,
        text("1=1")  # MUTATO'

SCELTO="${1:-}"; [ -z "$SCELTO" ] || SCELTO="giro_$SCELTO"

# ---- IL PRISTINO VA DIMOSTRATO, NON ASSUNTO ---------------------------------------------------------
# Un hash uguale a un valore sbagliato non e' una prova: se un file era gia' mutato da un'esecuzione
# morta a meta', questo script lo congelerebbe come "pristino".
echo "--- il pristino viene dimostrato prima di qualsiasi giro ---"
ANCORE=(
  "$TES|$REGOLA"
  "$TES|$UGUAGLIANZA"
  "$LIS|$GUARDIA"
  "$PER|$GATE"
  "$CAT|$IMPORTA"
)
n_ancore=0
for a in "${ANCORE[@]}"; do
  f="${a%%|*}"; fr="${a#*|}"
  n=$(python3 -c "import sys;print(open(sys.argv[1],encoding='utf-8').read().count(sys.argv[2]))" \
        "$TMP/$(basename "$f").pristino" "$fr" 2>/dev/null || echo "")
  n_ancore=$((n_ancore+1))
  if [ "$n" != "1" ]; then
    echo "  FAIL il 'pristino' di $f NON ha l'ancora di un giro (occorrenze=${n:-nessuna}):"
    echo "       $(printf '%.72s' "$fr")"
    echo "       Il file era gia' mutato PRIMA che questo script partisse. Fermarsi qui e' l'unica"
    echo "       cosa onesta: continuare significherebbe chiamare 'pristino' un backend con una regola rotta."
    echo "  0 passati, 1 falliti (prerequisiti)"; exit 1
  fi
done
echo "  ok   $n_ancore ancore dei giri trovate una sola volta nel pristino"
echo "PRISTINO: $PRISTINO (identico a quello nei container, verificato sopra)"

# ---------------------------------------------------------------------------
[ -z "$SCELTO" ] || [ "$SCELTO" = "giro_regola-annullata" ] && \
giro regola-annullata "$TES" "$REGOLA" "$REGOLA_ROT" \
  "con la data uscita nel passato NON compare nel roster" 2 \
  "persone.data_uscita esiste nel DB ed e' nullable"

[ -z "$SCELTO" ] || [ "$SCELTO" = "giro_data-ultimo-giorno" ] && \
giro data-ultimo-giorno "$TES" "$UGUAGLIANZA" "$UGUAGLIANZA_ROT" \
  "e da oggi NON e' piu' in lista" 1 \
  "e il ragazzo e' ANCORA in lista (la data non e' arrivata)"

[ -z "$SCELTO" ] || [ "$SCELTO" = "giro_guardia-foglio-tolta" ] && \
giro guardia-foglio-tolta "$LIS" "$GUARDIA" "$GUARDIA_ROT" \
  "con un ragazzo uscito -> 400" 2 \
  "mentre un ragazzo tesserato entra 200"

[ -z "$SCELTO" ] || [ "$SCELTO" = "giro_mister-puo" ] && \
giro mister-puo "$PER" "$GATE" "$GATE_ROT" \
  "il mister che la CAMBIA prende 403" 1 \
  "il mister che manda LO STESSO valore a terra passa 200"

[ -z "$SCELTO" ] || [ "$SCELTO" = "giro_importa-senza-filtro" ] && \
giro importa-senza-filtro "$CAT" "$IMPORTA" "$IMPORTA_ROT" \
  "copia SOLO il tesserato" 1 \
  "POST /categorie/importa-giocatori risponde 200"

echo
echo "verifica finale: i sorgenti sono tornati pristini?"
ADESSO=$(for c in "${COPPIE[@]}"; do printf '%s ' "$(sha "${c%%|*}")"; done)
if [ "$ADESSO" = "$PRISTINO" ]; then
  echo "  ok   pristine ($ADESSO)"
else
  echo "  FAIL sorgenti DIVERSI dal pristino ($ADESSO != $PRISTINO): rilanciare ./deploy_dev.sh"
  fail=$((fail+1))
fi
echo "  (GET /persone/ risponde $(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "$D/persone/?categoria_id=1") senza token: 401 = il backend di DEV e' quello giusto)"

echo
echo "negative test: $pass passati, $fail falliti"
[ "$fail" -eq 0 ] || exit 1
