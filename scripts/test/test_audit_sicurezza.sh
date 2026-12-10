#!/bin/bash
# Regression suite per i fix dell'audit statico di sicurezza (C-01, C-02, C-03, H-01, H-02, M-02, M-04, M-05, L-01).
# Crea SOLO oggetti di prova su DEV e li rimuove integralmente con trap su EXIT.
set -u

D=http://192.168.178.133:3000/api
WEB=http://192.168.178.133:3000
SSH="ssh -i $HOME/.ssh/id_ed25519_dev -o ConnectTimeout=15 root@192.168.178.133"
BE="registro_presenze-backend-1"
q() { $SSH "docker exec -i \$(docker ps -qf name=db) psql -U registro_user -d registro -tA -f -" <<< "$1" | tr -d '\r'; }

pass=0; fail=0
ck() { if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "  ok   $1"; else fail=$((fail+1)); echo "  FAIL $1 -> '$2' (atteso '$3')"; fi }
ck_in() { if echo "$2" | grep -qiF "$3"; then pass=$((pass+1)); echo "  ok   $1"; else fail=$((fail+1)); echo "  FAIL $1 -> manca '$3'"; fi }
ck_notin() { if echo "$2" | grep -qiF "$3"; then fail=$((fail+1)); echo "  FAIL $1 -> trovato '$3'"; else pass=$((pass+1)); echo "  ok   $1"; fi }

cleanup() {
  q "DELETE FROM scouting_giocatori WHERE segnalazione_id IN (SELECT id FROM scouting_segnalazioni WHERE titolo='TestAuditScouting');
     DELETE FROM scouting_segnalazioni WHERE titolo='TestAuditScouting';
     DELETE FROM infortuni WHERE tipo_infortunio='TestAuditInfortunio';
     DELETE FROM valutazioni WHERE note='TestAuditVal';
     DELETE FROM presenze_allenatori WHERE utente_id IN (SELECT id FROM utenti WHERE username LIKE 'testaudit%');
     DELETE FROM utente_categorie WHERE utente_id IN (SELECT id FROM utenti WHERE username LIKE 'testaudit%');
     DELETE FROM openday WHERE cognome='TESTAUDIT';
     DELETE FROM persone WHERE cognome='TESTAUDIT';
     DELETE FROM categorie WHERE nome='TestAuditArchiviata';
     DELETE FROM login_bloccaggi WHERE chiave LIKE 'testaudit%';
     DELETE FROM utenti WHERE username LIKE 'testaudit%';" >/dev/null 2>&1 || true
}
trap cleanup EXIT
cleanup

PW="TestAudit#2026!"
HASH=$($SSH "docker exec $BE python -c \"from app.core.security import hash_password; print(hash_password('$PW'))\"" 2>/dev/null | tr -d '\r' | tail -1)
[ -z "$HASH" ] && { echo "  impossibile generare hash"; exit 1; }

SOC2=$(q "SELECT id FROM societa WHERE id <> 1 ORDER BY id LIMIT 1")
CAT1=$(q "SELECT id FROM categorie WHERE societa_id=1 AND parent_id IS NOT NULL AND is_archiviata=0 ORDER BY id LIMIT 1")
CAT2=$(q "SELECT id FROM categorie WHERE societa_id=$SOC2 AND parent_id IS NOT NULL ORDER BY id LIMIT 1")
[ -z "$CAT2" ] && CAT2=$(q "SELECT id FROM categorie WHERE societa_id=$SOC2 ORDER BY id LIMIT 1")

q "INSERT INTO utenti (username,password_hash,societa_id,is_admin,is_super_admin,ruolo,nome,cognome,codice_fiscale)
   VALUES
     ('testaudit_admin1','$HASH',1,1,0,'admin','Admin','TestAudit','TSTAUD80A01H501X'),
     ('testaudit_mister1','$HASH',1,0,0,'mister','Mister','TestAudit','TSTMST80A01H501Y'),
     ('testaudit_dir1','$HASH',1,0,0,'dirigente','Dir','TestAudit','TSTDIR80A01H501Z'),
     ('testaudit_admin2','$HASH',$SOC2,1,0,'admin','AdminDue','TestAudit','TSTAD280A01H501W');
   INSERT INTO persone (societa_id,nome,cognome,categoria_id,totale_da_pagare)
   VALUES (1,'Uno','TESTAUDIT',$CAT1,100.0), ($SOC2,'Due','TESTAUDIT',$CAT2,200.0);" >/dev/null

