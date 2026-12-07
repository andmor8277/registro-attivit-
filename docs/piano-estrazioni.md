# Piano di estrazioni prioritarie

Principio: si estrae dove passa la mano (regola ~800–1000 righe o due concern nello stesso
file), non in campagna refactor. Ogni punto e' indipendente: si fa uno, si verifica, si rilascia.

Misura di partenza (dic 2026): 9 file sopra le 2000 righe; gli style block dominano
(Spogliatoi 2853 righe di CSS su 4287 totali). Backend: tornei.py 1042, convocazioni.py 860.

## 1. CSS base delle modali in globale — elimina la CLASSE di bug di oggi

`.modal-overlay`, `.modal`, `.modal-header`, `.modal-footer` sono duplicati nello style scoped
di almeno 6 file (Registro, SchedaAllenamento, Allenatori, PresenzeAllenatori, Responsabili,
Scelta). La duplicazione ha prodotto il bug del 07/12: la modale Teleportata di
TorneoInternoModal non riceveva il CSS di Registro e si apriva invisibile.

- Azione: definire una volta in `global.css` le regole base; nei file si tengono SOLO le
  varianti proprie (`.modal-edit { max-width: 520px }` ecc.). Si toglie il duplicato da un file
  per volta, quando si interviene su quel file, con verifica visiva (screenshot) della modale.
- Beneficio: il bug di oggi diventa strutturalmente impossibile; ~600–800 righe di CSS in meno;
  i file scendono tutti insieme.
- Rischio: medio (la cascade cambia: scoped → globale). Mitigato dal taglio uno-per-uno.
- Costo per step: basso.

## 2. Spogliatoi.vue (4287) — logica pura + 2 modali

- `core/utils/spogliatoi.js`: `partiteSovrapposte`, il controllo di occupazione spogliatoio
  (riga ~1243), gli helper di date canoniche (`getCanonicalDefaultDate`, `getLunesdiCorrente`).
  E' la logica piu' delicata del file piu' grande: testabile da node col pattern di
  test_bilanciamento.sh (copia in .mjs + import dinamico).
- Le 2 modali inline (edit spogliatoio/campo, export PDF) in componenti propri, col loro CSS.
- Beneficio: file a ~2500 righe; la logica dei conflitti protetta da test unitari.
- Rischio: basso (il pure module e' meccanico; le modali richiedono wiring props/eventi).

## 3. Convocazioni.vue (3291) — logica statistiche/avvisi giocatore

`getPlayerStatsForGara`, `getPlayerWarning*`, `getOtherGareForPlayer`, `getConvocatoBadge`:
trasformazioni pure su dati, oggi dentro il componente. Le regole di coerenza multi-gara sono
sottili e nessun test le copre.
- Azione: `core/utils/convocazioni.js` + test unitario.
- Beneficio: le regole di avviso diventano verificabili; file a ~2800.
- Rischio: basso.

## 4. Tornei.vue (2436) — le 3 modali inline

7 riferimenti Teleport, 2130 righe di CSS. Le modali (nuovo/modifica torneo, convocazioni,
+1) in componenti con stile proprio (pattern TorneoInternoModal, che gia' funziona).
- Beneficio: file a ~1500; Tornei e' toccato spesso (feature attiva).
- Rischio: medio (wiring piu' alto degli altri).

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
