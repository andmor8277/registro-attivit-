#!/bin/bash
# Runner dei NEGATIVE TEST del guard-rail della lavagna (scripts/test/ui_lavagna.cjs).
#
# Perche' esiste: un test che non ho visto rosso non ha testato niente. Qui si sfidano LE CINQUE
# serializzazioni dello stesso elemento, una per volta, e per ognuna si asserisce quali asserzioni
# DEVONO diventare rosse e quali devono restare verdi. Il verso "devono restare verdi" conta quanto
# l'altro: se una mutazione ne accende dieci a caso, il test non e' discriminatorio e non prova nulla.
#
# Le cinque superfici (e' esattamente il motivo per cui "la lavagna si rompe"):
#   loadelement  -> ramo di loadElement tolto      : sparisce alla riapertura IN SILENZIO
#   getelements  -> rami di getElements rinominati : l'oggetto perde il colore o la misura
#   pdf          -> tipo rinominato in drawElementsCanvas: a schermo c'e', nel PDF no
#   etichetta    -> etichetta palette cambiata     : il pulsante a schermo non corrisponde al sorgente
#   whitelist    -> campo tolto dalla lista bianca : arriva a terra monco, e il conteggio non lo dice
#
# In piu' i tre giri sulla richiesta del titolare del 25/11/2026 (Jolly e Portiere pieni, lettera J/P,
# rombo). Sono un'altra classe, e per questo stanno accanto e non in mezzo ai cinque: non toccano nessuna
# serializzazione, toccano cio' che il nodo Konva E' a schermo. `getElements` non serializza il riempimento,
# quindi la statica non li puo' vedere -- e infatti fra le asserzioni che DEVONO restare verdi c'e' proprio
# "esiste in getElements"/"esiste in pdf". Un difetto che esiste solo sul vetro ha bisogno di un test che
# guardi il vetro:
#   jolly-vuoto  -> Jolly e Portiere rimessi VUOTI dentro  : era esattamente il difetto segnalato
#   rombo        -> rotation:45 sul RegularPolygon          : il Jolly torna quadrato, la miniatura rombo
#   jolly-numero -> il Jolly ridipinge il numero            : la lettera J non c'e' piu'
#
# Poi i due giri sui 132 elementi salvati con i tipi di una versione vecchia della lavagna (player-red,
# disk-orange, ...), che prima non si dipingevano da nessuna parte:
#   legacy-identita -> tipoDisegno diventa l'identita'  : gli oggetti SPARISCONO in silenzio, e la misura
#                                                        statica resta verde perche' la mappa e' intatta
#   legacy-forma    -> player-red mappato su 'ball'     : l'elemento c'e', ma e' un altro oggetto
#
# E i due giri sulla PENNA a mano libera (3/12/2026), che sono la stessa cosa misurata da due lati:
#   penna-tensione -> createFreeEl perde la curva : rossa la nascita, VERDE la riapertura (la rimette
#                        loadElement). Se diventassero rosse entrambe, le due asserzioni sarebbero una la
#                        copia dell'altra e una delle due sarebbe codice morto
#   penna-carico   -> il ramo di loadElement non rimette piu' curva, spessore e capi arrotondati: rossa
#                        solo la meta' "dopo la riapertura". E' la classe di difetto che nessuna
#                        serializzazione vede: punti, colore e tipo restano giusti a terra
#   penna-cap      -> il costruttore perde gli spigoli arrotondati (`lineCap:'butt'`). E' ESATTAMENTE il
#                        difetto che ho scritto io il 3/12/2026: allora era `strokeLineCap`, un nome che in
#                        Konva 9.3.22 non esiste, quindi l'attributo non veniva mai letto e il tratto
#                        usciva squadrato mentre il codice raccontava "round". Nessun errore, nessuna
#                        serializzazione mossa (il cap non finisce nel JSONB): lo vede solo il nodo Konva
#
# Due meta' diverse, e la differenza e' il punto:
#   la PARTE A legge il SORGENTE LOCALE   -> basta mutare il file qui
#   le PARTI B..F girano contro DEV        -> serve la mutazione dentro il container (--dev)
# Il caso `pdf` e' la prova regina: la mutazione e' visibile SOLO alla statica, il browser resta
# verde. E' la classe di difetto che nessuno vede perche' nessuno guarda il PDF dal test.
#
# Uso: bash scripts/test/negative_lavagna.sh            # tutti e sedici i giri
#        bash scripts/test/negative_lavagna.sh whitelist # uno solo
set -u
# REPO derivato dalla posizione dello script (non il path della mia postazione): un arnese dei
# negative test che solo io posso lanciare e' un arnese che nessuno rilancera'
REPO="${THOF_REPO:-$(cd "$(dirname "$0")/../.." && pwd)}"
MUTA="${THOF_REPO:-$(cd "$(dirname "$0")" && pwd)}/muta_lavagna.sh"
LOG=/tmp/opencode/neg-lavagna
mkdir -p "$LOG"
F="$REPO/frontend/public/lavagna-20250702.html"
A="$REPO/frontend/src/features/allenamenti/Allenamenti.vue"
PRISTINO_F=$(sha256sum "$F" | cut -c1-16)
PRISTINO_A=$(sha256sum "$A" | cut -c1-16)
echo "  pristino: lavagna=$PRISTINO_F allenamenti=$PRISTINO_A"

