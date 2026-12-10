#!/usr/bin/env bash
# ==============================================================================
# test_cookie_session.sh — il Giro C: la sessione del browser vive in un cookie httpOnly
# ==============================================================================
# Cosa verifica, e perche' ogni asserzione c'e':
#   1. POST /auth/token emette Set-Cookie thof_session con HttpOnly (il punto del giro:
#      il JWT non deve piu' essere leggibile da script), SameSite=lax (mitiga CSRF: una
#      POST cross-site non porta il cookie), Path=/ e Max-Age (vita = vita del token).
#   2. Il body del login porta ANCORA access_token: l'APK autentica con Bearer e i test
#      API con curl — nessuno dei due legge i cookie. Rompere il body romperebbe l'APK.
#   3. GET /auth/me con SOLO il cookie (nessun Authorization) -> 200: e' la via nuova.
#   4. GET /auth/me con SOLO Bearer -> 200: retrocompatibilita' APK + test API.
#   5. GET /auth/me senza niente -> 401 (il smoke di verifica_deploy.sh conta su questo).
#   6. Cookie manomesso -> 401 (firma JWT verificata anche sulla via cookie).
#   7. POST /auth/logout -> 200 e Set-Cookie che CANCELLA il cookie (thof_session=; con
#      Max-Age=0 o Expires nel passato). E' la chiusura vera della sessione browser: prima
#      del giro il "Esci" e il logout per inattivita' lasciavano il JWT valido 30 giorni.
#   8. POST /auth/logout senza cookie -> 200 lo stesso: deve funzionare anche con la
#      sessione gia' morta, altrimenti il "Esci" di un utente con token scaduto non pulisce.
#   9. Su DEV (http) Secure NON c'e': se ci fosse, il browser su http scarterebbe il cookie
#      e il login muore in silenzio. Su PROD (https) arriva Secure: verificato a mano lì.
#
# Non tocca dati: fa login con un utente di prova creato e cancellato da solo, e pulisce
# anche login_bloccaggi (la regola dei test: utenti di prova + contatori, sempre).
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
ckcontiene() { # ckcontiene <nome> <haystack> <needle>
  case "$2" in *"$3"*) pass=$((pass+1)); echo "  ok $1";;
  *) fail=$((fail+1)); echo "  FAIL $1 -> non trovato '$3' in: ${2:0:160}";; esac
}
cknoncontiene() {
  case "$2" in *"$3"*) fail=$((fail+1)); echo "  FAIL $1 -> trovato '$3' (non doveva)";;
  *) pass=$((pass+1)); echo "  ok $1";; esac
}

# ── utente di prova ──────────────────────────────────────────────────────────
U="testcookie_$(date +%s)"
PW='CookieTest9!'
$SSH "docker exec $C python -c \"
from app.database import SessionLocal
from app.models import Utente
from app.core.security import hash_password
db = SessionLocal()
db.add(Utente(username='$U', password_hash=hash_password('$PW'), is_admin=0, is_super_admin=0, societa_id=1, nome='Test', cognome='Cookie', ruolo='mister'))
db.commit(); db.close()
\"" || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "FAIL creazione utente di prova"; exit 1; }

