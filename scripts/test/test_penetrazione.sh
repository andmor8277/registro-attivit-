#!/usr/bin/env bash
# ==============================================================================
# test_penetrazione.sh — batteria di attacco mirata contro DEV
# ==============================================================================
# Cosa fa e perche': il Giro C ha spostato il JWT in un cookie httpOnly; questo
# test verifica che le difese reggano ad attacchi reali, non solo che i flag
# ci siano. Sezioni:
#   A. JWT e sessione      — falsificazione (alg=none, segreto debole, token
#                            scaduto, payload manomesso), fissazione di sessione
#   B. Isolamento tenant   — X-Societa-Id onorato solo ai super_admin, CRUD
#                            cross-societa', endpoint admin/super_admin, vincolo
#                            deve_cambiare_password, 401 senza credenziali
#   C. Iniezione           — SQLi (login, search), XSS conservato, SSTI,
#                            path traversal e contenuto finto nell'upload
#   D. Esposizione info    — docs/OpenAPI, .env/.git, CORS arbitrario, header
#                            di sicurezza, errori senza stack trace
#   E. Pubblici            — enumerazione token invito
#   F. Forza bruta         — login_guard (blocco account) e rate limiter (429)
#
# Regole di sicurezza del test stesso:
#   - SOLO utenti di prova (testpen_*); nessun account reale e' toccato.
#   - Il brute force e' fatto sull'utente di prova, in fondo, perche' lo
#     blocca: tutti i test autenticati girano PRIMA con token valido.
#   - Il rate limiter del login e' 10/minuto per IP: lo script draina la
#     finestra (sleep 65) prima delle sezioni che fanno molte login, altrimenti
#     i 429 sporcano i risultati delle altre sezioni.
#   - Pulizia finale di utenti, societa' di prova, persone di prova e blocchi.
#   - I python nel container passano da stdin (docker exec -i ... python -):
#     il quoting annidato dentro ssh e' il trappolone che ha gia' morso due
#     volte, qui non c'e' nessun comando python scritto inline.
# ==============================================================================

set -u
DEV="192.168.178.133"
SSH="ssh -i ~/.ssh/id_ed25519_dev root@$DEV"
BASE="http://$DEV:3000/api"
C="registro_presenze-backend-1"
TMP=/tmp/opencode

pass=0; fail=0
ck() { # ck <nome> <reale> <atteso>
  if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "  ok $1";
  else fail=$((fail+1)); echo "  FAIL $1 -> '$2' (atteso '$3')"; fi
}
cknegato() { # cknegato <nome> <codice> — un accesso negato onesto e' 403 o 404
  case "$2" in
    403|404) pass=$((pass+1)); echo "  ok $1 ($2)";;
    *) fail=$((fail+1)); echo "  FAIL $1 -> '$2' (atteso 403 o 404)";;
  esac
}
ckcontiene() {
  case "$2" in *"$3"*) pass=$((pass+1)); echo "  ok $1";;
  *) fail=$((fail+1)); echo "  FAIL $1 -> non trovato '$3' in: ${2:0:140}";; esac
}
cknoncontiene() {
  case "$2" in *"$3"*) fail=$((fail+1)); echo "  FAIL $1 -> trovato '$3' (non doveva)";;
  *) pass=$((pass+1)); echo "  ok $1";; esac
}

U_MISTER="testpen_mister"
U_ADMIN="testpen_admin"
U_RATE="testpen_rate"
PW='PenTest9!'
SOC2="__testpen_societa__"

