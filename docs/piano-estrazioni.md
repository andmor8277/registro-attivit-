# Piano di estrazioni prioritarie

Principio: si estrae dove passa la mano (regola ~800–1000 righe o due concern nello stesso
file), non in campagna refactor. Ogni punto e' indipendente: si fa uno, si verifica, si rilascia.

Misura di partenza (dic 2026): 9 file sopra le 2000 righe; gli style block dominano
(Spogliatoi 2853 righe di CSS su 4287 totali). Backend: tornei.py 1042, convocazioni.py 860.

## 1. CSS base delle modali in globale — elimina la CLASSE di bug di oggi

**FATTO (07/12/2026, fase A).** Misura che ha ridimensionato il punto: le regole `.modal`,
`.modal-header`, `.modal-footer` nei vari file NON sono duplicati ma varianti vere (padding,
raggi, animazioni diverse, persino una modale scura in SchedaAllenamento). Globalizzarle
avrebbe richiesto classi-variante ovunque: rischio alto, beneficio basso. Quindi:

- Fase A (fatta): in `global.css` la base `.modal-overlay` con l'invariante comune a tutti i
  17 file che la definiscono (position:fixed, inset:0, centratura flex, z-index:1000) — niente
  `animation`, che alcuni file non vogliono. TorneoInternoModal ridotta alle sole varianti
  (sfondo, blur, padding, fade) come prova del caso Teleportato. Verificato su DEV: stili
  calcolati identici a prima (fixed, z 1000, bg 0.6, blur 8px, centro dx=0 dy=0), test UI 34/0.
  Il bug di oggi e' ora strutturalmente impossibile: un componente senza proprio CSS apre
  comunque una modale centrata e coprente.
- Fase B (da fare dove passa la mano): negli altri 16 file togliere dall'overlay le proprietà
  ora coperte dalla base, tenendo solo le varianti. Zero fretta: la duplicazione residua e'
  innocua (scoped vince sulla globale per specificita'), il guadagno e' solo di righe.

## 2. Spogliatoi.vue (4287) — logica pura + 2 modali

**Fase 1 fatta (07/12/2026):** `core/utils/spogliatoi.js` con le funzioni davvero pure:
`partiteSovrapposte` (la regola dei 90 minuti), `getCanonicalDefaultDate` +
`CANONICAL_DEFAULT_DATES`, `getLunesdiCorrente`, `formatDate`, `formatDateLungo`. File a 4234
righe. Test: `test_spogliatoi_utils.sh` (26 asserzioni, in suite) — ha subito beccato un
difetto reale: un'ora malformata veniva trattata come NESSUN conflitto ("NaN || 0" la
trasformava in mezzanotte), ora e' conflitto prudenziale come promesso.

**Fase 2 (da fare):** i controlli di occupazione (`isSpogliatoioOccupatoWeekend`,
`isCampoOccupatoWeekend`) leggono le mappe di assegnazione del componente e dipendono dal
formato delle chiavi (`casa_${id}_${itemId}`): renderli puri richiede prima estrarre un
helper per le chiavi e farlo usare a TUTTI i punti di lettura/scrittura della mappa --
intervento piu' ampio, da fare con la suite verde e con calma. Le 2 modali inline (edit
spogliatoio/campo, export PDF) in componenti propri col loro CSS.

## 3. Convocazioni.vue (3291) — logica statistiche/avvisi giocatore

**FATTO (07/12/2026):** `core/utils/convocazioni.js` con le regole di dominio: conteggio
presenze/assenze (X/P/R vs I/AI/AG, qualunque altra riga = "c'e' dato" ma ne' P ne' A),
etichetta "2P · 1A", titolo, severita' (le ASSENZE si leggono prima: 2P/2A e' a rischio, non
in forma), rangeSettimanaGara (la lun-ven che contiene la gara; senza data nessun range),
garePrecedenti e badgeGiaConvocato ("G1·G3"). `parseLocalDate` spostata in date.js (dove
stava di casa); `formatLocalDate` eliminata (duplicava getLocalDateStr). Convocazioni.vue
3291 -> 3246: i wrapper risolvono i refs e delegano. Test: test_convocazioni_utils.sh
(27 asserzioni, in suite).

Nota di verifica: le regole sono testate da node; la pagina su DEV carica senza errori
console, ma il rendering live degli avvisi non e' stato esercitato (il weekend di prova su
DEV e' nel passato e la vista non popola l'elenco giocatori -- comportamento preesistente).
La prova UI completa vuole uno scenario seminato su un weekend futuro: candidato per un
futuro ui_convocazioni.cjs.

## 4. Tornei.vue (2436) — le 3 modali inline

**FATTO (07/12/2026).** Tre componenti, non uno con tab: le tre modali non condividono quasi
nulla (stato, API e lifecycle separati). Pattern TorneoInternoModal: props `show` + dati,
`watch` su `show` che costruisce il form, `defineEmits`, blocco `<style>` proprio (lo scoped
NON attraversa i confini di componente — la classe del bug "modale invisibile"; la base
`.modal-overlay` arriva da global.css, fase A del punto 1).

