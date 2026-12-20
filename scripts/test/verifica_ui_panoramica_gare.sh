#!/bin/bash
# Verifica VISIVA della sezione "Prossima gara" della Panoramica, con Chrome headless su DEV.
#
# Perche' esiste, accanto ai test API: i due difetti segnalati dal titolare il 20/12/2026
# («non fa vedere tutte le partite in programma, anzi ne mette una del torneo fuori casa
# addirittura in casa») vivono nel modo in cui la Home DIPINGE la lista, non in una regola del
# backend. Il grep sul bundle direbbe che il testo e' distribuito, non che:
#   - una gara gia' giocata dentro un foglio ancora aperto non finisce in Panoramica (prima
#     diventava la prima della lista e la finestra sulla prima gara nascondeva tutto il resto);
#   - una gara di torneo in campo esterno finisce sotto "In trasferta" (prima: sempre "In casa",
#     perche' casa/fuori per le gare di torneo non esiste e il titolo senza " vs " non diceva niente).
#
# Scenario costruito (tutto marcato __demo_panoramica__, tutto ripulito alla fine):
#   - un torneo con tre gare dei Pulcini: una giocata T-2, una futura in campo esterno, una
#     futura in TIGERS STADIUM (impianto della societa' su DEV);
#   - un foglio del weekend che le contiene tutte e tre (come lo scrive creaConvocazioneDaWeekend);
#   - due partite di campionato future degli Esordienti, una marcata fuori e una casa.
# La Panoramica dell'admin di prova deve mostrare ESATTAMENTE le quattro gare future, ognuna nel
# gruppo giusto, e nessuna gara passata.
#
# NON e' nella suite di run_suite_dev.sh: vuole Google Chrome e crea dati di prova. Si lancia a mano:
#   bash scripts/test/verifica_ui_panoramica_gare.sh
# Esce 0 se tutto e' verde e la console della pagina e' pulita. Schermate in /tmp/opencode/ui-panoramica/.
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
CHROME="${CHROME:-/usr/bin/google-chrome-stable}"
SSH="ssh -i $HOME/.ssh/id_ed25519_dev -o ConnectTimeout=15 root@192.168.178.133"
D=http://192.168.178.133:3000/api
q() { $SSH "docker exec -i \$(docker ps -qf name=db) psql -U registro_user -d registro -tA -f -" <<< "$1" 2>&1 | tr -d '\r'; }

if [ ! -x "$CHROME" ]; then echo "serve Google Chrome ($CHROME). Sovrascrivibile con CHROME=/percorso/chrome"; exit 1; fi
if ! command -v node >/dev/null 2>&1; then echo "serve node"; exit 1; fi

P=__demo_panoramica__
U=demo_panoramica
CATP=19   # Pulcini 2016: la categoria del torneo e del foglio
CATE=26   # Esordienti 2015: la categoria delle partite di campionato
CAMPO_NOSTRO="TIGERS STADIUM"   # impianto di casa della societa' 1 su DEV: se cambia, cambia la premessa

OGGI=$(date +%F)
PASSATA=$(date -d "-2 days" +%F)
FUTURA=$(date -d "+1 day" +%F)
FUTURA2=$(date -d "+2 days" +%F)

pulisci() {
  q "DELETE FROM convocazione_giocatori WHERE gara_id IN (SELECT cg.id FROM convocazione_gare cg JOIN convocazioni c ON c.id=cg.convocazione_id WHERE c.weekend_id IN (SELECT id FROM weekend WHERE nome LIKE '$P%'));
     DELETE FROM convocazione_gare WHERE convocazione_id IN (SELECT id FROM convocazioni WHERE weekend_id IN (SELECT id FROM weekend WHERE nome LIKE '$P%'));
     DELETE FROM convocazioni WHERE weekend_id IN (SELECT id FROM weekend WHERE nome LIKE '$P%');
     DELETE FROM weekend WHERE nome LIKE '$P%';
     DELETE FROM liste_torneo_giocatori WHERE lista_id IN (SELECT id FROM liste_torneo WHERE nome LIKE '$P%');
     DELETE FROM liste_torneo WHERE nome LIKE '$P%';
     DELETE FROM tornei_gare WHERE torneo_id IN (SELECT id FROM tornei WHERE nome LIKE '$P%');
     DELETE FROM tornei_categorie WHERE torneo_id IN (SELECT id FROM tornei WHERE nome LIKE '$P%');
     DELETE FROM tornei WHERE nome LIKE '$P%';
     DELETE FROM partite WHERE avversario LIKE '$P%';
     DELETE FROM utente_categorie WHERE utente_id IN (SELECT id FROM utenti WHERE username LIKE '$U%');
     DELETE FROM login_bloccaggi WHERE chiave LIKE '$U%';
     DELETE FROM utenti WHERE username LIKE '$U%';" >/dev/null
  echo "  ripulito"
}

