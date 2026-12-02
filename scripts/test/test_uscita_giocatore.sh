#!/bin/bash
# `persone.data_uscita`: togliere un ragazzo dalle liste SENZA perdere il suo storico.
#
# Perche' questo file esiste. Il 2026-12-02 il titolare: «ho una bambina, Sara Barillaro 2016, che
# e' stata trasferita ad un altra societa', come posso toglierla dalle liste senza pero' perdere il
# suo storico?». L'unica azione che l'interfaccia offriva per "togliere" un ragazzo era
# `DELETE /persone/{id}`, che prima di cancellare la persona si porta via `registro`,
# `valutazioni`, `infortuni`, `schede_allenamento`, `liste_torneo_giocatori`,
# `convocazione_giocatori` e `openday`: faceva esattamente il contrario di quello che chiedeva.
# La risposta e' una data sulla riga di anagrafica, non una cancellazione.
#
# Cosa misura, e perche' proprio questo:
#  1. che **modello e database dicano la stessa cosa** (le due fonti confrontate, non un `YES`
#     scritto a mano) e che `run_migrations()` sia idempotente e silenziosa;
#  2. che il **roster lo escluda** e che `?includi_usciti=true` lo rimetta dentro **con la data
#     nel payload** -- perche' la scheda di un ragazzo trasferita si apre da quell'elenco, e se
#     l'elenco non lo restituisce lo storico "esiste nel DB e nessuno lo puo' leggere";
#  3. che la data sia il giorno **dell'uscita** e non l'ultimo giorno in lista: ieri fuori, oggi
#     fuori, domani dentro. E' la differenza tra un ragazzo che sparisce la sera prima della
#     partita e uno che sparisce il giorno della partita;
#  4. che lo **storico sopravviva** davvero: le righe di `registro` restano nel DB e continuano a
#     uscire da `GET /registro/mese/`, che e' cio' che il titolare ha chiesto di non perdere;
#  5. che la **regola unica** valga anche negli altri tre punti che leggono `persone`: l'aggiunta
#     al foglio giocatori di un torneo, i conteggi della settimana di Convocazioni, e
#     l'importazione dei giocatori dalla categoria dell'anno scorso (che altrimenti ogni settembre
#     riporterebbe dentro i trasferiti);
#  6. che **non la scriva un mister**: `PUT /persone/{id}` e' aperto a quattro ruoli, e il paragone
#     e' con il valore gia' a terra perche' il payload della scheda manda sempre tutti i campi.
#     Si misura sia il 403 che il 200 del "non l'ho toccata", e che il 403 non abbia scritto nulla;
#  7. che le DUE FORME della regola (il frammento SQL e la funzione Python) **concordino** sulle
#     quattro date che contano: due forme della stessa regola che nessuno confronta sono due regole
#     che divergono il giorno che qualcuno ne tocca una;
#  8. che il filtro di societa' regga anche con l'interruttore acceso.
#
# Crea solo righe marcate __usc__ (societa', categorie, persone, un foglio torneo) e le rimuove
# alla fine, trap incluso. Non tocca nessuna riga reale.
SSH="ssh -i $HOME/.ssh/id_ed25519_dev -o ConnectTimeout=15 root@192.168.178.133"
BE="registro_presenze-backend-1"
D=http://192.168.178.133:3000/api
q() { $SSH "docker exec -i \$(docker ps -qf name=db) psql -U registro_user -d registro -tA -f -" <<< "$1" | tr -d '\r'; }

pass=0; fail=0
ck() { if [ -z "$2" ] && [ -z "$3" ]; then fail=$((fail+1)); echo "  FAIL $1 -> entrambi vuoti: il test non ha misurato nulla"; return; fi
       if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "  ok   $1"; else fail=$((fail+1)); echo "  FAIL $1 -> '$2' (atteso '$3')"; fi; }
