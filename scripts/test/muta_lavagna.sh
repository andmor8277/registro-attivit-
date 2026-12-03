#!/bin/bash
# Arnese per i NEGATIVE TEST del guard-rail della lavagna (scripts/test/ui_lavagna.cjs).
#
# Perche' esiste un file dedicato: due incidenti reali con i backup durante i negative test. Un
# `[ -f backup ] || cp` riuso' un pristino stantio e il "ripristino" sovrascrisse il lavoro; poi un
# backup rifatto da un file gia' mutato lo contamino'. Qui: il backup si fa SEMPRE da zero (mai `||`)
# e viene verificato in ENTRAMBI i versi prima di essere usato -- deve essere byte-a-byte uguale
# all'originale, deve contenere le funzioni che la mutazione tocca, e non deve contenere mutazioni.
#
# Due superfici, perche' il test ha due meta' che si sfidano in modo diverso:
#   PARTE A      legge il SORGENTE LOCALE  -> basta mutare il file qui, nessun deploy
#   PARTI B/C/D  girano contro DEV          -> la mutazione va dentro il container (docker cp del
#                                              file statico, NESSUN rebuild) e tolta dopo
#
# Uso:
#   bash scripts/test/muta_lavagna.sh stato
#   bash scripts/test/muta_lavagna.sh mutare loadelement ring          # solo Parte A
#   bash scripts/test/muta_lavagna.sh mutare loadelement ring --dev    # anche B/C/D
#   bash scripts/test/muta_lavagna.sh ripristino
set -u
# REPO derivato dalla posizione dello script: un arnese dei negative test che solo una postazione
# puo' lanciare e' un arnese che nessuno rilancera'
REPO="${THOF_REPO:-$(cd "$(dirname "$0")/../.." && pwd)}"
F="$REPO/frontend/public/lavagna-20250702.html"
A="$REPO/frontend/src/features/allenamenti/Allenamenti.vue"
BK=/tmp/opencode/lavagna.pristino
BKA=/tmp/opencode/Allenamenti.pristino
KV="$HOME/.ssh/id_ed25519_dev"; DEVI=192.168.178.133
SSH="ssh -i $KV -o ConnectTimeout=15 root@$DEVI"
DST=/usr/share/nginx/html/lavagna-20250702.html
BKC=/tmp/opencode/Allenamenti-chunk.pristino.js
h() { sha256sum "$1" | cut -c1-16; }
cont() { $SSH 'docker ps -qf name=frontend' 2>/dev/null | tr -d '\r'; }
hash_container() { local c; c=$(cont); [ -n "$c" ] && $SSH "docker exec $c sha256sum $DST" 2>/dev/null | cut -c1-16 | sed 's|.*/||'; }
# Il chunk COMPILATO di Allenamenti.vue. Serve perche' Allenamenti.vue e' un SFC: mutare il sorgente
# locale cambia cio' che legge la PARTE A (che quel file lo apre da disco) ma NON cio' che esegue il
# browser, che scarica il bundle da /usr/share/nginx/html/assets/. E' il motivo per cui il caso
# `whitelist` era verde: la mutazione non arrivava mai al browser. Il nome del file porta l'hash dei
# contenuti, quindi va SCOPERTO a ogni uso e mai scritto a mano (un rebuild lo cambia).
trova_chunk() {
  local c; c=$(cont); [ -n "$c" ] || return 1
  $SSH "docker exec $c sh -c \"grep -l 'wavy:' /usr/share/nginx/html/assets/*.js 2>/dev/null\"" 2>/dev/null | tr -d '\r' | head -1
}
chunk_hash() { local c; c=$(cont); [ -n "$c" ] && [ -n "${1:-}" ] && $SSH "docker exec $c sha256sum '$1'" 2>/dev/null | cut -c1-16 | sed 's|.*/||'; }

# ── backup SEMPRE da zero, verificato prima di toccare che cosa ──
fa_backup() {
  mkdir -p /tmp/opencode
  cp "$F" "$BK"; cp "$A" "$BKA"
  cmp -s "$F"  "$BK"  || { echo "  BLOCCATO: il backup della lavagna non coincide col sorgente"; exit 1; }
  cmp -s "$A"  "$BKA" || { echo "  BLOCCATO: il backup di Allenamenti.vue non coincide"; exit 1; }
  grep -q "function loadElement("  "$BK" || { echo "  BLOCCATO: il backup non contiene loadElement: non e' un pristino valido"; exit 1; }
  grep -q "function getElements("  "$BK" || { echo "  BLOCCATO: il backup non contiene getElements"; exit 1; }
  grep -q "var toolSections=\["    "$BK" || { echo "  BLOCCATO: il backup non contiene la palette"; exit 1; }
  grep -q "function drawElementsCanvas(" "$BKA" || { echo "  BLOCCATO: il backup di Allenamenti.vue non contiene drawElementsCanvas"; exit 1; }
  if grep -q "__MUTATO__" "$BK" "$BKA"; then echo "  BLOCCATO: il backup contiene una mutazione: non usarlo per ripristinare"; exit 1; fi
  # il chunk si backuppa DENTRO->FUORI e la coincidenza si verifica DENTRO: se il backup non fosse
  # byte-a-byte il file che c'e' nel container, il "ripristino" scriverebbe li' un file diverso da
  # quello che ho mutato, e la cosa non si vedrebbe piu'
  CH=$(trova_chunk || true)
  if [ -n "$CH" ]; then
    local c; c=$(cont)
    $SSH "docker exec $c cat '$CH'" > "$BKC" || { echo "  BLOCCATO: non riesco a leggere il chunk dal container"; exit 1; }
    [ -s "$BKC" ] || { echo "  BLOCCATO: il backup del chunk e' vuoto"; exit 1; }
    grep -q "__MUTATO__" "$BKC" && { echo "  BLOCCATO: il chunk contiene gia' una mutazione: non e' un pristino"; exit 1; }
    local cd; cd=$(chunk_hash "$CH")
    [ "$cd" = "$(h "$BKC")" ] || { echo "  BLOCCATO: il chunk backuppato ($(h "$BKC")) non coincide con quello nel container ($cd)"; exit 1; }
    echo "  chunk   : $CH  $(h "$BKC")  (verificato dentro il container)"
  else
    echo "  chunk   : nessuno trovato (i casi che colpiscono il bundle si bloccheranno da soli)"
  fi
  echo "  backup verificato: lavagna $(h "$BK")  allenamenti $(h "$BKA")"
}

