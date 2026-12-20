<!-- Il modal della convocazione di UNA gara di torneo, estratto da Tornei.vue (punto #4 del piano
     di estrazioni). Stesso pattern di TorneoInternoModal: props in (show, torneo, gara, sezione,
     categorie), emit fuori (close, salvata), blocco <style> proprio perche' un componente non
     eredita nessun CSS scoped dal padre -- e la base .modal-overlay arriva da global.css.

     Cio' che NON si chiede qui: i dati logistici (avversario, campo, orari). Arrivano dalla gara
     del torneo, che e' l'unica fonte. Renderli modificabili qui avrebbe creato un secondo posto
     dove correggere l'orario della domenica, con il calendario che dice una cosa e il foglio
     un'altra. Le righe sopra alla griglia NON sono campi da compilare: sono la gara letta e basta. -->
<template>
  <Teleport to="body">
    <div v-if="show" class="modal-overlay" @click.self="chiudi">
      <div class="modal modal-conv">
        <div class="modal-header">
          <div>
            <h3>Convocazione — {{ gara?.avversario || 'Gara' }}</h3>
            <p class="conv-sottotitolo">
              {{ torneo?.nome }} · {{ convEtichettaCategoria }}
            </p>
          </div>
          <button class="modal-close" @click="chiudi" title="Chiudi">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="18" height="18">
              <line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/>
            </svg>
          </button>
        </div>

        <div class="modal-body">
          <div v-if="convCaricamento" class="stato piccolo">Carico i giocatori…</div>

          <template v-else>
            <p class="conv-logistica">
              <span v-if="gara?.data">{{ formatoData(gara.data) }}</span>
              <span v-if="gara?.ora">inizio {{ gara.ora }}</span>
              <span v-if="gara?.ora_appuntamento">appuntamento {{ gara.ora_appuntamento }}</span>
              <span v-if="gara?.campo">{{ gara.campo }}<template v-if="gara?.indirizzo"> — {{ gara.indirizzo }}</template></span>
            </p>

            <!-- Gara gia' convocata dentro il foglio del weekend: qui si legge, la scrittura e' la
                 pagina Convocazioni. Mostrare un foglio vuoto editabile che il backend rifiuterebbe
                 al salvataggio era esattamente il "non mi salva" del 20/12/2026 -->
            <p v-if="convSolaLettura" class="conv-avviso">
              Questa gara e' convocata nel foglio del weekend<template v-if="convWeekendNome"> «{{ convWeekendNome }}»</template>:
              la convocazione si modifica dalla pagina <strong>Convocazioni</strong>.
            </p>

            <div class="conv-colonna">
              <h4 class="conv-titolo">Convocati ({{ convConvocati.length }})</h4>
              <p v-if="!convConvocati.length" class="suggerimento">
                {{ convSolaLettura
                   ? 'Nessuno convocato: la convocazione di questa gara si fa dalla pagina Convocazioni.'
                   : 'Nessuno convocato ancora. Aggiungi i giocatori dalla lista qui sotto.' }}
              </p>
              <div v-for="(c, i) in convConvocatiDettaglio" :key="c.persona.id" class="conv-riga"
                   :class="{ assente: convAssenti.includes(c.persona.id) }">
                <span class="conv-pos">{{ c.posizione }}</span>
                <span class="conv-nome">{{ c.persona.cognome }} {{ c.persona.nome }}</span>
                <span v-if="!convSolaLettura" class="conv-ordinamento">
                  <button class="btn-mini" @click="spostaConvocato(i, -1)" :disabled="i === 0" title="Sposta su">▲</button>
                  <button class="btn-mini" @click="spostaConvocato(i, 1)" :disabled="i === convConvocatiDettaglio.length - 1" title="Sposta giù">▼</button>
                </span>
                <button v-if="!convSolaLettura" class="btn-mini leva" :class="{ on: convAssenti.includes(c.persona.id) }"
                        @click="scambiaAssente(c.persona.id)"
                        title="Segna presente o assente in gara">
                  {{ convAssenti.includes(c.persona.id) ? 'assente' : 'presente' }}
                </button>
                <button v-if="!convSolaLettura" class="btn-mini pericolo" @click="togliConvocato(c.persona.id)" title="Togli dalla convocazione">✕</button>
              </div>
            </div>

            <div v-if="!convSolaLettura" class="conv-colonna">
              <h4 class="conv-titolo">Da convocare ({{ convNonConvocati.length }})</h4>
              <p v-if="convListaNome" class="conv-lista-note" :title="'Roster: la lista bloccata consegnata all\'organizzatore'">
                Lista bloccata: {{ convListaNome }}
              </p>
              <input v-model="convRicerca" class="conv-ricerca" placeholder="Cerca per cognome o nome…" />
              <div v-for="p in convNonConvocati" :key="p.id" class="conv-riga">
                <span class="conv-nome">{{ p.cognome }} {{ p.nome }}</span>
                <button class="btn-mini primario" @click="convoca(p.id)">+ Convoca</button>
              </div>
            </div>

            <div class="form-group">
              <label>Note del foglio</label>
              <textarea v-model="convNota" rows="2" placeholder="Es. ritrovo al campo, portare la maglia rossa…"></textarea>
            </div>

            <p v-if="erroreConv" class="messaggio errore">{{ erroreConv }}</p>
          </template>
        </div>

        <div class="modal-footer">
          <button class="btn-secondary" @click="chiudi">Annulla</button>
          <!-- Il foglio esce da QUI, accanto a chi lo ha appena guardato: un pulsante sul calendario
               avrebbe esportato un foglio che nessuno aveva aperto. Per questo e' un .btn-esporta e non
               un .btn-secondary: quella classe ha la regola :disabled, l'altra no, e un pulsante spento
               che sembra acceso e' il difetto gia' visto sulla riga "Senza categoria" -->
          <button class="btn-esporta" @click="esportaConvocazionePDF()"
                  :disabled="convExport || convCaricamento || convSalvataggio || !convConvocati.length"
                  :title="!convConvocati.length
                          ? 'Nessun giocatore convocato: il foglio uscirebbe vuoto'
                          : 'Il foglio di convocazione in PDF: lo stesso documento della pagina Convocazioni'">
            {{ convExport ? 'Genero…' : 'Foglio convocazione (PDF)' }}
          </button>
          <!-- Stesso identico foglio, consegnato come immagine: nasce dai byte del PDF, quindi ha
               dentro gli stessi ragazzi e gli stessi orari. E' quella che i genitori si aprono in
               chat senza dover scaricare un PDF -->
          <button class="btn-esporta" @click="esportaConvocazionePDF('jpeg')"
                  :disabled="convExport || convCaricamento || convSalvataggio || !convConvocati.length"
                  :title="!convConvocati.length
                          ? 'Nessun giocatore convocato: il foglio uscirebbe vuoto'
                          : 'Condividi il foglio di convocazione come immagine (WhatsApp, messaggi): e\' l\'immagine del PDF. Si salva come .jpg'">
            {{ convExport ? 'Genero…' : 'Foglio convocazione (immagine)' }}
          </button>
          <button class="btn-primary" @click="salvaConvocazione"
                  :disabled="convSalvataggio || convCaricamento || convSolaLettura"
                  :title="convSolaLettura
                          ? 'La convocazione di questa gara si modifica dalla pagina Convocazioni'
                          : 'Salva il foglio di convocazione di questa gara'">
            {{ convSalvataggio ? 'Salvataggio…' : 'Salva convocazione' }}
          </button>
        </div>
      </div>
    </div>
  </Teleport>