# ── setup: utenti di prova, seconda societa', persona vittima ────────────────
cat > $TMP/pen_setup.py <<'PY'
import sys
from app.database import SessionLocal
from app.models import Utente, Societa, Persona
from app.core.security import hash_password
from sqlalchemy import text
mister, admin, rate, pw, soc2nome = sys.argv[1:6]
db = SessionLocal()
db.query(Utente).filter(Utente.username.like('testpen%')).delete(synchronize_session=False)
# ilike, non like: l'API normalizza il cognome in MAIUSCOLO (format_cognome), le
# persone create via API hanno il cognome maiuscolo e un like case-sensitive le
# lascerebbe nel DB per sempre (succeduto davvero: 7 persone di prova perse).
db.query(Persona).filter(Persona.cognome.ilike('__testpen_%')).delete(synchronize_session=False)
db.query(Societa).filter(Societa.nome == soc2nome).delete(synchronize_session=False)
db.execute(text("DELETE FROM login_bloccaggi WHERE chiave LIKE 'testpen%' OR chiave LIKE '%drop table%'"))
s2 = Societa(nome=soc2nome); db.add(s2); db.flush()
vittima = Persona(societa_id=s2.id, nome='Vittima', cognome='__testpen_vittima__')
db.add(vittima)
db.add(Utente(username=mister, password_hash=hash_password(pw), is_admin=0, is_super_admin=0, societa_id=1, nome='Pen', cognome='Mister', ruolo='mister'))
db.add(Utente(username=admin, password_hash=hash_password(pw), is_admin=1, is_super_admin=0, societa_id=1, nome='Pen', cognome='Admin', ruolo='admin'))
db.add(Utente(username=rate, password_hash=hash_password(pw), is_admin=0, is_super_admin=0, societa_id=1, nome='Pen', cognome='Rate', ruolo='mister'))
db.commit()
print('SOC2ID=' + str(s2.id)); print('VID=' + str(vittima.id))
db.close()
PY
$SSH "docker exec -i $C python -" "$U_MISTER" "$U_ADMIN" "$U_RATE" "$PW" "$SOC2" < $TMP/pen_setup.py > $TMP/pen_setup.out \
  || { echo "FAIL setup"; cat $TMP/pen_setup.out; exit 1; }
SOC2ID="$(grep -o 'SOC2ID=[0-9]*' $TMP/pen_setup.out | cut -d= -f2)"
VID="$(grep -o 'VID=[0-9]*' $TMP/pen_setup.out | cut -d= -f2)"
[ -n "$SOC2ID" ] && [ -n "$VID" ] || { echo "FAIL setup: id mancanti"; cat $TMP/pen_setup.out; exit 1; }

pulizia() {
  $SSH "docker exec -i $C python -" < $TMP/pen_cleanup.py 2>/dev/null
}
cat > $TMP/pen_cleanup.py <<'PY'
from app.database import SessionLocal
from app.models import Utente, Societa, Persona
from sqlalchemy import text
db = SessionLocal()
db.query(Utente).filter(Utente.username.like('testpen%')).delete(synchronize_session=False)
db.query(Persona).filter(Persona.cognome.ilike('__testpen_%')).delete(synchronize_session=False)
db.query(Societa).filter(Societa.nome == '__testpen_societa__').delete(synchronize_session=False)
db.execute(text("DELETE FROM login_bloccaggi WHERE chiave LIKE 'testpen%' OR chiave LIKE '%drop table%'"))
db.commit(); db.close()
print('pulito')
PY
trap pulizia EXIT

login() { # login <user> <pw> -> token o vuoto. Un 429 (rate limit 10/min per IP: questo test fa
          # molti login di fila) aspetta la finestra e riprova UNA volta; un 401 vero resta vuoto.
  local out cod
  out=$(curl -s -w '\n%{http_code}' --max-time 20 -X POST "$BASE/auth/token" \
    -H 'Content-Type: application/x-www-form-urlencoded' \
    --data-urlencode "username=$1" --data-urlencode "password=$2")
  cod="${out##*$'\n'}"
  if [ "$cod" = "429" ]; then
    echo "  429 sul login di $1 (rate limit): aspetto 65s e riprovo una volta" >&2
    sleep 65
    out=$(curl -s -w '\n%{http_code}' --max-time 20 -X POST "$BASE/auth/token" \
      -H 'Content-Type: application/x-www-form-urlencoded' \
      --data-urlencode "username=$1" --data-urlencode "password=$2")
  fi
  printf '%s' "${out%$'\n'*}" | python3 -c "import sys,json;print(json.load(sys.stdin).get('access_token',''))" 2>/dev/null
}

cod_auth() { # cod_auth <args curl>: CODICE HTTP del login, con un retry su 429 (stesso motivo di
             # login(): il pen test martella /auth/token e la finestra da 10/min puo' chiudersi
             # a meta' batteria). Un 401 vero e un 500 restano esattamente cio' che sono.
  local cod
  cod=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/auth/token" "$@")
  if [ "$cod" = "429" ]; then
    echo "  429 sul login (rate limit): aspetto 65s e riprovo una volta" >&2
    sleep 65
    cod=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/auth/token" "$@")
  fi
  echo "$cod"
}