ripristina() {
  [ -f "$BK" ] || { echo "  nessun backup: non ripristino niente"; exit 1; }
  grep -q "__MUTATO__" "$BK" && { echo "  BLOCCATO: il backup e' contaminato"; exit 1; }
  cp "$BK" "$F"
  [ "$(h "$F")" = "$(h "$BK")" ] || { echo "  BLOCCATO: sorgente non ripristinato (hash diversi)"; exit 1; }
  if [ -f "$BKA" ]; then
    cp "$BKA" "$A"
    [ "$(h "$A")" = "$(h "$BKA")" ] || { echo "  BLOCCATO: Allenamenti.vue non ripristinato"; exit 1; }
  fi
  echo "  sorgente locale : $(h "$F")  ripristinato"
  local c; c=$(cont)
  if [ -n "$c" ]; then
    # si rispedisce il PRISTINO nel container e si rilegge l'hash DA DENTRO: fidarsi del cp sarebbe
    # lo stesso errore di chi dichiara un deploy riuscito senza guardare l'immagine
    cat "$BK" | $SSH "cat > /tmp/_lavagna_pristino.html"
    $SSH "docker cp /tmp/_lavagna_pristino.html $c:$DST"
    local dentro; dentro=$(hash_container)
    if [ "$dentro" = "$(h "$BK")" ]; then echo "  nel container   : $dentro  = pristino"
    else echo "  BLOCCATO: nel container c'e' $dentro, il pristino e' $(h "$BK")"; exit 1; fi
    # il chunk va rimesso solo se era stato backuppato (c'era) e se ora DENTRO non e' piu' il pristino:
    # riscriverlo quando e' gia' a posto cancellerebbe l'effetto di un eventuale build nel frattempo
    if [ -f "$BKC" ]; then
      local ch2; ch2=$(trova_chunk || true)
      if [ -n "$ch2" ]; then
        local d2; d2=$(chunk_hash "$ch2")
        if [ "$d2" = "$(h "$BKC")" ]; then
          echo "  chunk           : $d2  gia' pristino, non lo tocco"
        else
          cat "$BKC" | $SSH "cat > /tmp/_Allenamenti_pristino.js"
          $SSH "docker cp /tmp/_Allenamenti_pristino.js $c:$ch2"
          local d3; d3=$(chunk_hash "$ch2")
          if [ "$d3" = "$(h "$BKC")" ]; then echo "  chunk           : $d3  ripristinato (era $d2)"
          else echo "  BLOCCATO: chunk non ripristinato (dentro $d3, pristino $(h "$BKC"))"; exit 1; fi
        fi
      fi
    fi
  fi
}

case "${1:-stato}" in
  stato)
    echo "  sorgente locale : $(h "$F")"
    echo "  Allenamenti.vue : $(h "$A")"
    echo "  backup lavagna  : $([ -f "$BK" ] && h "$BK" || echo 'nessuno')"
    echo "  nel container   : $(hash_container || echo 'n/d')"
    ;;
  ripristino) ripristina ;;

  mutare)
    MODO="${2:-}"; TIPO="${3:-ring}"; DEV="${4:-}"
    # I tre modi sul vetro (jolly-vuoto, rombo, jolly-numero) non hanno un TIPO da colpire. Senza questo
    # spostamento, `mutare rombo --dev` metteva `--dev` in TIPO e lasciava DEV **vuoto**: la mutazione
    # restava sul disco, il browser eseguiva il pristino e tutti e tre i giri hanno detto "MANCATO ROSSO"
    # (misurato 25/11/2026). Il contratto degli altri e' `mutare <modo> <tipo> [--dev]`
    if [ "${TIPO#--}" != "$TIPO" ]; then DEV="$TIPO"; TIPO="ring"; fi
    case "$MODO" in loadelement|getelements|pdf|etichetta|whitelist|jolly-vuoto|rombo|jolly-numero|legacy-identita|legacy-forma|penna-tensione|penna-carico|penna-cap|testo-non-applicato|testo-senza-gesto|testo-tap-non-bloccato|sconosciuto-perso|sconosciuto-non-azzerato|pulisci-non-svuota|badge-muto|badge-sempre-acceso) ;; *) echo "modi: loadelement|getelements|pdf|etichetta|whitelist|jolly-vuoto|rombo|jolly-numero|legacy-identita|legacy-forma|penna-tensione|penna-carico|penna-cap|testo-non-applicato|testo-senza-gesto|testo-tap-non-bloccato|sconosciuto-perso|sconosciuto-non-azzerato|pulisci-non-svuota|badge-muto|badge-sempre-acceso"; exit 2 ;; esac
    fa_backup
    ORIG=$(h "$F"); ORIG_A=$(h "$A")
    MODO="$MODO" TIPO="$TIPO" F="$F" A="$A" python3 <<'PY'
import os, re, sys
modo, tipo = os.environ['MODO'], os.environ['TIPO']
f, a = os.environ['F'], os.environ['A']

def scrivi(path, s):
    open(path, 'w', encoding='utf-8').write(s)