pulizia() {
  $SSH "docker exec $C python -c \"
from app.database import SessionLocal
from app.models import Utente
from sqlalchemy import text
db = SessionLocal()
db.query(Utente).filter(Utente.username=='$U').delete()
db.execute(text(\\\"DELETE FROM login_bloccaggi WHERE chiave='$U'\\\"))
db.commit(); db.close()
\"" 2>/dev/null
}
trap pulizia EXIT

# ── 1-2: login → Set-Cookie + body intatto ──────────────────────────────────
RISP="$(curl -s -D - -o /tmp/opencode/ck_body.json -X POST "$BASE/auth/token" \
  -H 'Content-Type: application/x-www-form-urlencoded' \
  --data-urlencode "username=$U" --data-urlencode "password=$PW")"
COOKIE="$(printf '%s' "$RISP" | grep -i '^set-cookie:' | grep -i 'thof_session=' | head -1 | sed 's/^[Ss]et-[Cc]ookie: //')"
ck "il login emette il cookie thof_session" "$([ -n "$COOKIE" ] && echo si || echo no)" "si"
ckcontiene "il cookie e' HttpOnly" "$COOKIE" "HttpOnly"
ckcontiene "il cookie e' SameSite=lax (mitiga CSRF cross-site)" "$COOKIE" "SameSite=lax"
ckcontiene "il cookie ha Path=/" "$COOKIE" "Path=/"
ckcontiene "il cookie ha Max-Age (vita = vita del token)" "$COOKIE" "Max-Age="
cknoncontiene "su DEV http il cookie NON e' Secure (altrimenti il browser lo scarta in silenzio)" "$COOKIE" "Secure"
ckcontiene "il body del login porta ancora access_token (APK e test API)" "$(cat /tmp/opencode/ck_body.json)" "access_token"
TOKEN="$(python3 -c "import json;print(json.load(open('/tmp/opencode/ck_body.json'))['access_token'])" 2>/dev/null)"
if [ -z "$TOKEN" ]; then echo "  0 passati, 1 falliti (prerequisiti)"; echo "FAIL token mancante dal login"; exit 1; fi

# ── 3: /auth/me con SOLO il cookie ──────────────────────────────────────────
ME_COOKIE="$(curl -s -o /tmp/opencode/ck_me.json -w '%{http_code}' "$BASE/auth/me" -H "Cookie: $COOKIE")"
ck "/auth/me con SOLO il cookie -> 200 (la via nuova del browser)" "$ME_COOKIE" "200"
ck "/auth/me col cookie restituisce l'utente giusto" "$(python3 -c "import json;print(json.load(open('/tmp/opencode/ck_me.json')).get('username',''))" 2>/dev/null)" "$U"

# ── 4: /auth/me con SOLO Bearer (APK + test API) ────────────────────────────
ME_BEARER="$(curl -s -o /dev/null -w '%{http_code}' "$BASE/auth/me" -H "Authorization: Bearer $TOKEN")"
ck "/auth/me con SOLO Bearer -> 200 (retrocompatibilita' APK e test)" "$ME_BEARER" "200"

# ── 5: senza niente -> 401 ──────────────────────────────────────────────────
ME_NULLA="$(curl -s -o /dev/null -w '%{http_code}' "$BASE/auth/me")"
ck "/auth/me senza cookie ne' header -> 401" "$ME_NULLA" "401"

# ── 6: cookie manomesso -> 401 ──────────────────────────────────────────────
# La firma e' sostituita per intero, non "ultimo carattere cambiato": in base64url l'ultimo
# char puo' contenere bit di padding che il decode ignora, quindi sostituirlo lascia a volte
# la firma identica e il test diventa flaky (verde con l'app rotta o rosso con l'app sana,
# a seconda dei bit del token random di quel giro).
SIG_ROTTO="$(printf '%s' "$TOKEN" | cut -d. -f1-2).AAAA"
COOKIE_CATTIVO="thof_session=$SIG_ROTTO; Path=/"
ME_CATTIVO="$(curl -s -o /dev/null -w '%{http_code}' "$BASE/auth/me" -H "Cookie: $COOKIE_CATTIVO")"
ck "cookie manomesso -> 401 (la firma vale anche sulla via cookie)" "$ME_CATTIVO" "401"

# ── 7: prima del logout, un'altra rotta autenticata accetta il cookie ────────
CAT="$(curl -s -o /dev/null -w '%{http_code}' "$BASE/categorie/" -H "Cookie: $COOKIE")"
ck "una rotta qualunque (GET /categorie/) accetta il cookie -> 200" "$CAT" "200"

# ── 8: logout cancella il cookie e revoca il JWT server-side (M-01) ─────────
OUT="$(curl -s -D - -o /dev/null -X POST "$BASE/auth/logout" -H "Cookie: $COOKIE")"
ck "POST /auth/logout -> 200" "$(printf '%s' "$OUT" | head -1 | grep -o '200' | head -1)" "200"
SET_OUT="$(printf '%s' "$OUT" | grep -i '^set-cookie:' | grep -i 'thof_session=' | head -1)"
# Starlette scrive il valore vuoto tra virgolette (thof_session=""); accetto entrambe le forme,
# cio' che conta e' che il valore sia vuoto e Max-Age=0 (asserito sotto).
case "$SET_OUT" in
  *'thof_session=""'*|*'thof_session;'*|*'thof_session='*) pass=$((pass+1)); echo "  ok il logout emette la cancellazione del cookie";;
  *) fail=$((fail+1)); echo "  FAIL il logout emette la cancellazione del cookie -> ${SET_OUT:0:160}";;
esac
ckcontiene "la cancellazione ha Max-Age=0 o Expires nel passato" "$SET_OUT" "Max-Age=0"

# ── 9: dopo il logout il vecchio JWT (cookie o Bearer) e' revocato -> 401 ───
REV_COOKIE="$(curl -s -o /dev/null -w '%{http_code}' "$BASE/auth/me" -H "Cookie: $COOKIE")"
ck "dopo logout il vecchio cookie e' rifiutato server-side -> 401" "$REV_COOKIE" "401"
REV_BEARER="$(curl -s -o /dev/null -w '%{http_code}' "$BASE/auth/me" -H "Authorization: Bearer $TOKEN")"
ck "dopo logout il vecchio Bearer e' rifiutato server-side -> 401" "$REV_BEARER" "401"

# ── 10: logout senza cookie -> 200 lo stesso ────────────────────────────────
OUT2="$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/auth/logout")"
ck "logout senza cookie -> 200 (deve funzionare a sessione gia' morta)" "$OUT2" "200"

echo "  $pass passati, $fail falliti"
[ "$fail" = "0" ] || exit 1
