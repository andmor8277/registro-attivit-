#!/usr/bin/env bash
# ==============================================================================
# test_weekend_gare_torneo.sh — le gare di torneo entrano nella programmazione del weekend
# ==============================================================================
# Cosa verifica, e perche' ogni asserzione c'e':
#   1. GET /weekend/{id}/gare-torneo risponde 200: l'endpoint esiste e l'auth passa.
#   2. Le gare di torneo DENTRO le date del weekend ci sono: e' il punto del giro — le gare
#      vivono in tornei_gare, tabella separata da partite, e prima il weekend le ignorava
#      del tutto (il caso reale: weekend 18-23 con le gare di Natale gia' in calendario).
#   3. La gara FUORI dalle date del weekend non c'e': il filtro e' per range, non "tutte".
#   4. La gara di un ALTRA societa' non c'e' anche se la data combacia: lo scope vale qui
#      come in tutto il resto dell'app (tornei.societa_id, non solo il weekend).
#   5. Il payload porta torneo_nome e categoria_nome: la UI li mostra (badge + gruppo).
#   6. L'ordine e' per data: il calendario si legge dal 18 al 23, non per id.
#   7. Un weekend senza gare nel range risponde []: stato vuoto pulito, non errore.
#   8. GET /weekend/{id}/partite continua a funzionare: il giro non tocca la strada vecchia.
#   9. Senza token -> 401, weekend inesistente -> 404, utente di altra societa' -> 403:
#      le stesse difese degli altri endpoint del weekend.
#
# Non tocca dati reali: torneo, weekend, societa' e utenti di prova con prefisso univoco,
# tutti cancellati alla fine (anche se il test fallisce, via trap).
# ==============================================================================

set -u
DEV="192.168.178.133"
SSH="ssh -i ~/.ssh/id_ed25519_dev root@$DEV"
BASE="http://$DEV:3000/api"
C="registro_presenze-backend-1"

pass=0; fail=0
ck() { # ck <nome> <reale> <atteso>
  if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "  ok $1";
  else fail=$((fail+1)); echo "  FAIL $1 -> '$2' (atteso '$3')"; fi
}
ckcontiene() {
  case "$2" in *"$3"*) pass=$((pass+1)); echo "  ok $1";;
  *) fail=$((fail+1)); echo "  FAIL $1 -> non trovato '$3' in: ${2:0:160}";; esac
}
cknoncontiene() {
  case "$2" in *"$3"*) fail=$((fail+1)); echo "  FAIL $1 -> trovato '$3' (non doveva)";;
  *) pass=$((pass+1)); echo "  ok $1";; esac
}

TS=$(date +%s)
P="testwgt_$TS"          # prefisso univoco di TUTTO cio' che creiamo
U="${P}_admin"
U2="${P}_altro"
PW='WeekendGare9!'

# ── utente di prova: admin della societa' 1 (come demo_tornei) ───────────────
$SSH "docker exec $C python -c \"
from app.database import SessionLocal
from app.models import Utente
from app.core.security import hash_password
db = SessionLocal()
db.add(Utente(username='$U', password_hash=hash_password('$PW'), is_admin=1, is_super_admin=0, societa_id=1, nome='Test', cognome='WeekendGare', ruolo=None))
db.commit(); db.close()
\"" || { echo "FAIL creazione utente di prova"; exit 1; }

pulizia() {
  $SSH "docker exec -i \$(docker ps -qf name=db) psql -U registro_user -d registro -f -" <<SQL 2>/dev/null
DELETE FROM tornei_gare WHERE torneo_id IN (SELECT id FROM tornei WHERE nome LIKE '$P%');
DELETE FROM tornei_categorie WHERE torneo_id IN (SELECT id FROM tornei WHERE nome LIKE '$P%');
DELETE FROM liste_torneo_giocatori WHERE lista_id IN (SELECT id FROM liste_torneo WHERE nome LIKE '$P%');
DELETE FROM liste_torneo WHERE nome LIKE '$P%';
DELETE FROM tornei WHERE nome LIKE '$P%';
DELETE FROM weekend WHERE nome LIKE '$P%';
DELETE FROM login_bloccaggi WHERE chiave LIKE '$P%';
DELETE FROM utenti WHERE username LIKE '$P%';
DELETE FROM societa WHERE nome LIKE '$P%';
SQL
}
trap pulizia EXIT