# caso atteso: <modo> <tipo> [--dev] | poi le asserzioni che DEVONO essere rosse e quelle verdi
cases() {
  case "$1" in
    loadelement)  echo "mutare loadelement ring --dev" ;;
    getelements)  echo "mutare getelements cone" ;;
    pdf)          echo "mutare pdf zone" ;;
    etichetta)    echo "mutare etichetta ring" ;;
    whitelist)    echo "mutare whitelist size --dev" ;;
    # i tre giri sulla richiesta del titolare del 25/11/2026 (Jolly e Portiere pieni, lettera J/P, rombo).
    # Tutti e tre servono `--dev`: sono asserzioni sul nodo Konva reso dal BROWSER, la sola Parte A non le
    # vede -- e infatti la statica deve restare verde, ed e' quello che asseriamo qui sotto
    jolly-vuoto)  echo "mutare jolly-vuoto --dev" ;;
    rombo)        echo "mutare rombo --dev" ;;
    jolly-numero) echo "mutare jolly-numero --dev" ;;
    # i due giri sui 132 elementi con i tipi della vecchia lavagna (player-red, disk-orange, ...).
    # `legacy-identita` e' il piu' utile: la mappa resta intatta, quindi la misura STATICA continua a
    # dire "0 buchi", e solo il browser vede che gli oggetti sono spariti. `legacy-forma` e' il
    # discriminatorio sull'asserzione della forma: l'elemento c'e', ma e' disegnato come un altro oggetto
    legacy-identita) echo "mutare legacy-identita --dev" ;;
    legacy-forma)    echo "mutare legacy-forma --dev" ;;
    # i due giri sulla PENNA a mano libera (3/12/2026). Sono la stessa asserzione misurata nei DUE punti
    # di codice che la producono -- `createFreeEl` (nascita) e `loadElement` (caricamento) -- e vanno tenuti
    # separati perche' e' cosi' che si vede che non sono una copia l'una dell'altra: con la curva tolta
    # alla sola nascita, la tensione dopo la riapertura RESTA verde (la rimette loadElement), e viceversa
    penna-tensione) echo "mutare penna-tensione --dev" ;;
    penna-carico)   echo "mutare penna-carico --dev" ;;
    # il terzo pezzo della penna: il CAP. E' il difetto che ho scritto io il 3/12/2026 (`strokeLineCap`,
    # nome che in Konva 9.3.22 non esiste), e va tenuto separato dagli altri due perche' e' la classe di
    # difetto che NESSUNA serializzazione vede: il cap non finisce nel JSONB, il costruttore non da'
    # errore, e a schermo il tratto esce squadrato
    penna-cap)      echo "mutare penna-cap --dev" ;;
    # i TRE giri sullo strumento Testo (3/12/2026, «lo strumento Testo non permette di modificare il
    # testo all'interno», e poi «invece di aprire una sandbox, non possiamo scrivere direttamente sul
    # campo dentro la finestra?»). `testo-non-applicato` e' il reclamo del titolare congelato: il cursore
    # si apre, si digita, la conferma viene buttata via
    testo-non-applicato) echo "mutare testo-non-applicato --dev" ;;
    testo-senza-gesto) echo "mutare testo-senza-gesto --dev" ;;
    # il prezzo della scrittura in campo (il prompt non lo poteva avere: il dialog bloccava la pagina da
    # solo): la pressione che spegne il cursore e' lo stesso tap che piazza l'oggetto successivo
    testo-tap-non-bloccato) echo "mutare testo-tap-non-bloccato --dev" ;;
    # GLI ELEMENTI CHE LA LAVAGNA NON SA DIPINGERE (46 su PROD, misurato 3/12/2026). Sono tre pezzi di
    # codice distinti e un giro solo non li distinguerebbe: il registro nella lavagna, il suo azzeramento
    # a ogni carico/Pulisci, e l'avviso nella pagina (che sta in UN CHUNK, quindi serve il --dev)
    sconosciuto-perso) echo "mutare sconosciuto-perso --dev" ;;
    sconosciuto-non-azzerato) echo "mutare sconosciuto-non-azzerato --dev" ;;
    pulisci-non-svuota) echo "mutare pulisci-non-svuota --dev" ;;
    badge-muto) echo "mutare badge-muto --dev" ;;
    badge-sempre-acceso) echo "mutare badge-sempre-acceso --dev" ;;
    *) return 1 ;;
  esac
}
# pattern di cio' che DEVE diventare rosso (uno per riga) e di cio' che DEVE restare verde
expected_rossi() {
  case "$1" in
    loadelement)  printf '%s\n' "esiste in loadElement" "si perde alla riapertura" "si perde nel caricamento sintetico" ;;
    # perche' SOLO la statica: il `tipo` serializzato viene preso da child.getAttr('dataElement')
    # (riga 393), NON da questi rami. Rinominarli fa perdere al cono il COLORE o la MISURA, non
    # l'esistenza -- pretendere rosso su "si perde nel salvataggio" qui era una aspettativa sbagliata,
    # e il primo giro lo ha dimostrato bloccandosi. Per il tipo che sparisce davvero c'e' `whitelist`.
    getelements)  printf '%s\n' "esiste in getElements" ;;
    pdf)          printf '%s\n' "esiste in pdf" ;;
    etichetta)    printf '%s\n' "un pulsante a schermo" "il pulsante e' cliccabile" ;;
    # la lista bianca del payload: qui il campo SPARISCE dal viaggio schermo->DB. Rossa la statica
    # che lo dichiara e rossa la confronto campo-per-campo; il CONTEGGIO degli elementi resta giusto
    # ed e' esattamente per questo che le asserzioni "nessun tipo si perde" non bastavano
    whitelist)    printf '%s\n' "il campo size sopravvive al payload" "arriva a terra identico" ;;
    # Jolly e Portiere tornano VUOTI: devono diventare rosse le tre asserzioni che guardano il nodo Konva
    # (riempimento, colore della lettera, fixedFill). Che la statica resti verde e' parte della prova:
    # un riempimento non e' un campo serializzato, nessun controllo sul sorgente lo puo' vedere
    jolly-vuoto)  printf '%s\n' "l'interno e' colorato" "la lettera e' bianca su fondo colorato" "la lettera e' protetta" ;;
    rombo)        printf '%s\n' "il Jolly e un ROMBO" ;;
    jolly-numero) printf '%s\n' "la lettera e' 'J', non il numero" ;;
    # la normalizzazione legacy e' l'unica cosa che tiene visibili 132 elementi: tolta quella, spariscono
    # senza errori. La statica resta VERDE (la mappa e' intatta, e' la funzione che non la consulta), e
    # questo e' parte della prova: e' la classe di difetto che nessun controllo sul sorgente vede
    legacy-identita) printf '%s\n' "i due tipi legacy NON spariscono" "arriva a getElements" \
                             "il nodo Konva di player-red esiste" "il nodo Konva di disk-orange esiste" ;;
    # l'elemento arriva, ma disegnato come un altro oggetto: rossa SOLO l'asserzione sulla forma
    legacy-forma)    printf '%s\n' "si disegna come un giocatore" ;;
    # LA PENNA, meta' NASCITA: createFreeEl perde la curva. I punti, il colore e il tipo restano quelli,
    # quindi tutto cio' che riguarda la serializzazione deve stare verde -- e deve stare verde ANCHE la
    # tensione dopo la riapertura, perche' quella la rimette loadElement. E' la prova che le due asserzioni
    # sulla curva non sono una copia l'altra
    penna-tensione) printf '%s\n' "addolcito dalla curva" ;;
    # LA PENNA, meta' CARICAMENTO: il ramo di loadElement non rimette piu' curva, spessore e capi. Rossa
    # solo la metà "dopo la riapertura", mentre la nascita resta verde per gli stessi motivi
    penna-carico)   printf '%s\n' "ancora addolcito" "estremita' restano arrotondate" "spessore e' quello del tratto" ;;
    # LA PENNA, meta' CAP: il costruttore perde gli spigoli arrotondati. Rossa SOLO la coppia sul nodo
    # Konva alla nascita. Il colore, i punti e la curva restano verdi (non sono toccati) e VERDE resta
    # anche l'asserzione sul cap DOPO la riapertura, perche' `loadElement` lo rimette esplicitamente:
    # e' la coppia discriminatoria che prova che le due non sono una la copia dell'altra
    penna-cap)      printf '%s\n' "le estremita' del tratto sono arrotondate" "incastri del tratto sono arrotondati" ;;
    # IL RECLAMO DEL TITOLARE CONGELATO: il cursore IN CAMPO si apre, si digita, la conferma viene buttata
    # via. Rosse le asserzioni che LEGGONO IL TESTO (le due sulla modifica, le due sulle strade che non
    # devono toccarlo, il prefill della seconda apertura e i due sul testo nato). VERDE che il cursore si
    # apra: `apriEditorTesto` e' un pezzo di codice diverso da `applicaTesto`, ed e' la discrimine col giro
    # qui sotto (che invece il cursore non lo apre affatto)
    testo-non-applicato) printf '%s\n' "il testo scritto in campo arriva" "arriva anche al nodo Konva" \
                                 "PRECOMPILATO col testo attuale" "Escape lascia il testo" \
                                 "un testo vuoto NON sostituisce" "porta la stringa di default" \
                                 "quello digitato, non un default" ;;
    # il doppio tap non e' agganciato al nodo creato dalla palette: qui diventa rossa ANCHE l'apertura del
    # cursore (che nell'altro giro resta VERDE) e il testo nato resta giusto, perche' la nascita non passa
    # dal gesto. E' la coppia che prova che i due giri non sono lo stesso giro
    testo-senza-gesto) printf '%s\n' "apre l'editor IN CAMPO sul testo" "il focus e' sul campo" \
                                 "PRECOMPILATO col testo attuale" "il testo scritto in campo arriva" \
                                 "arriva anche al nodo Konva" "Escape lascia il testo" \
                                 "un testo vuoto NON sostituisce" "porta la stringa di default" ;;
    # LA CORSA fra il blur dell'editor e i mousedown di Konva. Cio' che discrimina questo giro dagli altri
    # due e' "NON piazza un secondo oggetto", che li' resta verde; il resto della lista e' la CASCATA
    # coerente di quell'oggetto in piu' (il conto di C4, il totale, l'oggetto invisibile)
    testo-tap-non-bloccato) printf '%s\n' "NON piazza un secondo oggetto" \
                                 "il testo digitato alla nascita crea l'elemento" \
                                 "porta la stringa di default" "palette piu' quelli di C4" ;;
    # IL CODICE DI IERI, congelato: `if(newEl) add(newEl)` e chi non ha un ramo viene buttato via in
    # silenzio al primo salvataggio. Se questo giro non diventa rosso su QUESTE, le asserzioni nuove non
    # hanno mai visto il difetto che esistono per impedire
    sconosciuto-perso) printf '%s\n' "ma RESTA nel payload invece di sparire" \
                                 "e resta IDENTICO a com'era arrivato" \
                                 "la card LO DICHIARA con un avviso, non lo nasconde" \
                                 "l'avviso nomina il tipo che non sappiamo dipingere" \
                                 "e dice QUANTI sono, non solo che ce ne sono" \
                                 "e si RIACCENDE se l'elemento ricompare" \
                                 "il badge torna a nominarlo" \
                                 "l'elemento che NON sappiamo dipingere arriva a TERRA" \
                                 "e a terra porta ancora i SUOI valori" \
                                 "e con lui ci sono anche i 3 canarini" \
                                 "nessun altro esercizio del giorno si e' preso l'elemento sconosciuto" ;;
    # il registro non si azzera al carico: cio' che non sapevamo dipingere L'ULTIMA volta resta agganciato
    # e si ACCUMULA carico dopo carico (2 invece di 1, 6 invece di 5, due copie a terra). Il `clearBtn`
    # NON e' toccato da questa mutazione, quindi il Pulisci resta verde: e' l'altro giro a misurarlo, e
    # averli messi qui era una aspettativa sbagliata (misurato: MANCATO ROSSO su entrambi)
    sconosciuto-non-azzerato) printf '%s\n' "caricando un set SENZA l'elemento sconosciuto sparisce anche dal payload" \
                                 "e l'avviso della card si SPEGNE" \
                                 "e si RIACCENDE se l'elemento ricompare" \
                                 "e con lui ci sono anche i 3 canarini" \
                                 "l'elemento che NON sappiamo dipingere arriva a TERRA" \
                                 "nessun altro esercizio del giorno si e' preso l'elemento sconosciuto" ;;
    # "Cancellare tutto" lascia i tipi invisibili nel registro: campo bianco a schermo, badge acceso e
    # righe che tornano nel JSONB al prossimo salvataggio
    pulisci-non-svuota) printf '%s\n' "Pulisci azzera il payload" \
                                 "e spegne anche l'avviso" ;;
    # la meta' "lo dice a schermo", staccata dalla meta' "non lo perde": qui la lavagna CONSERVA (e le
    # asserzioni sotto restano verdi) ma il mister non ha nessun modo per saperlo
    badge-muto) printf '%s\n' "la card LO DICHIARA con un avviso, non lo nasconde" \
                                 "l'avviso nomina il tipo che non sappiamo dipingere" \
                                 "e dice QUANTI sono, non solo che ce ne sono" \
                                 "il badge torna a nominarlo" ;;
    # l'opposto, e serve perche' un avviso sempre acceso e' VERDE PER COSTRUZIONE: senza questo giro la
    # sola asserzione "c'e' un avviso" non distinguerebbe "lo dice" da "lo ripete sempre"
    badge-sempre-acceso) printf '%s\n' "e l'avviso della card si SPEGNE" \
                                 "e spegne anche l'avviso" ;;
  esac
}
expected_verdi() {
  case "$1" in
    loadelement)  printf '%s\n' "esiste in getElements" "esiste in pdf" "si perde nel salvataggio" "arriva a terra identico" ;;
    getelements)  printf '%s\n' "esiste in loadElement" "esiste in pdf" "si perde nel salvataggio" \
                            "si perde alla riapertura" "si perde nel caricamento sintetico" "arriva a terra identico" ;;
    pdf)          printf '%s\n' "esiste in getElements" "esiste in loadElement" "si perde alla riapertura" \
                            "il server ha gli stessi elementi" "arriva a terra identico" ;;
    etichetta)    printf '%s\n' "esiste in getElements" "esiste in loadElement" "esiste in pdf" "si perde alla riapertura" ;;
    whitelist)    printf '%s\n' "si perde nel salvataggio" "si perde alla riapertura" "esiste in getElements" \
                            "esiste in loadElement" "esiste in pdf" "il campo tipo sopravvive al payload" ;;
    # la lettera C'E' ancora, cambia solo il colore: se queste diventassero rosse, la mutazione starebbe
    # accendendo mezzo test e non sarebbe discriminatoria
    jolly-vuoto)  printf '%s\n' "la lettera e' 'J', non il numero" "la lettera e' 'P', non il numero" \
                            "il Jolly e un ROMBO" "esiste in getElements" "esiste in pdf" "nasce un elemento del suo tipo" ;;
    rombo)        printf '%s\n' "l'interno e' colorato" "la lettera e' 'J', non il numero" \
                            "la lettera e' bianca su fondo colorato" "esiste in pdf" ;;
    jolly-numero) printf '%s\n' "l'interno e' colorato" "la lettera e' bianca su fondo colorato" \
                            "la lettera e' protetta" "il Jolly e un ROMBO" "la lettera e' 'P', non il numero" ;;
    # i tipi veri non si toccano: se queste diventassero rosse la mutazione starebbe accendendo meta'
    # test. "un tipo sconosciuto non si aggiunge" e' il verso opposto della stessa funzione, e deve
    # continuare a valere anche con la normalizzazione spenta
    legacy-identita) printf '%s\n' "un tipo sconosciuto non si aggiunge" "il Jolly e un ROMBO" \
                             "l'interno e' colorato" "nessun tipo si perde nel salvataggio" ;;
    # qui gli oggetti CI SONO (cambia solo come sono dipinti): il conteggio deve restare verde, ed e'
    # esattamente la ragione per cui serve l'asserzione sulla forma e non solo quella sul conteggio
    legacy-forma)    printf '%s\n' "i due tipi legacy NON spariscono" "arriva a getElements" \
                             "il nodo Konva di disk-orange esiste" "il Jolly e un ROMBO" \
                             "un tipo sconosciuto non si aggiunge" ;;
    # la nascita perde la curva ma il CARICAMENTO la rimette: se "ancora addolcito" diventasse rossa anche
    # qui, le due asserzioni sarebbero una la copia dell'altra e una delle due e' codice morto
    penna-tensione) printf '%s\n' "NON e' un segmento da due capi" "ancora addolcito" \
                            "quello della tavolozza" "ha tanti punti" ;;
    penna-carico)   printf '%s\n' "addolcito dalla curva" "ha tanti punti" \
                            "il tratto c'e' ancora" "nessun tipo si perde alla riapertura" ;;
    # il cap nasce squadrato ma LA RIAPERTURA NO: `loadElement` lo rimette a mano. Se questa asserzione
    # diventasse rossa insieme a quelle sulla nascita, le due sarebbero una la copia dell'altra
    penna-cap)      printf '%s\n' "addolcito dalla curva" "NON e' un segmento da due capi" \
                            "quello della tavolozza" "dopo la riapertura le estremita' restano arrotondate" ;;
    # Il cursore SI APRE e il testo alla nascita ARRIVA: sono le meta' che la manomissione qui sopra non
    # tocca. Se diventano rosse anche qui, le due strade (aprire / applicare) sono una la copia dell'altra
    # e il giro non sta discriminando niente
    testo-non-applicato) printf '%s\n' "apre l'editor IN CAMPO sul testo" "alla nascita l'editor e' APERTO" \
                                 "il focus e' sul campo" "NON piazza un secondo oggetto" \
                                 "il testo digitato alla nascita crea l'elemento" \
                                 "NON lascia un oggetto invisibile" "a riposo e' chiuso" ;;
    # qui il cursore NON si apre col doppio tap, ma la nascita funziona: e' l'opposto del giro sopra, e le
    # due liste insieme sono la prova che `abilitaEditTesto` e `applicaTesto` sono due pezzi diversi
    testo-senza-gesto) printf '%s\n' "alla nascita l'editor e' APERTO" "NON piazza un secondo oggetto" \
                                 "il testo digitato alla nascita crea l'elemento" \
                                 "quello digitato, non un default" "NON lascia un oggetto invisibile" \
                                 "a riposo e' chiuso" ;;
    # qui il testo si scrive GIUSTO: se una di queste diventasse rossa, il giro starebbe colpendo il testo
    # e non la corsa fra il blur e i mousedown, cioe' starebbe misurando un'altra cosa
    testo-tap-non-bloccato) printf '%s\n' "apre l'editor IN CAMPO sul testo" \
                                 "il testo scritto in campo arriva" "quello digitato, non un default" \
                                 "alla nascita l'editor e' APERTO" "a riposo e' chiuso" ;;
    # qui l'elemento NON viene conservato: cio' che deve restare verde e' tutto cio' che riguarda i tipi
    # CHE SI SANNO DIPINGERE, piu' le due asserzioni sul "non diventa un nodo" e sul contenitore, che
    # sono l'altra meta' della toppa e non dipendono dalla conservazione
    sconosciuto-perso) printf '%s\n' "un tipo sconosciuto NON diventa un nodo sul campo" \
                                 "un tipo sconosciuto non si porta via gli elementi buoni" \
                                 "il giorno di prova ha i due esercizi attesi" \
                                 "l'esercizio su cui ho caricato esiste sul server" \
                                 "caricando un set SENZA l'elemento sconosciuto sparisce anche dal payload" \
                                 "Pulisci azzera il payload" ;;
    # la conservazione in se' funziona: se queste diventassero rosse, il giro starebbe colpendo il
    # registro e non il suo azzeramento, cioe' starebbe misurando un'altra cosa. I due controlli sul
    # Pulisci stanno QUI perche' questa mutazione non tocca `clearBtn`
    sconosciuto-non-azzerato) printf '%s\n' "ma RESTA nel payload invece di sparire" \
                                 "e resta IDENTICO a com'era arrivato" \
                                 "un tipo sconosciuto NON diventa un nodo sul campo" \
                                 "la card LO DICHIARA con un avviso, non lo nasconde" \
                                 "Pulisci azzera il payload" \
                                 "e spegne anche l'avviso" ;;
    # tutto il resto del blocco e' intatto: qui fallisce SOLO lo spegnimento al Pulisci
    pulisci-non-svuota) printf '%s\n' "ma RESTA nel payload invece di sparire" \
                                 "e l'avviso della card si SPEGNE" \
                                 "esiste ed e' cliccabile" \
                                 "l'elemento che NON sappiamo dipingere arriva a TERRA" ;;
    # la lavagna conserva DAVVERO: e' la prova che questo giro misura l'avviso e non la conservazione
    badge-muto) printf '%s\n' "ma RESTA nel payload invece di sparire" \
                                 "e resta IDENTICO a com'era arrivato" \
                                 "l'elemento che NON sappiamo dipingere arriva a TERRA" \
                                 "e a terra porta ancora i SUOI valori" \
                                 "un tipo sconosciuto NON diventa un nodo sul campo" ;;
    # l'avviso c'e' e nomina il tipo: a diventare rossa deve essere SOLO la meta' sullo spegnimento
    badge-sempre-acceso) printf '%s\n' "la card LO DICHIARA con un avviso, non lo nasconde" \
                                 "l'avviso nomina il tipo che non sappiamo dipingere" \
                                 "e dice QUANTI sono, non solo che ce ne sono" \
                                 "ma RESTA nel payload invece di sparire" \
                                 "il badge torna a nominarlo" ;;
  esac
}

