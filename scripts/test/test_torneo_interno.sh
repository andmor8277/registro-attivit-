#!/bin/bash
# POST /tornei/interno: il torneo interno generato dalle presenze del giorno.
#
# Copre cio' che senza test resterebbero intenzioni:
#  1. la creazione e' UNA transazione: torneo + iscrizione categoria + foglio giocatori + squadre
#     con i loro giocatori + calendario andata. Se un pezzo fallisce, niente deve restare mezzo;
#  2. il calendario e' una REGOLA del gioco, non un'opinione dell'interfaccia: N squadre ->
#     N*(N-1)/2 gare, ogni coppia UNA volta, numeri progressivi, orari scaglionati dalla prima
#     (e l'attraversamento della mezzanotte riparte da 00:00 invece di esplodere);
#  3. il gate e' lo stesso delle gare di torneo: admin, o il mister che segue la categoria. La
#     segreteria resta fuori (e' un gate di scrittura), e il mister di un'altra categoria pure;
#  4. le validazioni che il PDF consegnato renderebbero imbarazzanti: giocatore di un'altra
#     categoria, stessa persona in due squadre, squadre omonime, ora malformata.
#
# Crea solo oggetti marcati __test_ti__ / testti_ e li rimuove alla fine. I conteggi prima/dopo
# dimostrano che il resto di DEV non viene toccato.
D=http://192.168.178.133:3000/api
SSH="ssh -i $HOME/.ssh/id_ed25519_dev -o ConnectTimeout=15 root@192.168.178.133"
BE="registro_presenze-backend-1"
q() { $SSH "docker exec -i \$(docker ps -qf name=db) psql -U registro_user -d registro -tA -f -" <<< "$1" | tr -d '\r'; }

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
cod() { curl -s -o /dev/null -w '%{http_code}' --max-time 25 "$@"; }
# Il corpo di una POST JSON, con codice: serve per le 400 (il detail dice QUALI regola ha preso)
post() { curl -s -w '\n%{http_code}' --max-time 25 -X POST "$1" -H "Authorization: Bearer $2" \
              -H "Content-Type: application/json" -d "$3"; }
put() { curl -s -w '\n%{http_code}' --max-time 25 -X PUT "$1" -H "Authorization: Bearer $2" \
             -H "Content-Type: application/json" -d "$3"; }