# ── login ────────────────────────────────────────────────────────────────────
TOKEN="$(curl -s -X POST "$BASE/auth/token" -H 'Content-Type: application/x-www-form-urlencoded' \
  --data-urlencode "username=$U" --data-urlencode "password=$PW" | jq -r '.access_token // empty')"
ck "il login dell'utente di prova funziona" "$([ -n "$TOKEN" ] && echo si || echo no)" "si"
[ -z "$TOKEN" ] && { echo "FAIL senza token: il resto del test non ha senso"; exit 1; }
AUTH="Authorization: Bearer $TOKEN"

# ── dati di prova: categoria, torneo con 3 gare, weekend 18-23 ───────────────
CAT=$($SSH "docker exec \$(docker ps -qf name=db) psql -U registro_user -d registro -tA -c \"SELECT id FROM categorie WHERE societa_id=1 ORDER BY id LIMIT 1\"" | tr -d '\r')
[ -z "$CAT" ] && { echo "FAIL nessuna categoria su societa' 1"; exit 1; }

TORNEO=$(curl -s -X POST "$BASE/tornei/" -H "$AUTH" -H 'Content-Type: application/json' \
  -d "{\"nome\":\"$P WINTER CUP\",\"categorie_id\":[$CAT]}")
TID="$(printf '%s' "$TORNEO" | jq -r '.id // empty')"
ck "torneo di prova creato" "$([ -n "$TID" ] && echo si || echo no)" "si"

gara() { # gara <avversario> <data>
  curl -s -X POST "$BASE/tornei/$TID/gare" -H "$AUTH" -H 'Content-Type: application/json' \
    -d "{\"avversario\":\"$1\",\"data\":\"$2\",\"ora\":\"10:30\",\"campo\":\"Campo $1\"}" | jq -r '.id // empty'
}
G_IN1=$(gara "${P}-ROCCA" "2026-12-19")     # dentro il weekend
G_IN2=$(gara "${P}-RADIO" "2026-12-22")     # dentro il weekend
G_FUORI=$(gara "${P}-FUORI" "2026-12-30")   # fuori dal weekend
ck "gara dentro il range (19/12) creata" "$([ -n "$G_IN1" ] && echo si || echo no)" "si"
ck "gara dentro il range (22/12) creata" "$([ -n "$G_IN2" ] && echo si || echo no)" "si"
ck "gara fuori dal range (30/12) creata" "$([ -n "$G_FUORI" ] && echo si || echo no)" "si"

WK=$(curl -s -X POST "$BASE/weekend/" -H "$AUTH" -H 'Content-Type: application/json' \
  -d "{\"nome\":\"$P WEEKEND\",\"data_inizio\":\"2026-12-18\",\"data_fine\":\"2026-12-23\"}")
WID="$(printf '%s' "$WK" | jq -r '.id // empty')"
ck "weekend 18-23 creato" "$([ -n "$WID" ] && echo si || echo no)" "si"

# ── societa' + torneo + gara di un'altra societa', stessa data (scope) ───────
$SSH "docker exec -i \$(docker ps -qf name=db) psql -U registro_user -d registro -f -" <<SQL >/dev/null
INSERT INTO societa (nome, nome_breve) VALUES ('$P SOCIETA', '$P');
INSERT INTO tornei (societa_id, nome) SELECT id, '$P TORNEO ALTRO' FROM societa WHERE nome='$P SOCIETA';
INSERT INTO tornei_gare (torneo_id, avversario, data)
  SELECT id, '$P-ALTRASOC', '2026-12-20' FROM tornei WHERE nome='$P TORNEO ALTRO';
INSERT INTO utenti (username, password_hash, societa_id, is_admin, is_super_admin)
  VALUES ('$U2', (SELECT password_hash FROM utenti WHERE username='$U'),
          (SELECT id FROM societa WHERE nome='$P SOCIETA'), 1, 0);
SQL
TOKEN2="$(curl -s -X POST "$BASE/auth/token" -H 'Content-Type: application/x-www-form-urlencoded' \
  --data-urlencode "username=$U2" --data-urlencode "password=$PW" | jq -r '.access_token // empty')"