if modo == 'loadelement':
    # si toglie il RAMO, non la funzione: e' il difetto reale (tipo nella palette, dimenticato in
    # loadElement -> l'elemento sparisce alla riapertura IN SILENZIO, perche' doLoadElements fa
    # `if(newEl) add(newEl)` e il console.error scatta solo sulle eccezioni)
    s = open(f, encoding='utf-8').read()
    m = re.search(r"else if\(el\.tipo==='" + tipo + r"'\)\{.*?\n    \}", s, re.S)
    if not m: print(f"  BLOCCATO: nessun ramo loadElement per '{tipo}': la mutazione non partirebbe"); sys.exit(3)
    scrivi(f, s[:m.start()] + "/*__MUTATO__: ramo loadElement di " + tipo + " rimosso__*/" + s[m.end():])
    print(f"  mutato loadElement: ramo di '{tipo}' tolto")

elif modo == 'getelements':
    # ATTESO: `else if(tipo==='cone'){` compare DUE volte anche dentro il solo getElements, e non e'
    # un doppione: la prima catena (righe ~365-390) decide COME LEGGERE IL COLORE dal nodo Konva, la
    # seconda (~394 in poi) decide la GEOMETRIA (size/w/h/x1..y2). Sono le due catene che "si rompono
    # a ogni modifica": se ne aggiorna una e non l'altra l'oggetto nasce senza colore o senza misura.
    # Si opera SOLO dentro il corpo di getElements (fuori, `else if(tipo==='ring'){` compare altre
    # volte) e si rinominano TUTTI i rami del tipo: chiedere "esattamente 1" bloccava il caso.
    # DA SAPERE, perche' cambia cosa puo' dimostrare questo caso: rinominare questi rami NON cambia il
    # `tipo` serializzato, che alla riga 393 viene preso da child.getAttr('dataElement'). Quindi
    # l'asserzione "nessun tipo si perde nel salvataggio" NON puo' diventare rossa qui, e il negative
    # test infatti la mette fra quelle che DEVONO restare verdi. Per il tipo che sparisce c'e' il caso
    # `whitelist`, che colpisce la lista bianca del payload.
    s = open(f, encoding='utf-8').read()
    i0 = s.index('function getElements(')
    i1 = s.index('\n  function ', i0 + 10)
    corpo = s[i0:i1]
    vecchio = "else if(tipo==='" + tipo + "'){"
    n = corpo.count(vecchio)
    if n < 1: print(f"  BLOCCATO: nessun ramo getElements per '{tipo}': la mutazione non partirebbe"); sys.exit(3)
    scrivi(f, s[:i0] + corpo.replace(vecchio, "else if(tipo==='__MUTATO_" + tipo + "__'){") + s[i1:])
    print(f"  mutato getElements: {n} rami (colore e/o geometria) di '{tipo}' non piu' riconosciuti")

elif modo == 'pdf':
    s = open(a, encoding='utf-8').read()
    n = len(re.findall(r"tipo === '" + tipo + "'", s))
    if n == 0: print(f"  BLOCCATO: drawElementsCanvas non tratta '{tipo}'"); sys.exit(3)
    scrivi(a, re.sub(r"tipo === '" + tipo + "'", "tipo === '__MUTATO_" + tipo + "__'", s))
    print(f"  mutato pdf: {n} rami di '{tipo}' rinominati in drawElementsCanvas")

elif modo == 'whitelist':
    # LA LISTA BIANCA DEL PAYLOAD (Allenamenti.vue, dentro saveDataToServer): `elementi` e' costruita
    # elencando a mano 19 nomi di campo. Un nome rinominato o dimenticato non da' nessun errore --
    # l'elemento parte e quel campo non c'e', e il CONTEGGIO degli elementi resta giusto, quindi le
    # asserzioni "nessun tipo si perde" non lo vedono. E' il difetto che AGENTS.md chiama "un campo
    # nuovo viene perso in silenzio". Qui `tipo` e' il NOMEDICAMPO da far sparire (es. size).
    # Si opera SOLO dentro il corpo di saveDataToServer: `size: el.size ?? null,` esiste identico
    # anche in loadEsercizi, selezionaDaCatalogo e confirmSaveSelectedToCatalogo, e mutare uno di
    # quelli sarebbe un'altra mutazione con un altro nome.
    s = open(a, encoding='utf-8').read()
    i0 = s.index('function saveDataToServer(')
    mm = re.search(r"\n(?:async )?function ", s[i0 + 10:])
    if not mm: print("  BLOCCATO: non trovo la fine di saveDataToServer"); sys.exit(3)
    i1 = i0 + 10 + mm.start()
    corpo = s[i0:i1]
    pat = r"(\n\s*)" + tipo + r":(\s*el\." + tipo + r"\s*\?\?)"
    n = len(re.findall(pat, corpo))
    if n != 1: print(f"  BLOCCATO: {n} occorrenze di '{tipo}:' nel payload di salvataggio (atteso 1)"); sys.exit(3)
    nuovo = re.sub(pat, lambda m: m.group(1) + "__MUTATO_" + tipo + ":" + m.group(2), corpo, count=1)
    if nuovo == corpo: print("  BLOCCATO: la sostituzione non e' avvenuta"); sys.exit(3)
    scrivi(a, s[:i0] + nuovo + s[i1:])
    print(f"  mutata lista bianca: il campo '{tipo}' non viene piu' messo nel payload di salvataggio")

elif modo == 'etichetta':
    s = open(f, encoding='utf-8').read()
    vecchio = "{type:'" + tipo + "',label:'"
    if s.count(vecchio) != 1: print(f"  BLOCCATO: pattern etichetta per '{tipo}' non univoco"); sys.exit(3)
    scrivi(f, s.replace(vecchio, "{type:'" + tipo + "',label:'XX"))
    print(f"  mutata etichetta: '{tipo}' ora ha un titolo che a schermo non esiste")

