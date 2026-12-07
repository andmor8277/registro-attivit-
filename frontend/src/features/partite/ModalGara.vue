<!-- Il modal di nuova/modifica gara di un torneo, estratto da Tornei.vue (punto #4 del piano di
     estrazioni). Stesso pattern di TorneoInternoModal: props in, emit fuori, blocco <style> proprio
     perche' un componente non eredita nessun CSS scoped dal padre -- e la base .modal-overlay arriva
     da global.css.

     La categoria della gara serve solo quando il torneo ne ha piu' d'una: con una sola iscritta il
     backend la deduce da solo, e chiederla ogni volta sarebbe rumore. Quando sono piu' d'una va
     chiesta per forza: indovinarla vorrebbe dire mettere la gara nel foglio sbagliato da consegnare. -->
<template>
  <Teleport to="body">
    <div v-if="show" class="modal-overlay" @click.self="chiudi">
      <div class="modal">
        <div class="modal-header">
          <h3>{{ gara ? 'Modifica gara' : 'Nuova gara' }}</h3>
          <button class="modal-close" @click="chiudi">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
              <line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/>
            </svg>
          </button>
        </div>
        <div class="modal-body">
          <div v-if="categorieDelTorneoGara().length > 1" class="form-group">
            <label>Categoria della gara *</label>
            <select v-model="formGara.categoria_id">
              <option :value="null" disabled>Seleziona…</option>
              <option v-for="c in categorieDelTorneoGara()" :key="c.id" :value="c.id">{{ etichettaCategoria(c) }}</option>
            </select>
          </div>
          <div v-else-if="categorieDelTorneoGara().length === 1" class="form-group">
            <label>Categoria della gara</label>
            <p class="suggerimento">{{ etichettaCategoria(categorieDelTorneoGara()[0]) }} — l'unica iscritta al torneo</p>
          </div>
          <div class="form-riga">
            <div class="form-group">
              <label>Numero</label>
              <input type="number" v-model="formGara.numero" min="1" placeholder="automatico" />
            </div>
            <div class="form-group">
              <label>Avversario</label>
              <input v-model="formGara.avversario" placeholder="es. Young Boys" />
            </div>
          </div>
          <div class="form-riga">
            <div class="form-group">
              <label>Data</label>
              <input type="date" v-model="formGara.data" />
            </div>
            <div class="form-group">
              <label>Ora inizio</label>
              <input v-model="formGara.ora" placeholder="10:30" />
            </div>
          </div>
          <div class="form-riga">
            <div class="form-group">
              <label>Appuntamento</label>
              <input v-model="formGara.ora_appuntamento" placeholder="09:45" />
            </div>
            <div class="form-group">
              <label>Campo</label>
              <input v-model="formGara.campo" placeholder="es. Campo 2 sintetico" />
            </div>
          </div>
          <div class="form-group">
            <label>Indirizzo</label>
            <input v-model="formGara.indirizzo" />
          </div>
          <div class="form-group">
            <label>Note</label>
            <textarea v-model="formGara.note" rows="2"></textarea>
          </div>
          <p v-if="erroreModal" class="messaggio errore">{{ erroreModal }}</p>
        </div>
        <div class="modal-footer">
          <button class="btn-secondary" @click="chiudi">Annulla</button>
          <button class="btn-primary" @click="salvaGara" :disabled="salvataggio">
            {{ salvataggio ? 'Salvataggio…' : 'Salva' }}
          </button>
        </div>
      </div>
    </div>
  </Teleport>
</template>

<script setup>
import { ref, watch } from 'vue'
import { aggiungiGaraTorneo, modificaGaraTorneo } from '../../api/index.js'
import { etichettaCategoria, categorieDel } from '../../core/utils/tornei.js'