# Le tre verifiche sul log di un giro, in UNA funzione. La autoprovatura in fondo (--prova-arnese) deve
# eseguire QUESTO codice e non una copia dei suoi grep: un negative dell'arnese scritto duplicando i
# pattern resterebbe verde anche con l'arnese rotto, cioe' non proverebbe niente
controlla_log() {
  local caso="$1" log="$2" rc="$3" p mancano=0
  # 1) ogni asserzione attesa deve essere rossa
  while IFS= read -r p; do
    [ -z "$p" ] && continue
    grep -q "FAIL.*$p" "$log" || { echo "    MANCATO ROSSO: nessuna asserzione rossa su '$p'"; mancano=1; }
  done < <(expected_rossi "$caso")
  # 2) le asserzioni sorelle devono essere RESTATE verdi: e' la discrimine
  #    Non basta "non e' fra le FAIL": sarebbe verde anche se l'asserzione NON fosse proprio partita (il
  #    test si ferma prima) -- e' il falso verde gia' registrato per negative_registro.sh. Quindi si asserisce
  #    anche che COMPRAIA fra quelle eseguite, come riga `ok`.
  #    NON c'e' un confronto sul TOTALE delle asserzioni: misurato, `legacy-identita` ne esegue 173 su 175
  #    perche' i due ckVero che falliscono saltano le dipendenti (`if (n) ck(...)`), quindi un conteggio fisso
  #    sarebbe un falso rosso fisso. Si asserisce invece che il riepilogo ci sia: un test morto a meta' non lo
  #    stampa, ed e' il vero segnale di "verde ottenuto non misurando" (stessa regola di run_suite_dev.sh)
  while IFS= read -r p; do
    [ -z "$p" ] && continue
    if grep -q "FAIL.*$p" "$log"; then echo "    ROSSO INDESIDERATO: '$p' doveva restare verde"; mancano=1
    elif ! grep -q "^[[:space:]]*ok[[:space:]].*$p" "$log"; then
      echo "    NON ESEGUITA: '$p' doveva restare verde ma non compare fra le asserzioni eseguite"; mancano=1
    fi
  done < <(expected_verdi "$caso")
  grep -qE "[0-9]+ passati, [0-9]+ falliti" "$log" \
    || { echo "    IL TEST NON HA STAMPATO IL RIEPILOGO: e' morto per strada, nessun verde ha valore"; mancano=1; }
  [ "$rc" -eq 0 ] && { echo "    MANCATO ROSSO: il test e' uscito 0 con una mutazione in corso"; mancano=1; }
  [ $mancano -eq 0 ] && echo "    OK: la mutazione e' stata vista, e solo li'"
  return $mancano
}