elif modo == 'jolly-vuoto':
    # IL DIFETTO SEGNALATO DAL TITOLARE (25/11/2026): «deve avere il colore anche all'interno, adesso e'
    # vuoto». Riporta Jolly e Portiere a NON essere riempiti -- lo stato di prima. Se le asserzioni nuove
    # della PARTE C2 non diventano rosse QUI, non stavano misurando niente
    s = open(f, encoding='utf-8').read()
    vecchio = "isFilled=type==='player-bib'||type==='player-jolly'||type==='gk'"
    if s.count(vecchio) != 1: print(f"  BLOCCATO: {s.count(vecchio)} occorrenze del criterio di riempimento (atteso 1)"); sys.exit(3)
    nuovo = "isFilled=type==='player-bib'||type==='__MUTATO_player-jolly__'||type==='__MUTATO_gk__'"
    if nuovo == s: print("  BLOCCATO: la sostituzione non e' avvenuta"); sys.exit(3)
    scrivi(f, s.replace(vecchio, nuovo))
    print("  mutato riempimento: Jolly e Portiere tornano VUOTI dentro (come stavano prima)")

elif modo == 'rombo':
    # il Jolly torna QUADRATO: `rotation:45` su un RegularPolygon a 4 lati, che in Konva ha gia' un
    # vertice in alto. E' il caso in cui campo e miniatura raccontano due oggetti diversi (l'icona della
    # palette e la miniatura lo disegnano a rombo)
    s = open(f, encoding='utf-8').read()
    vecchio = "if(isDiamond){g.add(new Konva.RegularPolygon({sides:4,radius:r,stroke:currentColor"
    if s.count(vecchio) != 1: print(f"  BLOCCATO: {s.count(vecchio)} occorrenze del rombo (atteso 1)"); sys.exit(3)
    scrivi(f, s.replace(vecchio, vecchio.replace("radius:r,stroke", "radius:r,rotation:45,stroke")))
    print("  mutata forma: il Jolly torna un quadrato (rotation:45 rimesso)")

elif modo == 'jolly-numero':
    # il Jolly torna a mostrare il NUMERO progressivo invece della lettera J: e' quello che il titolare
    # non vuole («invece dei numeri solo la scritta J, uguale per tutti i Jolly che metto»)
    s = open(f, encoding='utf-8').read()
    vecchio = "text:isGK?'P':'J'"
    if s.count(vecchio) != 1: print(f"  BLOCCATO: {s.count(vecchio)} occorrenze della lettera (atteso 1)"); sys.exit(3)
    scrivi(f, s.replace(vecchio, "text:isGK?'P':String(num)"))
    print("  mutata lettera: il Jolly ridipinge il numero progressivo al posto della J")

elif modo == 'legacy-identita':
    # la mappa legacy resta intatta (quindi la misura STATICA continua a dire 0 buchi) ma la funzione che
    # la consulta diventa l'identita': i 132 elementi tornano invisibili IN SILENZIO. E' il giro che
    # dimostra che le asserzioni 3b del browser vedono una cosa che nessun controllo sul sorgente vede
    s = open(f, encoding='utf-8').read()
    vecchio = "function tipoDisegno(t){return Object.prototype.hasOwnProperty.call(legacyTipi,t)?legacyTipi[t]:t}"
    if s.count(vecchio) != 1: print(f"  BLOCCATO: {s.count(vecchio)} occorrenze di tipoDisegno (atteso 1)"); sys.exit(3)
    scrivi(f, s.replace(vecchio, "function tipoDisegno(t){return t}"))
    print("  mutata normalizzazione: tipoDisegno e' l'identita', i tipi legacy non trovano piu' nessun ramo")

elif modo == 'legacy-forma':
    # la mappa c'e' e l'elemento si dipinge, ma come un OGGETTO DIVERSO (player-red diventa un pallone):
    # "non spariscono" resta verde, rossa solo l'asserzione sulla forma. E' il discriminatorio che serve
    # a non accettare un verde dato dal semplice conteggio
    s = open(f, encoding='utf-8').read()
    vecchio = "'player-red':'player'"
    if s.count(vecchio) != 1: print(f"  BLOCCATO: {s.count(vecchio)} occorrenze della mappa (atteso 1)"); sys.exit(3)
    scrivi(f, s.replace(vecchio, "'player-red':'ball'"))
    print("  mutata la mappa: player-red viene disegnato come un pallone invece che come un giocatore")

elif modo == 'penna-tensione':
    # LA PENNA (3/12/2026). Il tratto nasce da `createFreeEl` senza la curva che lo addolcisce: i punti
    # sono gli stessi, la serializzazione e' identica, a schermo diventa una poligonale spezzata. Rossa
    # SOLO l'asserzione sulla tensione alla nascita -- e deve restare VERDE quella sulla tensione dopo la
    # riapertura, perche' `loadElement` la rimette: sono due pezzi di codice diversi e le due asserzioni
    # non sono una copia dell'altra (e' il senso del giro gemello `penna-carico`)
    s = open(f, encoding='utf-8').read()
    i0 = s.index('function createFreeEl(pts){')
    i1 = s.index('\n  }', i0)
    corpo = s[i0:i1]
    if corpo.count(',tension:FREE_TENSIONE') != 1:
        print(f"  BLOCCATO: {corpo.count(',tension:FREE_TENSIONE')} tensioni in createFreeEl (atteso 1)"); sys.exit(3)
    scrivi(f, s[:i0] + corpo.replace(',tension:FREE_TENSIONE', ',tension:0') + s[i1:])
    print("  mutata la penna: il tratto nasce SPEZZATO (tension 0), la serializzazione non cambia")

