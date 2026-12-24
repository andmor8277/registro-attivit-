#!/bin/bash
# Verifica VISIVA dell'export PDF/JPEG della SINGOLA gara in Convocazioni, con Chrome headless su DEV.
#
# Perche' esiste, accanto a verifica_ui_export_jpeg.sh: il foglio del weekend ha DUE livelli di
# export -- il foglio INTERO (bottoni in alto) e la SINGOLA gara (bottoni PDF/JPG nel pannello).
# La sonda clicca e conta i file davvero scaricati + i blob che passano da URL.createObjectURL;
# il nome del file scaricato e' asserzione esso stesso: deve dire quale gara (data), altrimenti due
# export dello stesso weekend finiscono in cartella con un (1) appeso.
#
# NON e' nella suite di run_suite_dev.sh (che scopre i test_*.sh): vuole Google Chrome e crea dati
# di prova. Si lancia a mano:
#   bash scripts/test/verifica_ui_export_gara.sh
# Gli scaricati restano in /tmp/opencode/ui-export-gara/: servono a guardare con i propri occhi.
#
# Il weekend di prova usa date FUORI dal weekend demo (18-23, gia' convocato): la pagina scarta come
# "gia' convocato" qualsiasi weekend che si sovrappone a un foglio esistente, quindi un weekend di
# prova sugli stessi giorni non mostrerebbe mai la sua chip (succeso davvero, prima prova).
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
CHROME="${CHROME:-/usr/bin/google-chrome-stable}"
SSH="ssh -i $HOME/.ssh/id_ed25519_dev -o ConnectTimeout=15 root@192.168.178.133"
q() { $SSH "docker exec -i \$(docker ps -qf name=db) psql -U registro_user -d registro -tA -f -" <<< "$1" 2>&1 | tr -d '\r'; }
API="http://192.168.178.133:3000/api"

if [ ! -x "$CHROME" ]; then echo "serve Google Chrome ($CHROME). Sovrascrivibile con CHROME=/percorso/chrome"; exit 1; fi
if ! command -v node >/dev/null 2>&1; then echo "serve node"; exit 1; fi

echo "--- preparazione ambiente demo ---"
PREP=$(bash "$DIR/prepara_demo_tornei.sh" 2>&1)
PW=$(printf '%s' "$PREP" | sed -n 's/.*password_admin_demo=\(.*\)/\1/p' | tail -1)
[ -z "$PW" ] && { echo "FAIL: preparazione demo (password mancante)"; exit 1; }

TOK=$(curl -s --max-time 25 -X POST "$API/auth/token" --data-urlencode "username=demo_tornei" \
  --data-urlencode "password=$PW" | python3 -c "import sys,json;print(json.load(sys.stdin).get('access_token',''))" 2>/dev/null)
[ -z "$TOK" ] && { echo "FAIL: login demo_tornei"; exit 1; }

WID=$(curl -s --max-time 25 -X POST "$API/weekend/" -H "Authorization: Bearer $TOK" -H 'Content-Type: application/json' \
  -d '{"nome":"PROBE export gara","data_inizio":"2027-01-08","data_fine":"2027-01-10"}' | python3 -c "import sys,json;print(json.load(sys.stdin).get('id',''))" 2>/dev/null)
[ -z "$WID" ] && { echo "FAIL: creazione weekend di prova"; exit 1; }
echo "weekend di prova: $WID"

PID=$(curl -s --max-time 25 -X POST "$API/partite/" -H "Authorization: Bearer $TOK" -H 'Content-Type: application/json' \
  -d '{"categoria_id":19,"data_partite":"2027-01-09","ora":"10:00","avversario":"PROBE AVVERSARIO","campo":"Campo PROBE","casa_fuori":"casa","societa_id":1,"weekend_id":'"$WID"'}' \
  | python3 -c "import sys,json;print(json.load(sys.stdin).get('id',''))" 2>/dev/null)
[ -z "$PID" ] && { echo "FAIL: creazione partita di prova"; curl -s -X DELETE "$API/weekend/$WID" -H "Authorization: Bearer $TOK" -o /dev/null; exit 1; }
echo "partita di prova: $PID"

node "$DIR/ui_export_gara.cjs" "$PW"
RC=$?

echo "--- pulizia ---"
FOGLI=$(q "SELECT coalesce(string_agg(id::text, ','), '') FROM convocazioni WHERE weekend_id = $WID")
if [ -n "$FOGLI" ]; then
  echo "pulizia fogli della prova: $FOGLI"
  q "DELETE FROM convocazione_giocatori WHERE gara_id IN (SELECT id FROM convocazione_gare WHERE convocazione_id IN ($FOGLI));
     DELETE FROM convocazione_gare WHERE convocazione_id IN ($FOGLI);
     DELETE FROM convocazioni WHERE id IN ($FOGLI);" >/dev/null
else
  echo "nessun foglio della prova da pulire (la sonda esporta senza salvare)"
fi
curl -s -X DELETE "$API/weekend/$WID" -H "Authorization: Bearer $TOK" -o /dev/null -w "pulizia weekend: %{http_code}\n"
q "DELETE FROM partite WHERE id = $PID;" >/dev/null
echo "pulizia partita: fatta"
exit $RC