U_A1=$(q "SELECT id FROM utenti WHERE username='testaudit_admin1'")
U_M1=$(q "SELECT id FROM utenti WHERE username='testaudit_mister1'")
U_A2=$(q "SELECT id FROM utenti WHERE username='testaudit_admin2'")
P1=$(q "SELECT id FROM persone WHERE cognome='TESTAUDIT' AND societa_id=1 LIMIT 1")
P2=$(q "SELECT id FROM persone WHERE cognome='TESTAUDIT' AND societa_id=$SOC2 LIMIT 1")

q "INSERT INTO scouting_segnalazioni (societa_id,categoria_id,autore_id,titolo,stato,creato_il,aggiornato_il)
   VALUES ($SOC2,$CAT2,$U_A2,'TestAuditScouting','inviata',NOW(),NOW());
   INSERT INTO infortuni (persona_id,categoria_id,societa_id,data_inizio,giorni_assenza,data_fine,tipo_infortunio,note,creato_il)
   VALUES ($P1,$CAT1,1,CURRENT_DATE - INTERVAL '10 days',5,CURRENT_DATE - INTERVAL '2 days','TestAuditInfortunio','NOTA_CLINICA_RISERVATA',NOW());" >/dev/null
SEG2=$(q "SELECT id FROM scouting_segnalazioni WHERE titolo='TestAuditScouting' LIMIT 1")

tok() {
  local out code i
  for i in 1 2 3 4 5; do
    out=$(curl -s -w '\n%{http_code}' --max-time 20 -X POST "$D/auth/token" \
             --data-urlencode "username=$1" --data-urlencode "password=$PW")
    code="${out##*$'\n'}"
    if [ "$code" = "429" ]; then sleep 8; continue; fi
    printf '%s' "${out%$'\n'*}" | python3 -c "import sys,json;print(json.load(sys.stdin).get('access_token',''))" 2>/dev/null
    return 0
  done
  echo ""
}

T_A1=$(tok testaudit_admin1)
T_M1=$(tok testaudit_mister1)
T_D1=$(tok testaudit_dir1)
ck "login utenti prova" "$([ -n "$T_A1" ] && [ -n "$T_M1" ] && [ -n "$T_D1" ] && echo si)" "si"

echo "=== C-01: Mass assignment su PUT /persone/{id} ==="
CODE=$(curl -s -o /dev/null -w '%{http_code}' -X PUT "$D/persone/$P1" -H "Authorization: Bearer $T_A1" -H "Content-Type: application/json" -d "{\"societa_id\":$SOC2}")
ck "C-01 admin non puo' cambiare societa_id -> 403" "$CODE" "403"
CODE=$(curl -s -o /dev/null -w '%{http_code}' -X PUT "$D/persone/$P1" -H "Authorization: Bearer $T_M1" -H "Content-Type: application/json" -d '{"totale_da_pagare":999.0}')
ck "C-01 mister non puo' alterare totale_da_pagare -> 403" "$CODE" "403"
CODE=$(curl -s -o /dev/null -w '%{http_code}' -X PUT "$D/persone/$P1" -H "Authorization: Bearer $T_M1" -H "Content-Type: application/json" -d "{\"categoria_id\":$CAT2}")
ck "C-01 mister non puo' spostare su categoria altrui -> 403" "$CODE" "403"

echo "=== C-02: IDOR cross-tenant su Scouting ==="
CODE=$(curl -s -o /dev/null -w '%{http_code}' "$D/scouting/segnalazioni/$SEG2" -H "Authorization: Bearer $T_A1")
ck "C-02 admin soc1 non legge scouting soc2 -> 403" "$CODE" "403"
CODE=$(curl -s -o /dev/null -w '%{http_code}' -X DELETE "$D/scouting/segnalazioni/$SEG2" -H "Authorization: Bearer $T_A1")
ck "C-02 admin soc1 non elimina scouting soc2 -> 403" "$CODE" "403"