# ── autoprovatura dell'arnese: `bash negative_lavagna.sh --prova-arnese` ──────────────────────────
# Un giro che dice "questa asserzione deve restare verde" dice NOTHING se quella asserzione non e' mai
# partita. Me ne sono accorto leggendo il mio codice, non da un rosso: per questo qui si sfida controlla_log
# su log manomessi, cosi' la prova che sa fallire non dipende dalla mia buona volonta'. Il fixture viene
# GENERATO dalle liste expected_rossi/expected_verdi: scrivere le etichette a mano avrebbe fatto provare
# una copia del log invece del log. Costa un secondo e non tocca ne' DEV ne' Chrome
prova_arnese() {
  local caso=legacy-forma f rc_ar=0 prima
  # Il fixture si GENERA dalle liste stesse: scrivere le etichette a mano avrebbe fatto provare una copia
  # del log invece del log. E si rigenera PRIMA DI OGNI caso: manomettendo in sequenza, il rosso del caso
  # successivo potrebbe venire dal caso prima -- e il caso non dimostrerebbe piu' niente da solo (difetto
  # gia' registrato per muta_registro.py)
  fai_fixture() {
    { expected_rossi "$caso" | sed 's/^/  FAIL /; s/$/ -> mutato per prova/'
      expected_verdi "$caso" | sed 's/^/  ok   /'
      echo '     174 passati, 1 falliti, 0 errori in console'
    } > "$1"
  }
  f=$(mktemp)

  echo "=== 1) log integro: l'arnese non deve dire niente (guardia contro i falsi rossi) ==="
  fai_fixture "$f"
  if controlla_log "$caso" "$f" 1; then echo "  ok   nessun falso rosso"; else echo "  DIFETTO DELL'ARNESE: giudica rotto un log sano"; rc_ar=1; fi

  echo "=== 2) un'asserzione 'da conservare verde' SPARISCE dal log (il test e' morto prima) ==="
  fai_fixture "$f"
  prima=$(expected_verdi "$caso" | head -1)
  grep -vF "$prima" "$f" > "$f.2" && mv "$f.2" "$f"
  if controlla_log "$caso" "$f" 1; then echo "  DIFETTO: '$prima' non c'e' piu' e l'arnese tace (era il falso verde)"; rc_ar=1
  else echo "  ok   vista come NON ESEGUITA"; fi

  echo "=== 3) il riepilogo non c'e' piu' (test morto a meta': '174 passati' sparito) ==="
  fai_fixture "$f"
  grep -vE "[0-9]+ passati, [0-9]+ falliti" "$f" > "$f.3" && mv "$f.3" "$f"
  if controlla_log "$caso" "$f" 1; then echo "  DIFETTO: nessun riepilogo e l'arnese tace"; rc_ar=1
  else echo "  ok   visto: il test non ha stampato il riepilogo"; fi

  echo "=== 4) un'asserzione attesa NON e' rossa (la mutazione non e' stata vista) ==="
  fai_fixture "$f"
  grep -v "^[[:space:]]*FAIL" "$f" > "$f.4" && mv "$f.4" "$f"
  if controlla_log "$caso" "$f" 1; then echo "  DIFETTO: nessuna asserzione rossa e l'arnese tace"; rc_ar=1
  else echo "  ok   visto come MANCATO ROSSO"; fi

  echo "=== 5) il test esce 0 con una mutazione in corso ==="
  fai_fixture "$f"
  if controlla_log "$caso" "$f" 0; then echo "  DIFETTO: exit 0 con mutazione applicata e l'arnese tace"; rc_ar=1
  else echo "  ok   visto: il test e' uscito 0 con la mutazione"; fi
  rm -f "$f"

  echo
  [ $rc_ar -eq 0 ] && echo "  l'arnese sa fallire: tutti e cinque i log manomessi sono stati visti, e il log integro no" \
                   || echo "  ARNESE DIFETTOSO: vedere le righe DIFETTO qui sopra"
  return $rc_ar
}