</template>

<script setup>
// Un foglio per OGNI gara del calendario: il backend ne tiene uno per `tornei_gara_id`, riaprire non
// ne crea un secondo. Il meccanismo dei convocati non e' importabile da Convocazioni.vue: quella
// pagina e' una SFC senza nessun export e con 1484 righe di CSS scoped. Qui si riprende la stessa
// IDEA (chi e' convocato, in che ordine, chi e' segnato assente) in una forma proporzionata a una
// gara sola.
import { ref, computed, watch } from 'vue'
import {
  getPersone, getConvocazione, getConvocazioneDiGaraTorneo, creaConvocazioneTorneo, salvaConvocazioneTorneo,
  getListeTorneo, getGiocatoriLista
} from '../../api/index.js'
// IL FOGLIO DI CONVOCAZIONE, la stessa funzione che usa la pagina Convocazioni il venerdi'. Non se ne
// scrive una seconda copia qui: due fogli di stile sono due documenti che il giorno dopo non si
// assomigliano piu', e in chat sembrano di due associazioni diverse
import { esportaFoglioConvocazione } from '../../core/utils/pdfConvocazione.js'
import { senzaSecondi, formatoData } from '../../core/utils/date.js'
import { etichettaCategoria, categorieDel, categoriaDellaGara } from '../../core/utils/tornei.js'
import { useStore } from '../../store.js'

