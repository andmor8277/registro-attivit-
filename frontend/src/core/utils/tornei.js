/**
 * Funzioni pure sui tornei, condivise da Tornei.vue e dai suoi modal estratti
 * (ModalTorneo, ModalGara, ModalConvocazione). Niente Vue, niente API: trasformazioni
 * su dati, testabili da node come spogliatoi.js e convocazioni.js.
 */

// Etichetta "2012 - Esordienti", il formato gia' usato in ProgrammazionePartite.vue. Senza l'anno
// le due "Esordienti" della societa' sembrano la stessa voce e il responsabile iscrive il torneo
// alla categoria sbagliata, con la lista dei giocatori gia' creata dietro di esso
export function etichettaCategoria(c) {
  if (!c) return 'categoria'
  return c.anno ? `${c.anno} - ${c.nome}` : c.nome
}

// ------------------------------------------------------- categorie e fogli di un torneo
// Un torneo iscrive N categorie. `t.categoria_id` e' solo la "prima", il ricordo del tempo in cui
// di categorie ne esisteva una sola: le liste della pagina leggono `t.categorie`, che e' la verita',
// e ripiegano sul vecchio campo solo se il backend e' piu' vecchio della migrazione.
export function categorieDel(t) {
  if (!t) return []
  if (Array.isArray(t.categorie)) return t.categorie
  return t.categoria_id ? [{ id: Number(t.categoria_id), nome: null, anno: null }] : []
}

// La categoria di una gara di torneo: la stessa regola del backend, anticipata lato client per non
// far aprire un modal che verrebbe rifiutato (e per spegnere il pulsante Convoca con il motivo,
// nel calendario). Con piu' categorie iscritte e la gara senza categoria, scegliere noi
// significherebbe convocare i Pulcini per la gara degli Esordienti: il backend risponde 400.
export function categoriaDellaGara(t, g) {
  if (g && g.categoria_id) return Number(g.categoria_id)
  const iscritte = categorieDel(t)
  return iscritte.length === 1 ? Number(iscritte[0].id) : null
}