echo "--- controllo statico del template ---"
(cd "$DIR/../../frontend" && node "$DIR/controllo_template.cjs" src/features/home/Home.vue)
if [ $? -ne 0 ]; then
  echo "  il template usa identificatori che <script setup> non espone: la pagina sarebbe bianca"
  echo "  0 passati, 1 falliti (controllo template)"
  exit 1
fi

echo "--- preparo i dati di prova su DEV (gara passata: $PASSATA, future: $FUTURA e $FUTURA2) ---"
pulisci
PW=$(openssl rand -hex 12)
BE="registro_presenze-backend-1"
HASH=$($SSH "docker exec $BE python -c \"from app.core.security import hash_password; print(hash_password('$PW'))\"" 2>/dev/null | tr -d '\r' | tail -1)
[ -z "$HASH" ] && { echo "  hash fallito"; exit 1; }
# utente demo: admin della societa' 1, la Panoramica di un admin mostra TUTTE le categorie
q "INSERT INTO utenti (username,password_hash,societa_id,is_admin,is_super_admin,ruolo)
   VALUES ('$U','$HASH',1,1,0,NULL);" >/dev/null

TOK=$(curl -s --max-time 25 -X POST "$D/auth/token" --data-urlencode "username=$U" --data-urlencode "password=$PW" \
      | python3 -c "import sys,json;print(json.load(sys.stdin).get('access_token',''))")
[ -z "$TOK" ] && { echo "  login fallito"; pulisci; exit 1; }
echo "  token ok"