const props = defineProps({
  show: { type: Boolean, default: false },
  torneo: { type: Object, default: null },   // il torneo, per dirlo nell'intestazione
  gara: { type: Object, default: null },     // la riga di tornei_gara
  sezione: { type: Object, default: null },  // per riaprire il calendario dove era, come per le gare
  categorie: { type: Array, default: () => [] }
})
const emit = defineEmits(['close', 'salvata'])

const { societaAttiva, stagioneCorrente } = useStore()

const convId = ref(null)              // id del foglio (convocazioni.id), null finche' non si crea
const convNota = ref('')
const convConvocati = ref([])         // persona_id in ordine: l'ordine a schermo E' l'ordine salvato
const convAssenti = ref([])           // persona_id marcati "non presente"
const convRoster = ref([])            // i tesserati della categoria della gara
const convRicerca = ref('')
const convCaricamento = ref(false)
const convSalvataggio = ref(false)
const convExport = ref(false)         // mentre il foglio si genera, perche' jsPDF ci mette un secondo
const erroreConv = ref('')
// Il nome della lista bloccata da cui si convoca, se il torneo ne ha una per la categoria della
// gara: e' l'etichetta che dice al mister DA DOVE sta scegliendo. Vuota = il torneo non ha lista
// e il roster resta l'intero tesserato della categoria (tornei vecchi, com'era)
const convListaNome = ref('')
// La gara e' gia' convocata DENTRO il foglio del weekend: il modal si apre in sola lettura con i
// convocati gia' scritti e il rimando alla pagina Convocazioni, invece di far rifare il lavoro su
// un foglio vuoto e rifiutarlo al salvataggio (il "non mi salva" del 20/12/2026)
const convSolaLettura = ref(false)
const convWeekendNome = ref('')

const convNonConvocati = computed(() => {
  const q = convRicerca.value.trim().toLowerCase()
  return convRoster.value
    .filter(p => !convConvocati.value.includes(p.id))
    .filter(p => !q || (`${p.cognome} ${p.nome}`).toLowerCase().includes(q))
    .sort((a, b) => String(a.cognome).localeCompare(String(b.cognome), 'it', { sensitivity: 'base' }))
})

const convConvocatiDettaglio = computed(() =>
  convConvocati.value
    .map((pid, i) => ({ persona: convRoster.value.find(p => p.id === pid), posizione: i + 1 }))
    .filter(x => x.persona))

// L'etichetta della categoria della gara, cercata nelle categorie caricate dalla pagina. Passare a
// etichettaCategoria un oggetto costruito a mano con solo l'id darebbe un'intestazione vuota, e il modal
// della convocazione senza dire PER QUALE categoria si sta scrivendo e' esattamente il tipo di foglio
// plausibile e falso contro cui questo progetto si difende
const convEtichettaCategoria = computed(() => {
  const catId = categoriaDellaGara(props.torneo, props.gara)
  if (!catId) return 'categoria da assegnare'
  const c = props.categorie.find(x => String(x.id) === String(catId))
  return c ? etichettaCategoria(c) : 'categoria ' + catId
})