if [ "${1:-}" = "--prova-arnese" ]; then prova_arnese; exit $?; fi

# `--log <caso> <file> [rc]`: riapplica le tre verifiche a un log gia' scritto, senza riaccendere ne' DEV
# ne' Chrome. Serve a due cose: rivedere un verdetto di ieri, e provare le verifiche dell'arnese sui log
# REALI (il fixture di --prova-arnese e' generato, quindi non dimostra che il prefisso `ok` sia quello
# vero che ui_lavagna.cjs stampa)
if [ "${1:-}" = "--log" ]; then
  [ -n "${2:-}" ] && [ -n "${3:-}" ] || { echo "uso: $0 --log <caso> <file> [rc]"; exit 2; }
  [ -f "$3" ] || { echo "log non trovato: $3"; exit 2; }
  controlla_log "$2" "$3" "${4:-1}"; exit $?
fi

UNO="${1:-}"
# I tre giri sulla penna vanno messi ANCHE qui, non solo in `cases`: un giro che esiste ma non sta nella
# lista di default non lo lancia mai nessuno, ed e' il modo in cui una promessa presidiata smette di
# esserlo in silenzio (gia' visto con il negative che "copre" un difetto che non esegue mai)
LISTA="loadelement getelements pdf etichetta whitelist jolly-vuoto rombo jolly-numero legacy-identita legacy-forma penna-tensione penna-carico penna-cap testo-non-applicato testo-senza-gesto testo-tap-non-bloccato sconosciuto-perso sconosciuto-non-azzerato pulisci-non-svuota badge-muto badge-sempre-acceso"
[ -n "$UNO" ] && LISTA="$UNO"
ESITO=0