echo "=== C-03: Immagine Docker pulita (credenziali non nel layer) ==="
IMG_CREDS=$($SSH "docker run --rm --entrypoint sh registro_presenze-backend -c 'test -f /app/google-credentials.json && echo PRESENT || echo ABSENT'" 2>/dev/null | tr -d '\r')
ck "C-03 google-credentials.json assente dal layer immagine" "$IMG_CREDS" "ABSENT"

echo "=== H-01: Isolamento multi-tenant endpoint ==="
CODE=$(curl -s -o /dev/null -w '%{http_code}' -X PUT "$D/auth/utenti/$U_M1/categorie" -H "Authorization: Bearer $T_A1" -H "Content-Type: application/json" -d "{\"categoria_ids\":[$CAT2]}")
ck "H-01 auth/utenti/categorie cross-tenant -> 403" "$CODE" "403"
CODE=$(curl -s -o /dev/null -w '%{http_code}' "$D/categorie/$CAT2/responsabili" -H "Authorization: Bearer $T_M1")
ck "H-01 categorie/responsabili cross-tenant -> 403" "$CODE" "403"
CODE=$(curl -s -o /dev/null -w '%{http_code}' "$D/categorie/$CAT2/utenti" -H "Authorization: Bearer $T_A1")
ck "H-01 categorie/utenti cross-tenant -> 403" "$CODE" "403"
CODE=$(curl -s -o /dev/null -w '%{http_code}' "$D/gruppi/?categoria_id=$CAT2" -H "Authorization: Bearer $T_M1")
ck "H-01 gruppi cross-tenant -> 403" "$CODE" "403"
CODE=$(curl -s -o /dev/null -w '%{http_code}' "$D/registro/mese/$CAT2/2026/11" -H "Authorization: Bearer $T_M1")
ck "H-01 registro/mese cross-tenant -> 403" "$CODE" "403"
CODE=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$D/infortuni/" -H "Authorization: Bearer $T_A1" -H "Content-Type: application/json" -d "{\"persona_id\":$P2,\"categoria_id\":$CAT1,\"data_inizio\":\"2026-11-10\",\"giorni_assenza\":5,\"tipo_infortunio\":\"TestAuditInfortunio\"}")
ck "H-01 POST infortuni con persona altrui -> 403" "$CODE" "403"
CODE=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$D/valutazioni/" -H "Authorization: Bearer $T_A1" -H "Content-Type: application/json" -d "{\"persona_id\":$P2,\"categoria_id\":$CAT1,\"note\":\"TestAuditVal\"}")
ck "H-01 POST valutazioni con persona altrui -> 403" "$CODE" "403"
CODE=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$D/presenze-allenatori/" -H "Authorization: Bearer $T_A1" -H "Content-Type: application/json" -d "{\"utente_id\":$U_A2,\"data\":\"2026-11-10\",\"codice\":\"P\"}")
ck "H-01 POST presenze-allenatori utente altrui -> 403" "$CODE" "403"
CODE=$(curl -s -o /dev/null -w '%{http_code}' "$D/societa/$SOC2" -H "Authorization: Bearer $T_M1")
ck "H-01 GET societa/{sid} altrui -> 403" "$CODE" "403"
SOC_CNT=$(curl -s "$D/societa/" -H "Authorization: Bearer $T_M1" | python3 -c "import sys,json;print(len(json.load(sys.stdin)))" 2>/dev/null)
ck "H-01 GET societa/ restituisce solo la propria (1)" "$SOC_CNT" "1"