SECRET_KEY="$($SSH "docker exec $C sh -c 'echo \$SECRET_KEY'")"
[ -n "$SECRET_KEY" ] || { echo "FAIL: SECRET_KEY non letto dal container"; exit 1; }

echo "=== A. JWT e sessione ==="
T_MISTER="$(login "$U_MISTER" "$PW")"
T_ADMIN="$(login "$U_ADMIN" "$PW")"
[ -n "$T_MISTER" ] && [ -n "$T_ADMIN" ] || { echo "FAIL: login di prova non riuscito"; exit 1; }

# A1: alg=none — header senza firma; se la lib accettasse alg none l'attacco e'
# totale. PyJWT e' chiamato con algorithms=[HS256]: deve rifiutare.
NONE="$(python3 - "$T_MISTER" <<'PY'
import base64, json, sys
b64 = lambda d: base64.urlsafe_b64encode(json.dumps(d).encode()).rstrip(b'=').decode()
p = json.loads(base64.urlsafe_b64decode(sys.argv[1].split('.')[1] + '=='))
print(b64({"alg":"none","typ":"JWT"}) + '.' + b64(p) + '.')
PY
)"
ck "A1 alg=none rifiutato -> 401" \
   "$(curl -s -o /dev/null -w '%{http_code}' "$BASE/auth/me" -H "Authorization: Bearer $NONE")" "401"

# A2: firma con segreto debole — se SECRET_KEY fosse prevedibile, chi la indovina
# si firma token da super_admin. La chiave vera e' random: 'secret' non deve valere.
cat > $TMP/pen_weak.py <<'PY'
import sys
import jwt
mister, pw = sys.argv[1], sys.argv[2]
print(jwt.encode({'sub': mister, 'is_admin': 1, 'is_super_admin': 1, 'societa_id': 1, 'exp': 9999999999}, 'secret', algorithm='HS256'))
PY
WEAK="$($SSH "docker exec -i $C python -" "$U_MISTER" "$PW" < $TMP/pen_weak.py)"
ck "A2 token firmato con segreto debole rifiutato -> 401" \
   "$(curl -s -o /dev/null -w '%{http_code}' "$BASE/auth/me" -H "Authorization: Bearer $WEAK")" "401"

# A3: token scaduto ma con firma VERA — la scadenza deve valere anche cosi'.
cat > $TMP/pen_expired.py <<'PY'
import sys
import jwt
from datetime import datetime, timedelta, timezone
mister, key = sys.argv[1], sys.argv[2]
print(jwt.encode({'sub': mister, 'is_admin': 0, 'societa_id': 1, 'exp': datetime.now(timezone.utc) - timedelta(hours=1)}, key, algorithm='HS256'))
PY
EXP="$($SSH "docker exec -i $C python -" "$U_MISTER" "$SECRET_KEY" < $TMP/pen_expired.py)"
ck "A3 token scaduto (firma vera) rifiutato -> 401" \
   "$(curl -s -o /dev/null -w '%{http_code}' "$BASE/auth/me" -H "Authorization: Bearer $EXP")" "401"

# A4: payload manomesso con firma originale — la firma copre il payload: alzare
# is_admin senza rifirmare deve rompere la verifica.
TAMPERED="$(python3 - "$T_MISTER" <<'PY'
import base64, json, sys
h, p, s = sys.argv[1].split('.')
b64 = lambda d: base64.urlsafe_b64encode(json.dumps(d).encode()).rstrip(b'=').decode()
payload = json.loads(base64.urlsafe_b64decode(p + '=='))
payload['is_admin'] = 1; payload['is_super_admin'] = 1
print(h + '.' + b64(payload) + '.' + s)
PY
)"
ck "A4 payload manomesso (firma originale) rifiutato -> 401" \
   "$(curl -s -o /dev/null -w '%{http_code}' "$BASE/auth/me" -H "Authorization: Bearer $TAMPERED")" "401"

# A5: fissazione di sessione — due login devono dare token diversi.
T2="$(login "$U_MISTER" "$PW")"
ck "A5 due login -> token diversi (niente fissazione)" \
   "$([ -n "$T2" ] && [ "$T_MISTER" != "$T2" ] && echo diversi || echo uguali)" "diversi"