elif modo == 'penna-carico':
    # il ramo di `loadElement` che rimette tensione, spessore e capi arrotondati sul tratto CARICATO.
    # Togliendolo il tratto resta giusto in tutto cio' che viene serializzato (punti, colore, tipo: le
    # asserzioni sul salvataggio e sulla riapertura restano verdi) ma a schermo torna una linea sottile
    # e spezzata. E' la meta' che il giro `penna-tensione` non puo' vedere
    s = open(f, encoding='utf-8').read()
    vecchio = "if(el.tipo==='free'){\n        line.strokeWidth(FREE_W);line.tension(FREE_TENSIONE);"
    if s.count(vecchio) != 1: print(f"  BLOCCATO: {s.count(vecchio)} occorrenze del ramo free di loadElement (atteso 1)"); sys.exit(3)
    scrivi(f, s.replace(vecchio, "if(el.tipo==='__MUTATO_free__'){\n        line.strokeWidth(FREE_W);line.tension(FREE_TENSIONE);"))
    print("  mutato il carico: il tratto ridipinto da loadElement perde curva, spessore e capi arrotondati")

elif modo == 'penna-cap':
    # IL DIFETTO CHE HO SCRITTO IO (3/12/2026). Il tratto nasceva con `strokeLineCap:'round'`: in Konva
    # 9.3.22 quel nome NON ESISTE (zero occorrenze nel build servito; l'accessore e' `lineCap` e il
    # contesto legge `attrs.lineCap` in `_applyLineCap`), quindi l'attributo non viene mai letto e il
    # tratto esce SQUADRATO mentre il codice racconta "round". Il costruttore non da' nessun errore, la
    # serializzazione non cambia (il cap non finisce nel JSONB) e nessun confronto campo-per-campo lo
    # vede: esiste solo l'asserzione sul nodo Konva. Rossa la nascita, VERDE la riapertura perche'
    # `loadElement` lo rimette esplicitamente -- e' la coppia che prova che le due non sono copie
    s = open(f, encoding='utf-8').read()
    i0 = s.index('function createFreeEl(pts){')
    i1 = s.index('\n  }', i0)
    corpo = s[i0:i1]
    ANCOR = "lineCap:'round',lineJoin:'round'"
    if corpo.count(ANCOR) != 1:
        print(f"  BLOCCATO: {corpo.count(ANCOR)} occorrenze del lineCap in createFreeEl (atteso 1)"); sys.exit(3)
    scrivi(f, s[:i0] + corpo.replace(ANCOR, "lineCap:'butt',lineJoin:'miter'") + s[i1:])
    print("  mutata la penna: il tratto nasce SQUADRATO (lineCap butt), nessuna serializzazione cambia")

elif modo == 'testo-non-applicato':
    # IL DIFETTO SEGNALATO DAL TITOLARE (3/12/2026): «lo strumento Testo non permette di modificare il
    # testo all'interno». Qui il cursore IN CAMPO si apre e si puo' digitare, ma la conferma viene buttata
    # via: a schermo resta 'Testo' e nel JSONB pure. E' la forma esatta del reclamo, congelata come
    # manomissione, ed e' la ragione per cui esiste la PARTE C4. Rosse le asserzioni che LEGGONO IL TESTO,
    # VERDE l'apertura del cursore (apriEditorTesto e' un pezzo di codice diverso)
    s = open(f, encoding='utf-8').read()
    vecchio = "function applicaTesto(nodo,testo){\n    nodo.text(testo);"
    if s.count(vecchio) != 1: print(f"  BLOCCATO: {s.count(vecchio)} occorrenze di applicaTesto (atteso 1)"); sys.exit(3)
    scrivi(f, s.replace(vecchio, "function applicaTesto(nodo,testo){\n    // MUTATO: quello che il mister digita viene buttato via"))
    print("  mutato il testo: il cursore si apre e si digita, ma la conferma non arriva al nodo")

elif modo == 'testo-senza-gesto':
    # l'altro mezzo: il nodo creato dalla palette non aggancia il doppio tap. `loadElement` lo aggancia
    # ancora, quindi il testo SALVATO resta modificabile e solo quello NUOVO non lo e' -- il tipo di
    # meta' che si rompe quando la guardia viene messa in un punto e non nell'altro
    s = open(f, encoding='utf-8').read()
    vecchio = "abilitaEditTesto(t);return t}"
    if s.count(vecchio) != 1: print(f"  BLOCCATO: {s.count(vecchio)} occorrenze dell'aggancio in createTextEl (atteso 1)"); sys.exit(3)
    scrivi(f, s.replace(vecchio, "return t}"))
    print("  mutato il gesto: il testo appena creato non ha il doppio tap, quello caricato si'")

elif modo == 'testo-tap-non-bloccato':
    # LA CORSA fra il blur dell'editor e i mousedown di Konva: tolta la guardia, la STESSA pressione che
    # spegne il cursore piazza anche un secondo oggetto. E' il difetto che il prompt NON poteva avere (il
    # dialog bloccava il resto della pagina da solo), ed e' il prezzo della scrittura in campo: per questo
    # il giro esiste, e deve essere l'unico rosso
    s = open(f, encoding='utf-8').read()
    vecchio = "    if(editorAperto())return;\n    if(Date.now()<ignoraPointerFino)return;"
    if s.count(vecchio) != 1: print(f"  BLOCCATO: {s.count(vecchio)} occorrenze della guardia in startDraw (atteso 1)"); sys.exit(3)
    scrivi(f, s.replace(vecchio, "    // MUTATO: guardia sul tap che chiude l'editor, tolta"))
    print("  mutata la corsa: il tap che chiude l'editor piazza anche un oggetto")

