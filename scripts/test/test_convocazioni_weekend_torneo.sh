#!/bin/bash
# Le gare di TORNEO DENTRO il foglio del weekend (dal 15/12/2026, richiesta del titolare).
#
# Perche' questo file esiste. Fino al 14/12 le gare di torneo convocate erano solo fogli separati
# (tornei_gara_id sul PADRE, un foglio per gara). Il titolare ha chiesto il contrario: il mister
# compila UN foglio per weekend, con le gare di campionato E quelle di torneo dentro. La riga di
# gara del foglio porta ora `tornei_gara_id` sul FIGLIO (convocazione_gare), e il codice che ha
# attorno e' lo stesso pericoloso di sempre: indovina la partita con `WHERE categoria_id AND
# data_partite`, INSERTA in `partite` se non la trova, sincronizza il mister. Se una riga di torneo
# attraversasse una sola di quelle strade, il danno non sarebbe un errore: sarebbe una partita di
# campionato inventata. Per questo le asserzioni qui guardano `partite` e dicono "non deve crescere".
#
# In piu' due guardie nuove, con il modo silenzioso di rompersi:
# - la gara di torneo nel foglio di un'altra categoria deve essere un 400 (i convocati finiscono
#   in mano all'organizzatore: il foglio sbagliato e' plausibile e falso);
# - il percorso torneo STANDALONE (Tornei -> Convoca) deve rifiutare una gara gia' convocata nel
#   foglio del suo weekend: due liste di convocati per la stessa gara, e nessuna delle due "vera".
#
# Crea solo oggetti marcati __test_convwk__ / testconvwk e li rimuove alla fine.
D=http://192.168.178.133:3000/api
SSH="ssh -i $HOME/.ssh/id_ed25519_dev -o ConnectTimeout=15 root@192.168.178.133"
BE=registro_presenze-backend-1
q() { $SSH "docker exec -i \$(docker ps -qf name=db) psql -U registro_user -d registro -tA -f -" <<< "$1" 2>&1 | tr -d '\r'; }

pass=0; fail=0
ck() { if [ -z "$2" ] && [ -z "$3" ]; then fail=$((fail+1)); echo "  FAIL $1 -> entrambi vuoti: il test non ha misurato nulla"; return; fi
       if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "  ok   $1"; else fail=$((fail+1)); echo "  FAIL $1 -> '$2' (atteso '$3')"; fi; }

