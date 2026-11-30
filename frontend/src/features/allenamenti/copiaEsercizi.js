/**
 * copiaEsercizi.js — la logica della copia «prende l'allenamento di un altro giorno».
 *
 * Perche' un file separato e non quattro funzioni dentro Allenamenti.vue, che e' gia' 2200 righe:
 * `applicaCopia` e' l'unica cosa che puo' cancellare il lavoro di un mister (la modalita' "sostituisci"),
 * e va potuta eseguire e manomettere senza browser ne' server. `scripts/test/prova_copia_allenamenti.cjs`
 * legge QUESTO file e ci gira sopra le mutazioni: se la logica fosse rimasta nel SFC l'unico modo per
 * provarla sarebbe stato il Chrome su DEV, che e' esattamente il punto per cui meta' delle regressioni di
 * questo progetto sono state scoperte a schermo dal titolare e non da un test.
 *
 * Perche' `normalizzaElementi` sta qui: la stessa mappa campo-per-campo degli elementi della lavagna
 * (`tipo/x/y/colore/numero/size/w/h/scaleX/scaleY/rotazione/length/wavy/x1..y2/points/text`) era gia'
 * scritta DUE volte in Allenamenti.vue, in `loadEsercizi` e in `selezionaDaCatalogo`. Una terza copia
 * (quella della copia tra giorni) avrebbe significato che il giorno in cui si aggiunge un campo -- e' gia'
 * successo con `wavy` e `length` -- se ne aggiunge uno solo e l'elemento arriva a meta'. Qui e' una copia
 * sola, usata da tutti e tre i percorsi.
 *
 * Una differenza rispetto alle due copie originali, voluta: il default di `tipo` era `'unknown'` nel
 * caricamento del giorno e `''` nel catalogo. Qui e' `''` perche' un elemento senza tipo e' spazzatura e
 * i disegnatori (PDF e canvas) saltano le voci senza tipo, mentre `'unknown'` lo mandava nel ramo `else`
 * del PDF. Non ci sono elementi cosi' nel DEV (verificato sul JSONB), quindi e' una scelta di sicurezza,
 * non un cambio di comportamento osservabile.
 */

/**
 * Copia la lista degli elementi di un esercizio.
 * `generaId` e' obbligatorio per la copia tra giorni: due esercizi con gli STESSI id degli elementi
 * sembrerebbero lo stesso disegno. `points` va copiato con `slice()`: copiare l'oggetto campo per campo
 * lasciando l'array condiviso vorrebbe dire che spostare una linea nel giorno copiato muove la stessa
 * linea anche nell'altro, e il mister non avrebbe modo di capire come mai.
 */
export function normalizzaElementi(elementi, generaId) {
  return (elementi || []).map(el => ({
    id: generaId ? generaId('el_') : (el.id ?? null),
    tipo: el.tipo ?? el.type ?? '',
    x: el.x ?? null,
    y: el.y ?? null,
    colore: el.colore ?? el.color ?? '#3b82f6',
    numero: el.numero ?? el.num ?? null,
    size: el.size ?? 28,
    w: el.w ?? null,
    h: el.h ?? null,
    scaleX: el.scaleX ?? null,
    scaleY: el.scaleY ?? null,
    rotazione: el.rotazione ?? 0,
    length: el.length ?? null,
    wavy: el.wavy ?? false,
    x1: el.x1 ?? undefined,
    y1: el.y1 ?? undefined,
    x2: el.x2 ?? undefined,
    y2: el.y2 ?? undefined,
    points: Array.isArray(el.points) ? el.points.slice() : (el.points ?? null),
    text: el.text ?? null,
  }))
}

/**
 * Normalizza la lista di esercizi che arriva dall'API (o dal catalogo) per usarla nella pagina.
 * `nuovoId = true` quando gli esercizi nascono come oggetti NUOVI (copia tra giorni, catalogo): gli id
 * vanno rifatti perche' sono la `:key` del `v-for` delle card. Con due card allo stesso id Vue ne riusa
 * una, e la lavagna riusata e' quella che il guardiano di TacticalBoard (`canvasModifiedAt >
 * canvasLoadedAt`) rifiuta di ricaricare: l'allenamento copiato resterebbe vuoto a schermo senza nessun
 * errore in console.
 * `...e` sta in testa, non in coda: la pagina legge solo i campi elencati qui sotto, ma `loadEsercizi`
 * faceva cosi' e toglierlo significherebbe far sparire in silenzio un campo che qualcuno aggiunge domani.
 */