async function apri() {
  erroreConv.value = ''
  convRicerca.value = ''
  convId.value = null
  convNota.value = ''
  convConvocati.value = []
  convAssenti.value = []
  convRoster.value = []
  convListaNome.value = ''
  convSolaLettura.value = false
  convWeekendNome.value = ''
  convCaricamento.value = true

  const t = props.torneo
  const g = props.gara
  const catId = categoriaDellaGara(t, g)
  try {
    // Il roster e' la LISTA BLOCCATA del torneo per la categoria della gara, quando esiste: e' il
    // file consegnato all'organizzatore, la fonte ufficiale di chi partecipa. Fino al 20/12/2026
    // qui c'erano TUTTI i tesserati della categoria e nessun controllo fermava un ragazzo fuori
    // lista: l'iscrizione al torneo era rispettata solo a mano. Se il torneo non ha lista (tornei
    // vecchi, liste mai aperte) si ripiega sui tesserati della categoria, com'era: il vincolo nasce
    // e muore con la lista bloccata.
    if (catId) {
      try {
        const resL = await getListeTorneo(catId, null, t.id)
        const lista = (resL.data || [])[0]
        if (lista) {
          const resG = await getGiocatoriLista(lista.id)
          // Nel response di /giocatori `id` e' la riga della lista: la persona e' `persona_id`
          convRoster.value = (resG.data || []).map(x => ({
            id: x.persona_id, cognome: x.cognome || '', nome: x.nome || '',
            gruppo_nome: x.gruppo_nome || ''
          }))
          convListaNome.value = lista.nome || ''
        }
      } catch (e) { console.error('Errore caricamento lista bloccata del torneo:', e) }
    }
    const perCognome = (a, b) => String(a.cognome).localeCompare(String(b.cognome), 'it', { sensitivity: 'base' })
    if (!convListaNome.value) {
      // Il roster della categoria della gara, non quella della sezione: sono la stessa cosa finche' la
      // gara ha una categoria, e quando non ce l'ha qui si ferma con un messaggio invece di proporre i
      // ragazzi di una categoria a caso
      const res = await getPersone(catId)
      convRoster.value = (res.data || []).slice().sort(perCognome)
    } else {
      convRoster.value = convRoster.value.slice().sort(perCognome)
    }

    // Se il foglio esiste gia' si riparte da quello che c'e' in banca dati: aprire la convocazione di
    // una gara gia' convocata e premere Salva senza toccare niente NON deve azzerare i convocati
    const esistente = await getConvocazioneDiGaraTorneo(g.id)
    const foglio = (esistente.data || [])[0]
    if (foglio) {
      // La ricerca ora trova ANCHE il foglio del weekend che contiene la gara (la riga di
      // convocazione_gare porta tornei_gara_id). Quello e' il foglio vero per la pagina Convocazioni:
      // qui si mostra in sola lettura con il rimando, non un foglio vuoto da rifare che il backend
      // rifiuterebbe al salvataggio
      if (foglio.weekend_id) {
        convSolaLettura.value = true
        convWeekendNome.value = foglio.weekend_nome || ''
        const det = await getConvocazione(foglio.id)
        const gareF = det.data.gare || []
        const garaF = gareF.find(x => x.tornei_gara_id === g.id) || gareF[0]
        const lista = (garaF?.giocatori || []).slice().sort((a, b) => a.posizione - b.posizione)
        convConvocati.value = lista.map(x => x.persona_id)
        convAssenti.value = lista.filter(x => x.non_presente).map(x => x.persona_id)
        // Un ragazzo convocato e poi uscito dalla lista non e' piu' nel roster: tenerlo lo mostrerebbe
        // come "senza nome". I convocati veri restano quelli del foglio del weekend
        convConvocati.value = convConvocati.value.filter(pid => convRoster.value.some(p => p.id === pid))
        return
      }
      convId.value = foglio.id
      convNota.value = foglio.note || ''
      const det = await getConvocazione(foglio.id)
      const gara = (det.data.gare || [])[0]
      const lista = (gara?.giocatori || []).slice().sort((a, b) => a.posizione - b.posizione)
      convConvocati.value = lista.map(x => x.persona_id)
      convAssenti.value = lista.filter(x => x.non_presente).map(x => x.persona_id)
      // Un ragazzo convocato e poi uscito dalla categoria non e' piu' nel roster: tenerlo lo mostrerebbe
      // come "senza nome" e salvarlo lo riconsegnerebbe al backend come se ci fosse ancora
      convConvocati.value = convConvocati.value.filter(pid => convRoster.value.some(p => p.id === pid))
    }
  } catch (e) {
    erroreConv.value = e.response?.data?.detail || 'Impossibile caricare la convocazione'
  } finally {
    convCaricamento.value = false
  }
}