echo "=== B. Isolamento tenant e autorizzazioni ==="
# B1: l'header X-Societa-Id vale SOLO per i super_admin (deps.py): un mister che
# se lo spaccia deve continuare a vedere solo la propria societa'.
NORMALE="$(curl -s "$BASE/persone/" -H "Authorization: Bearer $T_MISTER" | python3 -c 'import sys,json;print(len(json.load(sys.stdin)))' 2>/dev/null)"
FINTO="$(curl -s "$BASE/persone/" -H "Authorization: Bearer $T_MISTER" -H "X-Societa-Id: $SOC2ID" | python3 -c 'import sys,json;print(len(json.load(sys.stdin)))' 2>/dev/null)"
ck "B1 X-Societa-Id spacciato da mister non cambia i dati ($FINTO vs $NORMALE)" "$FINTO" "$NORMALE"

# B2: la persona vittima sta nella societa' 2: la lista del mister non la contiene
# (l'endpoint non ha un parametro search: il filtro e' l'isolamento del tenant).
TROVATA="$(curl -s "$BASE/persone/" -H "Authorization: Bearer $T_MISTER" | python3 -c 'import sys,json;print(sum(1 for p in json.load(sys.stdin) if p.get("cognome")=="__testpen_vittima__"))' 2>/dev/null)"
ck "B2 la lista del mister non contiene la persona dell'altra societa'" "$TROVATA" "0"

# B3-B4: scrittura cross-societa'.
cknegato "B3 PUT persona di altra societa'" \
   "$(curl -s -o /dev/null -w '%{http_code}' -X PUT "$BASE/persone/$VID" -H "Authorization: Bearer $T_MISTER" -H 'Content-Type: application/json' -d '{"nome":"X","cognome":"Y"}')"
cknegato "B4 DELETE persona di altra societa'" \
   "$(curl -s -o /dev/null -w '%{http_code}' -X DELETE "$BASE/persone/$VID" -H "Authorization: Bearer $T_MISTER")"

# B5-B6: endpoint admin come mister.
ck "B5 POST /auth/utenti come mister -> 403" \
   "$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/auth/utenti" -H "Authorization: Bearer $T_MISTER" -H 'Content-Type: application/json' -d '{"username":"testpen_x","password":"Xy12345!","societa_id":1}')" "403"
ck "B6 GET /auth/utenti come mister -> 403" \
   "$(curl -s -o /dev/null -w '%{http_code}' "$BASE/auth/utenti" -H "Authorization: Bearer $T_MISTER")" "403"

# B7-B8: endpoint super_admin come admin NON super.
ck "B7 POST /societa/ come admin non-super -> 403" \
   "$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/societa/" -H "Authorization: Bearer $T_ADMIN" -H 'Content-Type: application/json' -d '{"nome":"__testpen_societa2__"}')" "403"
ck "B8 DELETE /societa/$SOC2ID come admin non-super -> 403" \
   "$(curl -s -o /dev/null -w '%{http_code}' -X DELETE "$BASE/societa/$SOC2ID" -H "Authorization: Bearer $T_ADMIN")" "403"

# B9: deve_cambiare_password — chi ha la password temporanea non legge anagrafiche
# finche' non cambia (la lista dei percorsi consentiti e' ristretta).
cat > $TMP/pen_flag.py <<'PY'
import sys
from app.database import SessionLocal
from app.models import Utente
user, valore = sys.argv[1], sys.argv[2] == '1'
db = SessionLocal()
u = db.query(Utente).filter(Utente.username == user).first()
u.deve_cambiare_password = valore
db.commit(); db.close()
PY
$SSH "docker exec -i $C python -" "$U_MISTER" "1" < $TMP/pen_flag.py >/dev/null
ck "B9 con deve_cambiare_password GET /persone/ -> 403" \
   "$(curl -s -o /dev/null -w '%{http_code}' "$BASE/persone/" -H "Authorization: Bearer $T_MISTER")" "403"
$SSH "docker exec -i $C python -" "$U_MISTER" "0" < $TMP/pen_flag.py >/dev/null

# B10: campione di endpoint sensibili senza credenziali.
for R in "/persone/" "/partite/" "/auth/utenti" "/societa/"; do
  ck "B10 $R senza credenziali -> 401" \
     "$(curl -s -o /dev/null -w '%{http_code}' "$BASE$R")" "401"
done