export function normalizzaEsercizi(caricati, { generaId, nuovoId = false, prefixe = 'copia_' } = {}) {
  return (caricati || []).map((e, idx) => ({
    ...e,
    id: nuovoId
      ? (generaId ? generaId(prefixe) : `${prefixe}${idx}`)
      : (e.id || (generaId ? generaId('loaded_') : String(idx))),
    ordine: idx + 1,
    titolo: e.titolo || '',
    descrizione: e.descrizione || '',
    focus: e.focus || '',
    spazio: e.spazio || '',
    tempo: e.tempo || '',
    campo_con_righe: e.campo_con_righe ?? 'full',
    elementi: normalizzaElementi(e.elementi, generaId),
  }))
}

/**
 * Unisce la lista del giorno aperto con quella del giorno scelto.
 *   modalita' 'aggiungi'    -> gli esercizi del giorno corrente restano, gli altri si aggiungono in coda
 *   modalita' 'sostituisci' -> il giorno corrente viene sostituito dagli esercizi della fonte
 *
 * Ritorna `{ esercizi, copiati, persi }`. Gli array in ingresso non crescono ne' si riordinano, e la fonte
 * non viene toccata per niente; l'unica cosa che viene SCRITTA negli oggetti del giorno corrente e'
 * `ordine`, che tanto il server ricalca per indice in `save_allenamento`. `persi` si conta PRIMA di buttarli
 * perche' e' il numero che il confirm deve nominare ("stai per togliere 3 esercizi") e dopo l'assegnazione
 * non sarebbe piu' recuperabile.
 *
 * Cosa fa (e non fa) la copia degli oggetti:
 *  - gli esercizi **della fonte** vengono ricostruiti con `normalizzaElementi(..., generaId)`, quindi id
 *    degli esercizi NUOVI, id degli elementi NUOVI e `points` copiato: senza questo, il giorno copiato e la
 *    lista della modale condividono gli stessi array e spostare un token in una card muove anche l'altra;
 *  - gli esercizi **del giorno corrente**, in modalita' 'aggiungi', sono gli STESSI oggetti di prima: le
 *    loro lavagne sono gia' montate e hanno lo stato dentro, e sostituire l'oggetto con un clone farebbe
 *    ripartire il `watch` di TacticalBoard a vuoto (o peggio, far scattare il guardiano sui lavori non
 *    salvati). L'unica cosa che cambia per loro e' `ordine`, che pero' tanto viene ricalcolato dal server.
 */
export function applicaCopia(target, fonte, modalita, { generaId } = {}) {
  const t = Array.isArray(target) ? target : []
  const f = Array.isArray(fonte) ? fonte : []
  const nuoviDa = (lista, idxDa) => lista.map((e, i) => ({
    ...e,
    id: generaId ? generaId('copia_') : `${'copia_'}${idxDa + i}`,
    ordine: idxDa + i + 1,
    elementi: normalizzaElementi(e.elementi, generaId),
  }))
  if (modalita === 'aggiungi') {
    const esercizi = t.concat(nuoviDa(f, t.length))
    esercizi.forEach((e, idx) => { e.ordine = idx + 1 })
    return { esercizi, copiati: f.length, persi: 0 }
  }
  if (modalita === 'sostituisci') {
    return { esercizi: nuoviDa(f, 0), copiati: f.length, persi: t.length }
  }
  // una modalita' scritta male NON deve diventare "aggiungi" per comodita': significa che il pulsante ha
  // perso l'argomento, e salvare comunque vorrebbe dire decidere il destino di un allenamento a caso
  throw new Error(`modalita' di copia sconosciuta: ${JSON.stringify(modalita)} (ammesse: aggiungi, sostituisci)`)
}

/**
 * I motivi per cui la copia non si puo' fare, detti PRIMA di premere. Un pulsante che sembra attivo e poi
 * risponde "copiati 0 esercizi" e' il modo in cui uno pensa che la funzione non funzioni.
 */
export function puoiCopiareDa({ dataFonte, dataTarget, nEserciziFonte }) {
  if (!dataFonte) return { ok: false, perche: 'scegli il giorno da cui copiare' }
  if (dataTarget && String(dataFonte) === String(dataTarget)) {
    return { ok: false, perche: "è già il giorno che hai aperto: non c'è niente da copiare" }
  }
  if (!Number(nEserciziFonte)) return { ok: false, perche: 'quel giorno non ha esercizi' }
  return { ok: true, perche: '' }
}
