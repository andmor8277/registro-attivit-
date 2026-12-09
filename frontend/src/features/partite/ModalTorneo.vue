<!-- Il modal di nuovo/modifica torneo, estratto da Tornei.vue (punto #4 del piano di estrazioni).
     Stesso pattern di TorneoInternoModal: props in (show, torneo, sezioneCatId, categorie,
     categorieOperative, categoriaFiltro), emit fuori (close, salvata, iscrizione-cambiata), blocco
     <style> proprio perche' un componente non eredita nessun CSS scoped dal padre -- e la base
     .modal-overlay arriva da global.css.

     Il titolo nomina la sezione da cui stai lavorando: e' lei a decidere chi compare nel menu del
     Mister, e un menu piu' corto del previsto senza una ragione scritta in alto sembra un bug della
     lista. -->
<template>
  <Teleport to="body">
    <div v-if="show" class="modal-overlay" @click.self="chiudi">
      <div class="modal">
        <div class="modal-header">
          <h3>{{ (torneo ? 'Modifica torneo' : 'Nuovo torneo') + (etichettaCategoriaLavoro ? ' — ' + etichettaCategoriaLavoro : '') }}</h3>
          <button class="modal-close" @click="chiudi">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
              <line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/>
            </svg>
          </button>
        </div>
        <div class="modal-body">
          <p v-if="!torneo" class="suggerimento">
            Con il torneo viene creata anche la Lista Tornei della categoria: il mister la trova
            già pronta in Liste Tornei.
          </p>
          <div class="form-group">
            <label>Torneo *</label>
            <input v-model="formTorneo.nome" placeholder="es. Torneo di Natale" />
          </div>
          <!-- CREAZIONE: le categorie che partecipano. Caselle e non menu a tendina perche' la
               scelta e' multipla: un torneo di stagione con Pulcini ed Esordienti dentro e' la
               norma, non l'eccezione, e col menu a tendina diventavano due tornei omonimi -->
          <div v-if="!torneo" class="form-group">
            <label>
              Categorie iscritte *
              <span class="conteggio">{{ (formTorneo.categorie_id || []).length }} scelte</span>
            </label>
            <div class="scelta-categorie">
              <label v-for="c in categorieOperative" :key="c.id" class="scelta-categoria">
                <input type="checkbox" :value="c.id" v-model="formTorneo.categorie_id" />
                <span>{{ etichettaCategoria(c) }}</span>
              </label>
            </div>
            <p class="suggerimento">
              Per ognuna viene creato il suo foglio giocatori, quello da consegnare all'organizzatore.
            </p>
          </div>

          <!-- MODIFICA: le categorie NON si toccano con la richiesta che rinomina il torneo (il
               PUT le ignora di proposito, perche' toglierne una significa gestire il suo foglio
               giocatori). Qui si usano le rotte dedicate, con le loro regole. -->
          <div v-else class="form-group">
            <label>Categorie iscritte</label>
            <div class="scelta-categorie">
              <span v-for="c in categorieDel(torneo)" :key="c.id" class="chip-categoria">
                {{ etichettaCategoria(c) }}
                <button type="button" class="chip-x" title="Rimuovi l'iscrizione" @click="togliCategoria(c)">✕</button>
              </span>
              <span v-if="!categorieDel(torneo).length" class="suggerimento">nessuna categoria iscritta</span>
            </div>
            <div class="aggiungi-categoria">
              <select v-model="nuovaCategoria">
                <option :value="null" disabled>Aggiungi categoria…</option>
                <option v-for="c in categorieNonIscritte" :key="c.id" :value="c.id">{{ etichettaCategoria(c) }}</option>
              </select>
              <button type="button" class="btn-secondary" :disabled="!nuovaCategoria || salvataggio" @click="aggiungiCategoria">
                Iscriviti
              </button>
            </div>
          </div>
          <div class="form-riga">
            <div class="form-group">
              <label>Dal</label>
              <input type="date" v-model="formTorneo.data_inizio" />
            </div>
            <div class="form-group">
              <label>Al</label>
              <input type="date" v-model="formTorneo.data_fine" />
            </div>
          </div>
          <div class="form-group">
            <label>Luogo / struttura</label>
            <input v-model="formTorneo.luogo" placeholder="es. Palazzetto di Via Roma" />
          </div>
          <div class="form-group">
            <label>Organizzatore</label>
            <input v-model="formTorneo.organizzatore" placeholder="es. Società X" />
          </div>
          <!-- Il referente del torneo, UNA persona per il torneo intero e non una per categoria:
               l'organizzatore chiama un numero solo la mattina, e con le gare su due categorie il
               mister della singola gara non dice chi risponde del torneo. Stessa UX del weekend:
               menu a tendina + "manuale" per chi non ha un account -->
          <div class="form-group">
            <label>Mister del torneo</label>
            <select v-model="misterScelta" @change="cambioMister">
              <option value="">— da assegnare —</option>
              <option v-for="m in misterDisponibili" :key="m.id" :value="String(m.id)">
                {{ m.cognome }}{{ m.nome ? ' ' + m.nome : '' }}{{ m.cellulare ? ' (' + m.cellulare + ')' : '' }}
              </option>
              <!-- Il referente salvato puo' non essere piu' tra i responsabili delle categorie:
                   senza questa voce il menu sarebbe vuoto su un torneo che il mister ce l'ha -->
              <option v-if="misterFuoriLista" :value="String(misterFuoriLista.id)">
                {{ misterFuoriLista.nome }} ({{ misterFuoriLista.motivo }})
              </option>
              <option value="__manuale__">✏️ Inserisci manualmente (non censito)…</option>
            </select>
            <div v-if="misterScelta === '__manuale__'" class="mister-manuale">
              <input v-model="formTorneo.mister_manuale" maxlength="100"
                     placeholder="Nome e cognome (es. Mario Rossi)" />
            </div>
            <p class="suggerimento">{{ suggerimentoMister }}</p>
          </div>
          <div class="form-group">
            <label>Note</label>
            <textarea v-model="formTorneo.descrizione" rows="3"
                      placeholder="quote, orari di arrivo, documenti richiesti…"></textarea>
          </div>
          <p v-if="erroreModal" class="messaggio errore">{{ erroreModal }}</p>
        </div>
        <div class="modal-footer">
          <button class="btn-secondary" @click="chiudi">Annulla</button>
          <button class="btn-primary" @click="salvaTorneo" :disabled="salvataggio">
            {{ salvataggio ? 'Salvataggio…' : 'Salva' }}
          </button>
        </div>
      </div>
    </div>
  </Teleport>
</template>

<script setup>
// Il referente e' UNO per il torneo intero, non uno per categoria: l'organizzatore chiama un numero
// solo la mattina della domenica, e con le gare su due categorie il mister della singola gara (che
// nel weekend esiste gia') non dice chi risponde del torneo.
//
// La lista viene dagli STESSI responsabili di categoria che usa la programmazione partite del
// weekend, non dalla tabella allenatori: quella tabella in produzione e' vuota (zero righe,
// verificato sul DB di PROD e DEV), quindi un menu attaccato a quella non avrebbe mai offerto un
// nome e sarebbe rimasta solo la voce "manuale".
import { ref, computed, watch } from 'vue'
import {
  creaTorneo, aggiornaTorneo, iscriviCategoriaTorneo, rimuoviCategoriaTorneo,
  getCategoriaResponsabili, getTorneo
} from '../../api/index.js'
import { etichettaCategoria, categorieDel } from '../../core/utils/tornei.js'
import { conferma } from '../../composables/useConfirm.js'

const props = defineProps({
  show: { type: Boolean, default: false },
  torneo: { type: Object, default: null },      // null = creazione; in modifica il padre lo aggiorna
                                                // dopo ogni iscrizione/rimozione (emit 'iscrizione-cambiata')
  sezioneCatId: { type: Number, default: null }, // la categoria della sezione da cui e' stato aperto:
                                                 // e' lei a decidere chi finisce nel menu del Mister
  categorie: { type: Array, default: () => [] },
  categorieOperative: { type: Array, default: () => [] },
  categoriaFiltro: { type: [Number, String], default: '' }
})
const emit = defineEmits(['close', 'salvata', 'iscrizione-cambiata'])

const formTorneo = ref({})
// La categoria da iscrivere nel modal di modifica: niente di selezionato finche' non si sceglie
const nuovaCategoria = ref(null)
// '', l'id come stringa, o '__manuale__': lo stesso pattern del weekend
const misterScelta = ref('')
const misterPerCategoria = ref({})
const salvataggio = ref(false)
const erroreModal = ref('')

// L'etichetta da mostrare accanto al menu: dire "le persone delle categorie iscritte" quando poi il
// menu ne mostra solo una parte e' il genere di frase che fa scegliere la persona sbagliata
const etichettaCategoriaLavoro = computed(() => {
  const id = props.sezioneCatId
  if (!id) return ''
  const c = (props.categorie || []).find(x => String(x.id) === String(id))
  return c ? etichettaCategoria(c) : `categoria ${id}`
})

// Le categorie a cui il mister deve appartenere: la categoria della sezione in cui si sta lavorando
// (se e fra quelle del torneo), altrimenti quelle gia' iscritte in modifica o quelle spuntate in
// creazione. Non si chiedono i responsabili di tutte le categorie della societa' a ogni apertura di
// pagina: sono N richieste per un menu che serve solo a modal aperto
const categorieDelModal = computed(() => {
  const lav = props.sezioneCatId ? String(props.sezioneCatId) : null
  const candidate = props.torneo
    ? categorieDel(props.torneo)
    : (formTorneo.value.categorie_id || []).map(Number).map(id => ({ id }))
  // La categoria di lavoro vale solo se il torneo la contempla davvero: aprirlo da un altro punto
  // (o un filtro cambiato dopo) non deve far sparire le altre persone dal menu
  if (lav && candidate.some(c => String(c.id) === lav)) return [{ id: Number(lav) }]
  return candidate
})

const misterDisponibili = computed(() => {
  const visti = new Map()
  for (const c of categorieDelModal.value) {
    for (const r of (misterPerCategoria.value[String(c.id)] || [])) {
      if (!visti.has(r.id)) visti.set(r.id, r)
    }
  }
  // per cognome, come il weekend: due "Rossi" in fila sono due voci da indovinare, e qui accanto
  // al cognome esce anche il nome
  return [...visti.values()]
    .sort((a, b) => String(a.cognome || '').localeCompare(String(b.cognome || '')))
})

// Cosa nominare nel suggerimento: in modifica la sezione da cui hai aperto il modal, in creazione
// le categorie spuntate. Dire "le persone delle categorie iscritte" quando ne hai spuntata una sola
// non fa capire da dove arriva la lista, e chi crea il torneo non ha modo di accorgersi se il menu
// sta guardando la categoria sbagliata
const doveMenuTesto = computed(() => {
  if (etichettaCategoriaLavoro.value) return etichettaCategoriaLavoro.value
  return categorieDelModal.value
    .map(c => etichettaCategoria((props.categorie || []).find(x => String(x.id) === String(c.id)) || c))
    .join(' e ')
})

const suggerimentoMister = computed(() => {
  if (misterScelta.value === '__manuale__') return 'Verrà stampato nel PDF così com\'è scritto.'
  // Senza categorie non c'e' nessun menu da offrire, e dirlo e' diverso da "non ce ne sono": qui la
  // lista e' vuota perche' non hai ancora detto per chi la vuoi
  if (!categorieDelModal.value.length) return 'Spunta una categoria: il menu offre i mister di quella categoria.'
  if (misterDisponibili.value.length) return `I mister e gli amministrativi di ${doveMenuTesto.value}.`
  return `Nessun responsabile censito per ${doveMenuTesto.value}: scegli "Inserisci manualmente".`
})

// Il mister salvato puo' non essere piu' tra i responsabili delle categorie: cambia l'assegnazione
// di categoria, o il responsabile scioglie un'iscrizione. Senza questa opzione il menu si dipinge
// VUOTO mentre il torneo un referente ce l'ha, e chi apre il modal per cambiare il luogo vede
// "da assegnare" e con il prossimo Salva lo perde davvero. L'opzione si aggiunge solo quando le
// categorie sono gia' state lette, altrimenti per un attimo ogni mister salvato sembrerebbe "fuori
// lista" mentre le richieste sono ancora in volo
const misterFuoriLista = computed(() => {
  const id = misterScelta.value
  if (!id || id === '__manuale__') return null
  const categorie = categorieDelModal.value
  if (!categorie.length) return null
  if (!categorie.every(c => String(c.id) in misterPerCategoria.value)) return null
  if (misterDisponibili.value.some(m => String(m.id) === String(id))) return null
  const nome = (props.torneo && props.torneo.mister_nome) || `persona ${id}`
  // Il motivo va detto bene: con il menu ristretto alla sezione, un mister degli Esordienti aperto
  // dalla sezione dei Pulcini NON e' "un responsabile che non c'e' piu'", e' uno di un'altra
  // categoria. Scriverlo male fa pensare a un dato perso e induce a sostituirlo
  return { id, nome, motivo: `non e' tra i responsabili di ${doveMenuTesto.value}` }
})

const categorieNonIscritte = computed(() => {
  const gia = new Set(categorieDel(props.torneo).map(c => Number(c.id)))
  return props.categorieOperative.filter(c => !gia.has(Number(c.id)))
})

async function caricaMister(ids) {
  const mancanti = [...new Set((ids || []).map(String))].filter(id => !(id in misterPerCategoria.value))
  await Promise.all(mancanti.map(async id => {
    try {
      const res = await getCategoriaResponsabili(Number(id))
      // i dirigenti non guidano le squadre: il weekend li esclude dallo stesso menu, e qui il
      // backend li accetterebbe comunque (valida solo che sia una persona della societa')
      misterPerCategoria.value[id] = (res.data || []).filter(r => r.ruolo !== 'dirigente')
    } catch (e) {
      // un fallimento qui non deve lasciare il modal senza menu ne' impedire di salvare il torneo:
      // il campo resta compilabile a mano
      misterPerCategoria.value[id] = []
    }
  }))
}

function cambioMister() {
  // le due fonti si escludono a vicenda, e la scelta si fa qui per non mandare al backend un
  // payload con entrambe: lo rifiuterebbe con un 400, ma l'utente lo vedrebbe solo dopo un click
  // che sembrava riuscito
  const manuale = misterScelta.value === '__manuale__'
  formTorneo.value.mister_id = manuale || !misterScelta.value ? null : Number(misterScelta.value)
  if (!manuale) formTorneo.value.mister_manuale = ''
  // ^  se si sceglie una persona dal menu, il nome scritto a mano prima non deve restare nel form:
  //    il backend li vuole uno dei due, non entrambi
}

// Spuntando una categoria nuova il menu deve offrire anche le sue persone: senza questo, il
// responsabile iscrive gli Esordienti e nel menu restano solo i mister dei Pulcini
watch(() => [...(formTorneo.value.categorie_id || [])], ids => { caricaMister(ids) })

function apri() {
  erroreModal.value = ''
  nuovaCategoria.value = null
  const t = props.torneo
  formTorneo.value = t
    ? {
        nome: t.nome, data_inizio: t.data_inizio || '',
        data_fine: t.data_fine || '', luogo: t.luogo || '', organizzatore: t.organizzatore || '',
        descrizione: t.descrizione || '',
        mister_id: t.mister_id || null, mister_manuale: t.mister_manuale || ''
      }
    : {
        nome: '',
        // da Scelta.vue si arriva con la categoria gia' in testa: pre-selezione la sua, altrimenti
        // si parte vuoti e si lascia scegliere chi iscrive
        categorie_id: props.categoriaFiltro ? [Number(props.categoriaFiltro)] : [],
        data_inizio: '', data_fine: '', luogo: '', organizzatore: '', descrizione: '',
        mister_id: null, mister_manuale: ''
      }
  // Il menu riparte da quello che c'e' gia' scritto: un torneo con il mister a mano deve riaprirsi
  // con "manuale" selezionato e il nome dentro, non con il menu vuoto che sembrerebbe perso
  misterScelta.value = (formTorneo.value.mister_manuale || '').trim()
    ? '__manuale__'
    : (formTorneo.value.mister_id ? String(formTorneo.value.mister_id) : '')
  caricaMister(categorieDelModal.value.map(c => c.id))
}

watch(() => props.show, apri)

function chiudi() {
  emit('close')
}

async function salvaTorneo() {
  erroreModal.value = ''
  if (!formTorneo.value.nome?.trim()) { erroreModal.value = "Il nome del torneo e' obbligatorio"; return }
  const scelte = (formTorneo.value.categorie_id || []).map(Number)
  if (!props.torneo && !scelte.length) {
    erroreModal.value = 'Seleziona almeno una categoria: senza categorie il torneo non ha squadre'
    return
  }
  // "manuale" senza nome non e' un torneo senza mister: e' un nome perso per strada. Lasciarlo
  // passare significherebbe svuotare il campo senza che nessuno lo dica, e il PDF uscirebbe senza
  // referente mentre lo schermo mostrava la voce selezionata
  if (misterScelta.value === '__manuale__' && !(formTorneo.value.mister_manuale || '').trim()) {
    erroreModal.value = 'Scrivi il nome del mister, o scegli una persona dal menu'
    return
  }
  salvataggio.value = true
  try {
    const corpo = {
      nome: formTorneo.value.nome.trim(),
      data_inizio: formTorneo.value.data_inizio || null,
      data_fine: formTorneo.value.data_fine || null,
      luogo: formTorneo.value.luogo || null,
      organizzatore: formTorneo.value.organizzatore || null,
      descrizione: formTorneo.value.descrizione || null,
      // uno solo dei due, come deciso dal menu: il backend rifiuta chi li manda entrambi
      mister_id: misterScelta.value && misterScelta.value !== '__manuale__'
        ? Number(misterScelta.value) : null,
      mister_manuale: misterScelta.value === '__manuale__'
        ? (formTorneo.value.mister_manuale || '').trim() : null
    }
    if (props.torneo) {
      // niente categorie nel corpo: le gestiscono le rotte dedicate, con le loro regole
      await aggiornaTorneo(props.torneo.id, corpo)
      // il padre mostra il banner, chiude il modal e ricarica la pagina
      emit('salvata', 'Torneo aggiornato')
    } else {
      const n = scelte.length
      await creaTorneo({ ...corpo, categorie_id: scelte })
      emit('salvata', n === 1
        ? 'Torneo creato: il foglio giocatori della categoria e gia'
          + ' pronto in Liste Tornei'
        : `Torneo creato con ${n} categorie: i ${n} fogli giocatori sono gia' pronti in Liste Tornei`)
    }
  } catch (e) {
    erroreModal.value = e.response?.data?.detail || 'Errore nel salvataggio del torneo'
  } finally {
    salvataggio.value = false
  }
}

// Iscrivere una categoria a un torneo gia' creato porta con se' il suo foglio giocatori: lo fa il
// backend nello stesso transaction, il padre ricarica la pagina per mostrarlo
async function aggiungiCategoria() {
  if (!nuovaCategoria.value || !props.torneo) return
  erroreModal.value = ''
  salvataggio.value = true
  try {
    await iscriviCategoriaTorneo(props.torneo.id, Number(nuovaCategoria.value))
    emit('iscrizione-cambiata', 'Categoria iscritta: il suo foglio giocatori e gia'
      + ' pronto in Liste Tornei')
    nuovaCategoria.value = null
  } catch (e) {
    erroreModal.value = e.response?.data?.detail || "Errore nell'iscrizione della categoria"
  } finally {
    salvataggio.value = false
  }
}

async function togliCategoria(c) {
  if (!props.torneo) return
  const t = props.torneo
  // Si chiedono le gare davvero invece di leggere la cache: se il calendario non era mai stato
  // aperto la cache e' vuota, e leggerla avrebbe detto "nessun rischio" senza saperlo
  let gare = null
  try {
    const res = await getTorneo(t.id)
    gare = (res.data.gare || []).filter(g => Number(g.categoria_id) === Number(c.id)).length
  } catch (e) {
    gare = null
  }
  // Il backend rifiuta l'operazione se resterebbero gare orfane: dirlo qui, prima del click, costa
  // una domanda in meno a chi altrimenti si ritrova un errore senza capire da dove viene. E quando
  // non e' stato possibile saperlo, la domanda lo dice invece di far finta di niente
  const avvertenza = gare === null
    ? "\nNon ho potuto verificare il calendario: se questa categoria ha gare, il backend la rifiutera'."
    : gare
      ? `\nIl backend la rifiutera': questa categoria ha ${gare} ${gare === 1 ? 'gara' : 'gare'} nel calendario.`
      : "\nIl foglio giocatori di questa categoria restera' in Liste Tornei, non verra' cancellato."
  if (!(await conferma({
    titolo: `Rimuovere ${etichettaCategoria(c)} dal torneo "${t.nome}"?`,
    messaggio: avvertenza.trim(),
    confermaLabel: 'Rimuovi',
    pericoloso: true,
  }))) return
  salvataggio.value = true
  try {
    await rimuoviCategoriaTorneo(t.id, Number(c.id))
    emit('iscrizione-cambiata', 'Iscrizione rimossa')
  } catch (e) {
    erroreModal.value = e.response?.data?.detail || "Errore nella rimozione dell'iscrizione"
  } finally {
    salvataggio.value = false
  }
}
</script>

<style scoped>
/* Il chrome del modal e' la variante di questa pagina (Tornei.vue): la base .modal-overlay e' in
   global.css, qui restano box, testata, corpo e piede. Stesse regole che erano nel padre. */
.modal {
  background: var(--color-surface); border: 1px solid var(--color-border);
  border-radius: 16px; width: 92%; max-width: 460px; max-height: 90vh;
  display: flex; flex-direction: column; box-shadow: var(--shadow);
}
.modal-header {
  display: flex; align-items: center; justify-content: space-between;
  padding: 1.25rem 1.5rem 0.75rem;
}
.modal-header h3 { font-size: 1.125rem; font-weight: 700; color: var(--color-text); margin: 0; }
.modal-close {
  background: transparent; border: none; color: var(--color-text-muted); cursor: pointer; padding: 0.25rem;
  display: flex; align-items: center;
}
.modal-close:hover { color: var(--color-text); }
.modal-close svg { width: 20px; height: 20px; }
.modal-body { padding: 0 1.5rem; overflow-y: auto; }
.modal-footer {
  display: flex; justify-content: flex-end; gap: 0.5rem; padding: 1rem 1.5rem 1.25rem;
}
.suggerimento {
  font-size: 0.75rem; color: var(--color-info); background: var(--color-info-soft);
  border-left: 2px solid var(--color-info); padding: 0.5rem 0.625rem;
  border-radius: 6px; margin: 0 0 1rem;
}
.messaggio { padding: 0.5rem 0.75rem; border-radius: var(--radius-md, 8px); font-size: 0.8125rem; margin-bottom: 0.75rem; }
.messaggio.errore { background: var(--color-primary-soft); color: var(--color-error); }

.form-group { margin-bottom: 0.875rem; flex: 1; }
.form-group label {
  display: block; font-size: 0.75rem; font-weight: 600;
  color: var(--color-text-muted); margin-bottom: 0.3125rem;
}
.form-group input, .form-group select, .form-group textarea {
  width: 100%; padding: 0.5625rem 0.75rem; border: 1px solid var(--color-border);
  border-radius: 10px; background: var(--color-surface); color: var(--color-text);
  font-size: 0.875rem; box-sizing: border-box; font-family: inherit;
}
.form-group input:focus, .form-group select:focus, .form-group textarea:focus {
  outline: none; border-color: var(--color-primary);
}
/* Le opzioni del menu a tendina si dipingono da sole, fuori dal flusso della pagina: lasciarle
   scritte per un tema scuro dava un menu nero con testo chiarissimo su un'app bianca */
.form-group select option { background: var(--color-surface); color: var(--color-text); }
.form-group textarea { resize: vertical; }
.form-riga { display: flex; gap: 0.75rem; }

.btn-primary {
  display: flex; align-items: center; gap: 0.375rem; padding: 0.5rem 1rem; border: none;
  border-radius: 10px; background: var(--color-primary); color: white; font-size: 0.8125rem;
  font-weight: 600; cursor: pointer;
}
.btn-primary:hover:not(:disabled) { background: var(--color-primary-dark); }
.btn-primary:disabled { opacity: 0.6; cursor: wait; }
.btn-secondary {
  padding: 0.5rem 1rem; border: 1px solid var(--color-border-strong);
  border-radius: 10px; background: transparent; color: var(--color-text-secondary); font-size: 0.8125rem; cursor: pointer;
}
.btn-secondary:hover { color: var(--color-text); background: var(--color-slate-soft); }

.scelta-categorie {
  display: flex; flex-wrap: wrap; gap: 0.375rem; max-height: 11rem; overflow-y: auto;
  padding: 0.5rem; border: 1px solid var(--color-border);
  border-radius: 10px; background: var(--color-bg);
}
.scelta-categoria {
  display: flex; align-items: center; gap: 0.3125rem; padding: 0.25rem 0.5rem;
  border-radius: 999px; background: var(--color-surface); border: 1px solid var(--color-border);
  cursor: pointer;
  font-size: 0.75rem; font-weight: 500; color: var(--color-text-secondary); margin: 0;
}
.scelta-categoria:hover { border-color: var(--color-primary); color: var(--color-primary); }
.scelta-categoria input[type="checkbox"] {
  width: auto; padding: 0; margin: 0; accent-color: var(--color-primary); cursor: pointer;
}
.conteggio { font-weight: 500; color: var(--color-info); margin-left: 0.25rem; }
.chip-categoria {
  display: inline-flex; align-items: center; gap: 0.3125rem; padding: 0.25rem 0.5rem;
  border-radius: 999px; font-size: 0.75rem; font-weight: 600;
  background: var(--color-info-soft); color: var(--color-info);
}
.chip-x {
  border: none; background: transparent; color: inherit; cursor: pointer;
  font-size: 0.75rem; line-height: 1; padding: 0 0.1875rem; border-radius: 999px;
}
.chip-x:hover { background: var(--color-primary-soft); color: var(--color-error); }
.aggiungi-categoria { display: flex; gap: 0.5rem; margin-top: 0.5rem; align-items: flex-end; }
.aggiungi-categoria select { flex: 1; }
.aggiungi-categoria .btn-secondary { white-space: nowrap; }
.mister-manuale { margin-top: 0.375rem; }

@media (max-width: 560px) {
  .form-riga { flex-direction: column; gap: 0; }
  .modal { max-width: 100%; }
  .aggiungi-categoria { flex-direction: column; align-items: stretch; }
}
</style>