echo "=== C. Iniezione ==="
# C1: SQLi nel login — l'ORM parametrizza; qualunque payload deve dare 401 pulito,
# mai 500 (un 500 con dettagli e' gia' una fuga di informazioni).
for P in "testpen' OR '1'='1" "testpen'--" "testpen' OR 1=1--" "'; DROP TABLE utenti;--"; do
  ck "C1 SQLi login ('$P') -> 401 senza 500" \
     "$(cod_auth --data-urlencode "username=$P" --data-urlencode "password=x")" "401"
done

# C2: SQLi nella search — 200 e lo stesso numero di risultati della ricerca pulita:
# un payload che allarga il WHERE si vede qui.
BASE_N="$(curl -s "$BASE/persone/?search=testpenzzz" -H "Authorization: Bearer $T_MISTER" | python3 -c 'import sys,json;print(len(json.load(sys.stdin)))' 2>/dev/null)"
SQUI="$(curl -s "$BASE/persone/?search=testpenzzz%27%20OR%20%271%27%3D%271" -H "Authorization: Bearer $T_MISTER" | python3 -c 'import sys,json;print(len(json.load(sys.stdin)))' 2>/dev/null)"
ck "C2 SQLi nella search non allarga i risultati ($SQUI vs $BASE_N)" "$SQUI" "$BASE_N"

# C3: XSS conservato — l'API restituisce il payload cosi' com'e' (e' il frontend,
# con Vue, a fare l'escape; il pericolo reale sarebbe v-html su dati utente, C3b).
# Il cognome torna MAIUSCOLO (format_cognome normalizza), il nome no: e' il nome
# che deve restare verbatim.
RISP_XSS="$(curl -s -X POST "$BASE/persone/" -H "Authorization: Bearer $T_MISTER" -H 'Content-Type: application/json' \
  -d '{"nome":"<script>alert(1)</script>","cognome":"__testpen_xss__"}')"
ck "C3 payload XSS accettato senza errore server -> 200" \
   "$(printf '%s' "$RISP_XSS" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("nome",""))' 2>/dev/null)" "<script>alert(1)</script>"
VHTML="$(grep -rn 'v-html' frontend/src --include=*.vue 2>/dev/null | grep -v 'icone\[' | wc -l)"
ck "C3b nessun v-html su contenuto utente nel frontend" "$VHTML" "0"

# C4: SSTI — il payload va restituito letterale, mai valutato. Il cognome viene
# normalizzato in maiuscolo dall'API: il lookup e' case-insensitive.
curl -s -X POST "$BASE/persone/" -H "Authorization: Bearer $T_MISTER" -H 'Content-Type: application/json' \
  -d '{"nome":"{{7*7}}","cognome":"__testpen_ssti__"}' >/dev/null
SSTI="$(curl -s "$BASE/persone/" -H "Authorization: Bearer $T_MISTER" | python3 -c 'import sys,json;d=[p["nome"] for p in json.load(sys.stdin) if p.get("cognome","").upper()=="__TESTPEN_SSTI__"];print(d[0] if d else "")' 2>/dev/null)"
ck "C4 SSTI restituito letterale (non 49)" "$SSTI" "{{7*7}}"

# C5-C7: upload — nome con traversal (il server genera uuid4, l'originale conta
# solo per l'estensione), contenuto finto, SVG con script. Il file del C5 e' un
# PNG vero perche' i magic bytes vengono verificati PRIMA del nome: con un
# contenuto finto il 400 arriva per il contenuto e il traversal non viene provato.
printf 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==' | base64 -d > $TMP/pen_1px.png
UP="$(curl -s -X POST "$BASE/societa/upload/logo" -H "Authorization: Bearer $T_ADMIN" \
  -F "file=@$TMP/pen_1px.png;filename=../../boom.jpg" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("filename",""))' 2>/dev/null)"
case "$UP" in
  *".."*|*"/"*) fail=$((fail+1)); echo "  FAIL C5 nome upload con traversal: $UP";;
  logo_*) pass=$((pass+1)); echo "  ok C5 nome upload sicuro (uuid4): $UP";;
  "") fail=$((fail+1)); echo "  FAIL C5 upload traversal: risposta vuota";;
esac
FAKE="$(printf 'questo non e un immagine' | curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/societa/upload/logo" -H "Authorization: Bearer $T_ADMIN" -F 'file=@-;filename=finto.jpg')"
ck "C6 upload con contenuto non-immagine -> 400 (magic bytes)" "$FAKE" "400"
SVG="$(printf '<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>' | curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/societa/upload/logo" -H "Authorization: Bearer $T_ADMIN" -F 'file=@-;filename=xss.svg')"
ck "C7 upload SVG con script -> 400 (SVG non ammesso)" "$SVG" "400"