for caso in $LISTA; do
  echo
  echo "════════════════════════════════════════════════════════════"
  echo "  NEGATIVE TEST: $caso"
  echo "════════════════════════════════════════════════════════════"
  ARG=$(cases "$caso") || { echo "  caso sconosciuto: $caso"; ESITO=1; continue; }
  # shellcheck disable=SC2086
  bash "$MUTA" $ARG | sed 's/^/  /'
  # PIPESTATUS, non $?': $? dopo una pipeline da' il codice di `sed`, che e' SEMPRE 0. Misurato il
  # 3/12/2026: la guardia sugli ingrillaggi di `muta_lavagna.sh` aveva detto BLOCCATO (exit 3) e il
  # giro aveva comunque eseguito 309 asserzioni sul codice PRISTINO, per poi lamentarsi che la
  # mutazione non si vedeva. Un verdetto preso senza mutazione non parla dell'app: parla dell'arnese
  RC_MUTA=${PIPESTATUS[0]}
  if [ $RC_MUTA -ne 0 ]; then echo "  BLOCCATO: la mutazione non e' partita ($RC_MUTA): un eventuale verde sarebbe un falso verde"; bash "$MUTA" ripristino >/dev/null; ESITO=1; continue; fi

  # la mutazione deve essere PARTITA: hash cambiato, e la stringa del tipo non deve piu' esserci dove
  # doveva sparire
  NOW_F=$(sha256sum "$F" | cut -c1-16); NOW_A=$(sha256sum "$A" | cut -c1-16)
  if [ "$NOW_F" = "$PRISTINO_F" ] && [ "$NOW_A" = "$PRISTINO_A" ]; then
    echo "  BLOCCATO: nessun file e' cambiato dopo la mutazione"; bash "$MUTA" ripristino >/dev/null; ESITO=1; continue
  fi
  echo "  mutato: lavagna=$NOW_F allenamenti=$NOW_A"

  bash "$REPO/scripts/test/verifica_ui_lavagna.sh" > "$LOG/$caso.log" 2>&1
  RC=$?
  echo "  esito test con la mutazione: exit=$RC"
  grep -E "passati, |^  FAIL" "$LOG/$caso.log" | sed 's/^/    /' | cut -c1-165

  controlla_log "$caso" "$LOG/$caso.log" "$RC" || ESITO=1

  bash "$MUTA" ripristino | sed 's/^/  /'
  RIP_F=$(sha256sum "$F" | cut -c1-16); RIP_A=$(sha256sum "$A" | cut -c1-16)
  if [ "$RIP_F" != "$PRISTINO_F" ] || [ "$RIP_A" != "$PRISTINO_A" ]; then
    echo "  BLOCCATO: ripristino non riuscito (lavagna=$RIP_F allenamenti=$RIP_A)"; ESITO=1
  else
    echo "  ripristino verificato per hash"
  fi
done

echo
echo "════════════════════════════════════════════════════════════"
[ $ESITO -eq 0 ] && echo "  tutti i negative test hanno funzionato" || echo "  ALCUNI NEGATIVE TEST NON HANNO FUNZIONATO"
echo "════════════════════════════════════════════════════════════"
exit $ESITO