watch(() => props.show, apri)

function chiudi() {
  emit('close')
}

function convoca(personaId) {
  if (!convConvocati.value.includes(personaId)) convConvocati.value.push(personaId)
}

function togliConvocato(personaId) {
  convConvocati.value = convConvocati.value.filter(pid => pid !== personaId)
  convAssenti.value = convAssenti.value.filter(pid => pid !== personaId)
}

function scambiaAssente(personaId) {
  convAssenti.value = convAssenti.value.includes(personaId)
    ? convAssenti.value.filter(pid => pid !== personaId)
    : [...convAssenti.value, personaId]
}

function spostaConvocato(indice, verso) {
  const j = indice + verso
  if (j < 0 || j >= convConvocati.value.length) return
  const arr = convConvocati.value.slice()
  ;[arr[indice], arr[j]] = [arr[j], arr[indice]]
  convConvocati.value = arr
}

async function salvaConvocazione() {
  erroreConv.value = ''
  // Sola lettura = il foglio vero e' quello del weekend: qui non si scrive niente, e il pulsante
  // e' comunque disabilitato. La guardia in codice e' la seconda rete, non la prima
  if (convSolaLettura.value) {
    erroreConv.value = convWeekendNome.value
      ? `Questa gara e' convocata nel foglio del weekend '${convWeekendNome}': si modifica dalla pagina Convocazioni`
      : 'Questa gara e\' convocata nel foglio del weekend: si modifica dalla pagina Convocazioni'
    return
  }
  const t = props.torneo
  const g = props.gara
  const catId = categoriaDellaGara(t, g)
  if (!catId) {
    erroreConv.value = 'Questa gara non ha una categoria e il torneo ne ha piu\' di una: assegnala dal calendario prima di convocare'
    return
  }
  convSalvataggio.value = true
  const giocatori = convConvocati.value.map((pid, i) => ({
    persona_id: pid,
    // posizione = indice+1, ricalcolata qui come fa la pagina Convocazioni: non e' il numero di maglia,
    // e' l'ordine del foglio. Il backend la ricalcola comunque, ma mandarla coerente evita che un client
    // diverso possa lasciare buchi
    posizione: i + 1,
    non_presente: convAssenti.value.includes(pid)
  }))
  const corpo = { categoria_id: catId, tornei_gara_id: g.id, data_inizio: g.data || t.data_inizio,
                 note: convNota.value || null, giocatori }
  try {
    // Due scritture, perche' POST e' idempotente: se il foglio esiste gia' RESTITUISCE l'id esistente
    // senza applicare i giocatori (e' cio' che impedisce a un doppio click di creare un secondo foglio).
    // Il salvataggio vero deve quindi passare dal PUT in ogni caso.
    const creato = await creaConvocazioneTorneo(corpo)
    convId.value = creato.data.id
    await salvaConvocazioneTorneo(convId.value, corpo)
    // il padre chiude il modal e riapre il calendario dove era, con il dato nuovo
    emit('salvata', { torneoId: t.id, sezione: props.sezione })
  } catch (e) {
    erroreConv.value = e.response?.data?.detail || 'Errore nel salvataggio della convocazione'
  } finally {
    convSalvataggio.value = false
  }
}