# ── GLI ELEMENTI CHE LA LAVAGNA NON SA DIPINGERE (3/12/2026) ──
# 46 elementi su PROD hanno un tipo che nessun ramo sa disegnare. La toppa li conserva nel payload e
# li dichiara con un avviso sulla card. Sono TRE pezzi di codice distinti, e un giro solo non li
# distinguerebbe: il registro nella lavagna, il suo azzeramento a ogni carico, e l'avviso nella pagina
elif modo == 'sconosciuto-perso':
    # ESATTAMENTE il codice di ieri: `if(newEl) add(newEl)` e chi non ha un ramo viene buttato via in
    # silenzio. Se questo giro non diventa rosso, le asserzioni "resta nel payload" / "arriva a terra"
    # non hanno mai visto il difetto che devono impedire
    s = open(f, encoding='utf-8').read()
    vecchio = "if(newEl)elementLayer.add(newEl);\n          else serbaSconosciuto(el);"
    if s.count(vecchio) != 1: print(f"  BLOCCATO: {s.count(vecchio)} occorrenze del ramo di carico (atteso 1): la mutazione non partirebbe"); sys.exit(3)
    scrivi(f, s.replace(vecchio, "if(newEl)elementLayer.add(newEl); /* MUTATO: chi non ha un ramo viene buttato via */"))
    print("  mutato doLoadElements: l'elemento senza ramo non viene piu' serbato (il codice di ieri)")

elif modo == 'sconosciuto-non-azzerato':
    # il carico non riparte da zero: cio' che non sapevamo dipingere L'ULTIMA volta resta agganciato.
    # Discrimina le due asserzioni sul "carica un set senza" e sul "si spegne", che l'altro giro non tocca
    s = open(f, encoding='utf-8').read()
    vecchio = "sconosciuti=[];\n    canvasLoadedAt=Date.now();"
    if s.count(vecchio) != 1: print(f"  BLOCCATO: {s.count(vecchio)} occorrenze dell'azzeramento in doLoadElements (atteso 1)"); sys.exit(3)
    scrivi(f, s.replace(vecchio, "// MUTATO: azzera solo il layer, il registro degli invisibili resta\n    canvasLoadedAt=Date.now();"))
    print("  mutato doLoadElements: il registro degli elementi invisibili non si azzera al carico")

elif modo == 'pulisci-non-svuota':
    # "Cancellare tutto" lascia i tipi invisibili nel registro: il mister vede una lavagna bianca e il
    # badge resta acceso sopra un campo vuoto, e al prossimo salvataggio quelli tornano nel JSONB
    s = open(f, encoding='utf-8').read()
    vecchio = "transformer.nodes([]);sconosciuti=[];elementLayer.batchDraw()"
    if s.count(vecchio) != 1: print(f"  BLOCCATO: {s.count(vecchio)} occorrenze del Pulisci (atteso 1)"); sys.exit(3)
    # ATENZIONE al commento: qui serve un commento A BLOCCO, non `//`. La riga 1488 continua dopo
    # `elementLayer.batchDraw()` con `;canvasModifiedAt=Date.now();sendElements()}`, e un `//` appeso
    # alla fine INGOIA il resto della riga: la lavagna non dichiara piu' nulla, la pagina si spegne e
    # il giro diventa rosso per il motivo SBAGLIATO (misurato al primo run: 40 rossi, "pulsanti 0",
    # "nessuna risposta: il contratto postMessage non funziona"). Sotto c'e' una guardia che blocca
    # questa classe di mutazioni prima di spendere Chrome
    scrivi(f, s.replace(vecchio, "transformer.nodes([]);elementLayer.batchDraw() /* MUTATO: il registro degli invisibili sopravvive al Pulisci */"))
    print("  mutato Pulisci: gli elementi invisibili gli sopravvivono")

elif modo in ('badge-muto', 'badge-sempre-acceso'):
    # L'avviso sta nella PAGINA, non nella lavagna: e' un secondo pezzo di codice, e i due versi si
    # escludono a vicenda. `badge-muto` conserva gli elementi (la lavagna fa il suo lavoro) ma non lo
    # dice a schermo -- il "plausibile e falso" di questa toppa. `badge-sempre-acceso` e' l'opposto:
    # un avviso sempre acceso e' verde per costruzione, e senza questo giro nessuno se ne accorgerebbe
    a_s = open(a, encoding='utf-8').read()
    vecchio = "if (!lista.length) return ''"
    if a_s.count(vecchio) != 1: print(f"  BLOCCATO: {a_s.count(vecchio)} occorrenze della guardia dell'avviso in Allenamenti.vue (atteso 1)"); sys.exit(3)
    nuovo = ("if (true) return ''" if modo == 'badge-muto'
             else "if (true) return '\u26a0 1 elemento che la lavagna non sa dipingere: tipo-che-non-esiste. Restano salvati, ma non si vedono e non escono nel PDF.'")
    scrivi(a, a_s.replace(vecchio, nuovo))
    print(f"  mutato avviso nella card: {'non si vede MAI (la conservazione resta intatta)' if modo == 'badge-muto' else 'sempre acceso, anche con il campo pulito'}")