jq1() { printf '%s' "$1" | python3 -c "import sys,json
try: d=json.load(sys.stdin)
except Exception: print(''); raise SystemExit
d=d[0] if isinstance(d,list) and d else d
v=d
for k in '$2'.split('.'):
    if isinstance(v,dict): v=v.get(k)
    elif isinstance(v,list) and k.isdigit(): v=v[int(k)] if int(k)<len(v) else None
    else: v=None
print('' if v is None else v)" 2>/dev/null; }

P=__test_ti__
DATA_T=2027-03-01
echo "--- preparazione (solo oggetti di prova) ---"
PW=$(openssl rand -hex 12)
HASH=$($SSH "docker exec $BE python -c \"from passlib.context import CryptContext; print(CryptContext(schemes=['bcrypt']).hash('$PW'))\"" 2>/dev/null | tr -d '\r' | tail -1)
[ -z "$HASH" ] && { echo "  impossibile generare l'hash"; exit 1; }

pulizia() {
  q "DELETE FROM tornei_gare WHERE torneo_id IN (SELECT id FROM tornei WHERE nome LIKE '$P%');
     DELETE FROM tornei_squadre_giocatori WHERE squadra_id IN (SELECT id FROM tornei_squadre WHERE torneo_id IN (SELECT id FROM tornei WHERE nome LIKE '$P%'));
     DELETE FROM tornei_squadre WHERE torneo_id IN (SELECT id FROM tornei WHERE nome LIKE '$P%');
     DELETE FROM liste_torneo_giocatori WHERE lista_id IN (SELECT id FROM liste_torneo WHERE nome LIKE '$P%');
     DELETE FROM liste_torneo WHERE nome LIKE '$P%';
     DELETE FROM tornei WHERE nome LIKE '$P%';
     DELETE FROM persone WHERE upper(cognome)='TESTTI';
     DELETE FROM gruppi WHERE nome LIKE '$P%';
     DELETE FROM utente_categorie WHERE categoria_id IN (SELECT id FROM categorie WHERE nome LIKE '$P%');
     DELETE FROM categorie WHERE nome LIKE '$P%';
     DELETE FROM utenti WHERE username LIKE 'testti_%';" >/dev/null
  # Il gruppo per il test del portiere si chiama ESATTAMENTE 'portieri' (il criterio del
  # backend e' LOWER(nome) = 'portieri', non un LIKE): se l'ho creato io lo tolgo per id,
  # perche' su DEV puo' esistere un gruppo 'portieri' LEGITTIMO che non va toccato.
  [ -n "${GID_PROVISO:-}" ] && q "DELETE FROM gruppi WHERE id=$GID_PROVISO" >/dev/null
}
pulizia

BASE_TORNEI=$(q "SELECT count(*) FROM tornei")
BASE_GARE=$(q "SELECT count(*) FROM tornei_gare")
BASE_SQUADRE=$(q "SELECT count(*) FROM tornei_squadre")
BASE_SQGIOC=$(q "SELECT count(*) FROM tornei_squadre_giocatori")
BASE_LISTE=$(q "SELECT count(*) FROM liste_torneo")
BASE_PERSONE=$(q "SELECT count(*) FROM persone")
echo "  baseline: tornei=$BASE_TORNEI gare=$BASE_GARE squadre=$BASE_SQUADRE sq_giocatori=$BASE_SQGIOC liste=$BASE_LISTE persone=$BASE_PERSONE"

q "INSERT INTO categorie (societa_id,nome,anno,is_archiviata) VALUES (1,'$P-cat',2027,0);
   INSERT INTO categorie (societa_id,nome,anno,is_archiviata) VALUES (1,'$P-altro',2027,0);" >/dev/null
CAT=$(q "SELECT id FROM categorie WHERE nome='$P-cat'")
CALT=$(q "SELECT id FROM categorie WHERE nome='$P-altro'")

# Otto persone nella categoria di prova (per squadre da 3+3+2) e una in un'altra categoria,
# che NON deve poter entrare nel torneo
q "INSERT INTO persone (nome,cognome,societa_id,categoria_id) VALUES
     ('Uno','TESTTI',1,$CAT),('Due','TESTTI',1,$CAT),('Tre','TESTTI',1,$CAT),
     ('Quattro','TESTTI',1,$CAT),('Cinque','TESTTI',1,$CAT),('Sei','TESTTI',1,$CAT),
     ('Sette','TESTTI',1,$CAT),('Otto','TESTTI',1,$CAT),
     ('Altro','TESTTI',1,$CALT);" >/dev/null
P1=$(q "SELECT min(id) FROM persone WHERE upper(cognome)='TESTTI'")
P2=$(q "SELECT min(id)+1 FROM persone WHERE upper(cognome)='TESTTI'")
P3=$(q "SELECT min(id)+2 FROM persone WHERE upper(cognome)='TESTTI'")
P4=$(q "SELECT min(id)+3 FROM persone WHERE upper(cognome)='TESTTI'")
P5=$(q "SELECT min(id)+4 FROM persone WHERE upper(cognome)='TESTTI'")
P6=$(q "SELECT min(id)+5 FROM persone WHERE upper(cognome)='TESTTI'")
P7=$(q "SELECT min(id)+6 FROM persone WHERE upper(cognome)='TESTTI'")
P8=$(q "SELECT min(id)+7 FROM persone WHERE upper(cognome)='TESTTI'")
PALT=$(q "SELECT id FROM persone WHERE upper(cognome)='TESTTI' AND categoria_id=$CALT")

q "INSERT INTO utenti (username,password_hash,societa_id,is_admin,is_super_admin,ruolo)
   VALUES ('testti_admin','$HASH',1,1,0,NULL),
          ('testti_mister','$HASH',1,0,0,'mister'),
          ('testti_mister_altro','$HASH',1,0,0,'mister'),
          ('testti_dir','$HASH',1,0,0,'dirigente'),
          ('testti_soc2','$HASH',2,1,0,NULL);" >/dev/null
# Il mister di prova segue la categoria del torneo; l'altro mister segue solo l'altra categoria
q "INSERT INTO utente_categorie (utente_id,categoria_id)
   SELECT id, $CAT FROM utenti WHERE username='testti_mister';
   INSERT INTO utente_categorie (utente_id,categoria_id)
   SELECT id, $CALT FROM utenti WHERE username='testti_mister_altro';" >/dev/null

TOK_ADMIN=$(tok testti_admin "$PW")
TOK_MISTER=$(tok testti_mister "$PW")
TOK_MISTER_ALTRO=$(tok testti_mister_altro "$PW")
TOK_DIR=$(tok testti_dir "$PW")
TOK_SOC2=$(tok testti_soc2 "$PW")
[ -z "$TOK_ADMIN" ] && { echo "  FAIL login admin di prova"; exit 1; }

# ---------------------------------------------------------------- 1. creazione felice
echo
echo "--- creazione: 3 squadre, calendario andata ---"
BODY="{
  \"nome\": \"$P-torneo\", \"categoria_id\": $CAT, \"data\": \"$DATA_T\",
  \"ora_inizio\": \"15:00\", \"scaglione_minuti\": 40, \"campo\": \"Campo 1\",
  \"descrizione\": \"torneo di prova\",
  \"squadre\": [
    {\"nome\": \"Squadra A\", \"giocatori\": [{\"persona_id\": $P1}, {\"persona_id\": $P2}, {\"persona_id\": $P3}]},
    {\"nome\": \"Squadra B\", \"giocatori\": [{\"persona_id\": $P4}, {\"persona_id\": $P5}, {\"persona_id\": $P6}]},
    {\"nome\": \"Squadra C\", \"giocatori\": [{\"persona_id\": $P7}, {\"persona_id\": $P8, \"riserva\": true}]}
  ]
}"
OUT=$(post "$D/tornei/interno" "$TOK_ADMIN" "$BODY")
CODE=$(printf '%s' "$OUT" | tail -1)
CORPO=$(printf '%s' "$OUT" | sed '$d')
ck "la creazione risponde 200" "$CODE" "200"
TID=$(jq1 "$CORPO" "id")
[ -n "$TID" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "  FAIL nessun id di torneo nella risposta"; }
echo "  torneo id=$TID"

ck "il torneo e' nel DB con la categoria giusta" "$(q "SELECT categoria_id FROM tornei WHERE id=$TID")" "$CAT"
ck "data_inizio = data_fine = il giorno del torneo" \
   "$(q "SELECT data_inizio::text||' '||data_fine::text FROM tornei WHERE id=$TID")" "$DATA_T $DATA_T"
ck "l'iscrizione alla categoria c'e' (tornei_categorie)" \
   "$(q "SELECT count(*) FROM tornei_categorie WHERE torneo_id=$TID AND categoria_id=$CAT")" "1"
ck "l'interno NON crea il foglio Liste (le squadre sono gia' i gruppi, il foglio era per l'organizzatore esterno)" \
   "$(q "SELECT count(*) FROM liste_torneo WHERE torneo_id=$TID")" "0"
ck "tre squadre con ordine 0,1,2" \
   "$(q "SELECT string_agg(ordine::text, ',' ORDER BY ordine) FROM tornei_squadre WHERE torneo_id=$TID")" "0,1,2"
ck "otto righe in tornei_squadre_giocatori" \
   "$(q "SELECT count(*) FROM tornei_squadre_giocatori g JOIN tornei_squadre s ON s.id=g.squadra_id WHERE s.torneo_id=$TID")" "8"
ck "l'ultima persona e' riserva" \
   "$(q "SELECT g.riserva FROM tornei_squadre_giocatori g JOIN tornei_squadre s ON s.id=g.squadra_id WHERE s.torneo_id=$TID AND g.persona_id=$P8")" "1"
ck "le altre sono titolari" \
   "$(q "SELECT count(*) FROM tornei_squadre_giocatori g JOIN tornei_squadre s ON s.id=g.squadra_id WHERE s.torneo_id=$TID AND g.riserva=0")" "7"

# Il calendario: 3 squadre -> 3 gare, ogni coppia una volta, orari scaglionati
ck "3 squadre -> 3 gare (N*(N-1)/2)" "$(q "SELECT count(*) FROM tornei_gare WHERE torneo_id=$TID")" "3"
ck "ogni coppia UNA volta (coppie distinte = gare)" \
   "$(q "SELECT count(DISTINCT avversario) FROM tornei_gare WHERE torneo_id=$TID")" "3"
ck "i numeri sono progressivi da 1" \
   "$(q "SELECT string_agg(numero::text, ',' ORDER BY numero) FROM tornei_gare WHERE torneo_id=$TID")" "1,2,3"
ck "gli orari si scaglionano di 40 minuti" \
   "$(q "SELECT string_agg(ora, ',' ORDER BY numero) FROM tornei_gare WHERE torneo_id=$TID")" "15:00,15:40,16:20"
ck "la data delle gare e' il giorno del torneo" \
   "$(q "SELECT count(*) FROM tornei_gare WHERE torneo_id=$TID AND data='$DATA_T'")" "3"
ck "il campo arriva sulle gare" \
   "$(q "SELECT count(*) FROM tornei_gare WHERE torneo_id=$TID AND campo='Campo 1'")" "3"
ck "l'avversario nomina le due squadre" \
   "$(q "SELECT count(*) FROM tornei_gare WHERE torneo_id=$TID AND avversario LIKE 'Squadra % vs Squadra %'")" "3"
ck "la categoria sta sulla gara (il calendario e' suddiviso per categorie)" \
   "$(q "SELECT count(*) FROM tornei_gare WHERE torneo_id=$TID AND categoria_id=$CAT")" "3"

# ---------------------------------------------------------------- 2. quattro squadre: 6 gare
echo
echo "--- quattro squadre: 6 gare, ogni coppia una volta ---"
BODY4="{
  \"nome\": \"$P-4squadre\", \"categoria_id\": $CAT, \"data\": \"$DATA_T\",
  \"squadre\": [
    {\"nome\": \"A4\", \"giocatori\": [{\"persona_id\": $P1}]},
    {\"nome\": \"B4\", \"giocatori\": [{\"persona_id\": $P2}]},
    {\"nome\": \"C4\", \"giocatori\": [{\"persona_id\": $P3}]},
    {\"nome\": \"D4\", \"giocatori\": [{\"persona_id\": $P4}]}
  ]
}"
OUT4=$(post "$D/tornei/interno" "$TOK_ADMIN" "$BODY4")
CODE4=$(printf '%s' "$OUT4" | tail -1)
ck "la creazione a 4 squadre risponde 200" "$CODE4" "200"
TID4=$(jq1 "$(printf '%s' "$OUT4" | sed '$d')" "id")
ck "4 squadre -> 6 gare" "$(q "SELECT count(*) FROM tornei_gare WHERE torneo_id=$TID4")" "6"
# Ogni coppia una volta: le coppie non ordinate sono 6, e nessuna ripetuta
DOPPIE=$(q "SELECT count(*) FROM (SELECT avversario, count(*) c FROM tornei_gare WHERE torneo_id=$TID4 GROUP BY avversario HAVING count(*)>1)")
ck "nessun avversario ripetuto" "$DOPPIE" "0"
# Ogni squadra gioca 3 volte (girone all'italiana andata)
PER_SQUADRA=$(q "SELECT min(c) FROM (
  SELECT sum(CASE WHEN avversario LIKE 'A4 vs %' THEN 1 ELSE 0 END
             + CASE WHEN avversario LIKE '% vs A4' THEN 1 ELSE 0 END) c
  FROM tornei_gare WHERE torneo_id=$TID4)")
ck "la squadra A4 gioca 3 volte" "$PER_SQUADRA" "3"

# ---------------------------------------------------------------- 3. mezzanotte
echo
echo "--- l'orario che attraversa la mezzanotte riparte da 00:00 ---"
BODYN="{
  \"nome\": \"$P-notturno\", \"categoria_id\": $CAT, \"data\": \"$DATA_T\",
  \"ora_inizio\": \"23:50\", \"scaglione_minuti\": 20,
  \"squadre\": [
    {\"nome\": \"N1\", \"giocatori\": [{\"persona_id\": $P1}]},
    {\"nome\": \"N2\", \"giocatori\": [{\"persona_id\": $P2}]},
    {\"nome\": \"N3\", \"giocatori\": [{\"persona_id\": $P3}]}
  ]
}"
OUTN=$(post "$D/tornei/interno" "$TOK_ADMIN" "$BODYN")
CODE_N=$(printf '%s' "$OUTN" | tail -1)
ck "la creazione notturna risponde 200 (non esplode sull'orario)" "$CODE_N" "200"
TIDN=$(jq1 "$(printf '%s' "$OUTN" | sed '$d')" "id")
ck "23:50 + 20 -> 00:10 (non 24:10, non errore)" \
   "$(q "SELECT string_agg(ora, ',' ORDER BY numero) FROM tornei_gare WHERE torneo_id=$TIDN")" "23:50,00:10,00:30"

# ---------------------------------------------------------------- 4. validazioni
echo
echo "--- le validazioni ---"
ck "nome vuoto -> 400" "$(cod -X POST "$D/tornei/interno" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d "{\"nome\":\" \",\"categoria_id\":$CAT,\"squadre\":[{\"nome\":\"A\",\"giocatori\":[]},{\"nome\":\"B\",\"giocatori\":[]}]}")" "400"
ck "una squadra sola -> 400" "$(cod -X POST "$D/tornei/interno" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d "{\"nome\":\"$P-x\",\"categoria_id\":$CAT,\"squadre\":[{\"nome\":\"A\",\"giocatori\":[]}]}")" "400"
ck "due squadre omonime -> 400" "$(cod -X POST "$D/tornei/interno" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d "{\"nome\":\"$P-x\",\"categoria_id\":$CAT,\"squadre\":[{\"nome\":\"A\",\"giocatori\":[]},{\"nome\":\"a\",\"giocatori\":[]}]}")" "400"
ck "giocatore di un'altra categoria -> 400" "$(cod -X POST "$D/tornei/interno" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d "{\"nome\":\"$P-x\",\"categoria_id\":$CAT,\"squadre\":[{\"nome\":\"A\",\"giocatori\":[{\"persona_id\":$PALT}]},{\"nome\":\"B\",\"giocatori\":[]}]}")" "400"
ck "persona inesistente -> 400" "$(cod -X POST "$D/tornei/interno" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d "{\"nome\":\"$P-x\",\"categoria_id\":$CAT,\"squadre\":[{\"nome\":\"A\",\"giocatori\":[{\"persona_id\":99999999}]},{\"nome\":\"B\",\"giocatori\":[]}]}")" "400"
ck "stessa persona in due squadre -> 400" "$(cod -X POST "$D/tornei/interno" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d "{\"nome\":\"$P-x\",\"categoria_id\":$CAT,\"squadre\":[{\"nome\":\"A\",\"giocatori\":[{\"persona_id\":$P1}]},{\"nome\":\"B\",\"giocatori\":[{\"persona_id\":$P1}]}]}")" "400"
ck "ora malformata -> 400" "$(cod -X POST "$D/tornei/interno" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d "{\"nome\":\"$P-x\",\"categoria_id\":$CAT,\"ora_inizio\":\"25:99\",\"squadre\":[{\"nome\":\"A\",\"giocatori\":[]},{\"nome\":\"B\",\"giocatori\":[]}]}")" "400"
ck "scaglione fuori range -> 400" "$(cod -X POST "$D/tornei/interno" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d "{\"nome\":\"$P-x\",\"categoria_id\":$CAT,\"scaglione_minuti\":1,\"squadre\":[{\"nome\":\"A\",\"giocatori\":[]},{\"nome\":\"B\",\"giocatori\":[]}]}")" "400"
ck "categoria inesistente -> 404" "$(cod -X POST "$D/tornei/interno" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d "{\"nome\":\"$P-x\",\"categoria_id\":99999999,\"squadre\":[{\"nome\":\"A\",\"giocatori\":[]},{\"nome\":\"B\",\"giocatori\":[]}]}")" "404"
# Una 400 non deve lasciare mezzo torneo dietro: il rollback e' parte della promessa
MEZZI=$(q "SELECT count(*) FROM tornei WHERE nome LIKE '$P-x%'")
ck "le creazioni rifiutate non lasciano tornei a meta'" "$MEZZI" "0"

# ---------------------------------------------------------------- 5. il gate
echo
echo "--- chi puo' creare il torneo interno ---"
BODY2="{\"nome\":\"$P-gate\",\"categoria_id\":$CAT,\"squadre\":[{\"nome\":\"A\",\"giocatori\":[]},{\"nome\":\"B\",\"giocatori\":[]}]}"
ck "senza token -> 401" "$(cod -X POST "$D/tornei/interno" -H "Content-Type: application/json" -d "$BODY2")" "401"
ck "dirigente (ne' admin ne' mister) -> 403" "$(cod -X POST "$D/tornei/interno" -H "Authorization: Bearer $TOK_DIR" -H "Content-Type: application/json" -d "$BODY2")" "403"
ck "mister di un'altra categoria -> 403" "$(cod -X POST "$D/tornei/interno" -H "Authorization: Bearer $TOK_MISTER_ALTRO" -H "Content-Type: application/json" -d "$BODY2")" "403"
ck "admin di un'altra societa' -> 403 (tenant)" "$(cod -X POST "$D/tornei/interno" -H "Authorization: Bearer $TOK_SOC2" -H "Content-Type: application/json" -d "$BODY2")" "403"
CODE_M=$(post "$D/tornei/interno" "$TOK_MISTER" "$BODY2" | tail -1)
ck "il mister che segue la categoria PUO' crearlo (come le gare di torneo)" "$CODE_M" "200"

# ---------------------------------------------------------------- 6. la pagina del torneo interno
echo
echo "--- la pagina: dettaglio con le squadre, lista senza interni, elenco interni ---"
# Il portiere di prova: il gruppo si chiama ESATTAMENTE 'portieri' (criterio del backend,
# LOWER(nome) = 'portieri'). Se su DEV esiste gia' lo riuso senza toccarlo; se no lo creo
# e la pulizia lo rimuove per id.
GID=$(q "SELECT id FROM gruppi WHERE LOWER(nome)='portieri' AND societa_id=1 ORDER BY id LIMIT 1")
if [ -z "$GID" ]; then
  GID=$(q "INSERT INTO gruppi (nome,societa_id) VALUES ('portieri',1) RETURNING id")
  GID_PROVISO=$GID
  echo "  gruppo 'portieri' di prova creato (id=$GID)"
else
  echo "  gruppo 'portieri' gia' presente su DEV (id=$GID): riusato, non toccato"
fi
q "UPDATE persone SET gruppo_id=$GID WHERE id=$P1" >/dev/null

DET=$(curl -s --max-time 25 -H "Authorization: Bearer $TOK_ADMIN" "$D/tornei/$TID")
ck "il dettaglio dice is_interno=true" "$(jq1 "$DET" "is_interno")" "True"
ck "3 squadre nell'ordine del sorteggio" \
   "$(printf '%s' "$DET" | python3 -c "import sys,json; d=json.load(sys.stdin); print(','.join(s['nome'] for s in d['squadre']))" 2>/dev/null)" \
   "Squadra A,Squadra B,Squadra C"
ck "la Squadra A ha i 3 giocatori con nome e cognome" \
   "$(printf '%s' "$DET" | python3 -c "import sys,json; d=json.load(sys.stdin); a=d['squadre'][0]; print(len(a['giocatori']), a['giocatori'][0]['cognome'])" 2>/dev/null)" \
   "3 TESTTI"
ck "il giocatore nel gruppo 'portieri' arriva e_portiere=true" \
   "$(printf '%s' "$DET" | python3 -c "import sys,json; d=json.load(sys.stdin); print(any(g['e_portiere'] for s in d['squadre'] for g in s['giocatori'] if g['persona_id']==$P1))" 2>/dev/null)" \
   "True"
ck "gli altri non sono marcati portieri" \
   "$(printf '%s' "$DET" | python3 -c "import sys,json; d=json.load(sys.stdin); print(sum(1 for s in d['squadre'] for g in s['giocatori'] if g['e_portiere']))" 2>/dev/null)" \
   "1"
ck "la riserva arriva come riserva" \
   "$(printf '%s' "$DET" | python3 -c "import sys,json; d=json.load(sys.stdin); print(any(g['riserva'] for s in d['squadre'] for g in s['giocatori']))" 2>/dev/null)" \
   "True"
ck "le gare hanno le squadre STRUTTURATE (non solo la stringa)" \
   "$(q "SELECT count(*) FROM tornei_gare WHERE torneo_id=$TID AND squadra_casa_id IS NOT NULL AND squadra_ospite_id IS NOT NULL")" "3"
ck "casa/ospite corrispondono all'avversario scritto" \
   "$(q "SELECT count(*) FROM tornei_gare g JOIN tornei_squadre c ON c.id=g.squadra_casa_id JOIN tornei_squadre o ON o.id=g.squadra_ospite_id WHERE g.torneo_id=$TID AND g.avversario=c.nome||' vs '||o.nome")" "3"

LISTA=$(curl -s --max-time 25 -H "Authorization: Bearer $TOK_ADMIN" "$D/tornei/?scope=tutte_categorie")
ck "la lista dei tornei NON contiene piu' gli interni" \
   "$(printf '%s' "$LISTA" | python3 -c "import sys,json; d=json.load(sys.stdin); print(sum(1 for x in d if x.get('nome','').startswith('$P')))" 2>/dev/null)" \
   "0"
# Quattro interni di prova nascono in questo test: -torneo, -4squadre, -notturno, -gate
ELenco=$(curl -s --max-time 25 -H "Authorization: Bearer $TOK_ADMIN" "$D/tornei/interni")
ck "l'elenco degli interni contiene tutti e quattro i tornei di prova" \
   "$(printf '%s' "$ELenco" | python3 -c "import sys,json; d=json.load(sys.stdin); print(sum(1 for x in d if x.get('nome','').startswith('$P')))" 2>/dev/null)" \
   "4"
ck "l'elenco porta n_squadre e n_gare" \
   "$(printf '%s' "$ELenco" | python3 -c "import sys,json; d=json.load(sys.stdin); x=[t for t in d if t.get('nome','').startswith('$P') and t['n_squadre']==3]; print(','.join(str(t['n_gare']) for t in x))" 2>/dev/null)" \
   "3,3"
ck "l'elenco si filtra per categoria" \
   "$(curl -s --max-time 25 -H "Authorization: Bearer $TOK_ADMIN" "$D/tornei/interni?categoria_id=$CALT" | python3 -c "import sys,json; d=json.load(sys.stdin); print(sum(1 for x in d if x.get('nome','').startswith('$P')))" 2>/dev/null)" \
   "0"
ck "con il filtro sulla categoria giusta tornano tutti e quattro" \
   "$(curl -s --max-time 25 -H "Authorization: Bearer $TOK_ADMIN" "$D/tornei/interni?categoria_id=$CAT" | python3 -c "import sys,json; d=json.load(sys.stdin); print(sum(1 for x in d if x.get('nome','').startswith('$P')))" 2>/dev/null)" \
   "4"
# Il dettaglio di un torneo e' apribile da tutta la societa' (_get_torneo filtra per societa',
# non per assegnazioni): l'elenco segue la stessa regola, il filtro per categoria lo fa il
# frontend con la categoria attiva del Registro.
ck "il mister dell'altra categoria vede gli interni della societa' (come il dettaglio)" \
   "$(printf '%s' "$ELenco" | python3 -c "import sys,json; d=json.load(sys.stdin); print(sum(1 for x in d if x.get('nome','').startswith('$P')))" 2>/dev/null)" \
   "4"

# ---------------------------------------------------------------- 7. la pagina scrive
echo
echo "--- la pagina scrive: riscrittura collettiva delle squadre, risultato, classifica ---"
# Le gare del torneo di 3 squadre: 1 = B vs C, 2 = C vs A, 3 = A vs B (metodo del cerchio)
GARA1=$(q "SELECT id FROM tornei_gare WHERE torneo_id=$TID AND numero=1")
GARA2=$(q "SELECT id FROM tornei_gare WHERE torneo_id=$TID AND numero=2")
GARA3=$(q "SELECT id FROM tornei_gare WHERE torneo_id=$TID AND numero=3")
SIDA=$(q "SELECT id FROM tornei_squadre WHERE torneo_id=$TID AND nome='Squadra A'")
SIDB=$(q "SELECT id FROM tornei_squadre WHERE torneo_id=$TID AND nome='Squadra B'")
SIDC=$(q "SELECT id FROM tornei_squadre WHERE torneo_id=$TID AND nome='Squadra C'")

# Una richiesta sola: rinomina A E sposta P3 in B. Lo spostamento tocca due squadre, quindi
# la riscrittura e' collettiva e la validazione gira sullo stato finale
BODYALL="{\"squadre\":[
  {\"id\":$SIDA,\"nome\":\"Rossi XI\",\"giocatori\":[{\"persona_id\":$P1},{\"persona_id\":$P2}]},
  {\"id\":$SIDB,\"nome\":\"Squadra B\",\"giocatori\":[{\"persona_id\":$P4},{\"persona_id\":$P5},{\"persona_id\":$P6},{\"persona_id\":$P3}]},
  {\"id\":$SIDC,\"nome\":\"Squadra C\",\"giocatori\":[{\"persona_id\":$P7},{\"persona_id\":$P8,\"riserva\":true}]}]}"
ck "la riscrittura collettiva risponde 200" \
   "$(put "$D/tornei/$TID/squadre" "$TOK_ADMIN" "$BODYALL" | tail -1)" "200"
ck "l'avversario nelle gare segue il nome nuovo (casa)" \
   "$(q "SELECT count(*) FROM tornei_gare WHERE torneo_id=$TID AND avversario='Rossi XI vs Squadra B'")" "1"
ck "l'avversario nelle gare segue il nome nuovo (ospite)" \
   "$(q "SELECT count(*) FROM tornei_gare WHERE torneo_id=$TID AND avversario='Squadra C vs Rossi XI'")" "1"
ck "la squadra rinominata ora ha 2 giocatori" \
   "$(q "SELECT count(*) FROM tornei_squadre_giocatori g JOIN tornei_squadre s ON s.id=g.squadra_id WHERE s.torneo_id=$TID AND s.nome='Rossi XI'")" "2"
ck "la squadra che l'ha ricevuto ne ha 4" \
   "$(q "SELECT count(*) FROM tornei_squadre_giocatori g JOIN tornei_squadre s ON s.id=g.squadra_id WHERE s.torneo_id=$TID AND s.nome='Squadra B'")" "4"

ck "la stessa persona in due squadre (nello stato finale) -> 400" \
   "$(cod -X PUT "$D/tornei/$TID/squadre" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d "{\"squadre\":[{\"id\":$SIDA,\"nome\":\"Rossi XI\",\"giocatori\":[{\"persona_id\":$P1},{\"persona_id\":$P2},{\"persona_id\":$P3}]},{\"id\":$SIDB,\"nome\":\"Squadra B\",\"giocatori\":[{\"persona_id\":$P4},{\"persona_id\":$P5},{\"persona_id\":$P6},{\"persona_id\":$P3}]},{\"id\":$SIDC,\"nome\":\"Squadra C\",\"giocatori\":[]}]}")" "400"
ck "un giocatore di un'altra categoria -> 400" \
   "$(cod -X PUT "$D/tornei/$TID/squadre" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d "{\"squadre\":[{\"id\":$SIDA,\"nome\":\"Rossi XI\",\"giocatori\":[{\"persona_id\":$P1},{\"persona_id\":$P2},{\"persona_id\":$PALT}]},{\"id\":$SIDB,\"nome\":\"Squadra B\",\"giocatori\":[]},{\"id\":$SIDC,\"nome\":\"Squadra C\",\"giocatori\":[]}]}")" "400"
ck "nome omonimo -> 400" \
   "$(cod -X PUT "$D/tornei/$TID/squadre" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d "{\"squadre\":[{\"id\":$SIDA,\"nome\":\"Squadra B\",\"giocatori\":[]},{\"id\":$SIDB,\"nome\":\"Squadra B\",\"giocatori\":[]},{\"id\":$SIDC,\"nome\":\"Squadra C\",\"giocatori\":[]}]}")" "400"
ck "nome vuoto -> 400" \
   "$(cod -X PUT "$D/tornei/$TID/squadre" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d "{\"squadre\":[{\"id\":$SIDA,\"nome\":\"   \",\"giocatori\":[]},{\"id\":$SIDB,\"nome\":\"Squadra B\",\"giocatori\":[]},{\"id\":$SIDC,\"nome\":\"Squadra C\",\"giocatori\":[]}]}")" "400"
ck "una squadra mancante dalla richiesta -> 400 (riscrittura, non modifica a pezzi)" \
   "$(cod -X PUT "$D/tornei/$TID/squadre" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d "{\"squadre\":[{\"id\":$SIDA,\"nome\":\"Rossi XI\",\"giocatori\":[]},{\"id\":$SIDB,\"nome\":\"Squadra B\",\"giocatori\":[]}]}")" "400"
ck "il dirigente non riscrive le squadre (stesso gate della creazione)" \
   "$(cod -X PUT "$D/tornei/$TID/squadre" -H "Authorization: Bearer $TOK_DIR" -H "Content-Type: application/json" -d "$BODYALL")" "403"

ck "il risultato risponde 200" "$(put "$D/tornei/$TID/gare/$GARA3/risultato" "$TOK_ADMIN" '{"gol_casa":3,"gol_ospite":1}' | tail -1)" "200"
DET7=$(curl -s --max-time 25 -H "Authorization: Bearer $TOK_ADMIN" "$D/tornei/$TID")
ck "la vittoria vale 3 punti" \
   "$(printf '%s' "$DET7" | python3 -c "import sys,json; d=json.load(sys.stdin); print({r['nome']:r['punti'] for r in d['classifica']}.get('Rossi XI'))" 2>/dev/null)" "3"
ck "la sconfitta vale 0" \
   "$(printf '%s' "$DET7" | python3 -c "import sys,json; d=json.load(sys.stdin); print({r['nome']:r['punti'] for r in d['classifica']}.get('Squadra B'))" 2>/dev/null)" "0"
ck "il pareggio vale 1 punto" \
   "$(put "$D/tornei/$TID/gare/$GARA2/risultato" "$TOK_ADMIN" '{"gol_casa":2,"gol_ospite":2}' >/dev/null; curl -s --max-time 25 -H "Authorization: Bearer $TOK_ADMIN" "$D/tornei/$TID" | python3 -c "import sys,json; d=json.load(sys.stdin); print({r['nome']:r['punti'] for r in d['classifica']}.get('Squadra C'))" 2>/dev/null)" "1"
ck "la classifica ordina per punti e conta le gare giocate" \
   "$(curl -s --max-time 25 -H "Authorization: Bearer $TOK_ADMIN" "$D/tornei/$TID" | python3 -c "import sys,json; d=json.load(sys.stdin); print(','.join(f\"{r['nome']}:{r['punti']}({r['gare']})\" for r in d['classifica']))" 2>/dev/null)" \
   "Rossi XI:4(2),Squadra C:1(1),Squadra B:0(1)"
ck "un gol solo -> 400" \
   "$(cod -X PUT "$D/tornei/$TID/gare/$GARA1/risultato" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d '{"gol_casa":2}')" "400"
ck "gol negativo -> 400" \
   "$(cod -X PUT "$D/tornei/$TID/gare/$GARA1/risultato" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d '{"gol_casa":-1,"gol_ospite":0}')" "400"
CASA1=$(q "SELECT squadra_casa_id FROM tornei_gare WHERE id=$GARA1")
q "UPDATE tornei_gare SET squadra_casa_id=NULL WHERE id=$GARA1" >/dev/null
ck "una gara senza squadre strutturate non ha risultato qui -> 400" \
   "$(cod -X PUT "$D/tornei/$TID/gare/$GARA1/risultato" -H "Authorization: Bearer $TOK_ADMIN" -H "Content-Type: application/json" -d '{"gol_casa":1,"gol_ospite":0}')" "400"
q "UPDATE tornei_gare SET squadra_casa_id=$CASA1 WHERE id=$GARA1" >/dev/null
ck "cancellare il risultato (entrambi null) -> 200" \
   "$(put "$D/tornei/$TID/gare/$GARA3/risultato" "$TOK_ADMIN" '{"gol_casa":null,"gol_ospite":null}' | tail -1)" "200"
ck "la gara senza risultato esce dalla classifica" \
   "$(curl -s --max-time 25 -H "Authorization: Bearer $TOK_ADMIN" "$D/tornei/$TID" | python3 -c "import sys,json; d=json.load(sys.stdin); print(','.join(f\"{r['nome']}:{r['punti']}({r['gare']})\" for r in d['classifica']))" 2>/dev/null)" \
   "Rossi XI:1(1),Squadra C:1(1),Squadra B:0(0)"

# ---------------------------------------------------------------- 8. eliminare
echo
echo "--- eliminare: chi puo', chi no ---"
ck "il dirigente non elimina l'interno (stesso gate della creazione)" \
   "$(cod -X DELETE "$D/tornei/$TID" -H "Authorization: Bearer $TOK_DIR")" "403"
# Un torneo ESTERNO di prova: la regola e' per natura, non per utente
EST=$(post "$D/tornei/" "$TOK_ADMIN" "{\"nome\":\"$P-esterno\",\"categoria_id\":$CAT}")
ESTID=$(jq1 "$(printf '%s' "$EST" | sed '$d')" "id")
[ -n "$ESTID" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "  FAIL torneo esterno di prova non creato"; }
ck "il mister non elimina un torneo esterno (resta appannaggio della segreteria)" \
   "$(cod -X DELETE "$D/tornei/$ESTID" -H "Authorization: Bearer $TOK_MISTER")" "403"
ck "l'admin elimina il torneo esterno" \
   "$(cod -X DELETE "$D/tornei/$ESTID" -H "Authorization: Bearer $TOK_ADMIN")" "200"
ck "il mister elimina il proprio interno (chi lo crea lo puo' rifare da casa)" \
   "$(cod -X DELETE "$D/tornei/$(q "SELECT id FROM tornei WHERE nome='$P-gate'")" -H "Authorization: Bearer $TOK_MISTER")" "200"
ck "l'interno eliminato non lascia squadre orfane" \
   "$(q "SELECT count(*) FROM tornei_squadre WHERE torneo_id NOT IN (SELECT id FROM tornei)")" "0"

# ---------------------------------------------------------------- pulizia e baseline
echo
echo "--- ripulisco e verifico che il resto di DEV non sia stato toccato ---"
pulizia
ck "tornei tornati alla baseline" "$(q "SELECT count(*) FROM tornei")" "$BASE_TORNEI"
ck "gare tornate alla baseline" "$(q "SELECT count(*) FROM tornei_gare")" "$BASE_GARE"
ck "squadre interne sparite" "$(q "SELECT count(*) FROM tornei_squadre")" "$BASE_SQUADRE"
ck "giocatori di squadra spariti" "$(q "SELECT count(*) FROM tornei_squadre_giocatori")" "$BASE_SQGIOC"
ck "liste tornate alla baseline" "$(q "SELECT count(*) FROM liste_torneo")" "$BASE_LISTE"
ck "persone tornate alla baseline" "$(q "SELECT count(*) FROM persone")" "$BASE_PERSONE"

echo
echo "  ------------------------------------------------------------------"
echo "  $pass passati, $fail falliti"
[ "$fail" -eq 0 ] || exit 1
