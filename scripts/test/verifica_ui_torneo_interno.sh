#!/bin/bash
# Verifica VISIVA del torneo del giorno su DEV con Chrome headless: pulsante nel registro, modale
# con presenti/valutazioni/gruppi veri, distribuzione bilanciata, creazione del torneo con
# calendario, e il database che torna esattamente com'era.
#
# Perche' esiste: l'algoritmo di bilanciamento e' testato da solo (test_bilanciamento.sh) e le API
# da test_torneo_interno.sh, ma il giro che l'utente fa e' un CLICK nel registro: se il binding del
# pulsante si perde, se la modale non carica i presenti, se il payload della creazione e' sbagliato,
# nessun test API lo vede. Qui si apre DAVVERO la modale e si crea DAVVERO il torneo.
#
# NON e' nella suite di run_suite_dev.sh (che scopre i test_*.sh): vuole Google Chrome. Si lancia
# a mano:  bash scripts/test/verifica_ui_torneo_interno.sh
#
# Il registro di oggi su DEV puo' essere vuoto e la modale rifiuta giustamente di creare un torneo
# senza presenti: il wrapper semina il codice X su 16 persone della categoria (SALVANDO le righe
# che esistevano gia') e le RIPRISTINA alla fine. Il torneo creato dal test viene cancellato per id
# (torneo_creato.txt, scritto dal .cjs): mai un DELETE per nome, che un giorno cancellerebbe il
# torneo vero creato questa mattina dal titolare.
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
CHROME="${CHROME:-/usr/bin/google-chrome-stable}"
SSH="ssh -i $HOME/.ssh/id_ed25519_dev -o ConnectTimeout=15 root@192.168.178.133"
q() { $SSH "docker exec -i \$(docker ps -qf name=db) psql -U registro_user -d registro -tA -f -" <<< "$1" 2>&1 | tr -d '\r'; }
CAT="${CAT:-19}"
N_SEMINATI="${N_SEMINATI:-16}"
FRONT="$DIR/../../frontend"
DATA="$(date +%F)"
export THOF_UI_BASE="${THOF_UI_BASE:-http://192.168.178.133:3000}"
export THOF_UI_OUT="${THOF_UI_OUT:-/tmp/opencode/ui-torneo-interno}"

if [ ! -x "$CHROME" ]; then echo "serve Google Chrome ($CHROME). Sovrascrivibile con CHROME=/percorso/chrome"; exit 1; fi
if ! command -v node >/dev/null 2>&1; then echo "serve node"; exit 1; fi