ck "login utente dell'altra societa'" "$([ -n "$TOKEN2" ] && echo si || echo no)" "si"

# ── 1-6: l'endpoint restituisce le gare giuste, e solo quelle ────────────────
RIS="$(curl -s -w '\n%{http_code}' "$BASE/weekend/$WID/gare-torneo" -H "$AUTH")"
COD="$(printf '%s' "$RIS" | tail -1)"
BODY="$(printf '%s' "$RIS" | sed '$d')"
ck "GET gare-torneo risponde 200" "$COD" "200"
ckcontiene "la gara del 19/12 (dentro il weekend) c'e'" "$BODY" "$P-ROCCA"
ckcontiene "la gara del 22/12 (dentro il weekend) c'e'" "$BODY" "$P-RADIO"
cknoncontiene "la gara del 30/12 (fuori dal weekend) non c'e'" "$BODY" "$P-FUORI"
cknoncontiene "la gara dell'altra societa' non c'e' (scope)" "$BODY" "$P-ALTRASOC"
ckcontiene "il payload porta il nome del torneo" "$BODY" "$P WINTER CUP"
ckcontiene "il payload porta il nome della categoria" "$BODY" '"categoria_nome"'
ckcontiene "il payload porta le categorie iscritte del torneo (per dedurre le gare senza categoria)" "$BODY" '"torneo_categorie"'
# L'ordine e' per data: la colonna data non decresce MAI (nel range ci possono essere anche
# gare reali della societa', non solo quelle del test) e le due gare del test stanno in
# ordine relativo (19/12 prima di 22/12).
ORDINE="$(printf '%s' "$BODY" | jq -r 'if ([.[].data]) == ([.[].data] | sort) then "si" else "no" end')"
POS1="$(printf '%s' "$BODY" | jq -r 'to_entries[] | select(.value.avversario=="'"$P"'-ROCCA") | .key')"
POS2="$(printf '%s' "$BODY" | jq -r 'to_entries[] | select(.value.avversario=="'"$P"'-RADIO") | .key')"
ck "le date sono in ordine non decrescente" "$ORDINE" "si"
ck "le gare del test sono in ordine relativo (19/12 prima di 22/12)" "$([ "$POS1" -lt "$POS2" ] 2>/dev/null && echo si || echo no)" "si"

# ── 7: weekend senza gare nel range -> [] ────────────────────────────────────
WK2=$(curl -s -X POST "$BASE/weekend/" -H "$AUTH" -H 'Content-Type: application/json' \
  -d "{\"nome\":\"$P VUOTO\",\"data_inizio\":\"2027-01-02\",\"data_fine\":\"2027-01-03\"}")
WID2="$(printf '%s' "$WK2" | jq -r '.id // empty')"
VUOTO="$(curl -s "$BASE/weekend/$WID2/gare-torneo" -H "$AUTH")"
ck "weekend senza gare nel range risponde lista vuota" "$VUOTO" "[]"

# ── 8: la strada vecchia (partite del weekend) non e' toccata ────────────────
COD_PARTITE="$(curl -s -o /dev/null -w '%{http_code}' "$BASE/weekend/$WID/partite" -H "$AUTH")"
ck "GET partite del weekend continua a rispondere 200" "$COD_PARTITE" "200"

# ── 9: le difese ─────────────────────────────────────────────────────────────
COD_401="$(curl -s -o /dev/null -w '%{http_code}' "$BASE/weekend/$WID/gare-torneo")"
ck "senza token -> 401" "$COD_401" "401"
COD_404="$(curl -s -o /dev/null -w '%{http_code}' "$BASE/weekend/99999999/gare-torneo" -H "$AUTH")"
ck "weekend inesistente -> 404" "$COD_404" "404"
COD_403="$(curl -s -o /dev/null -w '%{http_code}' "$BASE/weekend/$WID/gare-torneo" -H "Authorization: Bearer $TOKEN2")"
ck "utente di altra societa' -> 403" "$COD_403" "403"

echo
echo "════════════════════════════════════════"
echo "  $pass passati, $fail falliti"
echo "════════════════════════════════════════"
[ "$fail" -eq 0 ]
