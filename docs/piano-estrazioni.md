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

Le modali, con i loro flag e righe (aggiornare se il file cambia):
- riga ~374: `modalTorneo` — nuovo/modifica torneo
- riga ~498: `modalGara` — nuova/modifica gara
- riga ~580: `modalConv` (classe `modal-conv`) — convocazioni

Note per chi esegue (sessione fresca):
- pattern da seguire: TorneoInternoModal.vue (props `show`/`categoriaId`, emit `close`/`creato`,
  blocco <style> proprio). La base `.modal-overlay` ora arriva da global.css: nel componente
  estratto restano SOLO le varianti (vedi il commento in TorneoInternoModal.vue).
- le tre modali condividono lo stato del componente (torneo in modifica, gare, convocati):
  valutare se estrarle in UN componente con tab o in tre, leggendo prima quanto stato
  condividono davvero -- non estrarre a priori in tre se poi si passano 15 props.
- verifica: controllo_template + controllo_identificatori sui nuovi file, build, e le suite
  API esistenti (test_tornei_categorie.sh, test_tornei_mister.sh) devono restare verdi; sonda
  browser su /tornei/<cat> con le tre modali aperte (screenshot) prima e dopo.
- obiettivo: Tornei.vue a ~1500 righe; il grosso del taglio viene dal CSS che segue le modali.

## 5. Backend tornei.py (1042) — calendario in modulo puro

`_gare_round_robin` (circle method) e `_ora_sommata` in `app/utils/calendario.py`: la regola
del gioco testabile senza FastAPI né client, come gia' fatto lato frontend con
bilanciamento.js.
- Beneficio: test diretti del round-robin (coppie uniche, N(N-1)/2 gare, mezzanotte); router
  piu' leggibile.
- Rischio: basso (spostamento + import).

## 6. Registro.vue (2028) — completa l'opera

Gia' estratti TorneoInternoModal e RegistroPrintSheet. Resta la modale di edit persona
(sezione "Modals") da spostare in componente. Priorita' bassa: il file e' gia' migliorato e
l'edit e' stabile da tempo.

## Cosa NON fare

- Spezzettare in micro-file: i confini contano, non la dimensione. Un flusso spalmato su 15
  file costa piu' contesto di uno da 900 righe autocontenuto.
- Big-bang: sito in produzione ogni giorno; diff piccoli e verificabili, uno alla volta.
- Toccare gli style block di un file senza verifica visiva: lo screenshot e' parte del test.