PY
    [ $? -ne 0 ] && exit 3
    [ "$(h "$F")" != "$ORIG" ] || [ "$(h "$A")" != "$ORIG_A" ] || {
      echo "  BLOCCATO: nessun file e' cambiato: la mutazione non e' partita. Un eventuale verde sarebbe un falso verde"; exit 1; }
    echo "  lavagna   : $ORIG -> $(h "$F")"
    echo "  allenam.  : $ORIG_A -> $(h "$A")"
    # ── GUARDIA SULLA MUTAZIONE STESSA, prima di spendere Chrome ────────────────────────────────
    # Una mutazione puo' sbagliare SENZA dirlo e il giro diventa rosso per il motivo SBAGLIATO, cioe'
    # non misura piu' niente. Misurato il 3/12/2026 con `pulisci-non-svuota`: un commento `//` appeso
    # alla fine della riga 1488 si e' mangiato `;canvasModifiedAt=Date.now();sendElements()}`, la
    # lavagna non ha piu' dichiarato nulla e il run e' affogato in 40 rossi fuori fuoco ("pulsanti
    # trovati: 0", "nessuna risposta: il contratto postMessage non funziona"). Il controllo e' uno
    # solo, `node --check` sul JS ESTRAPOLATO, e costa un secondo senza browser.
    #
    # Cosa NON fa questa guardia, e perche' non la si rimetta a fare: la prima versione confrontava
    # anche il CONTEGGIO delle parentesi fra pristino e mutato. Era inutile e rumorosa insieme. Inutile
    # perche' il `//` non CANCELLA niente: il `}` resta li', come carattere, solo commentato -- quindi
    # nessun contatore lo vede, e chi gridava lo faceva per il motivo sbagliato (i giri che tolgono
    # `sconosciuti=[];` fanno sparire due quadre INSIEME, e quelli bloccava). Regola: un controllo che
    # non si muove davanti al difetto che dichiara di vedere non e' un controllo, e se oltre a dormire
    # ogni tanto grida e' rumore -- e il rumore e' il posto dove un buco vero si nasconde
    rm -f /tmp/opencode/_lavagna_da_controllare.js
    python3 - "$BK" "$F" <<'PY'
import re, sys
pristino, mutato = sys.argv[1], sys.argv[2]
p = open(pristino, encoding='utf-8').read()
m = open(mutato, encoding='utf-8').read()
if p == m:
    sys.exit(0)          # la lavagna non e' toccata da questa mutazione: niente da controllare
corpi = '\n;\n'.join(re.findall(r"<script(?![^>]*\bsrc=)[^>]*>(.*?)</script>", m, re.S))
# Guardia sull'estrazione: `node --check` su un file vuoto o mezzo e' un verde per assenza, che e' il
# modo peggiore di fallire (stessa ragione di `codice_puro()` in misura_serializzazioni_lavagna.py)
assert len(corpi) > 0.5 * len(m), (
    f'estratti solo {len(corpi)} byte di JS su {len(m)} del file: un <script> non chiuso o un apice fuori '
    'da una stringa hanno tagliato l\'estrazione. Il node --check sarebbe verde senza guardare niente')
open('/tmp/opencode/_lavagna_da_controllare.js', 'w', encoding='utf-8').write(corpi)
print(f"  JS estratto per il controllo: {len(corpi)} byte su {len(m)} del file")
PY
    [ $? -eq 0 ] || exit 3
    if [ -f /tmp/opencode/_lavagna_da_controllare.js ]; then
      node --check /tmp/opencode/_lavagna_da_controllare.js || {
        echo "  BLOCCATO: il JS della lavagna MUTATA non compila (estrapolato dai <script> inline): la pagina";
        echo "     non si aprirebbe nemmeno, e i rossi del giro sarebbero dell'arnese, non del prodotto.";
        echo "     quasi sempre e' un commento \`//\` appeso a una riga minificata: usare un commento a blocco"; exit 3; }
      echo "  il JS mutato compila (node --check)"
    fi
    if [ "$DEV" = "--dev" ]; then
      local_c=$(cont); [ -n "$local_c" ] || { echo "  BLOCCATO: nessun container frontend su DEV"; exit 1; }
      cat "$F" | $SSH "cat > /tmp/_lavagna_mutato.html"
      $SSH "docker cp /tmp/_lavagna_mutato.html $local_c:$DST"
      # Non basta stamparla, la coincidenza: va ASSERTA. Il 25/11/2026 i tre giri sul vetro sono rimasti
      # verdi 162/0 perche' la mutazione non era mai arrivata nel container -- e questo riga la stampava e
      # basta, dicendo "deve essere il nuovo X" senza confrontare. Un verde del browser su un file che il
      # browser non ha mai eseguito non e' un verdetto
      NUOVA=$(h "$F"); DENTRO=$(hash_container)
      [ "$DENTRO" = "$NUOVA" ] || { echo "  BLOCCATO: la mutazione non e' nel file SERVITO (container=$DENTRO, file=$NUOVA): il browser eseguirebbe il pristino"; exit 3; }
      echo "  container   : $DENTRO  = il nuovo $NUOVA  (verificato nei byte del container)"
      if [ "$MODO" = "whitelist" ]; then
        # Qui sta la ragione di tutto il ramo: mutare Allenamenti.vue sul disco cambia cio' che legge
        # la PARTE A (quel file la' lo apre da disco) ma NON cio' che esegue il browser, che scarica
        # il bundle compilato. Senza questo passo il caso `whitelist` era VERDE PER MOTIVO SBAGLIATO:
        # il browser salvava tutti i campi perche' stava eseguendo il codice pristino.
        [ -n "${CH:-}" ] || CH=$(trova_chunk || true)
        [ -n "$CH" ] || { echo "  BLOCCATO: non trovo il chunk di Allenamenti nel container"; exit 1; }
        [ -f "$BKC" ] || { echo "  BLOCCATO: nessun backup del chunk: non muto un file che non posso ripristinare"; exit 1; }
        python3 - "$BKC" /tmp/opencode/_Allenamenti_mutato.js "$TIPO" <<'PY'