RC=0
ck() { if [ -z "$2" ] && [ -z "$3" ]; then echo "  FAIL $1 -> entrambi vuoti: non ha misurato nulla"; RC=1; return; fi
       if [ "$2" = "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1 -> '$2' (atteso '$3')"; RC=1; fi; }

# ---------------------------------------------------------------- guard-rail statico
echo "--- controllo statico dei template ---"
for V in src/features/presenze/Registro.vue src/features/presenze/TorneoInternoModal.vue; do
  (cd "$FRONT" && node "$DIR/controllo_template.cjs" "$V") || {
    echo "  $V: il template usa identificatori che <script setup> non espone, la pagina sarebbe bianca"
    echo "  0 passati, 1 falliti (controllo template)"
    exit 1
  }
done

# ---------------------------------------------------------------- dati di prova
echo
echo "--- preparo l'utente di prova su DEV ---"
PREP=$(bash "$DIR/prepara_demo_tornei.sh" 2>&1)
echo "$PREP" | sed 's/^/  /'
PW=$(printf '%s' "$PREP" | sed -n 's/.*password_admin_demo=\(.*\)/\1/p' | tail -1)
if [ -z "$PW" ]; then
  echo "  gli utenti di prova non ci sono: mi fermo, perche' senza login le asserzioni non misurano niente"
  bash "$DIR/prepara_demo_tornei.sh" --pulisci >/dev/null
  echo "  0 passati, 1 falliti (prerequisiti)"
  exit 1
fi

rm -rf "$THOF_UI_OUT"; mkdir -p "$THOF_UI_OUT"

# ---------------------------------------------------------------- baseline del database
# La creazione del torneo scrive in CINQUE tabelle (tornei, tornei_categorie, liste_torneo,
# tornei_squadre, tornei_squadre_giocatori, tornei_gare): il confronto prima/dopo e' l'asserzione
# che il ripristino ha rimesso tutto a posto, e che il test non ha toccato altro
T_PRIMA=$(q "SELECT count(*) FROM tornei")
G_PRIMA=$(q "SELECT count(*) FROM tornei_gare")
S_PRIMA=$(q "SELECT count(*) FROM tornei_squadre")
SG_PRIMA=$(q "SELECT count(*) FROM tornei_squadre_giocatori")
L_PRIMA=$(q "SELECT count(*) FROM liste_torneo")
V_PRIMA=$(q "SELECT count(*) FROM valutazioni")
P_PRIMA=$(q "SELECT count(*) FROM persone")
R_PRIMA=$(q "SELECT count(*) FROM registro WHERE data='$DATA' AND categoria_id=$CAT")
echo
echo "  baseline: tornei=$T_PRIMA gare=$G_PRIMA squadre=$S_PRIMA sq_giocatori=$SG_PRIMA liste=$L_PRIMA valutazioni=$V_PRIMA persone=$P_PRIMA registro_oggi=$R_PRIMA"

# ---------------------------------------------------------------- semina delle presenze di oggi
echo
echo "--- semino il codice X su $N_SEMINATI persone della categoria $CAT (con ripristino) ---"
# Le righe che esistono GIA' oggi per le persone che sto per seminare: e' il file del ripristino
q "SELECT persona_id, coalesce(codice,'NULL') FROM registro
   WHERE data='$DATA' AND categoria_id=$CAT
     AND persona_id IN (SELECT id FROM persone WHERE categoria_id=$CAT ORDER BY id LIMIT $N_SEMINATI)" \
   > "$THOF_UI_OUT/presenze_preesistenti.txt"
N_PREE=$(wc -l < "$THOF_UI_OUT/presenze_preesistenti.txt" | tr -d ' ')
echo "  righe gia' presenti oggi per le persone scelte: $N_PREE"
q "INSERT INTO registro (societa_id, persona_id, data, codice, categoria_id)
   SELECT 1, p.id, '$DATA', 'X', $CAT
   FROM persone p WHERE p.categoria_id = $CAT
   ORDER BY p.id LIMIT $N_SEMINATI
   ON CONFLICT (persona_id, data, categoria_id) DO UPDATE SET codice = 'X'" >/dev/null
DOPO_SEMINA=$(q "SELECT count(*) FROM registro WHERE data='$DATA' AND categoria_id=$CAT AND codice='X'")
echo "  presenti oggi (codice X) dopo la semina: $DOPO_SEMINA"

ripristina() {
  # 1. le persone che avevano GIA' una riga oggi tornano al loro codice (anche NULL: era una
  #    presenza non segnata). 2. le persone seminate senza riga preesistente perdono la riga:
  #    sono le seminate con codice X che NON stanno nel file delle preesistenti
  while IFS='|' read -r pid cod; do
    [ -z "$pid" ] && continue
    if [ "$cod" = "NULL" ]; then
      q "UPDATE registro SET codice = NULL WHERE persona_id=$pid AND data='$DATA' AND categoria_id=$CAT" >/dev/null
    else
      q "UPDATE registro SET codice = '$cod' WHERE persona_id=$pid AND data='$DATA' AND categoria_id=$CAT" >/dev/null
    fi
  done < "$THOF_UI_OUT/presenze_preesistenti.txt"
  PREESISTENTI=$(awk -F'|' '{printf "%s,", $1}' "$THOF_UI_OUT/presenze_preesistenti.txt" | sed 's/,$//')
  if [ -n "$PREESISTENTI" ]; then
    q "DELETE FROM registro WHERE data='$DATA' AND categoria_id=$CAT AND codice='X'
       AND persona_id IN (SELECT id FROM persone WHERE categoria_id=$CAT ORDER BY id LIMIT $N_SEMINATI)
       AND persona_id NOT IN ($PREESISTENTI)" >/dev/null
  else
    q "DELETE FROM registro WHERE data='$DATA' AND categoria_id=$CAT AND codice='X'
       AND persona_id IN (SELECT id FROM persone WHERE categoria_id=$CAT ORDER BY id LIMIT $N_SEMINATI)" >/dev/null
  fi
}

# ---------------------------------------------------------------- il test browser
echo
echo "--- apro il registro con Chrome headless ---"
node "$DIR/ui_torneo_interno.cjs" "$PW" "demo_tornei" "$CAT"
RC_CJS=$?
[ "$RC_CJS" -ne 0 ] && RC=1

# ---------------------------------------------------------------- ripristino
echo
echo "--- ripristino le presenze e tolgo il torneo di prova ---"
TID=$(cat "$THOF_UI_OUT/torneo_creato.txt" 2>/dev/null | tr -d '[:space:]')
if [ -n "$TID" ]; then
  q "DELETE FROM liste_torneo_giocatori WHERE lista_id IN (SELECT id FROM liste_torneo WHERE torneo_id=$TID);
     DELETE FROM liste_torneo WHERE torneo_id=$TID;
     DELETE FROM tornei WHERE id=$TID;" >/dev/null
  echo "  torneo di prova $TID cancellato"
else
  echo "  nessun torneo creato dal test: niente da cancellare (il .cjs e' rosso sopra, guarda i FAIL)"
fi
ripristina
R_DOPO=$(q "SELECT count(*) FROM registro WHERE data='$DATA' AND categoria_id=$CAT")
ck "il registro di oggi e' tornato com'era" "$R_DOPO" "$R_PRIMA"

echo
echo "--- cosa dice il database di cio' che ho premuto ---"
ck "nessun torneo lasciato dal test" "$(q "SELECT count(*) FROM tornei")" "$T_PRIMA"
ck "nessuna gara lasciata" "$(q "SELECT count(*) FROM tornei_gare")" "$G_PRIMA"
ck "nessuna squadra interna lasciata" "$(q "SELECT count(*) FROM tornei_squadre")" "$S_PRIMA"
ck "nessun giocatore di squadra lasciato" "$(q "SELECT count(*) FROM tornei_squadre_giocatori")" "$SG_PRIMA"
ck "nessuna lista lasciata" "$(q "SELECT count(*) FROM liste_torneo")" "$L_PRIMA"
ck "le valutazioni non sono state toccate" "$(q "SELECT count(*) FROM valutazioni")" "$V_PRIMA"
ck "l'anagrafica non e' stata toccata" "$(q "SELECT count(*) FROM persone")" "$P_PRIMA"

echo
echo "--- ripulisco i dati di prova ---"
bash "$DIR/prepara_demo_tornei.sh" --pulisci >/dev/null
echo "  fatto"

if [ "$RC" -eq 0 ]; then
  echo
  echo "  wrapper: verde (torneo creato e cancellato, presenze ripristinate, database invariato)"
else
  echo
  echo "  wrapper: ROSSO (vedi i FAIL sopra)"
fi
exit $RC