# Un'asserzione "non c'e'" non puo' essere verde per assenza: prima di dire che un ragazzo non
# compare, l'elenco deve essere non vuoto e l'altro ragazzo ci deve essere.
ckin() { # <nome> <json> <id> <si|no> [chiave=id|persona_id]
  local presente chiave=${5:-id}
  presente=$(printf '%s' "$2" | python3 -c "
import sys,json
try: a=json.load(sys.stdin)
except Exception: print('JSON-ROTTO'); sys.exit()
if not isinstance(a,list): print('NON-LISTA'); sys.exit()
print('si' if any(str(p.get('$chiave'))==str('$3') for p in a) else 'no')")
  ck "$1" "$presente" "$4"
}

pulisci() {
  # Gli utenti si chiamano `test_usc*` e NON `usc*`: il controllo residui di `run_suite_dev.sh` cerca
  # `username LIKE 'test%'` e `login_bloccaggi.chiave LIKE 'test%'`. Con un prefisso diverso questo
  # test sarebbe l'unico a vedere i propri orfani, e la riga qui sotto resterebbe l'unica rete.
  # `gruppi` NON e' codice morto di questa pulizia: `run_migrations()` -- che questo test stesso
  # riesegue per misurare l'idempotenza -- inserisce di sua iniziativa un gruppo "Portieri" e un
  # "1°Gruppo" per ogni categoria che non li ha. Senza questa riga il DELETE di `societa` resta
  # bloccato dalla FK `gruppi_societa_id_fkey`, lo stderr di `q` viene scartato, e il residuo
  # rimane li' a rendere bugiardo il giro successivo (lezione gia' scritta per test_fix_a2_a8_a9).
  q "DELETE FROM registro WHERE persona_id IN (SELECT id FROM persone WHERE cognome LIKE '__usc__%');
     DELETE FROM convocazione_giocatori WHERE persona_id IN (SELECT id FROM persone WHERE cognome LIKE '__usc__%');
     DELETE FROM liste_torneo_giocatori WHERE persona_id IN (SELECT id FROM persone WHERE cognome LIKE '__usc__%');
     DELETE FROM persone WHERE cognome LIKE '__usc__%';
     DELETE FROM gruppi WHERE societa_id IN (SELECT id FROM societa WHERE nome LIKE '__usc__%')
        OR categoria_id IN (SELECT id FROM categorie WHERE nome LIKE '__usc__%');
     DELETE FROM liste_torneo WHERE nome LIKE '__usc__%';
     DELETE FROM categorie WHERE nome LIKE '__usc__%';
     DELETE FROM utenti WHERE username LIKE 'test_usc%';
     DELETE FROM login_bloccaggi WHERE chiave LIKE 'test_usc%';
     DELETE FROM societa WHERE nome LIKE '__usc__%';" >/dev/null
}
pulisci
trap pulisci EXIT

echo "--- semina ---"
# Le date le calcola Postgres, non la macchina che esegue lo script: la regola e' definita su
# CURRENT_DATE del DB, e un orologio locale in un altro fuso renderebbe "domani" un giorno a caso.
GIORNI=$(q "SELECT to_char(CURRENT_DATE - 30,'YYYY-MM-DD')||';'||to_char(CURRENT_DATE,'YYYY-MM-DD')||';'||to_char(CURRENT_DATE + 1,'YYYY-MM-DD');")
IERI=${GIORNI%%;*}; RESTO=${GIORNI#*;}; OGGI=${RESTO%%;*}; DOMANI=${RESTO#*;}
if [ -z "$IERI" ] || [ -z "$OGGI" ] || [ -z "$DOMANI" ]; then
  echo "  FAIL date di prova non lette dal DB (\`$GIORNI\`): ogni asserzione sulla data sarebbe verde per assenza"
  echo "  0 passati, 1 falliti (prerequisiti)"; exit 1
fi
echo "  date: ieri=$IERI oggi=$OGGI domani=$DOMANI"

CODICE=$(q "SELECT codice FROM codici LIMIT 1;")
[ -n "$CODICE" ] || { echo "  FAIL nessun codice presenza in \`codici\`: la riga di registro non e' seminabile"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }

SOC_ALT=$(q "INSERT INTO societa (nome) VALUES ('__usc__-altra') RETURNING id;" | head -1 | tr -d '[:space:]')
CAT=$(q "INSERT INTO categorie (societa_id,nome,anno,is_portieri,is_archiviata,giorni)
          VALUES (1,'__usc__-rosa',2098,0,0,'1,3,5') RETURNING id;" | head -1 | tr -d '[:space:]')
CAT_OLD=$(q "INSERT INTO categorie (societa_id,nome,anno,is_portieri,is_archiviata)
              VALUES (1,'__usc__-vecchia',2099,0,1) RETURNING id;" | head -1 | tr -d '[:space:]')
CAT_NEW=$(q "INSERT INTO categorie (societa_id,nome,anno,is_portieri,is_archiviata)
              VALUES (1,'__usc__-nuova',2099,0,0) RETURNING id;" | head -1 | tr -d '[:space:]')
CAT_ALT=$(q "INSERT INTO categorie (societa_id,nome,anno,is_portieri,is_archiviata)
              VALUES ($SOC_ALT,'__usc__-altra',2098,0,0) RETURNING id;" | head -1 | tr -d '[:space:]')
for v in CAT CAT_OLD CAT_NEW CAT_ALT SOC_ALT; do
  [ -n "${!v}" ] || { echo "  FAIL semina fallita: $v vuoto (vedi gli errori di psql sopra)"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }
done

# Due ragazzi nella stessa categoria: uno con la data uscita GIA' a terra, uno no. Il secondo non
# e' un riempitivo -- e il controllo positivo che impedisce a ogni asserzione "non c'e'" di essere
# verde perche' il filtro ha buttato via TUTTI.
#
# La data si seme qui e NON con una PUT poco piu' sotto: le asserzioni del blocco "il roster"
# dicono "con la data uscita nel passato NON compare", e se a quel punto la data non c'e' ancora
# diventano rosse per colpa del test. E' il gemello dell'asserzione verde per assenza, al contrario.
P_USC=$(q "INSERT INTO persone (societa_id,nome,cognome,categoria_id,data_nascita,data_uscita)
            VALUES (1,'Prova','__usc__-uscito',$CAT,'2016-03-10','$IERI') RETURNING id;" | head -1 | tr -d '[:space:]')
P_ATT=$(q "INSERT INTO persone (societa_id,nome,cognome,categoria_id,data_nascita)
            VALUES (1,'Prova','__usc__-attivo',$CAT,'2016-04-10') RETURNING id;" | head -1 | tr -d '[:space:]')
P_ALT=$(q "INSERT INTO persone (societa_id,nome,cognome,categoria_id,data_nascita)
            VALUES ($SOC_ALT,'Prova','__usc__-altra',$CAT_ALT,'2016-05-10') RETURNING id;" | head -1 | tr -d '[:space:]')
# ... e una presenza vecchia, che e' LO storico di cui il titolare non vuole perdere nulla
q "INSERT INTO registro (societa_id,persona_id,data,codice,categoria_id)
     VALUES (1,$P_USC,'$IERI','$CODICE',$CAT);" >/dev/null
REG_PRIMA=$(q "SELECT count(*) FROM registro WHERE persona_id=$P_USC;")
[ -n "$P_USC" ] && [ -n "$P_ATT" ] && [ -n "$P_ALT" ] || { echo "  FAIL persone di prova non create"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }
ck "la presenza storica e' seminata (1 riga di \`registro\`)" "$REG_PRIMA" "1"

# Un foglio torneo creato a mano (torneo_id NULL): serve a misurare che il ragazzo uscito non ci
# possa entrare, e che se c'e' gia' dentro la riga resti VISIBILE (altrimenti non si puo' togliere)
FOGLIO=$(q "INSERT INTO liste_torneo (nome,categoria_id,societa_id,torneo_id)
             VALUES ('__usc__-foglio',$CAT,1,NULL) RETURNING id;" | head -1 | tr -d '[:space:]')
[ -n "$FOGLIO" ] || { echo "  FAIL foglio torneo di prova non creato"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }

# Tre account: admin (puo' scrivere la data), mister (NON puo'), segreteria (puo').
# Le password sono casuali e passate con --data-urlencode perche' contengono & % #.
declare -A PW TOK
for U in test_usc_adm test_usc_mister test_usc_seg; do
  P=$(openssl rand -hex 9)'aA1'
  PW[$U]=$P
  H=$($SSH "docker exec $BE python -c \"from passlib.context import CryptContext; print(CryptContext(schemes=['bcrypt']).hash('$P'))\"" 2>/dev/null | tr -d '\r' | tail -1)
  [ -n "$H" ] || { echo "  FAIL hash bcrypt per $U: nessun login sara' possibile"; echo "  0 passati, 1 falliti (prerequisiti)"; exit 1; }
  RUOLO=admin; [ "$U" = "test_usc_mister" ] && RUOLO=mister; [ "$U" = "test_usc_seg" ] && RUOLO=segreteria
  ADM=1; [ "$U" != "test_usc_adm" ] && ADM=0
  q "INSERT INTO utenti (username,password_hash,societa_id,is_admin,is_super_admin,ruolo)
       VALUES ('$U','$H',1,$ADM,0,'$RUOLO');" >/dev/null
done
# Il mister deve seguire la categoria, altrimenti non e' il caso reale: un mister senza assegnazione
# non e' quello che apre la scheda di un ragazzo.
q "INSERT INTO utente_categorie (utente_id,categoria_id)
     SELECT id,$CAT FROM utenti WHERE username='test_usc_mister';" >/dev/null

tok() { # <username> <password> -> token su stdout, vuoto se non arriva
  local u=$1 p=$2 out code t
  for i in 1 2 3 4 5; do
    out=$(curl -s -w '\n%{http_code}' --max-time 25 -X POST "$D/auth/token" \
             --data-urlencode "username=$u" --data-urlencode "password=$p")
    code="${out##*$'\n'}"
    if [ "$code" = "429" ]; then sleep 8; continue; fi
    t=$(printf '%s' "${out%$'\n'*}" | python3 -c "import sys,json;print(json.load(sys.stdin).get('access_token',''))" 2>/dev/null)
    [ -n "$t" ] && { printf '%s' "$t"; return 0; }
    sleep 2
  done
  return 1
}
TOK_ADM=$(tok test_usc_adm "${PW[test_usc_adm]}")
TOK_MIS=$(tok test_usc_mister "${PW[test_usc_mister]}")
TOK_SEG=$(tok test_usc_seg "${PW[test_usc_seg]}")
if [ -z "$TOK_ADM" ] || [ -z "$TOK_MIS" ] || [ -z "$TOK_SEG" ]; then
  echo "  FAIL login di prova fallito (429 o hash non valido): meta' delle asserzioni qui sotto"
  echo "       misurerebbe il vuoto invece del permesso"
  echo "  $pass passati, $((fail+1)) falliti (prerequisiti)"; exit 1
fi

roster() { # <categoria> [includi_usciti]
  local qs="categoria_id=$1"
  [ -n "$2" ] && qs="$qs&includi_usciti=true"
  curl -s --max-time 25 "$D/persone/?$qs" -H "Authorization: Bearer $TOK_ADM"
}
put_p() { # <token> <persona_id> <json> -> http_code
  curl -s -o /dev/null -w '%{http_code}' --max-time 25 -X PUT "$D/persone/$2" \
       -H "Authorization: Bearer $1" -H 'Content-Type: application/json' -d "$3"
}
data_a_terra() { q "SELECT coalesce(to_char(data_uscita,'YYYY-MM-DD'),'(null)') FROM persone WHERE id=$1;"; }

echo
echo "--- lo schema: modello e database devono dire la stessa cosa ---"
CKNULL=$(q "SELECT is_nullable FROM information_schema.columns
             WHERE table_schema = current_schema() AND table_name = 'persone'
               AND column_name = 'data_uscita';")
[ -n "$CKNULL" ] || echo "  ATTENZIONE: information_schema non ha restituito nulla per persone.data_uscita: la migrazione non e' corsa"
ck "persone.data_uscita esiste nel DB ed e' nullable" "$CKNULL" "YES"
ck "e il modello dice la stessa cosa (tipo DATE letto nel container)" \
   "$( $SSH "docker exec $BE python -c \"from app.models import Persona; c=Persona.__table__.columns['data_uscita']; print(str(c.type).upper()+'|'+str(c.nullable))\"" 2>/dev/null | tr -d '\r' | tail -1 )" \
   "DATE|True"
ck "e lo schema Pydantic la dichiara (un campo assente da PersonaCreate non lo scrive piu' nessuno)" \
   "$( $SSH "docker exec $BE python -c \"from app import schemas; print('data_uscita' in schemas.PersonaCreate.model_fields)\"" 2>/dev/null | tr -d '\r' | tail -1 )" \
   "True"
MIG=$( $SSH "docker exec $BE python -c 'from app.migrations.run import run_migrations; run_migrations()' 2>&1" )
ck "run_migrations() rieseguita non stampa warning su questo blocco" \
   "$(printf '%s' "$MIG" | grep -c 'Migration warning (persone.data_uscita)')" "0"
ck "  e non ripete il suo print (l'ALTER non viene rieseguito a ogni avvio)" \
   "$(printf '%s' "$MIG" | grep -c 'persone.data_uscita aggiunta')" "0"
ck "  e nessun traceback" "$(printf '%s' "$MIG" | grep -ci traceback)" "0"

echo
echo "--- il roster: fuori di default, dentro con l'interruttore ---"
R=$(roster $CAT)
ckin "con la data uscita nel passato NON compare nel roster" "$R" "$P_USC" "no"
ckin "  ma il roster non e' vuoto (l'asserzione sopra non e' verde per assenza)" "$R" "$P_ATT" "si"
R2=$(roster $CAT includi)
ckin "con ?includi_usciti=true ricompare" "$R2" "$P_USC" "si"
ckin "  e l'altro ragazzo c'e' comunque" "$R2" "$P_ATT" "si"
ck "e la risposta porta la data, cosi' la UI puo' mostrare perche' non e' in lista" \
   "$(printf '%s' "$R2" | python3 -c "
import sys,json
a=json.load(sys.stdin)
r=[p for p in a if str(p.get('id'))=='$P_USC']
print(r[0].get('data_uscita') if r else 'NON-TROVATO')")" "$IERI"

echo
echo "--- la data e' il giorno DELL'USCITA, non l'ultimo giorno in lista ---"
ck "PUT admin con data_uscita=domani -> 200" "$(put_p "$TOK_ADM" $P_USC "{\"data_uscita\":\"$DOMANI\"}")" "200"
ckin "  e il ragazzo e' ANCORA in lista (la data non e' arrivata)" "$(roster $CAT)" "$P_USC" "si"
ck "PUT admin con data_uscita=oggi -> 200" "$(put_p "$TOK_ADM" $P_USC "{\"data_uscita\":\"$OGGI\"}")" "200"
ckin "  e da oggi NON e' piu' in lista" "$(roster $CAT)" "$P_USC" "no"
ck "PUT admin con data_uscita=null -> 200 (la segreteria puo' riammetterlo)" \
   "$(put_p "$TOK_ADM" $P_USC '{"data_uscita":null}')" "200"
ckin "  e torna in lista" "$(roster $CAT)" "$P_USC" "si"
ck "  e a terra la colonna e' tornata vuota" "$(data_a_terra $P_USC)" "(null)"
ck "PUT admin con data_uscita=ieri -> 200" "$(put_p "$TOK_ADM" $P_USC "{\"data_uscita\":\"$IERI\"}")" "200"
ckin "  e non e' in lista" "$(roster $CAT)" "$P_USC" "no"

echo
echo "--- chi puo' scriverla (PUT /persone/ e' aperto anche a mister e infermeria) ---"
ck "il mister che manda LO STESSO valore a terra passa 200 (il payload della scheda manda sempre tutti i campi)" \
   "$(put_p "$TOK_MIS" $P_USC "{\"data_uscita\":\"$IERI\"}")" "200"
ck "il mister che la CAMBIA prende 403" \
   "$(put_p "$TOK_MIS" $P_USC "{\"data_uscita\":\"$DOMANI\"}")" "403"
ck "  e il 403 non ha scritto niente (un 403 che scrive e' il difetto, non il codice HTTP)" \
   "$(data_a_terra $P_USC)" "$IERI"
ck "la segreteria invece puo' (e' una decisione di tesseramento)" \
   "$(put_p "$TOK_SEG" $P_USC "{\"data_uscita\":\"$DOMANI\"}")" "200"
ck "  e a terra la data e' cambiata davvero" "$(data_a_terra $P_USC)" "$DOMANI"
put_p "$TOK_ADM" $P_USC "{\"data_uscita\":\"$IERI\"}" >/dev/null

echo
echo "--- lo storico sopravvive (la domanda del titolare) ---"
ck "le righe di \`registro\` della ragazza sono ancora tutte li'" \
   "$(q "SELECT count(*) FROM registro WHERE persona_id=$P_USC")" "$REG_PRIMA"
ck "  e GET /registro/mese/ continua a restituirle (e' il calendario che il mister apre)" \
   "$(curl -s --max-time 25 "$D/registro/mese/$CAT/$(echo $IERI | cut -c1-4)/$(echo $IERI | cut -c6-7)" \
        -H "Authorization: Bearer $TOK_ADM" | python3 -c "
import sys,json
try: a=json.load(sys.stdin)
except Exception: print('JSON-ROTTO'); sys.exit()
righe=a if isinstance(a,list) else (a.get('records') or a.get('data') or [])
print('si' if any(str(r.get('persona_id'))=='$P_USC' for r in righe) else 'no')")" "si"
ck "  e la sua anagrafica e' intatta (nome, data di nascita e categoria non sono stati toccati)" \
   "$(q "SELECT nome||'|'||coalesce(to_char(data_nascita,'YYYY-MM-DD'),'-')||'|'||categoria_id::text FROM persone WHERE id=$P_USC")" \
   "Prova|2016-03-10|$CAT"

echo
echo "--- la regola unica vale anche negli altri tre punti ---"
# 1) il foglio che viene consegnato all'organizzatore: l'unico posto che scrive un documento esterno
ck "POST /liste-torneo/{foglio}/giocatori con un ragazzo uscito -> 400" \
   "$(curl -s -o /dev/null -w '%{http_code}' --max-time 25 -X POST "$D/liste-torneo/$FOGLIO/giocatori?persona_id=$P_USC" \
        -H "Authorization: Bearer $TOK_ADM")" "400"
ck "  e la riga nel foglio NON e' nata (un 400 che scrive e' il difetto)" \
   "$(q "SELECT count(*) FROM liste_torneo_giocatori WHERE lista_id=$FOGLIO AND persona_id=$P_USC")" "0"
ck "  mentre un ragazzo tesserato entra 200" \
   "$(curl -s -o /dev/null -w '%{http_code}' --max-time 25 -X POST "$D/liste-torneo/$FOGLIO/giocatori?persona_id=$P_ATT" \
        -H "Authorization: Bearer $TOK_ADM")" "200"
# 2) i conteggi della settimana, che il mister guarda prima di fare la distinta
PS=$(curl -s --max-time 25 "$D/convocazioni/presenze-settimana/$CAT?data_gara=$DOMANI" -H "Authorization: Bearer $TOK_ADM")
ckin "in presenze-settimana il ragazzo uscito non c'e'" "$PS" "$P_USC" "no" "persona_id"
ckin "  e il ragazzo tesserato si'" "$PS" "$P_ATT" "si" "persona_id"
# 3) l'importazione dalla categoria archiviata dell'anno scorso. L'anno 2099 non lo usa nessuna
#    categoria vera, e `vecchie[0]` con una sola corrispondenza e' deterministico.
q "UPDATE persone SET categoria_id=$CAT_OLD WHERE id IN ($P_USC,$P_ATT);" >/dev/null
ck "POST /categorie/importa-giocatori risponde 200" \
   "$(curl -s -o /dev/null -w '%{http_code}' --max-time 25 -X POST "$D/categorie/importa-giocatori/$CAT_NEW" \
        -H "Authorization: Bearer $TOK_ADM")" "200"
# Il numero che conta: 1, non 2. Riportare dentro il trasferito a ogni settembre e' il motivo per
# cui questo filtro esiste, e sarebbe verde anche con la riga copiata e `data_uscita` perso.
ck "  e copia SOLO il tesserato (1 riga nella nuova categoria, non 2)" \
   "$(q "SELECT count(*) FROM persone WHERE categoria_id=$CAT_NEW AND cognome LIKE '__usc__%'")" "1"

echo
echo "--- le due forme della regola concordano (frammento SQL vs funzione Python) ---"
CONCORDA=$( $SSH "docker exec $BE python -c \"
from datetime import date, timedelta
from sqlalchemy import text
from app.database import engine
from app.core.tesseramento import FRAMMENTO_ORM, e_usciato
ieri = date.today() - timedelta(days=1); oggi = date.today(); dom = oggi + timedelta(days=1)
casi = [('NULL', None), ('ieri', ieri), ('oggi', oggi), ('domani', dom)]
gap = []
with engine.connect() as c:
    for nome, d in casi:
        sql = c.execute(text('SELECT (persone.data_uscita IS NULL OR persone.data_uscita > CURRENT_DATE) '
                             'FROM (SELECT (:d)::date AS data_uscita) persone'), {'d': d}).scalar()
        py = not e_usciato(d)
        if bool(sql) != bool(py): gap.append(nome + ': sql=' + str(sql) + ' py=' + str(py))
print('CONCORDANO' if not gap else 'DIVERGONO ' + ', '.join(gap))
\"" 2>&1 | tr -d '\r' | tail -1 )
ck "SQL e Python dicono la stessa cosa su NULL, ieri, oggi e domani" "$CONCORDA" "CONCORDANO"

echo
echo "--- il filtro di societa' regge anche con l'interruttore acceso ---"
ckin "il ragazzo dell'altra societa' non compare nel roster della societa' 1" "$(roster $CAT)" "$P_ALT" "no"
ckin "  nemmeno chiedendo includi_usciti (l'interruttore non allarga il tenant)" "$(roster $CAT includi)" "$P_ALT" "no"

echo
echo "--- ripulitura ---"
pulisci
ck "nessun residuo di prova" \
   "$(q "SELECT (SELECT count(*) FROM persone WHERE cognome LIKE '__usc__%')
              + (SELECT count(*) FROM categorie WHERE nome LIKE '__usc__%')
              + (SELECT count(*) FROM societa WHERE nome LIKE '__usc__%')
              + (SELECT count(*) FROM liste_torneo WHERE nome LIKE '__usc__%')
              + (SELECT count(*) FROM utenti WHERE username LIKE 'test_usc%')")" "0"

echo
echo "  $pass passati, $fail falliti"
[ "$fail" -eq 0 ]