post() { curl -s --max-time 25 -X POST "$D$1" -H "Authorization: Bearer $TOK" -H 'Content-Type: application/json' -d "$2"; }
post_id() { post "$1" "$2" | python3 -c "import sys,json
try: print(json.load(sys.stdin).get('id',''))
except Exception: print('')" 2>/dev/null; }

TID=$(post_id /tornei/ "{\"nome\":\"$P-WINTER CUP\",\"categorie_id\":[$CATP],\"data_inizio\":\"$PASSATA\",\"data_fine\":\"$FUTURA2\",\"luogo\":\"Centro Sportivo Prova\"}")
[ -z "$TID" ] && { echo "  creazione torneo fallita"; pulisci; exit 1; }
echo "  torneo $TID"

gara_id() { post /tornei/$TID/gare "$1" | python3 -c "import sys,json
try: print(json.load(sys.stdin).get('id',''))
except Exception: print('')" 2>/dev/null; }
# Tre gare: una GIOCATA (T-2, campo esterno), una futura in campo esterno, una futura nel campo nostro
G1=$(gara_id "{\"categoria_id\":$CATP,\"numero\":1,\"avversario\":\"$P-RIVA PASSATA\",\"data\":\"$PASSATA\",\"ora\":\"10:30\",\"ora_appuntamento\":\"09:45\",\"campo\":\"CAMPO PASSATO ESTERNO\"}")
G2=$(gara_id "{\"categoria_id\":$CATP,\"numero\":2,\"avversario\":\"$P-RIVA FUTURA\",\"data\":\"$FUTURA\",\"ora\":\"12:00\",\"ora_appuntamento\":\"11:15\",\"campo\":\"CAMPO FUTURO ESTERNO\"}")
G3=$(gara_id "{\"categoria_id\":$CATP,\"numero\":3,\"avversario\":\"$P-RIVA CASA\",\"data\":\"$FUTURA\",\"ora\":\"16:00\",\"ora_appuntamento\":\"15:15\",\"campo\":\"$CAMPO_NOSTRO\"}")
[ -z "$G1" ] || [ -z "$G2" ] || [ -z "$G3" ] && { echo "  creazione gare fallita ($G1 $G2 $G3)"; pulisci; exit 1; }
echo "  gare $G1 (passata) $G2 $G3"

WID=$(post_id /weekend/ "{\"nome\":\"$P-WEEKEND\",\"data_inizio\":\"$PASSATA\",\"data_fine\":\"$FUTURA2\"}")
[ -z "$WID" ] && { echo "  creazione weekend fallita"; pulisci; exit 1; }

# Il foglio del weekend con le tre gare di torneo DENTRO, scritte come le scrive
# creaConvocazioneDaWeekend: titolo "Avversario (Torneo)", tornei_gara_id sulla riga, niente partita_id
CID=$(post_id /convocazioni/ "{\"categoria_id\":$CATP,\"weekend_id\":$WID,\"data_inizio\":\"$PASSATA\",\"data_fine\":\"$FUTURA2\",\"gare\":[
  {\"numero\":1,\"tornei_gara_id\":$G1,\"gara\":\"$P-RIVA PASSATA ($P-WINTER CUP)\",\"data\":\"$PASSATA\",\"campo\":\"CAMPO PASSATO ESTERNO\",\"inizio_gara\":\"10:30\",\"giocatori\":[]},
  {\"numero\":2,\"tornei_gara_id\":$G2,\"gara\":\"$P-RIVA FUTURA ($P-WINTER CUP)\",\"data\":\"$FUTURA\",\"campo\":\"CAMPO FUTURO ESTERNO\",\"inizio_gara\":\"12:00\",\"giocatori\":[]},
  {\"numero\":3,\"tornei_gara_id\":$G3,\"gara\":\"$P-RIVA CASA ($P-WINTER CUP)\",\"data\":\"$FUTURA\",\"campo\":\"$CAMPO_NOSTRO\",\"inizio_gara\":\"16:00\",\"giocatori\":[]}]}" )
[ -z "$CID" ] && { echo "  creazione foglio fallita"; pulisci; exit 1; }
echo "  foglio $CID con le tre gare di torneo"

# Due partite di campionato future di un'ALTRA categoria: la Panoramica deve mostrarle tutte e due
post /partite/ "{\"categoria_id\":$CATE,\"data_partite\":\"$FUTURA\",\"ora\":\"15:00\",\"avversario\":\"$P-ELIS TEST\",\"campo\":\"CAMPO PARTITA ESTERNO\",\"casa_fuori\":\"fuori\"}" >/dev/null
post /partite/ "{\"categoria_id\":$CATE,\"data_partite\":\"$FUTURA2\",\"ora\":\"18:00\",\"avversario\":\"$P-CASA TEST\",\"campo\":\"$CAMPO_NOSTRO\",\"casa_fuori\":\"casa\"}" >/dev/null
NP=$(q "SELECT count(*) FROM partite WHERE avversario LIKE '$P%'")
[ "$NP" != "2" ] && { echo "  creazione partite fallita ($NP/2)"; pulisci; exit 1; }
echo "  due partite di campionato future"

echo
echo "--- apro la Panoramica con Chrome headless ---"
node "$DIR/ui_panoramica_gare.cjs" "$PW" "$U"
RC=$?

# La verita' dietro i verdi a schermo: il browser dice cosa e' dipinto, il DB dice che il fixture
# era davvero quello dichiarato (una gara passata dentro un foglio aperto, un campo nostro, un
# campo esterno). Si fa PRIMA della ripulitura: dopo non c'e' piu' niente da guardare.
echo
echo "--- cosa dice il database di cio' che ho visto a schermo ---"
ck() { if [ -z "$2" ] && [ -z "$3" ]; then echo "  FAIL $1 -> entrambi vuoti: non ha misurato nulla"; RC=1; return; fi
       if [ "$2" = "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1 -> '$2' (atteso '$3')"; RC=1; fi; }
ck "il foglio di prova esiste con le tre gare di torneo" \
  "$(q "SELECT count(*) FROM convocazione_gare WHERE convocazione_id=$CID AND tornei_gara_id IS NOT NULL")" "3"
ck "la gara passata e' davvero passata ($PASSATA)" \
  "$(q "SELECT to_char(data, 'YYYY-MM-DD') FROM tornei_gare WHERE id=$G1")" "$PASSATA"
ck "il campo nostro e' un impianto della societa'" \
  "$(q "SELECT count(*) FROM campi_da_gioco WHERE societa_id=1 AND etichetta='$CAMPO_NOSTRO'")" "1"
ck "le gare future sono davvero future" \
  "$(q "SELECT count(*) FROM tornei_gare WHERE id IN ($G2,$G3) AND data > CURRENT_DATE")" "2"

echo
echo "--- ripulisco i dati di prova ---"
pulisci

exit $RC