/**
 * Il foglio di convocazione di questa gara di torneo, in PDF.
 *
 * E' LO STESSO DOCUMENTO della pagina Convocazioni: chiama `esportaFoglioConvocazione`, non una copia
 * scritta qui. Un torneo ha una gara per foglio, quindi la `gare` e' un array di uno, e i dati logistici
 * si prendono da `gara` (la riga di `tornei_gare`) con gli STESSI accoppiamenti che scrive il backend
 * nel foglio: `appuntamento`<-`ora_appuntamento` e `inizio_gara`<-`ora`. Scambiarli qui darebbe un foglio
 * con l'ora del ritrovo al posto del calcio d'inizio, e nel PDF dei calendari e' gia' successo.
 *
 * Cosa si esporta: QUELLO CHE C'E' A SCHERMO, non una rilettura dal database. Il pulsante sta accanto a
 * "Salva convocazione" proprio per questo: chi esporta ha davanti la lista che sta per uscire. Se il
 * documento rileggesse il DB, un mister che aggiunge un ragazzo e stampa senza salvare si ritroverebbe in
 * chat un foglio diverso da quello che ha visto, cioe' un documento plausibile e falso. La pagina
 * Convocazioni fa gia' cosi' (esporta `convocazione.value`, non un GET fresco).
 *
 * Perche' `etichettaAllenatori` e' vuota: la riga "Allenatore" del weekend legge i responsabili della
 * partita, e una gara di torneo non li ha (il backend scrive `allenatore = None`). Il referente del
 * torneo NON viene messo qui per scelta del titolare: il suo posto e' la colonna Mister del calendario
 * tornei, che esce da un altro documento. Il foglio uscira' quindi con "Allenatore  —".
 */