const props = defineProps({
  show: { type: Boolean, default: false },
  torneo: { type: Object, default: null },   // il torneo a cui aggiungere/modificare la gara
  gara: { type: Object, default: null },     // null = nuova gara
  sezione: { type: Object, default: null },  // per riaprire il calendario ESATTAMENTE dove era:
                                             // con la pagina suddivisa per categorie la chiave e'
                                             // torneo+sezione, e "riapri il torneo" non riapre niente
                                             // (era il bug che faceva sparire il calendario dopo aver
                                             // salvato una gara)
  categorie: { type: Array, default: () => [] }
})
const emit = defineEmits(['close', 'salvata'])

const formGara = ref({})
const salvataggio = ref(false)
const erroreModal = ref('')

// Le categorie iscritte al torneo su cui si sta lavorando: e' la stessa lista che il calendario
// mostra, letta dal torneo passato all'apertura (mentre il modal e' aperto la pagina non si ricarica)
function categorieDelTorneoGara() {
  return categorieDel(props.torneo)
}

function apri() {
  erroreModal.value = ''
  const t = props.torneo
  const g = props.gara
  const sez = props.sezione
  // Con una sola categoria iscritta la si pre-seleziona: il backend la dedurrebbe comunque, ma
  // vederla scritta nel modal evita la sorpresa di una gara finita in un foglio non previsto.
  // Con piu' d'una si parte vuoti: scegliere noi sarebbe mettere la gara nel foglio sbagliato.
  const iscritte = categorieDel(t)
  const unaSola = iscritte.length === 1 ? Number(iscritte[0].id) : null
  // La sezione in cui si sta lavorando vince sul "una sola": aggiungere una gara dentro i Pulcini
  // vuol dire metterla nei Pulcini, anche se il torneo ne iscrive altre due. Non vale per la
  // sezione "Senza categoria", che di una categoria non ha niente
  const diSezione = sez && sez.catId && sez.catId !== '__nessuna__' ? Number(sez.catId) : null
  formGara.value = g
    ? {
        categoria_id: g.categoria_id ? Number(g.categoria_id) : (diSezione || unaSola),
        numero: g.numero, avversario: g.avversario || '', data: g.data || '', ora: g.ora || '',
        ora_appuntamento: g.ora_appuntamento || '', campo: g.campo || '',
        indirizzo: g.indirizzo || '', note: g.note || ''
      }
    : {
        categoria_id: diSezione || unaSola,
        numero: null, avversario: '', data: t.data_inizio || '', ora: '',
        ora_appuntamento: '', campo: '', indirizzo: '', note: ''
      }
}

watch(() => props.show, apri)

function chiudi() {
  emit('close')
}

async function salvaGara() {
  erroreModal.value = ''
  // Il controllo sta anche qui, e non solo nel backend, per non far premere "Salva" per niente:
  // con piu' categorie iscritte la gara senza categoria verrebbe rifiutata comunque
  const disponibili = categorieDelTorneoGara()
  if (disponibili.length > 1 && !formGara.value.categoria_id) {
    erroreModal.value = "Indica a quale categoria appartiene la gara: il torneo ne ha " + disponibili.length
    return
  }
  salvataggio.value = true
  const tid = props.torneo.id
  try {
    const corpo = {
      categoria_id: formGara.value.categoria_id ? Number(formGara.value.categoria_id) : null,
      numero: formGara.value.numero ? Number(formGara.value.numero) : null,
      avversario: formGara.value.avversario || null,
      data: formGara.value.data || null,
      ora: formGara.value.ora || null,
      ora_appuntamento: formGara.value.ora_appuntamento || null,
      campo: formGara.value.campo || null,
      indirizzo: formGara.value.indirizzo || null,
      note: formGara.value.note || null
    }
    if (props.gara) {
      await modificaGaraTorneo(tid, props.gara.id, corpo)
    } else {
      await aggiungiGaraTorneo(tid, corpo)
    }
    // il padre chiude il modal e riapre il calendario dove era, con il dato nuovo
    emit('salvata', { torneoId: tid, sezione: props.sezione })
  } catch (e) {
    erroreModal.value = e.response?.data?.detail || 'Errore nel salvataggio della gara'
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

@media (max-width: 560px) {
  .form-riga { flex-direction: column; gap: 0; }
  .modal { max-width: 100%; }
}
</style>