import re, sys
src, dst, campo = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(src, encoding='utf-8').read()
# lo shape della lista bianca, minificato: size:t.size??null
pat = re.compile(r"(?<![\w$])" + re.escape(campo) + r":([\w$]+)\." + re.escape(campo) + r"\s*\?\?\s*null")
nuovo, n = pat.subn(lambda m: "__MUTATO_" + campo + ":" + m.group(1) + "." + m.group(1) + "??null", s)
if n < 1:
    print(f"  BLOCCATO: nessuna occorrenza di '{campo}:VAR.{campo}??null' nel chunk: la mutazione non partirebbe")
    sys.exit(3)
open(dst, 'w', encoding='utf-8').write(nuovo)
print(f"  chunk mutato: {n} occorrenze del campo '{campo}' tolte dai payload (salvataggio e catalogo)")
PY
        [ $? -eq 0 ] || { echo "  BLOCCATO: la mutazione del chunk non e' partita"; exit 3; }
        cat /tmp/opencode/_Allenamenti_mutato.js | $SSH "cat > /tmp/_Allenamenti_mutato.js"
        $SSH "docker cp /tmp/_Allenamenti_mutato.js $local_c:$CH"
        echo "  chunk       : $(chunk_hash "$CH")  (pristino $(h "$BKC"): devono essere DIVERSI)"
        [ "$(chunk_hash "$CH")" != "$(h "$BKC")" ] || { echo "  BLOCCATO: il chunk nel container e' ancora il pristino"; exit 1; }
      elif [ "$MODO" = "badge-muto" ] || [ "$MODO" = "badge-sempre-acceso" ]; then
        # Stessa ragione del ramo `whitelist`, stessa classe di falso verde: l'avviso sta in
        # Allenamenti.vue, che il browser NON legge -- esegue il chunk compilato. Mutare solo il .vue
        # darebbe un giro verde perche' il browser sta eseguendo il codice pristino
        [ -n "${CH:-}" ] || CH=$(trova_chunk || true)
        [ -n "$CH" ] || { echo "  BLOCCATO: non trovo il chunk di Allenamenti nel container"; exit 1; }
        [ -f "$BKC" ] || { echo "  BLOCCATO: nessun backup del chunk: non muto un file che non posso ripristinare"; exit 1; }
        MODO_BADGE="$MODO" python3 - "$BKC" /tmp/opencode/_Allenamenti_badge.js <<'PY'
import os, re, sys, json
src, dst = sys.argv[1], sys.argv[2]
modo = os.environ['MODO_BADGE']
s = open(src, encoding='utf-8').read()
# L'avviso e' l'unica funzione del chunk che legge un array e esce con la stringa vuota subito dopo il
# `|| []`. L'identificatore minificato (`lista` -> `e`, `t`, ...) NON va scritto a mano: si cattura, e
# un'àncora letterale sarebbe morta al rebuild successivo senza dire niente (gia' pagato tre volte)
pat = re.compile(r"\|\|\s*\[\s*\]\s*;\s*if\s*\(\s*!\s*([\w$]+)\.length\s*\)\s*return\s*(?:\"\"|'')")
m = list(pat.finditer(s))
if len(m) != 1:
    print(f"  BLOCCATO: {len(m)} occorrenze della guardia dell'avviso nel chunk (atteso 1): l'àncora non coincide piu' con il minificato")
    sys.exit(3)
nome = m[0].group(1)
if modo == 'badge-muto':
    # `!0` e' vero: la funzione esce sempre con la stringa vuota, quindi il `v-if` non lo dipinge mai.
    # La CONSERVAZIONE nella lavagna non e' toccata: questo giro misura solo la meta' "lo dice a schermo"
    rimp = f"||[];if(!0)return\"\""
else:
    # un avviso sempre acceso e' verde per costruzione: senza questo giro nessuno se ne accorgerebbe.
    # Il testo nomina il tipo e dice "1", cosi' a diventare rossa e' SOLO l'asserzione sul "si spegne"
    fisso = ('\u26a0 1 elemento che la lavagna non sa dipingere: tipo-che-non-esiste. '
             'Restano salvati, ma non si vedono e non escono nel PDF.')
    rimp = "||[];if(!0)return" + json.dumps(fisso, ensure_ascii=False)
nuovo, k = pat.subn(rimp, s, count=1)
if k != 1 or nuovo == s:
    print("  BLOCCATO: la sostituzione dell'avviso non e' partita nel chunk"); sys.exit(3)
open(dst, 'w', encoding='utf-8').write(nuovo)
print(f"  chunk mutato (identificatore {nome}): l'avviso " +
      ("non si vede MAI, la conservazione resta intatta" if modo == 'badge-muto' else "e' sempre acceso, anche col campo pulito"))
PY
        [ $? -eq 0 ] || { echo "  BLOCCATO: la mutazione del chunk non e' partita"; exit 3; }
        # E il chunk mutato va MESSO NEL CONTAINER, non solo scritto su disco. Il primo giro di questi
        # due li ho visti verdi 309/0 con la mutazione "applicata": il file stava in /tmp/opencode e il
        # browser eseguiva il pristino -- stesso falso verde che `whitelist` aveva gia' pagato, e la
        # ragione per cui l'hash del chunk dentro il container va ASSERTO, non stampato
        cat /tmp/opencode/_Allenamenti_badge.js | $SSH "cat > /tmp/_Allenamenti_badge.js"
        $SSH "docker cp /tmp/_Allenamenti_badge.js $local_c:$CH"
        echo "  chunk       : $(chunk_hash "$CH")  (pristino $(h "$BKC"): devono essere DIVERSI)"
        [ "$(chunk_hash "$CH")" != "$(h "$BKC")" ] || {
          echo "  BLOCCATO: il chunk nel container e' ancora il pristino: il browser eseguirebbe il codice buono"; exit 1; }
      fi
    fi
    ;;
  *) echo "uso: $0 stato|ripristino|mutare <modo> <tipo> [--dev]"; exit 2 ;;
esac