tok() {
  local out code i
  for i in 1 2 3 4 5; do
    out=$(curl -s -w '\n%{http_code}' --max-time 25 -X POST "$D/auth/token" \
             --data-urlencode "username=$1" --data-urlencode "password=$2")
    code="${out##*$'\n'}"
    if [ "$code" = "429" ]; then sleep 8; continue; fi
    printf '%s' "${out%$'\n'*}" | python3 -c "import sys,json;print(json.load(sys.stdin).get('access_token',''))" 2>/dev/null
    return 0
  done
  echo ""
}
det() { curl -s --max-time 25 "$@" | python3 -c "import sys,json
try: print(json.load(sys.stdin).get('detail',''))
except Exception: print('')" 2>/dev/null; }
# la risposta contiene una data id? (stesso helper di test_convocazioni_torneo.sh)
contiene_id() { curl -s --max-time 25 "$1" -H "Authorization: Bearer $2" | python3 -c "import sys,json
try: d=json.load(sys.stdin)
except Exception: print('')
print('si' if isinstance(d,list) and any(t.get('id')==$3 for t in d) else 'no')" 2>/dev/null; }
jq1() { curl -s --max-time 25 "$1" -H "Authorization: Bearer $2" | python3 -c "import sys,json
try: d=json.load(sys.stdin)
except Exception: print(''); raise SystemExit
d=d[0] if isinstance(d,list) and d else d
v=d
for k in '$3'.split('.'):
    if isinstance(v,dict): v=v.get(k)
    elif isinstance(v,list) and k.isdigit(): v=v[int(k)] if int(k)<len(v) else None
    else: v=None
print('null' if v is None else v)" 2>/dev/null; }
post_cod() { curl -s -o /dev/null -w '%{http_code}' --max-time 25 -X POST "$1" -H "Content-Type: application/json" \
             ${3:+-H "Authorization: Bearer $3"} -d "$2"; }
put_cod()  { curl -s -o /dev/null -w '%{http_code}' --max-time 25 -X PUT  "$1" -H "Content-Type: application/json" \
             ${3:+-H "Authorization: Bearer $3"} -d "$2"; }
del_cod()  { curl -s -o /dev/null -w '%{http_code}' --max-time 25 -X DELETE "$1" \
             ${2:+-H "Authorization: Bearer $2"}; }
post_id()  { curl -s --max-time 25 -X POST "$1" -H "Content-Type: application/json" \
             ${3:+-H "Authorization: Bearer $3"} -d "$2" | python3 -c "import sys,json
try: print(json.load(sys.stdin).get('id',''))
except Exception: print('')" 2>/dev/null; }

P=__test_convwk__
U=testconvwk
SOC=1

echo "--- preparazione ---"
PW=$(openssl rand -hex 12)
HASH=$($SSH "docker exec $BE python -c \"from app.core.security import hash_password; print(hash_password('$PW'))\"" 2>/dev/null | tr -d '\r' | tail -1)
[ -z "$HASH" ] && { echo "  FAIL prerequisito: impossibile generare l'hash bcrypt"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }

pulisci() {
q "DELETE FROM convocazione_giocatori WHERE gara_id IN (SELECT cg.id FROM convocazione_gare cg JOIN convocazioni c ON c.id=cg.convocazione_id WHERE c.categoria_id IN (SELECT id FROM categorie WHERE nome LIKE '$P%'));
   DELETE FROM convocazione_gare WHERE convocazione_id IN (SELECT id FROM convocazioni WHERE categoria_id IN (SELECT id FROM categorie WHERE nome LIKE '$P%'));
   DELETE FROM convocazioni WHERE categoria_id IN (SELECT id FROM categorie WHERE nome LIKE '$P%');
   DELETE FROM tornei_gare WHERE torneo_id IN (SELECT id FROM tornei WHERE nome LIKE '$P%');
   DELETE FROM tornei_categorie WHERE torneo_id IN (SELECT id FROM tornei WHERE nome LIKE '$P%');
   DELETE FROM liste_torneo_giocatori WHERE lista_id IN (SELECT id FROM liste_torneo WHERE nome LIKE '$P%');
   DELETE FROM liste_torneo WHERE nome LIKE '$P%';
   DELETE FROM tornei WHERE nome LIKE '$P%';
   DELETE FROM partite WHERE avversario LIKE '$P%';
   DELETE FROM persone WHERE cognome LIKE '$P%';
   DELETE FROM categorie WHERE nome LIKE '$P%';
   DELETE FROM utente_categorie WHERE utente_id IN (SELECT id FROM utenti WHERE username LIKE '$U%');
   DELETE FROM login_bloccaggi WHERE chiave LIKE '$U%';
   DELETE FROM utenti WHERE username LIKE '$U%';
   DELETE FROM weekend WHERE nome LIKE '$P%';" >/dev/null; }
pulisci
RESIDUI_INIZIALI=$(q "SELECT (SELECT count(*) FROM categorie WHERE nome LIKE '$P%')
                        + (SELECT count(*) FROM tornei WHERE nome LIKE '$P%')
                        + (SELECT count(*) FROM persone WHERE cognome LIKE '$P%')
                        + (SELECT count(*) FROM utenti WHERE username LIKE '$U%')
                        + (SELECT count(*) FROM partite WHERE avversario LIKE '$P%');")
[ "$RESIDUI_INIZIALI" != "0" ] && { echo "  FAIL prerequisito: la pulizia iniziale non ha svuotato tutto ($RESIDUI_INIZIALI residui)"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }

q "INSERT INTO categorie (nome, anno, societa_id, is_archiviata, is_portieri) VALUES
     ('${P}A', 2016, $SOC, 0, 0), ('${P}B', 2015, $SOC, 0, 0);" >/dev/null
CA=$(q "SELECT id FROM categorie WHERE nome='${P}A'")
CB=$(q "SELECT id FROM categorie WHERE nome='${P}B'")

# due ragazzi nella categoria A: i convocati del foglio
q "INSERT INTO persone (nome, cognome, societa_id, categoria_id, data_nascita) VALUES
     ('Alpha', '${P}G1', $SOC, $CA, '2016-01-05'),
     ('Bravo', '${P}G2', $SOC, $CA, '2016-02-06');" >/dev/null
PG1=$(q "SELECT id FROM persone WHERE cognome='${P}G1'")
# Il secondo ragazzo serve alla sezione della lista bloccata: e' quello FUORI lista da rifiutare
PG2=$(q "SELECT id FROM persone WHERE cognome='${P}G2'")

q "INSERT INTO utenti (username,password_hash,societa_id,is_admin,is_super_admin,ruolo)
   VALUES ('$U','$HASH',$SOC,1,0,NULL);" >/dev/null
TOK=$(tok "$U" "$PW")
[ -z "$TOK" ] && { echo "  FAIL prerequisito: login admin di prova"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }
TID=$(post_id "$D/tornei/" "{\"nome\":\"$P WINTER CUP\",\"categorie_id\":[$CA,$CB]}" "$TOK")
[ -z "$TID" ] && { echo "  FAIL prerequisito: creazione torneo di prova"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }

# La lista bloccata della categoria A NASCE col torneo (una per categoria iscritta: il backend la
# crea da solo, e il vincolo ux_liste_torneo_torneo_categoria impedisce i doppioni). Qui ci metto
# DENTRO PG1 perche' le sezioni sotto convocrano; PG2 resta fuori ed e' il ragazzo che le guardie
# devono rifiutare. Una lista vuota rifiuterebbe chiunque — ed e' proprio la regola: si convoca
# solo da chi e' iscritto al file consegnato all'organizzatore.
LWK=$(q "SELECT id FROM liste_torneo WHERE torneo_id=$TID AND categoria_id=$CA")
q "INSERT INTO liste_torneo_giocatori (lista_id, persona_id, ordine) VALUES ($LWK,$PG1,1);" >/dev/null
[ -z "$LWK" ] && { echo "  FAIL prerequisito: la lista bloccata del torneo di prova non esiste"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }

gara_id() { curl -s --max-time 25 -X POST "$D/tornei/$TID/gare" -H "Content-Type: application/json" \
  -H "Authorization: Bearer $TOK" -d "$1" | python3 -c "import sys,json
try: print(json.load(sys.stdin).get('id',''))
except Exception: print('')" 2>/dev/null; }
# due gare della categoria A nel weekend, una della categoria B (per la guardia), tutte nel range
GA1=$(gara_id "{\"categoria_id\":$CA,\"avversario\":\"${P}-ROCCA\",\"data\":\"2026-12-19\",\"ora\":\"10:30\",\"campo\":\"Campo $P\"}")
GA2=$(gara_id "{\"categoria_id\":$CA,\"avversario\":\"${P}-RADIO\",\"data\":\"2026-12-21\",\"ora\":\"17:00\"}")
GB1=$(gara_id "{\"categoria_id\":$CB,\"avversario\":\"${P}-ALTRACAT\",\"data\":\"2026-12-20\",\"ora\":\"15:00\"}")
[ -z "$GA1" ] || [ -z "$GA2" ] || [ -z "$GB1" ] && { echo "  FAIL prerequisito: creazione gare di prova ($GA1 $GA2 $GB1)"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }

WID=$(post_id "$D/weekend/" "{\"nome\":\"$P WEEKEND\",\"data_inizio\":\"2026-12-18\",\"data_fine\":\"2026-12-23\"}" "$TOK")
[ -z "$WID" ] && { echo "  FAIL prerequisito: creazione weekend di prova"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }

PARTITE_PRIMA=$(q "SELECT count(*) FROM partite WHERE avversario LIKE '$P%';")

echo
echo "=== 1. il foglio del weekend contiene le gare di torneo ==="
CID=$(post_id "$D/convocazioni/" "{\"categoria_id\":$CA,\"weekend_id\":$WID,\"data_inizio\":\"2026-12-18\",\"data_fine\":\"2026-12-23\",\"gare\":[
  {\"numero\":1,\"tornei_gara_id\":$GA1,\"gara\":\"${P}-ROCCA (${P} WINTER CUP)\",\"data\":\"2026-12-19\",\"campo\":\"Campo $P\",\"giocatori\":[]},
  {\"numero\":2,\"gara\":\"${P} MANUALE\",\"data\":\"2026-12-20\",\"giocatori\":[]}]}" "$TOK")
ck "il foglio del weekend con le gare di torneo si crea" "$([ -n "$CID" ] && echo si || echo no)" "si"

ck "la riga di torneo porta tornei_gara_id" "$(jq1 "$D/convocazioni/$CID" "$TOK" "gare.0.tornei_gara_id")" "$GA1"
ck "la riga manuale non ne ha" "$(jq1 "$D/convocazioni/$CID" "$TOK" "gare.1.tornei_gara_id")" "null"
ck "la riga di torneo NON ha partita_id (niente partita indovinata per data)" "$(jq1 "$D/convocazioni/$CID" "$TOK" "gare.0.partita_id")" "null"

# Il punto piu' pericoloso del giro: la riga di torneo non deve toccare `partite`. L'unica riga che
# il percorso weekend puo' scrivere li' e' la MANUALE (comportamento esistente: la registra).
PARTITE_DOPO=$(q "SELECT count(*) FROM partite WHERE avversario LIKE '$P%';")
ck "partite non cresce per la gara di torneo (1 sola riga: quella manuale)" "$PARTITE_DOPO" "1"

echo
echo "=== 2. il salvataggio (PUT) mantiene le gare di torneo e i loro convocati ==="
COD=$(put_cod "$D/convocazioni/$CID" "{\"categoria_id\":$CA,\"weekend_id\":$WID,\"data_inizio\":\"2026-12-18\",\"data_fine\":\"2026-12-23\",\"gare\":[
  {\"numero\":1,\"tornei_gara_id\":$GA1,\"gara\":\"${P}-ROCCA (${P} WINTER CUP)\",\"data\":\"2026-12-19\",\"campo\":\"Campo $P\",\"giocatori\":[{\"persona_id\":$PG1,\"posizione\":1,\"non_presente\":false}]},
  {\"numero\":2,\"gara\":\"${P} MANUALE\",\"data\":\"2026-12-20\",\"giocatori\":[]}]}" "$TOK")
ck "il PUT con le gare di torneo risponde 200" "$COD" "200"
ck "il convocato sta sulla riga di torneo" "$(jq1 "$D/convocazioni/$CID" "$TOK" "gare.0.giocatori.0.persona_id")" "$PG1"
ck "e la riga di torneo e' ancora agganciata alla gara" "$(jq1 "$D/convocazioni/$CID" "$TOK" "gare.0.tornei_gara_id")" "$GA1"

echo
echo "=== 3. la gara di un'altra categoria nel foglio e' un 400 ==="
DET3=$(det -X POST "$D/convocazioni/" -H "Content-Type: application/json" -H "Authorization: Bearer $TOK" \
  -d "{\"categoria_id\":$CA,\"weekend_id\":$WID,\"data_inizio\":\"2026-12-18\",\"gare\":[{\"numero\":1,\"tornei_gara_id\":$GB1,\"data\":\"2026-12-20\",\"giocatori\":[]}]}")
COD3=$(post_cod "$D/convocazioni/" "{\"categoria_id\":$CA,\"weekend_id\":$WID,\"data_inizio\":\"2026-12-18\",\"gare\":[{\"numero\":1,\"tornei_gara_id\":$GB1,\"data\":\"2026-12-20\",\"giocatori\":[]}]}" "$TOK")
ck "il foglio dei Pulcini con una gara degli Esordienti e' rifiutato" "$COD3" "400"
ck "il messaggio dice la categoria giusta" "$(printf '%s' "$DET3" | grep -o "appartiene alla categoria $CB" | head -1)" "appartiene alla categoria $CB"

echo
echo "=== 4. il percorso torneo standalone rifiuta una gara gia' nel foglio del weekend ==="
DET4=$(det -X POST "$D/convocazioni/" -H "Content-Type: application/json" -H "Authorization: Bearer $TOK" \
  -d "{\"categoria_id\":$CA,\"tornei_gara_id\":$GA1,\"data_inizio\":\"2026-12-19\",\"giocatori\":[]}")
COD4=$(post_cod "$D/convocazioni/" "{\"categoria_id\":$CA,\"tornei_gara_id\":$GA1,\"data_inizio\":\"2026-12-19\",\"giocatori\":[]}" "$TOK")
ck "Convoca dalla pagina Tornei su una gara gia' nel foglio del weekend -> 400" "$COD4" "400"
ck "il messaggio rimanda al foglio del weekend" "$(printf '%s' "$DET4" | grep -oc "gia' convocata nel foglio del weekend")" "1"

echo
echo "=== 5. la lista bloccata comanda anche nel foglio del weekend ==="
# Dal 20/12/2026: la lista del torneo e' il file consegnato all'organizzatore. Il foglio del weekend
# contiene le gare di torneo, quindi e' ANCHE lui un posto dove si potrebbe convocare fuori lista:
# senza il controllo sarebbe la porta laterale. La lista (riempita nel setup con PG1 dentro, PG2
# fuori) e' quella nata col torneo: crearne una seconda sarebbe una violazione di chiave, non un test.
WBODY5="{\"categoria_id\":$CA,\"weekend_id\":$WID,\"data_inizio\":\"2026-12-18\",\"gare\":[
  {\"numero\":1,\"tornei_gara_id\":$GA1,\"gara\":\"${P}-ROCCA (${P} WINTER CUP)\",\"data\":\"2026-12-19\",\"campo\":\"Campo $P\",\"giocatori\":[{\"persona_id\":$PG2,\"posizione\":1,\"non_presente\":false}]},
  {\"numero\":2,\"gara\":\"${P} MANUALE\",\"data\":\"2026-12-20\",\"giocatori\":[]}]}"
RC=$(put_cod "$D/convocazioni/$CID" "$WBODY5" "$TOK")
ck "il PUT del weekend rifiuta un convocato fuori lista" "$RC" "400"
DET5=$(det -X PUT "$D/convocazioni/$CID" -H "Content-Type: application/json" -H "Authorization: Bearer $TOK" -d "$WBODY5")
ck "il messaggio nomina la lista bloccata" "$(printf '%s' "$DET5" | grep -oc "lista bloccata")" "1"
WBODY5OK="{\"categoria_id\":$CA,\"weekend_id\":$WID,\"data_inizio\":\"2026-12-18\",\"gare\":[
  {\"numero\":1,\"tornei_gara_id\":$GA1,\"gara\":\"${P}-ROCCA (${P} WINTER CUP)\",\"data\":\"2026-12-19\",\"campo\":\"Campo $P\",\"giocatori\":[{\"persona_id\":$PG1,\"posizione\":1,\"non_presente\":false}]},
  {\"numero\":2,\"gara\":\"${P} MANUALE\",\"data\":\"2026-12-20\",\"giocatori\":[]}]}"
RC=$(put_cod "$D/convocazioni/$CID" "$WBODY5OK" "$TOK")
ck "con il giocatore DENTRO lista il PUT passa" "$RC" "200"
# La ricerca per gara deve trovare ANCHE il foglio del weekend che contiene la gara (ramo figlio
# dell'UNION: convocazione_gare.tornei_gara_id). Prima del 20/12/2026 restituiva vuoto: il modal di
# Tornei si apriva vuoto su una gara gia' convocata, ed e' il "non mi salva" riferito dal titolare.
ck "la ricerca per gara trova il foglio del WEEKEND che contiene la gara" \
   "$(contiene_id "$D/convocazioni/?tornei_gara_id=$GA1" "$TOK" "$CID")" "si"
ck "e la ricerca dice che e' un foglio con weekend" \
   "$(jq1 "$D/convocazioni/?tornei_gara_id=$GA1" "$TOK" "weekend_id")" "$WID"

echo
echo "=== 6. cancellare la gara dal calendario toglie la riga dal foglio, non il foglio ==="
COD5=$(del_cod "$D/tornei/$TID/gare/$GA1" "$TOK")
ck "la gara si cancella dal calendario" "$COD5" "200"
ck "il foglio esiste ancora" "$(jq1 "$D/convocazioni/$CID" "$TOK" "id")" "$CID"
ck "la riga di torneo e' sparita (cascade sul figlio)" "$(jq1 "$D/convocazioni/$CID" "$TOK" "gare.0.tornei_gara_id")" "null"
ck "e la riga manuale e' rimasta" "$(jq1 "$D/convocazioni/$CID" "$TOK" "gare.0.gara")" "${P} MANUALE"

echo
echo "--- pulizia ---"
pulisci
RESIDUI=$(q "SELECT (SELECT count(*) FROM categorie WHERE nome LIKE '$P%')
              + (SELECT count(*) FROM tornei WHERE nome LIKE '$P%')
              + (SELECT count(*) FROM persone WHERE cognome LIKE '$P%')
              + (SELECT count(*) FROM utenti WHERE username LIKE '$U%')
              + (SELECT count(*) FROM partite WHERE avversario LIKE '$P%')
              + (SELECT count(*) FROM weekend WHERE nome LIKE '$P%');")
ck "nessun residuo di prova nel DB" "$RESIDUI" "0"

echo
echo "════════════════════════════════════════"
echo "  $pass passati, $fail falliti"
echo "════════════════════════════════════════"
[ "$fail" -eq 0 ]