echo "=== H-02: Note cliniche e PATCH certificato ==="
SCAD=$(curl -s "$D/infortuni/scaduti" -H "Authorization: Bearer $T_M1")
ck_notin "H-02 GET infortuni/scaduti nasconde note cliniche a mister" "$SCAD" "NOTA_CLINICA_RISERVATA"
SCAD_ADM=$(curl -s "$D/infortuni/scaduti" -H "Authorization: Bearer $T_A1")
ck_in "H-02 GET infortuni/scaduti mostra note cliniche ad admin" "$SCAD_ADM" "NOTA_CLINICA_RISERVATA"
CODE=$(curl -s -o /dev/null -w '%{http_code}' -X PATCH "$D/persone/$P1/certificato" -H "Authorization: Bearer $T_D1" -H "Content-Type: application/json" -d '{"scadenza_certificato":"2027-01-01"}')
ck "H-02 PATCH certificato bloccato a dirigente -> 403" "$CODE" "403"

echo "=== M-02 / M-04 / M-05: GDPR JSON body, header Nginx, WebP ==="
CODE=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$D/auth/verify-gdpr" -H "Authorization: Bearer $T_A1" -H "Content-Type: application/json" -d '{"codice_fiscale":"TSTAUD80A01H501X"}')
ck "M-02 verify-gdpr accetta CF nel body JSON -> 200" "$CODE" "200"
HDR_SPA=$(curl -s -D - -o /dev/null "$WEB/")
ck_notin "M-04 SPA non espone versione nginx" "$HDR_SPA" "nginx/"
ck_in "M-04 SPA include Referrer-Policy" "$HDR_SPA" "Referrer-Policy"
ck_in "M-04 SPA include Permissions-Policy" "$HDR_SPA" "Permissions-Policy"
XFO_CNT=$(curl -s -D - -o /dev/null "$D/" | grep -ci '^x-frame-options:')
ck "M-04 API emette esattamente 1 X-Frame-Options (zero conflitti)" "$XFO_CNT" "1"
FAKE_RIFF=$(mktemp)
printf 'RIFF\x00\x00\x00\x00WAVEfmt ' > "$FAKE_RIFF"
CODE=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$D/societa/upload/logo" -H "Authorization: Bearer $T_A1" -F "file=@$FAKE_RIFF;filename=fake.webp")
rm -f "$FAKE_RIFF"
ck "M-05 upload RIFF/WAVE mascherato da .webp rifiutato -> 400" "$CODE" "400"

PORT8000=$($SSH "ss -tln | grep -E '(\*|0\.0\.0\.0):8000 '" || true)
ck "C-03 porta 8000 backend non esposta su 0.0.0.0 (solo loopback)" "$PORT8000" ""

echo "=== Pacchetto 2: H-03 (AES-GCM, anamnesi, openday, encryption-key), M-01, M-03 ==="
# H-03: cifratura AES-256-GCM non deterministica su anamnesi e codice_fiscale
ANAM_A=$(curl -s -X PUT "$D/persone/$P1" -H "Authorization: Bearer $T_A1" -H "Content-Type: application/json" \
  -d '{"nome":"AuditUno","cognome":"TESTAUDIT","anamnesi":"Allergia polline test"}')
RAW_A1=$(q "SELECT anamnesi FROM persone WHERE id=$P1")
ck "H-03 anamnesi cifrata in DB con prefisso GCM1 (47434d31)" "${RAW_A1:0:8}" "47434d31"
curl -s -o /dev/null -X PUT "$D/persone/$P1" -H "Authorization: Bearer $T_A1" -H "Content-Type: application/json" \
  -d '{"nome":"AuditUno","cognome":"TESTAUDIT","anamnesi":"Allergia polline test"}'
RAW_A2=$(q "SELECT anamnesi FROM persone WHERE id=$P1")
ck "H-03 AES-GCM non deterministico (stesso testo -> ciphertext diverso)" "$([ "$RAW_A1" != "$RAW_A2" ] && echo si || echo no)" "si"
DEC_ANAM=$(curl -s "$D/persone/?categoria_id=$CAT1" -H "Authorization: Bearer $T_A1" | python3 -c "import sys,json; rows=[r for r in json.load(sys.stdin) if r['id']==$P1]; print(rows[0].get('anamnesi','') if rows else '')" 2>/dev/null)
ck "H-03 GET persone decifra correttamente anamnesi GCM1" "$DEC_ANAM" "Allergia polline test"