async function esportaConvocazionePDF(formato = 'pdf') {
  const t = props.torneo
  const g = props.gara
  if (!g) return
  const catId = categoriaDellaGara(t, g)
  // L'oggetto categoria vero, non uno costruito a mano con solo l'id: il foglio ci scrive
  // `nome + anno` sotto il titolo, e un'etichetta vuota sarebbe un foglio senza destinatario
  const categoria = catId ? (props.categorie.find(x => String(x.id) === String(catId)) || null) : null
  convExport.value = true
  try {
    await esportaFoglioConvocazione({
      convocazione: {
        // Stessa regola del salvataggio: la data della gara, e se l'organizzatore non l'ha messa quella
        // del torneo. Il foglio a schermo e il foglio salvato devono avere la stessa data
        data_inizio: g.data || t?.data_inizio || null,
        data_fine: null,
        note: convNota.value || '',
        // Una gara sola: il foglio di convocazione di una gara di torneo copre quella gara
        gare: [{
          numero: 1,
          // `avversario` e' il titolo del blocco, come `gara` lo e' per il weekend: senza, il foglio non
          // dice nemmeno contro chi si gioca
          gara: g.avversario || `Gara ${g.numero || 1}`,
          data: g.data,
          campo: g.campo,
          indirizzo: g.indirizzo,
          // Orari senza secondi su ENTRAMBI i campi del foglio: qui il 25/11/2026 il titolare ha visto
          // "13:45:00" nell'appuntamento, e il difetto era esattamente una riga di questa coppia che
          // normalizzava e l'altra no (in Convocazioni.vue). La stessa regola va applicata alle due
          // meta', altrimenti la prossima che diverge non la vede nessuno.
          appuntamento: senzaSecondi(g.ora_appuntamento),
          inizio_gara: senzaSecondi(g.ora),
          // array di persona_id, come lo aspetta `buildRows`; `.slice()` perche' il foglio non tocchi
          // l'ordine del modal (lo riordina in base ai cognomi, e a schermo deve restare il nostro)
          giocatori: convConvocati.value.slice()
        }]
      },
      persone: convRoster.value,
      societa: societaAttiva.value,
      categoria,
      stagione: stagioneCorrente.value,
      etichettaAllenatori: () => '',
      // Il formato non tocca il foglio: il modal esporta cio' che c'e' a schermo, e la JPEG esce dai
      // byte dello stesso identico documento che uscirebbe in PDF
      formato
    })
  } finally {
    convExport.value = false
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
/* L'avviso di sola lettura: la gara e' nel foglio del weekend e qui non si scrive. Giallo, perche'
   non e' un errore: e' un rimando a dove si fa il lavoro */
.conv-avviso {
  font-size: 0.78rem; color: var(--color-warning); background: var(--color-warning-soft);
  border-left: 2px solid var(--color-warning); padding: 0.5rem 0.625rem;
  border-radius: 6px; margin: 0 0 0.75rem;
}
/* L'etichetta della lista bloccata da cui si sta scegliendo: senza, una colonna di 20 nomi al
   posto dei 47 tesserati sembrerebbe un difetto dei dati invece che la regola */
.conv-lista-note {
  font-size: 0.72rem; color: var(--color-success); background: var(--color-success-soft);
  border-left: 2px solid var(--color-success); padding: 0.375rem 0.5rem;
  border-radius: 6px; margin: 0 0 0.4rem;
}
.stato { padding: 2rem; text-align: center; color: var(--color-text-muted); font-size: 0.875rem; }
.stato.piccolo { padding: 0.75rem; font-size: 0.8125rem; }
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
.btn-esporta {
  display: inline-flex; align-items: center; gap: 0.3125rem;
  padding: 0.3125rem 0.625rem; border-radius: var(--radius-md, 8px);
  border: 1px solid var(--color-border-strong); background: var(--color-surface);
  color: var(--color-text-secondary); font-size: 0.75rem; font-weight: 600; cursor: pointer;
}
.btn-esporta:hover:not(:disabled) { border-color: var(--color-primary); color: var(--color-primary); background: var(--color-primary-soft); }
.btn-esporta:disabled { opacity: 0.5; cursor: not-allowed; }

.modal-conv { max-width: 620px; }
.conv-sottotitolo { margin: 0.15rem 0 0; font-size: 0.78rem; color: var(--color-text-secondary); }
.conv-logistica {
  display: flex; flex-wrap: wrap; gap: 0.5rem;
  margin: 0 0 0.75rem; padding: 0.5rem 0.625rem;
  background: var(--color-slate-soft); border-radius: 8px;
  font-size: 0.8rem; color: var(--color-secondary);
}
.conv-colonna { margin-bottom: 0.9rem; }
.conv-titolo { margin: 0 0 0.4rem; font-size: 0.85rem; color: var(--color-secondary); }
.conv-riga {
  display: flex; align-items: center; gap: 0.4rem;
  padding: 0.3rem 0.4rem; border: 1px solid var(--color-border);
  border-radius: 8px; margin-bottom: 0.25rem; background: var(--color-surface);
}
/* Il ragazzo segnato assente resta nel foglio (e' convocato, non partecipa): il segno e' il nome
   cancellato, come nella pagina Convocazioni. Togliere la riga sarebbe un'altra cosa — sarebbe non
   convocarlo affatto */
.conv-riga.assente .conv-nome { text-decoration: line-through; color: var(--color-text-secondary); }
.conv-pos {
  min-width: 1.4rem; text-align: center; font-size: 0.72rem; font-weight: 600;
  color: var(--color-primary); background: var(--color-primary-soft); border-radius: 999px;
}
.conv-nome { flex: 1; font-size: 0.85rem; }
.conv-ordinamento { display: flex; gap: 0.1rem; }
.btn-mini {
  border: 1px solid var(--color-border); background: var(--color-surface);
  color: var(--color-secondary); cursor: pointer;
  font-size: 0.7rem; line-height: 1; padding: 0.25rem 0.4rem; border-radius: 6px;
}
.btn-mini:hover:not(:disabled) { border-color: var(--color-primary); color: var(--color-primary); }
.btn-mini:disabled { opacity: 0.4; cursor: default; }
.btn-mini.primario { color: var(--color-success); border-color: var(--color-success); background: var(--color-success-soft); }
.btn-mini.pericolo:hover:not(:disabled) { color: var(--color-error); border-color: var(--color-error); }
/* La leva presente/assente: verde a destra quando e' "assente", come nella pagina Convocazioni, perche'
   chi guarda il foglio deve vedere a colpo quale nome e' da sostituire */
.btn-mini.leva { min-width: 4.2rem; text-align: center; }
.btn-mini.leva.on { color: var(--color-warning); border-color: var(--color-warning); background: var(--color-warning-soft); }
.conv-ricerca {
  width: 100%; box-sizing: border-box; margin-bottom: 0.4rem;
  padding: 0.4rem 0.5rem; border: 1px solid var(--color-border);
  border-radius: 8px; font-size: 0.85rem; background: var(--color-surface); color: var(--color-secondary);
}

@media (max-width: 560px) {
  .modal { max-width: 100%; }
}
</style>