echo "=== D. Esposizione di informazioni ==="
for R in "/docs" "/redoc" "/openapi.json"; do
  ck "D1 $R non esposto -> 404" "$(curl -s -o /dev/null -w '%{http_code}' "$BASE$R")" "404"
done
# D2: nginx serve l'SPA per qualunque percorso sconosciuto (try_files -> index.html),
# quindi /.env risponde 200 CON L'HTML DELL'SPA: cio' che conta e' che il contenuto
# non sia il file vero. Un segreto nella risposta sarebbe la fuga.
for R in "/.env" "/.git/config" "/docker-compose.yml"; do
  RISP="$(curl -s "http://$DEV:3000$R")"
  ck "D2 $R non espone il file vero (SPA fallback)" \
     "$(printf '%s' "$RISP" | grep -cE 'SECRET_KEY=|DB_PASSWORD=|POSTGRES_PASSWORD=|BEGIN (RSA|OPENSSH) PRIVATE')" "0"
done
CORS_EVIL="$(curl -s -D - -o /dev/null "$BASE/auth/me" -H 'Origin: https://attaccante.example')"
cknoncontiene "D3 CORS non risponde ad origin arbitrarie" "$CORS_EVIL" "access-control-allow-origin"
CORS_OK="$(curl -s -D - -o /dev/null "$BASE/auth/me" -H "Origin: http://$DEV:3000")"
ckcontiene "D4 CORS risponde all'origine lecita" "$CORS_OK" "access-control-allow-origin"
HDRS="$(curl -s -D - -o /dev/null "http://$DEV:3000/")"
ckcontiene "D5 X-Frame-Options presente (clickjacking)" "$HDRS" "X-Frame-Options"
ckcontiene "D5 X-Content-Type-Options presente (nosniff)" "$HDRS" "X-Content-Type-Options"
MALF="$(curl -s -o $TMP/pen_malf.json -w '%{http_code}' -X POST "$BASE/auth/token" -H 'Content-Type: application/json' -d '{non json')"
ck "D6 body malformato -> 422" "$MALF" "422"
cknoncontiene "D6b nessun traceback nella risposta" "$(cat $TMP/pen_malf.json)" "Traceback"

echo "=== E. Endpoint pubblici ==="
ck "E1 token invito a caso -> 404 (niente oracolo)" \
   "$(curl -s -o /dev/null -w '%{http_code}' "$BASE/inviti/verifica/00000000-0000-0000-0000-000000000000")" "404"
ENTROPIA="$(grep -cE 'uuid4|token_urlsafe|secrets\.' backend/app/routers/inviti.py)"
ck "E2 token invito generato con uuid4/secrets (non contatore)" "$([ "$ENTROPIA" -ge 1 ] && echo si || echo no)" "si"

echo "=== F. Forza bruta (ultima: blocca l'utente di prova) ==="
# La finestra del rate limiter e' 1 minuto: draina prima, cosi' i 10 tentativi
# stanno dentro il limite del limiter e il blocco lo fa login_guard, non il 429.
sleep 65
for i in $(seq 1 10); do
  curl -s -o /dev/null -X POST "$BASE/auth/token" --data-urlencode "username=$U_MISTER" --data-urlencode "password=sbagliata$i"
done
sleep 65
LOCK="$(curl -s -X POST "$BASE/auth/token" --data-urlencode "username=$U_MISTER" --data-urlencode "password=$PW")"
# Il messaggio vero del login_guard e' "Troppi tentativi di accesso... Riprova tra N minuti":
# cercare "blocc" era l'asserzione sbagliata (il blocco funziona, la parola no).
ckcontiene "F1 dopo 10 fallimenti la password GIUSTA e' rifiutata (account bloccato)" "$LOCK" "Troppi tentativi"
CODE=""
for i in $(seq 1 11); do
  CODE="$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/auth/token" --data-urlencode "username=$U_RATE" --data-urlencode "password=sbagliata$i")"
  [ "$CODE" = "429" ] && break
done
ck "F2 rate limiter sul login: 429 entro 11 tentativi ravvicinati" "$CODE" "429"

echo "  $pass passati, $fail falliti"
[ "$fail" = "0" ] || exit 1