# H-03: openday tel_papa cifrato in DB e decifrato in lettura
OD_ID=$(curl -s -X POST "$D/openday/" -H "Authorization: Bearer $T_A1" -H "Content-Type: application/json" \
  -d '{"nome":"Test","cognome":"TESTAUDIT","data_nascita":"2015-05-05","tel_papa":"3331234567"}' | python3 -c "import sys,json;print(json.load(sys.stdin).get('id',''))" 2>/dev/null)
RAW_OD=$(q "SELECT tel_papa FROM openday WHERE id=${OD_ID:-0}")
ck "H-03 openday tel_papa cifrato in DB con prefisso GCM1" "${RAW_OD:0:8}" "47434d31"
DEC_OD=$(curl -s "$D/openday/" -H "Authorization: Bearer $T_A1" | python3 -c "import sys,json; rows=[r for r in json.load(sys.stdin) if r['id']==${OD_ID:-0}]; print(rows[0].get('tel_papa','') if rows else '')" 2>/dev/null)
ck "H-03 GET openday decifra correttamente tel_papa" "$DEC_OD" "3331234567"

# H-03: rotazione chiave in-memory disabilitata -> 410 (solo super_admin ha accesso)
q "UPDATE utenti SET is_super_admin=1 WHERE username='testaudit_admin1'" >/dev/null
T_SA=$(tok testaudit_admin1)
CODE=$(curl -s -o /dev/null -w '%{http_code}' -X PUT "$D/persone/encryption-key" -H "Authorization: Bearer $T_SA" -H "Content-Type: application/json" -d '{"key":"1234567890123456"}')
ck "H-03 PUT /persone/encryption-key disabilitato -> 410" "$CODE" "410"
q "UPDATE utenti SET is_super_admin=0 WHERE username='testaudit_admin1'" >/dev/null

# M-03: categoria archiviata bloccata sugli endpoint pubblici
CAT_ARCH=$(q "INSERT INTO categorie (societa_id,nome,anno,stagione,is_archiviata) VALUES (1,'TestAuditArchiviata',2010,2020,1) RETURNING id" | head -1)
CODE=$(curl -s -o /dev/null -w '%{http_code}' "$D/persone/public/categoria/$CAT_ARCH")
ck "M-03 GET public/categoria archiviata -> 404" "$CODE" "404"
CODE=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$D/persone/public/" -H "Content-Type: application/json" \
  -d "{\"nome\":\"Spam\",\"cognome\":\"TESTAUDIT\",\"categoria_id\":$CAT_ARCH}")
ck "M-03 POST persone/public su categoria archiviata -> 400" "$CODE" "400"

# M-01: is_active=FALSE blocca immediatamente un JWT valido + logout revoca il token
q "UPDATE utenti SET is_active=FALSE WHERE username='testaudit_dir1'" >/dev/null
CODE=$(curl -s -o /dev/null -w '%{http_code}' "$D/auth/me" -H "Authorization: Bearer $T_D1")
ck "M-01 utente disattivato (is_active=FALSE) bloccato -> 401" "$CODE" "401"
q "UPDATE utenti SET is_active=TRUE WHERE username='testaudit_dir1'" >/dev/null
curl -s -o /dev/null -X POST "$D/auth/logout" -H "Authorization: Bearer $T_D1"
CODE=$(curl -s -o /dev/null -w '%{http_code}' "$D/auth/me" -H "Authorization: Bearer $T_D1")
ck "M-01 JWT revocato dopo POST /auth/logout -> 401" "$CODE" "401"

# M-05: python-jose e passlib rimossi, PyJWT + bcrypt diretti attivi
DEPS_OK=$($SSH "docker exec $BE python -c \"
import importlib.util, jwt, bcrypt
assert importlib.util.find_spec('jose') is None, 'jose ancora presente'
assert importlib.util.find_spec('passlib') is None, 'passlib ancora presente'
print('OK')
\"" 2>/dev/null | tr -d '\r')
ck "M-05 PyJWT+bcrypt attivi senza python-jose ne' passlib" "$DEPS_OK" "OK"

echo
echo "  $pass passati, $fail falliti"
[ "$fail" -eq 0 ]