- `features/partite/ModalTorneo.vue` — props `show, torneo, sezioneCatId, categorie,
  categorieOperative, categoriaFiltro`; emits `close, salvata(msg), iscrizione-cambiata(msg)`.
  Porta con se' tutto il blocco Mister (computed + `caricaMister` + watch su `categorie_id`) e
  le rotte iscrivi/rimuovi categoria. Il padre mantiene `torneoDaModificare` come prop e dopo
  `iscrizione-cambiata` fa `ricaricaTorneoInModifica()`: la prop fluisce giu', il form NON va
  ricostruito (watch solo su `show`).
- `features/partite/ModalGara.vue` — props `show, torneo, gara, sezione, categorie`; emits
  `close, salvata({torneoId, sezione})` -> il padre chiude e fa `ricaricaConCalendarioAperto`.
- `features/partite/ModalConvocazione.vue` — stesso contratto di ModalGara; porta il foglio di
  convocazione (`esportaFoglioConvocazione`, il modulo UNICO condiviso col weekend) e
  `senzaSecondi`. `confermaConv` era morta (mai letta nel template): eliminata, non spostata.
- Funzioni pure in `core/utils/tornei.js` (`etichettaCategoria`, `categorieDel`,
  `categoriaDellaGara` — quest'ultima serve anche al calendario della pagina, quindi sta nel
  modulo e non nel componente) e `formatoData` in `core/utils/date.js`. Test:
  `test_tornei_utils.sh` (18 asserzioni, in suite).
- `salvataggio`/`erroreModal` avevano ZERO usi nella pagina: si spostano interamente nei
  componenti. `gareDel` resta nel padre (serve a `esportaPDF`); il `togliCategoria` del
  componente si fetcha le gare da solo via `getTorneo` (un GET in piu' solo a cache calda).

Tornei.vue 2436 -> 1619 righe. Verifica: controllo_template + controllo_identificatori verdi
sui 6 file toccati, build ok, `test_tornei_utils.sh` 18/0, suite API `test_tornei_categorie.sh`
60/0 + `test_tornei_mister.sh` 40/0, browser `verifica_ui_tornei.sh` 155/0 +
`verifica_ui_convocazioni_torneo.sh` 71/0 (console vuota), piu' sonda CDP sul percorso che i
test non coprono (crea torneo -> iscrivi categoria -> togli -> elimina): 17/0. Nota della
sonda: dopo aver tolto la categoria del filtro pagina il modal si chiude da solo, perche' il
torneo esce dalla lista filtrata — comportamento preesistente di `ricaricaTorneoInModifica`,
non un difetto dell'estrazione.

## 5. Backend tornei.py (1042) — calendario in modulo puro

**FATTO (09/12/2026).** `gare_round_robin` e `ora_sommata` in `app/utils/calendario.py`
(nomi pubblici, come `genera_codice_fiscale`/`send_email`), spostate VERBATIM da tornei.py;
i due chiamanti di `POST /tornei/interno` importano dal modulo. tornei.py 1042 -> 1008.

Test: `test_calendario_utils.sh` (**49** asserzioni, in suite): le proprieta' promesse per
N=2..8 (N(N-1)/2 gare, ogni coppia una volta, nessuno contro se stesso, N-1 gare a squadra,
riposo una volta a testa con N dispari), il golden N=4 — l'unico discriminante
dell'alternanza del campo, perche' senza lo scambio `r % 2` le coppie restano le stesse e
solo le giornate esatte lo vedono — e N=3, la mezzanotte di `ora_sommata`, e il wiring (il
router non porta piu' le sue copie e usa LE STESSE funzioni del modulo). Esegue le funzioni
vere nel container backend (`docker exec python -`), senza DB ne' API. **Provato che sa
fallire**: rosso prima del deploy (modulo assente), e in locale due mutazioni viste rosse
(scambio `r % 2` tolto -> golden N=4 rosso; `% 24` -> `% 25` -> "24:10" invece di "00:10").
Verificato anche il percorso end-to-end: `test_torneo_interno.sh` 45/0 (POST /tornei/interno
-> DB: 3 squadre -> 3 gare, orari scaglionati 15:00/15:40/16:20).

## 6. Registro.vue (2028) — completa l'opera

Gia' estratti TorneoInternoModal e RegistroPrintSheet. Resta la modale di edit persona
(sezione "Modals") da spostare in componente. Priorita' bassa: il file e' gia' migliorato e
l'edit e' stabile da tempo.

## Cosa NON fare

- Spezzettare in micro-file: i confini contano, non la dimensione. Un flusso spalmato su 15
  file costa piu' contesto di uno da 900 righe autocontenuto.
- Big-bang: sito in produzione ogni giorno; diff piccoli e verificabili, uno alla volta.
- Toccare gli style block di un file senza verifica visiva: lo screenshot e' parte del test.
