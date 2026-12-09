<template>
  <div class="rotate-device-overlay" v-if="showRotateMessage">
    <div class="rotate-device-message">
      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="80" height="80">
        <rect x="4" y="2" width="16" height="20" rx="2" ry="2"/>
        <line x1="12" y1="18" x2="12" y2="18"/>
      </svg>
      <span>Ruota il dispositivo in orizzontale</span>
    </div>
  </div>
  <div class="allenamenti-page">
    <div class="bg-glow bg-glow-1"></div>
    <div class="bg-glow bg-glow-2"></div>

    <header class="page-header">
      <div class="header-top">
        <button class="btn-back-pill" @click="router.push('/scelta/' + route.params.id)">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
            <line x1="19" y1="12" x2="5" y2="12"/>
            <polyline points="12 19 5 12 12 5"/>
          </svg>
          Indietro
        </button>
        <button class="btn-pill" @click="router.push('/')">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
            <path d="M3 9l9-7 9 7v11a2 2 0 01-2 2H5a2 2 0 01-2-2z"/>
            <polyline points="9 22 9 12 15 12 15 22"/>
          </svg>
          Home
        </button>
      </div>
      <div v-if="!selectedDay" class="header-main">
        <h1 class="category-name">
          <span class="name-gradient">{{ categoriaAttiva?.nome }} {{ categoriaAttiva?.anno }}</span>
        </h1>
        <p class="header-subtitle">Allenamenti</p>
      </div>
    </header>

    <div class="allenamenti-body">
      <div v-if="!selectedDay" class="month-nav-pill">
        <button class="btn-nav-mese" @click="prevMonth">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="18" height="18">
            <polyline points="15 18 9 12 15 6"/>
          </svg>
        </button>
        <span class="current-month">{{ currentMonthName }} {{ currentYear }}</span>
        <button class="btn-nav-mese" @click="nextMonth">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="18" height="18">
            <polyline points="9 18 15 12 9 6"/>
          </svg>
        </button>
      </div>

      <div v-if="!selectedDay" class="weeks-grid">
        <div v-for="week in weeksInMonth" :key="week.num" class="week-card" :class="{ active: selectedWeek?.num === week.num }" @click="selectWeek(week)">
          <div class="week-header">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14">
              <rect x="3" y="4" width="18" height="18" rx="2" ry="2"/>
              <line x1="16" y1="2" x2="16" y2="6"/>
              <line x1="8" y1="2" x2="8" y2="6"/>
              <line x1="3" y1="10" x2="21" y2="10"/>
            </svg>
            Settimana {{ week.num }}
          </div>
          <div class="week-dates">{{ formatDateRange(week.start, week.end) }}</div>
          <div class="week-days">
            <span v-for="day in week.days" :key="day.date" class="day-chip" :class="{ 'has-training': day.isSelectable, 'today': day.isToday, 'other-month': day.month !== currentMonth }" @click.stop="selectDay(day)">{{ day.dayNum }}</span>
          </div>
        </div>
      </div>

      <div v-if="selectedDay" class="day-detail">
        <div class="day-header">
          <button class="btn-back-pill" @click="clearSelectedDay">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
              <line x1="19" y1="12" x2="5" y2="12"/>
              <polyline points="12 19 5 12 12 5"/>
            </svg>
            Calendario
          </button>
          <h3>Allenamento del {{ formatDate(selectedDay.data) }}</h3>
          <div class="day-actions">
            <button class="btn-action" @click="addEsercizio">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
                <line x1="12" y1="5" x2="12" y2="19"/>
                <line x1="5" y1="12" x2="19" y2="12"/>
              </svg>
              Esercizio
            </button>
            <button class="btn-action" @click="openCatalogo">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
                <path d="M4 19.5A2.5 2.5 0 016.5 17H20"/>
                <path d="M6.5 2H20v20H6.5A2.5 2.5 0 014 19.5v-15A2.5 2.5 0 016.5 2z"/>
              </svg>
              Catalogo
            </button>
            <!-- Copiare un allenamento intero di un altro giorno: gesto che prima si faceva a mano (apri il
                 giorno vecchio, ricrea gli esercizi uno per uno) e che il mister chiede quando ripete la
                 stessa seduta. -->
            <button class="btn-action" @click="apriCopiaDa">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
                <rect x="9" y="9" width="12" height="12"/>
                <line x1="5" y1="15" x2="5" y2="5"/>
                <line x1="5" y1="5" x2="15" y2="5"/>
              </svg>
              Copia da
            </button>
            
            <button class="btn-action" @click="openSaveToCatalogoDialog">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
                <path d="M22 11.08V12a10 10 0 11-5.93-9.14"/>
                <polyline points="22 4 12 14.01 9 11.01"/>
              </svg>
              Condividi
            </button>
            <button class="btn-action" @click="exportPdf">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
                <path d="M14 2H6a2 2 0 00-2 2v16a2 2 0 002 2h12a2 2 0 002-2V8z"/>
                <polyline points="14 2 14 8 20 8"/>
                <line x1="16" y1="13" x2="8" y2="13"/>
                <line x1="16" y1="17" x2="8" y2="17"/>
                <polyline points="10 9 9 9 8 9"/>
              </svg>
              PDF
            </button>
          </div>
        </div>

        <div class="esercizi-list">
          <div v-for="(ex, idx) in esercizi" :key="ex.id" class="esercizio-card" :class="{ active: selectedExercise?.id === ex.id }" :data-ex-id="ex.id" @click="selectExercise(ex)">
            <div class="esercizio-header">
              <span class="esercizio-num">{{ idx + 1 }}</span>
              <input v-model="ex.titolo" class="esercizio-titolo" placeholder="Titolo esercizio..." @change="saveEsercizio(ex)" :id="'titolo-' + idx" name="titolo" />

              <button class="btn-delete" @click="deleteEsercizio(ex)">×</button>
            </div>

            <div class="esercizio-meta">
              <div class="focus-field">
                <label>Focus:</label>
                <select v-model="ex.focus" @change="saveEsercizio(ex)">
                  <option value="">Nessuno</option>
                  <option value="attivazione">Attivazione</option>
                  <option value="tecnica">Tecnica</option>
                  <option value="tattica">Tattica</option>
                  <option value="fisico">Fisico</option>
                  <option value="capacita-coordinativa">Capacità Coordinativa</option>
                  <option value="palleggio">Palleggio</option>
                  <option value="passaggio">Passaggio</option>
                  <option value="conclusione">Conclusione</option>
                  <option value="difesa">Difesa</option>
                  <option value="attacco">Attacco</option>
                  <option value="possessione">Possesso</option>
                  <option value="set-piece">Set Piece</option>
                </select>
              </div>
              <div class="meta-row">
                <div class="meta-field">
                  <label :for="'spazio-' + idx">Spazio:</label>
                  <input type="text" v-model="ex.spazio" placeholder="es. 20x30m" @change="saveEsercizio(ex)" :id="'spazio-' + idx" name="spazio" />
                </div>
                <div class="meta-field">
                  <label :for="'tempo-' + idx">Tempo:</label>
                  <input type="text" v-model="ex.tempo" placeholder="es. 3x4'" @change="saveEsercizio(ex)" :id="'tempo-' + idx" name="tempo" />
                </div>
              </div>
              <textarea v-model="ex.descrizione" placeholder="Descrizione dell'esercizio..." @change="saveEsercizio(ex)" :id="'desc-' + idx" name="descrizione"></textarea>
            </div>

            <div class="board-area" ref="boardArea">
              <!-- gli elementi che la lavagna non sa dipingere restano nel disegno (non si perdono al
                   primo salvataggio) ma a schermo non ci sono e nel PDF nemmeno: senza questa riga il
                   mister vede un campo pulito e crede di avere un campo pulito -->
              <div v-if="avvisoNonRiconosciuti(idx)" class="board-avviso">{{ avvisoNonRiconosciuti(idx) }}</div>
              <TacticalBoard
                :ref="(el) => { if (el) tacticalBoardRefs[idx] = el }"
                :elements="ex.elementi"
                :field-mode="ex.campo_con_righe === 'blank' ? 'blank' : (ex.campo_con_righe === 'half' ? 'half' : 'full')"
                @update:elements="(newElements) => updateElementi(ex, newElements)"
                @update:field-mode="handleFieldModeChange(ex, $event)"
                @update:non-riconosciuti="(tipi) => setNonRiconosciuti(idx, tipi)"
              />
            </div>
          </div>
        </div>

        <div v-if="saveError" class="save-error-banner">
          <span>{{ saveError }}</span>
          <button @click="saveError = ''">✕</button>
        </div>
        <div v-if="esercizi.length === 0" class="no-esercizi">
          <p>Nessun esercizio. Clicca "Esercizio" per iniziare.</p>
        </div>
      </div>
    </div>

    <div v-if="showCatalogo" class="catalogo-overlay" @click.self="closeCatalogo">
      <div class="catalogo-modal">
        <div class="catalogo-header">
          <h2>📚 Catalogo Esercizi</h2>
          <button class="catalogo-close" @click="closeCatalogo">×</button>
        </div>
        <div class="catalogo-filters">
          <select v-model="catalogoFocus" @change="loadCatalogo">
            <option v-for="opt in focusOptions" :key="opt.value" :value="opt.value">{{ opt.label }}</option>
          </select>
          <span class="catalogo-count">{{ catalogoEsercizi.length }} esercizi unici</span>
        </div>
        <div class="catalogo-list">
          <div v-for="(ex, idx) in catalogoEsercizi" :key="idx" class="catalogo-item" :class="{ 'already-added': titoloGiaPresente(ex.titolo) }" @click="selezionaDaCatalogo(ex)">
            <div class="catalogo-item-header">
              <span class="catalogo-item-title">{{ ex.titolo }}</span>
              <div style="display:flex;gap:0.35rem;align-items:center;">
                <span v-if="ex.visibilita === 'societa'" class="catalogo-visibilita-badge" title="Visibile solo nella tua società">🔒 Società</span>
                <span class="catalogo-item-focus" :class="'focus-' + ex.focus">{{ ex.focus_label }}</span>
              </div>
            </div>
            <div class="catalogo-item-body">
              <div class="catalogo-item-info">
                <div v-if="ex.descrizione" class="catalogo-item-desc">{{ ex.descrizione }}</div>
                <div v-if="ex.spazio || ex.tempo" class="catalogo-item-details">
                  <span v-if="ex.spazio" class="detail-item">📐 {{ ex.spazio }}</span>
                  <span v-if="ex.tempo" class="detail-item">⏱ {{ ex.tempo }}</span>
                </div>
              </div>
              <div class="catalogo-item-preview">
                <canvas :id="'cat-canvas-' + idx" width="400" height="250" class="catalogo-canvas"></canvas>
              </div>
            </div>
            <div class="catalogo-item-footer">
              <span class="catalogo-item-count">Creato {{ formatDateShort(ex.creato_il) }}</span>
              <span v-if="titoloGiaPresente(ex.titolo)" class="catalogo-item-already">✓ Già nell'allenamento</span>
              <button v-if="ex.can_delete" class="catalogo-delete-btn" @click.stop="deleteFromCatalogo(ex)" title="Elimina dal catalogo">🗑️</button>
            </div>
          </div>
          <div v-if="catalogoEsercizi.length === 0" class="catalogo-empty">
            Nessun esercizio trovato per questo focus
          </div>
        </div>
      </div>
    </div>

    <div v-if="showCatalogoSelectDialog" class="catalogo-overlay" @click.self="closeCatalogoSelectDialog">
      <div class="save-dialog">
        <div class="save-dialog-header">
          <h3>Condividi Esercizi</h3>
        </div>
        <div class="save-dialog-body">
          <p>Seleziona gli esercizi da condividere:</p>
          <div class="esercizi-selezione">
              <label class="esercizio-checkbox" v-for="ex in eserciziConTitolo" :key="ex.id">
              <input type="checkbox" v-model="selectedForCatalogo[ex.id]" :disabled="!ex.titolo || !ex.titolo.trim()" name="esercizio-selezione" />
              <span class="checkbox-titolo" :class="{ 'no-titolo': !ex.titolo || !ex.titolo.trim() }">{{ ex.titolo || 'Esercizio senza titolo' }}</span>
            </label>
            <div v-if="eserciziConTitolo.length === 0" class="no-esercizi-selezione">
              Non ci sono esercizi in questo allenamento
            </div>
          </div>
          <div class="save-dialog-visibility">
            <label>Visibilità:</label>
            <select v-model="catalogoVisibilita">
              <option value="pubblico">🌍 Tutti — visibile a tutte le società</option>
              <option value="societa">🔒 Solo mia società</option>
            </select>
          </div>
        </div>
        <div class="save-dialog-actions">
          <button class="btn-save-catalogo" @click="confirmSaveSelectedToCatalogo" :disabled="!hasSelectedForCatalogo">Condividi selezionati</button>
          <button class="btn-cancel" @click="closeCatalogoSelectDialog">Annulla</button>
        </div>
      </div>
    </div>

    <!-- ── Copia l'allenamento completo di un altro giorno ──
         Elenco dei giorni che HANNO davvero qualcosa dentro (li dice l'API `giorni-con-esercizi`), non di
         tutti i giorni del calendario: venti voci di cui diciannove vuote non sono una scelta. -->
    <div v-if="showCopiaDa" class="catalogo-overlay" @click.self="closeCopiaDa">
      <div class="catalogo-modal copia-modal">
        <div class="catalogo-header">
          <h3>Copia su «{{ formatDate(selectedDay?.data) }}»</h3>
          <button class="catalogo-close" @click="closeCopiaDa">✕</button>
        </div>
        <div class="catalogo-body">
          <p class="copia-spiegazione">
            Scegli il giorno da cui prendere <b>tutti</b> gli esercizi, lavagne comprese.
            <b>Aggiungi</b> li mette in coda a quelli che hai già oggi;
            <b>Sostituisci</b> butta via l'allenamento di oggi.
          </p>
          <div v-if="copiaErrore" class="copia-errore">{{ copiaErrore }}</div>
          <div class="copia-periodo">
            <label for="copia-periodo-select">Periodo:</label>
            <!-- Il default dell'API sono gli ultimi 4 mesi + il mese prossimo. Un select e non un campo data
                 perche' le tre cose che un mister vuole sono "l'altro ieri", "quest'anno" e "anche l'anno
                 scorso", e un date picker per dire quello e' piu' lavoro di quanto ne facesse ricreare gli
                 esercizi a mano. -->
            <select id="copia-periodo-select" v-model="copiaPeriodo" @change="caricaGiorniCopia">
              <option value="1">Ultimo mese</option>
              <option value="4">Ultimi 4 mesi</option>
              <option value="12">Tutto l'anno</option>
            </select>
            <span class="copia-conta" v-if="!giorniCopiaCarica">{{ giorniCopia.length }} {{ giorniCopia.length === 1 ? 'giorno' : 'giorni' }} con allenamento</span>
          </div>
          <div v-if="giorniCopiaCarica" class="catalogo-loading">Carico i giorni con allenamento…</div>
          <template v-else>
            <label v-for="g in giorniCopia" :key="g.data" class="copia-giorno" :class="{ scelta: copiaScelta === g.data }">
              <input type="radio" name="copia-giorno" :value="g.data" v-model="copiaScelta" />
              <span class="copia-giorno-data">{{ formatDate(g.data) }}</span>
              <span class="copia-giorno-conta">{{ g.n_esercizi }} {{ g.n_esercizi === 1 ? 'esercizio' : 'esercizi' }}<template v-if="g.n_elementi"> · {{ g.n_elementi }} elementi</template></span>
              <span class="copia-giorno-titoli">{{ titoliDelGiorno(g) }}</span>
            </label>
            <div v-if="giorniCopia.length === 0" class="catalogo-empty">{{ copiaNessunGiorno }}</div>
          </template>
        </div>
        <div class="save-dialog-actions">
          <button class="btn-save-catalogo" :disabled="!copiaPronta" @click="confermaCopia('aggiungi')">Aggiungi</button>
          <button class="btn-save-catalogo btn-copia-sostituisci" :disabled="!copiaPronta" @click="confermaCopia('sostituisci')">Sostituisci</button>
          <button class="btn-cancel" @click="closeCopiaDa">Annulla</button>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, computed, onMounted, onUnmounted, watch, nextTick } from 'vue'
import { useRouter, useRoute, onBeforeRouteLeave } from 'vue-router'
import { useStore } from '../../store.js'
import { getAllCategorie, getAllenamentiGiornoByData, getGiorniConEsercizi, saveAllenamenti, getCatalogoEsercizi, getCatalogoEserciziNew, saveEsercizioToCatalogo, deleteEsercizioFromCatalogo, getFocusList, saveOrSharePdf } from '../../api/index.js'
import { normalizzaEsercizi, applicaCopia, puoiCopiareDa } from './copiaEsercizi.js'
import { jsPDF } from 'jspdf'
import html2canvas from 'html2canvas'
import TacticalBoard from '../../components/TacticalBoard.vue'
import { toast } from '../../composables/useToast.js'
import { conferma } from '../../composables/useConfirm.js'
import { msgErrore } from '../../core/utils/errori.js'

const router = useRouter()
const route = useRoute()
const { categoriaAttiva, setCategoria, hideTopbar } = useStore()
const categoriaId = parseInt(route.params.id)

const trainingDays = computed(() => {
  if (!categoriaAttiva.value?.giorni) return []
  return categoriaAttiva.value.giorni.split(',').map(Number)
})

const currentDate = new Date()
const currentYear = ref(currentDate.getFullYear())
const currentMonth = ref(currentDate.getMonth() + 1)
const selectedWeek = ref(null)
const selectedDay = ref(null)
const esercizi = ref([])
const selectedExercise = ref(null)
const showRotateMessage = ref(false)
const showCatalogo = ref(false)
const catalogoFocus = ref('')
const catalogoEsercizi = ref([])
const focusOptions = ref([])
const currentUserId = ref(null)
const isSuperAdmin = ref(false)
const showCatalogoSelectDialog = ref(false)
const selectedForCatalogo = ref({})
const catalogoVisibilita = ref('pubblico')
const saveError = ref('')
const hasChanges = ref(false)
let saveDebounceTimer = null
const saveLoading = ref(false)
const tacticalBoardRefs = ref([])
let idCounter = 0
function generateId(prefix = '') {
  idCounter++
  return prefix + Date.now() + '_' + idCounter
}

const eserciziConTitolo = computed(() => {
  return esercizi.value.filter(e => e.titolo && e.titolo.trim())
})
const hasSelectedForCatalogo = computed(() => {
  return esercizi.value.some(ex => selectedForCatalogo.value[ex.id] && ex.titolo && ex.titolo.trim())
})

const monthNames = ['Gennaio', 'Febbraio', 'Marzo', 'Aprile', 'Maggio', 'Giugno', 'Luglio', 'Agosto', 'Settembre', 'Ottobre', 'Novembre', 'Dicembre']
const currentMonthName = computed(() => monthNames[currentMonth.value - 1])

const weeksInMonth = computed(() => {
  const weeks = []
  const firstDay = new Date(currentYear.value, currentMonth.value - 1, 1)
  const lastDay = new Date(currentYear.value, currentMonth.value, 0)
  const dayNames = ['Dom', 'Lun', 'Mar', 'Mer', 'Gio', 'Ven', 'Sab']
  
  let firstMonday = new Date(firstDay)
  const dayOfWeek = firstMonday.getDay()
  const daysToSubtract = dayOfWeek === 0 ? 6 : dayOfWeek - 1
  firstMonday.setDate(firstMonday.getDate() - daysToSubtract)
  
  let currentWeekStart = new Date(firstMonday)
  let weekNum = 1
  
  while (currentWeekStart <= lastDay) {
    const weekEnd = new Date(currentWeekStart)
    weekEnd.setDate(weekEnd.getDate() + 4)
    
    const firstDayOfWeek = new Date(currentWeekStart)
    const weekStartsInMonth = firstDayOfWeek.getMonth() + 1 === currentMonth.value
    
    if (weekStartsInMonth) {
      const days = []
      for (let i = 0; i < 5; i++) {
        const d = new Date(currentWeekStart)
        d.setDate(d.getDate() + i)
        const dayOfWeek = d.getDay()
        const isTrainingDay = trainingDays.value.includes(dayOfWeek === 0 ? 7 : dayOfWeek)
        if (isTrainingDay) {
          const year = d.getFullYear()
          const month = String(d.getMonth() + 1).padStart(2, '0')
          const day = String(d.getDate()).padStart(2, '0')
          const dateStr = `${year}-${month}-${day}`
          const today = new Date()
          const todayStr = `${today.getFullYear()}-${String(today.getMonth() + 1).padStart(2, '0')}-${String(today.getDate()).padStart(2, '0')}`
          days.push({ 
            date: dateStr, 
            dayNum: d.getDate(),
            dayName: dayNames[dayOfWeek],
            month: d.getMonth() + 1,
            isToday: dateStr === todayStr, 
            hasTraining: true, 
            isSelectable: true, 
            data: dateStr 
          })
        }
      }
      
      if (days.length > 0) {
        const weekLabel = `Sett ${weekNum} (Lun-Ven)`
        const fmt = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
        weeks.push({ num: weekNum, label: weekLabel, start: fmt(currentWeekStart), end: fmt(weekEnd), days })
        weekNum++
      }
    }
    
    currentWeekStart.setDate(currentWeekStart.getDate() + 7)
  }
  return weeks
})

function formatDateRange(start, end) {
  const [sy, sm, sd] = start.split('-').map(Number)
  const [ey, em, ed] = end.split('-').map(Number)
  const s = new Date(sy, sm - 1, sd)
  const e = new Date(ey, em - 1, ed)
  const sMonth = s.toLocaleDateString('it-IT', { month: 'short' })
  const eMonth = e.toLocaleDateString('it-IT', { month: 'short' })
  if (s.getMonth() !== e.getMonth()) {
    return `${s.getDate()} ${sMonth} - ${e.getDate()} ${eMonth}`
  }
  return `${s.getDate()} - ${e.getDate()} ${eMonth}`
}

function prevMonth() {
  if (currentMonth.value === 1) { currentMonth.value = 12; currentYear.value-- } else { currentMonth.value-- }
}

function nextMonth() {
  if (currentMonth.value === 12) { currentMonth.value = 1; currentYear.value++ } else { currentMonth.value++ }
}

function formatDate(dateStr) {
  if (!dateStr) return ''
  const [year, month, day] = dateStr.split('-')
  const d = new Date(parseInt(year), parseInt(month) - 1, parseInt(day))
  return d.toLocaleDateString('it-IT', { day: 'numeric', month: 'long', year: 'numeric' })
}

function selectWeek(week) { selectedWeek.value = week }

function selectExercise(ex) { selectedExercise.value = ex }

function selectDay(day) {
  if (!day.isSelectable) return
  selectedDay.value = day
  // se la modale della copia era rimasta aperta su un altro giorno, la scelta precedente non c'entra piu'
  closeCopiaDa()
  loadEsercizi(day.data)
}

function clearSelectedDay() {
  selectedDay.value = null
  esercizi.value = []
  hasChanges.value = false
  saveError.value = ''
  closeCopiaDa()
}

function getCurrentExercise() {
  return selectedExercise.value || esercizi.value[0]
}

function loadEsercizi(data) {
  selectedExercise.value = null
  
  getAllenamentiGiornoByData(categoriaId, data).then(res => {
    const dayData = res.data
    // la mappa degli elementi NON e' piu' qui: sta in copiaEsercizi.js, dove la usano anche il catalogo
    // e la copia da un altro giorno. Tre copie della stessa mappa campo-per-campo e' il modo in cui un
    // campo nuovo (e' gia' successo con `wavy` e `length`) arriva nel JSONB ma non a schermo
    const loadedEsercizi = normalizzaEsercizi(dayData.esercizi, { generaId: generateId })
    
    esercizi.value = loadedEsercizi
    selectedExercise.value = loadedEsercizi.length > 0 ? loadedEsercizi[0] : null
  }).catch((e) => {
    // NON si inghiotte in silenzio: un `catch` muto trasforma qualunque eccezione — anche un
    // ReferenceError per un nome scritto male, come e' successo davvero qui con `generaId` al posto di
    // `generateId` — in "giorno senza esercizi". La pagina sembra vuota perche' il mister non ha ancora
    // allenamenti, la console resta pulita e `npm run build` non dice niente: il lavoro di una settimana
    // sparisce dallo schermo e l'unica che lo vede e' la console. Il guard-rail sul browser ha
    // un'asserzione sugli errori in console, quindi ora quell'errore lo vede davvero
    console.error('loadEsercizi: impossibile caricare gli esercizi del giorno', data, e)
    esercizi.value = []
    selectedExercise.value = null
  })
}

async function openCatalogo() {
  showCatalogo.value = true
  try {
    const res = await getFocusList()
    focusOptions.value = res.data.focus_options
  } catch (e) {
    console.error('Errore caricamento focus:', e)
  }
  await loadCatalogo()
}

async function loadCatalogo() {
  try {
    const res = await getCatalogoEserciziNew(catalogoFocus.value)
    catalogoEsercizi.value = res.data.esercizi || []
    currentUserId.value = res.data.current_user_id
    isSuperAdmin.value = res.data.is_super_admin
    await nextTick()
    drawCatalogoPreviews()
    setTimeout(drawCatalogoPreviews, 60)
  } catch (e) {
    console.error('Errore caricamento catalogo:', e)
    catalogoEsercizi.value = []
  }
}

// Larghezza reale del campo dentro l'iframe (riportata dalla lavagna);
// il pannello strumenti a lato riduce il campo rispetto al contenitore .board-area.
function getBoardWidth() {
  const refs = tacticalBoardRefs.value || []
  for (let i = 0; i < refs.length; i++) {
    const w = refs[i] && refs[i].boardWidth
    if (w && w > 0) return w
  }
  return (document.querySelector('.board-area')?.clientWidth) || 650
}

function drawCatalogoPreviews() {
  catalogoEsercizi.value.forEach((ex, idx) => {
    const canvas = document.getElementById('cat-canvas-' + idx)
    if (!canvas) return
    const ctx = canvas.getContext('2d')
    ctx.clearRect(0, 0, canvas.width, canvas.height)
    const fieldMode = ex.campo_con_righe === 'half' ? 'half' : (ex.campo_con_righe === 'blank' ? 'blank' : 'full')
    const rect = drawFieldCanvas(ctx, canvas.width, canvas.height, fieldMode)
    // Nessuna larghezza reale da passare: la miniatura non ha una lavagna montata dietro, e
    // quindi resta sul riferimento standard. Passarla lo stesso, e non riscrivere la divisione:
    // la regola delle dimensioni e' una sola (vedi scalaElementiExport)
    drawElementsCanvas(ctx, ex.elementi, rect, scalaElementiExport(canvas.width), 1.0)
  })
}

function closeCatalogo() {
  showCatalogo.value = false
}

function titoloGiaPresente(titolo) {
  if (!titolo) return false
  const titoloNorm = titolo.trim().toLowerCase()
  return esercizi.value.some(e => e.titolo && e.titolo.trim().toLowerCase() === titoloNorm)
}

function formatDateShort(dateStr) {
  if (!dateStr) return '?'
  const d = new Date(dateStr)
  return d.toLocaleDateString('it-IT', { day: 'numeric', month: 'short' })
}

async function deleteFromCatalogo(ex) {
  if (!(await conferma({ titolo: 'Eliminare dal catalogo', messaggio: `"${ex.titolo}" verrà rimosso dal catalogo condiviso.`, confermaLabel: 'Elimina', pericoloso: true }))) return
  try {
    await deleteEsercizioFromCatalogo(ex.id)
    await loadCatalogo()
  } catch (e) {
    console.error('Errore eliminazione:', e)
    toast.error(msgErrore(e, "Errore durante l'eliminazione"))
  }
}

function selezionaDaCatalogo(ex) {
  if (titoloGiaPresente(ex.titolo)) {
    return
  }
  
  // stesso normalizzatore della copia e del caricamento del giorno: vedere qui la terza copia della mappa
  // degli elementi era il punto in cui un campo nuovo restava indietro
  const [copiato] = normalizzaEsercizi([ex], { generaId: generateId, nuovoId: true })
  esercizi.value.push({ ...copiato, fromCatalogo: true, catalogoTitolo: ex.titolo })
  selectedExercise.value = esercizi.value[esercizi.value.length - 1]
  markDirty()
  debouncedSave()
  closeCatalogo()
}

function addEsercizio() {
  esercizi.value.push({ id: generateId(), ordine: esercizi.value.length + 1, titolo: '', descrizione: '', focus: '', campo_con_righe: 'full', elementi: [] })
  selectedExercise.value = esercizi.value[esercizi.value.length - 1]
  markDirty()
  debouncedSave()
}

function deleteEsercizio(ex) { 
  esercizi.value = esercizi.value.filter(e => e.id !== ex.id)
  if (esercizi.value.length > 0) {
    selectedExercise.value = esercizi.value[0]
  }
  markDirty()
  saveDataToServer()
}



// ── Copia l'allenamento completo di un altro giorno ──
// Perche' la lista dei giorni viene da un'API e non dal calendario gia' caricato: la pagina sa quali giorni
// sono *selezionabili* (`categorie.giorni`), non quali hanno degli esercizi dentro. Un elenco di tutto il
// mese da provare uno per uno sarebbe lavoro del mister al posto della funzione.
const showCopiaDa = ref(false)
const giorniCopia = ref([])
const giorniCopiaCarica = ref(false)
const copiaScelta = ref('')
const copiaErrore = ref('')
// mesi all'indietro da cui cercare: e' una scelta di chi copia, non un default da indovinare
const copiaPeriodo = ref('4')

function oggiMenoMesi(m) {
  // data locale formattata a mano: `toISOString()` guarda l'UTC, e a cavallo di mezzanotte il "da" sarebbe
  // di un giorno prima, cioe' un allenamento in piu' o in meno nell'elenco senza motivo visibile
  const d = new Date()
  d.setMonth(d.getMonth() - m)
  const p = n => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`
}

function titoliDelGiorno(g) {
  const titoli = g.titoli || []
  const coda = g.titoli_mancanti ? ` · ${g.titoli_mancanti} senza titolo` : ''
  return titoli.length ? `${titoli.join(' · ')}${coda}` : (coda ? `tutti senza titolo` : '—')
}

const copiaPronta = computed(() => {
  const g = giorniCopia.value.find(x => x.data === copiaScelta.value)
  return puoiCopiareDa({
    dataFonte: g?.data,
    dataTarget: selectedDay.value?.data,
    nEserciziFonte: g?.n_esercizi,
  }).ok
})

const copiaNessunGiorno = computed(() => {
  const etichette = { 1: 'ultimo mese', 4: 'ultimi 4 mesi', 12: 'tutto l\'anno' }
  return `Nessun giorno con un allenamento da cui copiare nell'${etichette[copiaPeriodo.value] || 'intervallo scelto'}.`
})

async function apriCopiaDa() {
  if (!selectedDay.value) return
  copiaScelta.value = ''
  copiaErrore.value = ''
  giorniCopia.value = []
  showCopiaDa.value = true
  await caricaGiorniCopia()
}

async function caricaGiorniCopia() {
  if (!selectedDay.value) return
  giorniCopiaCarica.value = true
  try {
    const params = { da: oggiMenoMesi(parseInt(copiaPeriodo.value, 10) || 4), a: oggiMenoMesi(-1) }
    const res = await getGiorniConEsercizi(categoriaId, params)
    // il giorno aperto va tolto dall'elenco: copiarlo su se stesso raddoppierebbe gli esercizi, che non e'
    // quello che intende nessuno, e `puoiCopiareDa` lo rifiuterebbe comunque lasciando una voce grigia
    giorniCopia.value = (res.data?.giorni || []).filter(g => g.data !== selectedDay.value.data)
  } catch (e) {
    giorniCopia.value = []
    copiaErrore.value = e?.response?.data?.detail || 'Non riesco a leggere i giorni con allenamento'
  } finally {
    giorniCopiaCarica.value = false
  }
}

function closeCopiaDa() {
  showCopiaDa.value = false
  copiaScelta.value = ''
  copiaErrore.value = ''
}

async function confermaCopia(modalita) {
  if (!selectedDay.value) return
  const scelto = giorniCopia.value.find(g => g.data === copiaScelta.value)
  const via = puoiCopiareDa({
    dataFonte: scelto?.data,
    dataTarget: selectedDay.value.data,
    nEserciziFonte: scelto?.n_esercizi,
  })
  if (!via.ok) {
    copiaErrore.value = via.perche
    return
  }
  const daData = formatDate(scelto.data)
  const aData = formatDate(selectedDay.value.data)
  if (modalita === 'sostituisci' && esercizi.value.length) {
    // il confirm deve NOMINARE cosa si perde: "sicuro?" non ferma nessuno, "stai per buttare 4 esercizi" sì
    const nomi = esercizi.value.map(e => e.titolo?.trim() || 'senza titolo').slice(0, 5).join(', ')
    const altri = esercizi.value.length > 5 ? ` e altri ${esercizi.value.length - 5}` : ''
    if (!(await conferma({
      titolo: `Sostituire l'allenamento del ${aData}?`,
      messaggio: `Vengono ELIMINATI ${esercizi.value.length} esercizi: ${nomi}${altri}.\nAl loro posto arrivano i ${scelto.n_esercizi} esercizi del ${daData}.`,
      confermaLabel: 'Sostituisci',
      pericoloso: true,
    }))) {
      return
    }
  }
  // la fonte si RILEGGE dal server: i conteggi della modale sono una fotografia presa all'apertura, e se
  // nel frattempo un altro allenatore ha svuotato quel giorno, "copiati 0 esercizi" dopo un "sostituisci"
  // vorrebbe dire aver cancellato l'allenamento per niente
  let res
  try {
    res = await getAllenamentiGiornoByData(categoriaId, scelto.data)
  } catch (e) {
    copiaErrore.value = e?.response?.data?.detail || `Non riesco a leggere l'allenamento del ${daData}`
    return
  }
  const fonte = normalizzaEsercizi(res.data?.esercizi || [], { generaId: generateId, nuovoId: true, prefixe: 'copia_' })
  if (!fonte.length) {
    copiaErrore.value = `Il ${daData} non ha più esercizi: niente da copiare.`
    return
  }
  const esito = applicaCopia(esercizi.value, fonte, modalita, { generaId: generateId })
  esercizi.value = esito.esercizi
  selectedExercise.value = esito.esercizi[esito.esercizi.length - esito.copiati] || esito.esercizi[0] || null
  // le lavagne vecchie NON si resettano: in "aggiungi" le card rimaste hanno gia' la loro, e svuotare
  // l'array lascierebbe le card conservate senza riferimento per l'export PDF. Le nuove si registrano da
  // se con il `:ref` del template, e `esportaPDF` legge solo gli indici degli esercizi esistenti
  showCopiaDa.value = false
  copiaErrore.value = ''
  markDirty()
  // subito, non `debouncedSave()`: la copia e' un'azione singola e il mister passa al telefono dopo
  saveDataToServer()
}

// ── Rendering campo + elementi condiviso (export PDF e anteprime catalogo) ──
const MANNEQUIN_SVG_PATH = 'M120 1280 L60 700 L40 400 A100 100 0 0 1 130 300 A80 80 0 0 0 190 180 L170 140 A86 86 0 1 1 330 140 L310 180 A80 80 0 0 0 370 300 A100 100 0 0 1 460 400 L440 700 L380 1280 Z'

// Disegna il campo su un canvas 2D e ritorna il rettangolo utile {fx, fy, fw, fh}
function drawFieldCanvas(ctx, W, H, fieldMode) {
  const isBlank = fieldMode === 'blank'
  const isHalfC = fieldMode === 'half'
  // Stessa geometria della lavagna: rapporto 105:68 (intero) o 52.5:68 (metà), pad 2%
  const ratio = isHalfC ? (105 / 2) / 68 : 105 / 68
  const pad = H * 0.02
  const availW = W - pad * 2
  const availH = H - pad * 2
  let fw, fh
  // La lavagna NORMALIZZA le coordinate nel rettangolo campo anche per 'blank'
  // (vedi getFieldRect: isBlank non modifica il rect). Quindi il rect di ritorno
  // è quello standard, sia per blank che per full; solo lo sfondo cambia.
  if (isHalfC) { fw = Math.min(availW / 2, availH * ratio); fh = fw / ratio }
  else if (availW / availH > ratio) { fh = availH; fw = fh * ratio } else { fw = availW; fh = fw / ratio }
  const fx = (W - fw) / 2
  const fy = (H - fh) / 2

  if (isBlank) {
    ctx.fillStyle = '#2d8a4e'
    ctx.fillRect(0, 0, W, H)
    return { fx, fy, fw, fh }
  }
  ctx.fillStyle = '#1a2535'
  ctx.fillRect(0, 0, W, H)

  // Strisce verdi dentro il campo
  const stripeCount = 11
  const sw = fw / stripeCount
  for (let i = 0; i < stripeCount; i++) {
    ctx.fillStyle = i % 2 === 0 ? '#2d5a1b' : '#346b20'
    ctx.fillRect(fx + i * sw, fy, sw, fh)
  }

  ctx.strokeStyle = 'rgba(255,255,255,0.88)'
  ctx.lineWidth = Math.max(2, H * 0.005)
  ctx.lineCap = 'round'
  ctx.strokeRect(fx, fy, fw, fh)

  if (fieldMode === 'full') {
    // Linea di metà campo
    ctx.beginPath()
    ctx.moveTo(fx + fw / 2, fy)
    ctx.lineTo(fx + fw / 2, fy + fh)
    ctx.stroke()
    // Cerchio di centrocampo
    ctx.beginPath()
    ctx.arc(fx + fw / 2, fy + fh / 2, fh * 0.1346, 0, Math.PI * 2)
    ctx.stroke()
    // Punto di centrocampo
    ctx.beginPath()
    ctx.arc(fx + fw / 2, fy + fh / 2, H * 0.008, 0, Math.PI * 2)
    ctx.fillStyle = 'rgba(255,255,255,0.88)'
    ctx.fill()
    // Aree grandi e piccole
    const paH = fh * 0.384
    const paW = fw * 0.157
    const paY = fy + (fh - paH) / 2
    const gaH = fh * 0.27
    const gaW = fw * 0.052
    const gaY = fy + (fh - gaH) / 2
    ctx.strokeRect(fx, paY, paW, paH)
    ctx.strokeRect(fx, gaY, gaW, gaH)
    ctx.strokeRect(fx + fw - paW, paY, paW, paH)
    ctx.strokeRect(fx + fw - gaW, gaY, gaW, gaH)
    // Arci di rigore
    ctx.beginPath()
    ctx.arc(fx + fw * 0.105, fy + fh / 2, fh * 0.1346, -0.93, 0.93)
    ctx.stroke()
    ctx.beginPath()
    ctx.arc(fx + fw * 0.895, fy + fh / 2, fh * 0.1346, Math.PI - 0.93, Math.PI + 0.93)
    ctx.stroke()
    // Punti di rigore
    ctx.beginPath()
    ctx.arc(fx + fw * 0.105, fy + fh / 2, H * 0.006, 0, Math.PI * 2)
    ctx.fill()
    ctx.beginPath()
    ctx.arc(fx + fw * 0.895, fy + fh / 2, H * 0.006, 0, Math.PI * 2)
    ctx.fill()
    // Porte
    const gH = fh * 0.11
    const gW = fw * 0.024
    const gY = fy + (fh - gH) / 2
    ctx.strokeStyle = 'rgba(255,255,255,0.7)'
    ctx.lineWidth = 2
    ctx.strokeRect(fx - gW, gY, gW, gH)
    ctx.strokeRect(fx + fw, gY, gW, gH)
  } else {
    // Metà campo (metà larghezza): linea di metà a sinistra, area e porta a destra
    ctx.beginPath()
    ctx.moveTo(fx, fy)
    ctx.lineTo(fx, fy + fh)
    ctx.stroke()
    const paH = fh * 0.384
    const paW = fw * 0.157
    const paY = fy + (fh - paH) / 2
    const gaH = fh * 0.27
    const gaW = fw * 0.052
    const gaY = fy + (fh - gaH) / 2
    ctx.strokeRect(fx + fw - paW, paY, paW, paH)
    ctx.strokeRect(fx + fw - gaW, gaY, gaW, gaH)
    const gH = fh * 0.11
    const gW = fw * 0.024
    const gY = fy + (fh - gH) / 2
    ctx.strokeStyle = 'rgba(255,255,255,0.7)'
    ctx.lineWidth = 2
    ctx.strokeRect(fx + fw, gY, gW, gH)
  }
  return { fx, fy, fw, fh }
}

// Riferimento storico delle dimensioni della lavagna: 800 px di stage. E' il numero che l'export
// usava come UNICA scala, ed e' ancora il riferimento della miniatura del catalogo, che una lavagna
// vera dietro non ce l'ha (e' un disegno di un esercizio salvato, non di una lavagna montata).
const REF_BOARD_W = 800

// Perche' una funzione e non la divisione scritta nei due punti d'uso: questa e' L'unica regola che
// trasforma i pixel assoluti della lavagna nei pixel del documento, e il guard-rail
// (scripts/test/misura_pdf_lavagna.cjs, e scripts/test/misura_serializzazioni_lavagna.py per la
// parte statica) la ESTRAE e la ESEGUE invece di riscriverla. Un arnese che si rifacesse la formula
// per conto suo misurerebbe la propria copia: verde anche con la regola sbagliata nel .vue.
//
// Perche' la larghezza reale e non un numero fisso: la lavagna dipinge gli elementi in PIXEL
// ASSOLUTI (un giocatore e' 46.5 px a schermo a qualunque larghezza, misurato: 46.5x46.5 su stage
// da 1010, 810, 610, 492 e 232 px) mentre il CAMPO riempie lo stage. La frazione di campo che un
// oggetto occupa dipende dunque da quanto e' largo lo schermo, e il documento deve riportare la
// scala a quella larghezza, non a 800.
//
// Il fallback NON e' un numero decorativo: senza una larghezza dichiarata (lavagna non ancora
// montata, o miniatura del catalogo) si torna al riferimento di prima, non a undefined o a zero.
function scalaElementiExport(canvasWidth, boardWidth) {
  const W = (boardWidth && boardWidth > 0) ? boardWidth : REF_BOARD_W
  return canvasWidth / W
}

// Disegna gli elementi della lavagna (coordinate % 0-100 sul campo) scalati con baseScale
function drawElementsCanvas(ctx, elementi, rect, baseScale, sizeBoost = 1) {
  const sb = baseScale * sizeBoost
  const toX = (xp) => rect.fx + (xp / 100) * rect.fw
  const toY = (yp) => rect.fy + (yp / 100) * rect.fh
  const legacyColors = { 'player-home': '#3b82f6', 'player-away': '#ef4444', 'player-gk': '#f59e0b' }
  // I 5 tipi di una versione vecchia della lavagna, ancora negli esercizi salvati (misurato su PROD
  // 25/11/2026: player-red 51, disk-orange 25, player-blue 19, player-yellow 19, disk-yellow 18 = 132
  // elementi). Senza questa mappa non si dipingevano ne' qui ne' nel PDF: nessun ramo li nominava.
  // DEVE coincidere con `legacyTipi` di frontend/public/lavagna-20250702.html: i due file non possono
  // importarsi (iframe IIFE vs SFC), quindi la coincidenza e' ASSERTA da
  // scripts/test/misura_serializzazioni_lavagna.py, non fidata.
  const legacyTipi = { 'player-red': 'player', 'player-blue': 'player', 'player-yellow': 'player', 'disk-orange': 'disc', 'disk-yellow': 'disc' }
  ;(elementi || []).forEach(el => {
    // Normalizza tipi legacy (vecchia lavagna)
    let tipo = el.tipo
    if (tipo === 'player-home') tipo = 'player'
    else if (tipo === 'player-away') tipo = 'player-bib'
    else if (tipo === 'player-gk') tipo = 'gk'
    else if (tipo === 'arrow' || tipo === 'arrow-curve') tipo = 'pass'
    else if (tipo === 'arrow-dash' || tipo === 'arrow-curve-dash') tipo = 'dribble'
    // hasOwnProperty, non `legacyTipi[tipo]`: con un tipo tipo 'constructor' si leggerebbe la funzione
    // ereditata da Object.prototype e si dipingerebbe un oggetto inesistente
    else if (Object.prototype.hasOwnProperty.call(legacyTipi, tipo)) tipo = legacyTipi[tipo]

    const ex_ = toX(el.x || 0)
    const ey = toY(el.y || 0)
    const ex1 = toX(el.x1 || 0)
    const ey1 = toY(el.y1 || 0)
    const ex2 = toX(el.x2 || 0)
    const ey2 = toY(el.y2 || 0)
    const color = el.colore || el.color || legacyColors[el.tipo] || '#3b82f6'
    const rotation = el.rotazione || 0
    const sX = (el.scaleX || 1) * sb
    const sY = (el.scaleY || 1) * sb
    const fontVisible = 14 * sX >= 5

    if (tipo === 'player' || tipo === 'player-bib' || tipo === 'player-jolly' || tipo === 'gk') {
      ctx.save()
      ctx.translate(ex_, ey)
      ctx.rotate((rotation * Math.PI) / 180)
      ctx.scale(sX, sY)
      const r = 22
      if (tipo === 'player-jolly') {
        // Diamante PIENO, come sul campo (titolare 25/11/2026: «deve avere il colore anche all'interno,
        // adesso e' vuoto»). Vuoto, in miniatura, era un contorno da 2.5px su un campo di 400px
        ctx.beginPath()
        ctx.moveTo(0, -r)
        ctx.lineTo(r, 0)
        ctx.lineTo(0, r)
        ctx.lineTo(-r, 0)
        ctx.closePath()
        ctx.fillStyle = color
        ctx.fill()
        ctx.strokeStyle = color
        ctx.lineWidth = 2.5
        ctx.stroke()
      } else {
        // Cerchio
        ctx.beginPath()
        ctx.arc(0, 0, r, 0, Math.PI * 2)
        ctx.strokeStyle = color
        ctx.lineWidth = 2.5
        ctx.stroke()
        // Fratinato e Portiere pieni. `player` resta VUOTO: non ha piu' il pulsante ma gli esercizi gia'
        // salvati del mister sono pieni di cerchi vuoti, e qui devono restare come li ha lasciati
        if (tipo === 'player-bib' || tipo === 'gk') {
          ctx.fillStyle = color
          ctx.fill()
        }
      }
      // Numero progressivo giocatore. Jolly e Portiere NO: portano una lettera fissa
      if (el.numero && tipo !== 'gk' && tipo !== 'player-jolly' && fontVisible) {
        ctx.fillStyle = tipo === 'player-bib' ? '#ffffff' : color
        ctx.font = 'bold 18px sans-serif'
        ctx.textAlign = 'center'
        ctx.textBaseline = 'middle'
        ctx.fillText(String(el.numero), 0, 1)
      }
      // Jolly: lettera J, Portiere: lettera P. Bianche perche' l'interno ora e' colorato, e a 22px come
      // le dipinge la lavagna (era 16: qui e nel PDF la lettera usciva piu' piccola che a schermo)
      if ((tipo === 'gk' || tipo === 'player-jolly') && fontVisible) {
        ctx.fillStyle = '#ffffff'
        ctx.font = 'bold 22px sans-serif'
          ctx.textAlign = 'center'
          ctx.textBaseline = 'middle'
          ctx.fillText(tipo === 'gk' ? 'P' : 'J', 0, 1)
      }
      ctx.restore()
    } else if (tipo === 'ball') {
      ctx.save()
      ctx.translate(ex_, ey)
      ctx.rotate((rotation * Math.PI) / 180)
      ctx.scale(sX, sY)
      // Corpo bianco del pallone
      ctx.beginPath()
      ctx.arc(0, 0, 14, 0, Math.PI * 2)
      ctx.fillStyle = '#ffffff'
      ctx.fill()
      ctx.strokeStyle = color
      ctx.lineWidth = 2
      ctx.stroke()
      // Pentagono centrale
      const r = 6.5
      ctx.beginPath()
      for (let i = 0; i < 5; i++) {
        const a = ((-90 + i * 72) * Math.PI) / 180
        const px = r * Math.cos(a), py = r * Math.sin(a)
        if (i === 0) ctx.moveTo(px, py)
        else ctx.lineTo(px, py)
      }
      ctx.closePath()
      ctx.fillStyle = color
      ctx.fill()
      // 5 raggi dal pentagono al bordo
      ctx.lineWidth = 1.5
      for (let i = 0; i < 5; i++) {
        const a = ((-90 + i * 72) * Math.PI) / 180
        ctx.beginPath()
        ctx.moveTo(r * Math.cos(a), r * Math.sin(a))
        ctx.lineTo(13.5 * Math.cos(a), 13.5 * Math.sin(a))
        ctx.strokeStyle = color
        ctx.stroke()
      }
      ctx.restore()
    } else if (tipo === 'cone') {
      ctx.save()
      ctx.translate(ex_, ey)
      ctx.rotate((rotation * Math.PI) / 180)
      ctx.scale(sX, sY)
      // Base del cono
      ctx.beginPath()
      ctx.ellipse(0, 7, 16, 5, 0, 0, Math.PI * 2)
      ctx.fillStyle = color
      ctx.fill()
      // Corpo trapezoidale
      ctx.beginPath()
      ctx.moveTo(-10, 7)
        ctx.lineTo(-4, -12)
        ctx.lineTo(4, -12)
        ctx.lineTo(10, 7)
      ctx.closePath()
      ctx.fill()
      // Banda riflettente
      ctx.beginPath()
      ctx.moveTo(-6, -3)
        ctx.lineTo(6, -3)
      ctx.strokeStyle = 'rgba(255,255,255,0.35)'
      ctx.lineWidth = 2
      ctx.stroke()
      ctx.restore()
    } else if (tipo === 'disc') {
      ctx.save()
      ctx.translate(ex_, ey)
      ctx.rotate((rotation * Math.PI) / 180)
      ctx.scale(sX, sY)
      // Disco piatto con cupoletta centrale
      ctx.beginPath()
      ctx.ellipse(0, 0, 18, 12, 0, 0, Math.PI * 2)
      ctx.fillStyle = color
      ctx.fill()
      ctx.beginPath()
      ctx.ellipse(0, -6, 6, 3, 0, 0, Math.PI * 2)
      ctx.fillStyle = 'rgba(0,0,0,0.3)'
      ctx.fill()
      ctx.restore()
    } else if (tipo === 'flag') {
      ctx.save()
      ctx.translate(ex_, ey)
      ctx.rotate((rotation * Math.PI) / 180)
      ctx.scale(sX, sY)
      // Asta
      ctx.fillStyle = '#cbd5e1'
      ctx.fillRect(-1.5, -36, 3, 36)
      // Bandierina triangolare
      ctx.beginPath()
      ctx.moveTo(1.5, -36)
        ctx.lineTo(20, -30)
        ctx.lineTo(1.5, -24)
      ctx.closePath()
      ctx.fillStyle = color
      ctx.fill()
      ctx.restore()
    } else if (tipo === 'ring') {
      ctx.save()
      ctx.translate(ex_, ey)
      ctx.rotate((rotation * Math.PI) / 180)
      ctx.scale(sX, sY)
      ctx.beginPath()
      ctx.arc(0, 0, 18, 0, Math.PI * 2)
      ctx.strokeStyle = color
      ctx.lineWidth = 5
      ctx.stroke()
      ctx.restore()
    } else if (tipo === 'ladder') {
      ctx.save()
      ctx.translate(ex_, ey)
      ctx.rotate((rotation * Math.PI) / 180)
      ctx.scale(sX, sY)
      ctx.fillStyle = color
      ctx.fillRect(-28, -8.5, 56, 3)
      ctx.fillRect(-28, 5.5, 56, 3)
      for (const rx of [-21, -7, 7, 21]) {
          ctx.fillRect(rx - 1.5, -8.5, 3, 17)
      }
      ctx.restore()
    } else if (tipo === 'hurdle') {
      ctx.save()
      ctx.translate(ex_, ey)
      ctx.rotate((rotation * Math.PI) / 180)
      ctx.scale(sX, sY)
      ctx.fillStyle = color
      ctx.fillRect(-22, -13, 44, 3)
      ctx.fillRect(-22, -10, 3, 13)
      ctx.fillRect(19, -10, 3, 13)
      ctx.beginPath()
      ctx.ellipse(-20.5, 4.5, 5, 2, 0, 0, Math.PI * 2)
      ctx.fill()
      ctx.beginPath()
      ctx.ellipse(20.5, 4.5, 5, 2, 0, 0, Math.PI * 2)
      ctx.fill()
      ctx.restore()
    } else if (tipo === 'mannequin') {
      ctx.save()
      ctx.translate(ex_, ey)
      ctx.rotate((rotation * Math.PI) / 180)
      ctx.scale(sX * 0.046, sY * 0.046)
      ctx.translate(-250, -650)
      ctx.fillStyle = color
      ctx.fill(new Path2D(MANNEQUIN_SVG_PATH))
      ctx.restore()
    } else if (tipo === 'zone' && el.x1 != null) {
      // Zona legacy (definita dagli angoli)
      ctx.save()
      ctx.strokeStyle = color
      ctx.lineWidth = 1
      ctx.setLineDash([3, 2])
      ctx.strokeRect(Math.min(ex1, ex2), Math.min(ey1, ey2), Math.abs(ex2 - ex1), Math.abs(ey2 - ey1))
      ctx.setLineDash([])
      ctx.restore()
    } else if (tipo === 'zone') {
      ctx.save()
      ctx.translate(ex_, ey)
      ctx.rotate((rotation * Math.PI) / 180)
      ctx.scale(sX, sY)
      ctx.globalAlpha = 0.25
      ctx.fillStyle = color
      ctx.fillRect(-75, -50, 150, 100)
      ctx.globalAlpha = 1
      ctx.strokeStyle = color
      ctx.lineWidth = 1.5
      ctx.setLineDash([6, 4])
      ctx.strokeRect(-75, -50, 150, 100)
      ctx.setLineDash([])
      ctx.restore()
    } else if (tipo === 'free') {
      // Tratto a mano libera. I punti arrivano PIATTI [x,y,...] in %, come `line`: e' cosi' che li
      // serializza getElements nella lavagna. Il ramo che c'era qui prima leggeva punti {x,y} e li
      // chiamava "legacy": forma che NON esiste in nessun esercizio, misurato il 2026-12-03 su DEV e
      // PROD (`jsonb_typeof` su ogni elemento di allenamenti.esercizi: zero righe di tipo `free`, zero
      // righe con `points` di oggetti). La si tollera comunque appiattendola, perche' "non conosco la
      // forma e quindi non la dipingo" e' esattamente il modo in cui un disegno sparisce in silenzio
      let pts = Array.isArray(el.points) ? el.points.slice()
        : (el.x1 != null && el.x2 != null && el.y1 != null && el.y2 != null)
          ? [el.x1, el.y1, el.x2, el.y2]
          : null
      if (pts && pts.length && typeof pts[0] === 'object') {
        const flat = []
        pts.forEach(p => { flat.push(p && p.x != null ? p.x : 0, p && p.y != null ? p.y : 0) })
        pts = flat
      }
      if (pts && pts.length >= 4) {
        ctx.save()
        ctx.strokeStyle = color
        ctx.lineCap = 'round'
        ctx.lineJoin = 'round'
        // 2.5 = FREE_W della lavagna (frontend/public/lavagna-20250702.html), perche' la miniatura e il
        // PDF devono riportare lo SPESSORE che il mister ha visto, non uno inventato qui
        ctx.lineWidth = Math.max(1.5, 2.5 * sb)
        ctx.beginPath()
        ctx.moveTo(toX(pts[0]), toY(pts[1]))
        // la lavagna addolcisce gli stessi segmenti con Konva tension 0.4: qui si passa per i punti
        // medi, che e' l'equivalente in canvas 2D. Disegnarli diritti avrebbe dato campo e miniatura di
        // due oggetti diversi (la lezione del rombo che in miniatura era un quadrato)
        for (let i = 2; i < pts.length - 2; i += 2) {
          const mx = (pts[i] + pts[i + 2]) / 2, my = (pts[i + 1] + pts[i + 3]) / 2
          ctx.quadraticCurveTo(toX(pts[i]), toY(pts[i + 1]), toX(mx), toY(my))
        }
        ctx.lineTo(toX(pts[pts.length - 2]), toY(pts[pts.length - 1]))
        ctx.stroke()
        ctx.restore()
      }
    } else if (tipo === 'coord') {
      ctx.save()
      ctx.translate(ex_, ey)
      ctx.rotate((rotation * Math.PI) / 180)
      ctx.scale(sX, sY)
      // Rettangolo giallo
      ctx.fillStyle = color
      ctx.beginPath()
      ctx.roundRect(-20, -4, 40, 8, 2)
      ctx.fill()
      // Cerchi ai lati
      ctx.fillStyle = color
      ctx.beginPath()
      ctx.arc(-20, 0, 5, 0, Math.PI * 2)
      ctx.fill()
      ctx.beginPath()
      ctx.arc(20, 0, 5, 0, Math.PI * 2)
      ctx.fill()
      ctx.restore()
    } else if (tipo === 'pole') {
      ctx.save()
      ctx.translate(ex_, ey)
      ctx.rotate((rotation * Math.PI) / 180)
      ctx.scale(sX, sY)
      // Ombra
      ctx.fillStyle = color
      ctx.beginPath()
      ctx.ellipse(0, 15, 8, 4, 0, 0, Math.PI * 2)
      ctx.fill()
      // Asta rossa
      ctx.fillStyle = color
      ctx.fillRect(-3, -15, 6, 30)
      ctx.restore()
    } else if (tipo === 'goal') {
      ctx.save()
      ctx.translate(ex_, ey)
      ctx.rotate((rotation * Math.PI) / 180)
      ctx.scale(sX, sY)
      const w = 36, h = 18
      ctx.strokeStyle = '#fff'
      ctx.lineWidth = 3
      // Linea di porta
      ctx.beginPath()
      ctx.moveTo(-w, -h)
      ctx.lineTo(-w, h)
      ctx.stroke()
      ctx.beginPath()
      ctx.moveTo(w, -h)
      ctx.lineTo(w, h)
      ctx.stroke()
      // Attraverso
      ctx.beginPath()
      ctx.moveTo(-w, -h)
      ctx.lineTo(w, -h)
      ctx.stroke()
      // Rete (linee orizzontali)
      ctx.strokeStyle = 'rgba(255,255,255,0.3)'
      ctx.lineWidth = 0.8
      for (let i = -h + 6; i < h; i += 6) {
        ctx.beginPath()
        ctx.moveTo(-w, i)
        ctx.lineTo(w, i)
        ctx.stroke()
      }
      // Linee verticali rete
      for (let i = -w + 12; i < w; i += 12) {
        ctx.beginPath()
        ctx.moveTo(i, -h)
        ctx.lineTo(i, h)
        ctx.stroke()
      }
      ctx.restore()
    } else if (tipo === 'line') {
      ctx.save()
      ctx.strokeStyle = color
      ctx.lineCap = 'round'
      ctx.lineJoin = 'round'
      ctx.lineWidth = Math.max(1.5, 2 * sb)
      const pts = (Array.isArray(el.points) && el.points.length >= 4)
        ? el.points
        : (el.x1 != null && el.x2 != null && el.y1 != null && el.y2 != null)
          ? [el.x1, el.y1, el.x2, el.y2]
          : null
      if (pts && pts.length >= 4) {
        ctx.beginPath()
        ctx.moveTo(toX(pts[0]), toY(pts[1]))
        for (let i = 2; i < pts.length; i += 2) {
          ctx.lineTo(toX(pts[i]), toY(pts[i + 1]))
        }
        ctx.stroke()
      }
      ctx.restore()
    } else if (['pass', 'dribble', 'wallpass', 'shot', 'movement'].includes(tipo)) {
      ctx.save()
      let x1 = el.x1, y1 = el.y1, x2 = el.x2, y2 = el.y2
      if (x1 == null || x2 == null || y1 == null || y2 == null) {
        const cx = el.x != null ? el.x : 50, cy = el.y != null ? el.y : 50
        const rLen = el.length || 15
        const rad = (el.rotazione || 0) * Math.PI / 180
        x1 = cx - (rLen / 2) * Math.cos(rad)
        y1 = cy - (rLen / 2) * Math.sin(rad)
        x2 = cx + (rLen / 2) * Math.cos(rad)
        y2 = cy + (rLen / 2) * Math.sin(rad)
      }
      const p1x = toX(x1), p1y = toY(y1)
      const p2x = toX(x2), p2y = toY(y2)
      const dx = p2x - p1x, dy = p2y - p1y
      const len = Math.sqrt(dx * dx + dy * dy)
      if (len > 0) {
        const ux = dx / len, uy = dy / len
        const px = -uy, py = ux
        const aLen = Math.min(18 * sb, len * 0.4)
        const aWidth = aLen * 0.5
        const lw = Math.max(1.8, 2.5 * sb)
        ctx.strokeStyle = color
        ctx.fillStyle = color
        ctx.lineWidth = lw
        ctx.lineCap = 'round'
        ctx.lineJoin = 'round'

        if (tipo === 'pass') {
          ctx.beginPath()
          ctx.moveTo(p1x, p1y)
          ctx.lineTo(p2x, p2y)
          ctx.stroke()
          // Arrowhead
          ctx.beginPath()
          ctx.moveTo(p2x, p2y)
          ctx.lineTo(p2x - ux * aLen + px * aWidth, p2y - uy * aLen + py * aWidth)
          ctx.lineTo(p2x - ux * aLen - px * aWidth, p2y - uy * aLen - py * aWidth)
          ctx.closePath()
          ctx.stroke()
        } else if (tipo === 'dribble') {
          ctx.setLineDash([6 * sb, 4 * sb])
          ctx.beginPath()
          ctx.moveTo(p1x, p1y)
          ctx.lineTo(p2x, p2y)
          ctx.stroke()
          ctx.setLineDash([])
          // Arrowhead
          ctx.beginPath()
          ctx.moveTo(p2x, p2y)
          ctx.lineTo(p2x - ux * aLen + px * aWidth, p2y - uy * aLen + py * aWidth)
          ctx.lineTo(p2x - ux * aLen - px * aWidth, p2y - uy * aLen - py * aWidth)
          ctx.closePath()
          ctx.stroke()
        } else if (tipo === 'wallpass') {
          ctx.beginPath()
          ctx.moveTo(p1x, p1y)
          ctx.lineTo(p2x, p2y)
          ctx.stroke()
          // Forward Arrowhead
          ctx.beginPath()
          ctx.moveTo(p2x, p2y)
          ctx.lineTo(p2x - ux * aLen + px * aWidth, p2y - uy * aLen + py * aWidth)
          ctx.lineTo(p2x - ux * aLen - px * aWidth, p2y - uy * aLen - py * aWidth)
          ctx.closePath()
          ctx.stroke()
          // Backward Arrowhead
          ctx.beginPath()
          ctx.moveTo(p1x, p1y)
          ctx.lineTo(p1x + ux * aLen + px * aWidth, p1y + uy * aLen + py * aWidth)
          ctx.lineTo(p1x + ux * aLen - px * aWidth, p1y + uy * aLen - py * aWidth)
          ctx.closePath()
          ctx.stroke()
        } else if (tipo === 'shot') {
          // Due linee parallele
          const off = 3.5 * sb
          ctx.beginPath()
          ctx.moveTo(p1x + px * off, p1y + py * off)
          ctx.lineTo(p2x + px * off, p2y + py * off)
          ctx.stroke()
          ctx.beginPath()
          ctx.moveTo(p1x - px * off, p1y - py * off)
          ctx.lineTo(p2x - px * off, p2y - py * off)
          ctx.stroke()
          // Arrowhead
          ctx.beginPath()
          ctx.moveTo(p2x, p2y)
          ctx.lineTo(p2x - ux * aLen + px * aWidth, p2y - uy * aLen + py * aWidth)
          ctx.lineTo(p2x - ux * aLen - px * aWidth, p2y - uy * aLen - py * aWidth)
          ctx.closePath()
          ctx.stroke()
          // Barretta perpendicolare alla fine
          const barOff = 6 * sb
          const barHalf = 10 * sb
          const barCenterX = p2x + ux * barOff
          const barCenterY = p2y + uy * barOff
          ctx.beginPath()
          ctx.moveTo(barCenterX + px * barHalf, barCenterY + py * barHalf)
          ctx.lineTo(barCenterX - px * barHalf, barCenterY - py * barHalf)
          ctx.stroke()
        } else if (tipo === 'movement') {
          // Onda sinusoidale
          const amp = 5 * sb
          const nWaves = Math.max(1, Math.round(len / (24 * sb)))
          const steps = nWaves * 12
          ctx.beginPath()
          ctx.moveTo(p1x, p1y)
          for (let i = 0; i <= steps; i++) {
            const t = len * i / steps
            const waveOff = amp * Math.sin(2 * Math.PI * nWaves * t / len)
            ctx.lineTo(p1x + ux * t + px * waveOff, p1y + uy * t + py * waveOff)
          }
          ctx.stroke()
          // Arrowhead
          ctx.beginPath()
          ctx.moveTo(p2x, p2y)
          ctx.lineTo(p2x - ux * aLen + px * aWidth, p2y - uy * aLen + py * aWidth)
          ctx.lineTo(p2x - ux * aLen - px * aWidth, p2y - uy * aLen - py * aWidth)
          ctx.closePath()
          ctx.stroke()
        }
      }
      ctx.restore()
    } else if (tipo === 'text' && fontVisible) {
      ctx.save()
      ctx.translate(ex_, ey)
      ctx.rotate((rotation * Math.PI) / 180)
      ctx.scale(sX, sY)
      ctx.fillStyle = color
      // 16px e Arial, non 20px sans-serif: la lavagna dipinge la stessa scritta con
      // `Konva.Text({fontSize:16})` e il fontFamily di default di Konva e' Arial
      // (lavagna-20250702.html, createTextEl). Erano due costanti indipendenti nei due renderer,
      // e il testo era l'unico tipo a crescere del 25% nel documento: misurato 30/11/2026, a
      // parita' di larghezza della lavagna il testo stava 1.23x la mediana degli altri tipi
      ctx.font = '16px Arial'
      ctx.textAlign = 'center'
      ctx.textBaseline = 'middle'
      ctx.fillText(el.text || 'Testo', 0, 0)
      ctx.restore()
    }
  })
}

async function exportPdf() {
  const doc = new jsPDF('portrait', 'mm', 'a4')
  const pageWidth = doc.internal.pageSize.getWidth()
  const pageHeight = doc.internal.pageSize.getHeight()
  const margin = 15

  const focusLabels = {
    'tecnica': 'Tecnica',
    'tattica': 'Tattica',
    'fisico': 'Fisico',
    'capacita-coordinativa': 'Cap. Coordinativa',
    'palleggio': 'Palleggio',
    'passaggio': 'Passaggio',
    'conclusione': 'Conclusione',
    'difesa': 'Difesa',
    'attacco': 'Attacco',
    'possessione': 'Possesso',
    'set-piece': 'Set Piece',
    'attivazione': 'Attivazione'
  }

  // Header sulla prima pagina
  doc.setFontSize(22)
  doc.setTextColor(220, 38, 38)
  doc.text('Allenamento del ' + formatDate(selectedDay.value?.data || ''), pageWidth / 2, 25, { align: 'center' })
  doc.setFontSize(12)
  doc.setTextColor(100, 100, 100)
  doc.text(categoriaAttiva.value?.nome + ' ' + (categoriaAttiva.value?.anno || ''), pageWidth / 2, 37, { align: 'center' })

  // Sincronizza elementi aggiornati dalle lavagne visibili
  if (tacticalBoardRefs.value) {
    for (let i = 0; i < tacticalBoardRefs.value.length; i++) {
      const tb = tacticalBoardRefs.value[i]
      if (tb && typeof tb.requestElements === 'function') {
        try {
          const freshEl = await tb.requestElements()
          if (freshEl && esercizi.value[i]) {
            esercizi.value[i].elementi = freshEl
          }
        } catch (e) {
          // Qui il muto era `catch (e) {}`, e il costo non e' un errore in meno: e' un PDF STAMPA TO con
          // il disegno vecchio. Questo e' il punto in cui l'export chiede alla lavagna viva gli elementi
          // aggiornati prima di disegnarli; se la domanda fallisce e non lo dice, il foglio esce con la
          // copia in memoria di prima — plausibile, e falso, e parte in chat verso i genitori.
          // Non si interrompe l'export (il titolare ha chiesto che il contenuto non si tocchi mai), ma
          // il nome dell'esercizio e l'indice vanno in console: e' l'unica traccia che resta
          console.error('export PDF: la lavagna non ha risposto, questo esercizio esce con gli elementi in memoria',
            esercizi.value[i]?.titolo, i, e)
        }
      }
    }
  }

  for (let idx = 0; idx < esercizi.value.length; idx++) {
    const ex = esercizi.value[idx]
    if (idx > 0) doc.addPage()
    let y = idx === 0 ? 48 : 18

    // Titolo esercizio con numero
    doc.setTextColor(220, 38, 38)
    doc.setFontSize(16)
    doc.text('Esercizio ' + (idx + 1) + ': ' + (ex.titolo || 'Senza titolo'), margin, y)

    // Focus, Spazio, Tempo - stessa riga
    y += 14
    doc.setFontSize(9)
    let metaX = margin
    if (ex.focus) {
      const focusLabel = 'Focus: ' + (focusLabels[ex.focus] || ex.focus)
      const focusW = doc.getTextWidth(focusLabel) + 6
      doc.setFillColor(59, 130, 246)
      doc.roundedRect(metaX, y - 3, focusW, 6, 1.5, 1.5, 'F')
      doc.setTextColor(255, 255, 255)
      doc.text(focusLabel, metaX + focusW / 2, y + 1, { align: 'center' })
      metaX += focusW + 4
    }
    if (ex.spazio) {
      const spazioW = doc.getTextWidth('Spazio: ' + ex.spazio) + 6
      doc.setFillColor(16, 185, 129)
      doc.roundedRect(metaX, y - 3, spazioW, 6, 1.5, 1.5, 'F')
      doc.setTextColor(255, 255, 255)
      doc.text('Spazio: ' + ex.spazio, metaX + spazioW / 2, y + 1, { align: 'center' })
      metaX += spazioW + 4
    }
    if (ex.tempo) {
      const tempoW = doc.getTextWidth('Tempo: ' + ex.tempo) + 6
      doc.setFillColor(245, 158, 11)
      doc.roundedRect(metaX, y - 3, tempoW, 6, 1.5, 1.5, 'F')
      doc.setTextColor(255, 255, 255)
      doc.text('Tempo: ' + ex.tempo, metaX + tempoW / 2, y + 1, { align: 'center' })
    }

    // Separatore
    y += 6
    doc.setDrawColor(220, 38, 38)
    doc.setLineWidth(0.4)
    doc.line(margin, y, pageWidth - margin, y)

    // Descrizione
    y += 8
    if (ex.descrizione) {
      doc.setFontSize(10)
      doc.setTextColor(50, 50, 50)
      const descLines = doc.splitTextToSize(ex.descrizione, pageWidth - (margin * 2))
      doc.text(descLines, margin, y)
      y += descLines.length * 5.5
    }

    // Canvas snapshot - disegna il campo su un canvas nascosto
    y += 5
    await nextTick()

    const fieldMode = ex.campo_con_righe === 'half' ? 'half' : (ex.campo_con_righe === 'blank' ? 'blank' : 'full')
    // Canvas sempre a piena larghezza (come la lavagna): il campo a metà è
    // centrato e limitato a metà larghezza da drawFieldCanvas, non il canvas
    const canvasWidth = 800
    const canvasHeight = Math.round(canvasWidth * 68 / 105)
    const exportCanvas = document.createElement('canvas')
    exportCanvas.width = canvasWidth
    exportCanvas.height = canvasHeight
    const ctx = exportCanvas.getContext('2d')

    // Campo da calcio (stessa geometria della lavagna)
    const rect = drawFieldCanvas(ctx, canvasWidth, canvasHeight, fieldMode)

    // Elementi proporzionati al campo: la scala la decide la lavagna VERA, non un 800 fisso.
    // Il riferimento era `canvasWidth / 800`, cioe' "la lavagna e' larga 800 px": falso quasi
    // sempre, perche' la larghezza reale e' quella che la lavagna dichiara (boardWidth). Misurato
    // il 30/11/2026 sulla lavagna vera (scripts/test/misura_pdf_lavagna.cjs, stesso arnese di
    // scripts/test/verifica_ui_lavagna.sh) su stage da 1010/810/610/492/232 px: rapporto
    // pdf/campo 1.30 / 1.05 / 0.79 / 0.64 / 0.30, cioe' gli oggetti raddoppiavano o dimezzavano
    // la frazione di campo solo in base a quanto era largo lo schermo del mister.
    const tb = (tacticalBoardRefs.value || [])[idx]
    drawElementsCanvas(ctx, ex.elementi, rect, scalaElementiExport(canvasWidth, tb && tb.boardWidth))

    // Aggiungi immagine al PDF
    const imgData = exportCanvas.toDataURL('image/png')
    const availableH = pageHeight - y - 10
    const maxW = pageWidth - (margin * 2)
    const imgWidth = canvasWidth
    const imgHeight = canvasHeight
    const ratio = Math.min(maxW / imgWidth, availableH / imgHeight, 1)
    const imgW = imgWidth * ratio
    const imgH = imgHeight * ratio
    const imgX = margin + (maxW - imgW) / 2
    doc.addImage(imgData, 'PNG', imgX, y, imgW, imgH)
    
  }

  const categoriaNome = (categoriaAttiva.value?.nome || 'Categoria').replace(/[/\\?%*:|"<>]/g, '_')
  const dataSelezionata = selectedDay.value?.data || 'data'
  const dataFormattata = dataSelezionata.split('-').reverse().join('-')
  const filename = `Scheda_${categoriaNome}_del_${dataFormattata}.pdf`
  await saveOrSharePdf(doc, filename, `Scheda Allenamento ${categoriaAttiva.value?.nome || ''}`.trim())
}

function saveEsercizio(ex) {
  if (!selectedDay.value) return
  markDirty()
  debouncedSave()
}

function updateElementi(ex, newElements) {
  const idx = esercizi.value.findIndex(e => e.id === ex.id)
  if (idx !== -1) {
    const current = JSON.stringify(esercizi.value[idx].elementi || [])
    const incoming = JSON.stringify(newElements || [])
    if (current === incoming) return
    esercizi.value[idx].elementi = newElements
  }
  markDirty()
  debouncedSave()
}

// GLI ELEMENTI CHE LA LAVAGNA NON SA DIPINGERE. Restano nel disegno (la lavagna li conserva e li
// rimanda identici: senza quello, il primo salvataggio dopo l'apertura li cancellava) ma a schermo
// non ci sono e nel PDF nemmeno. Qui si dichiara QUANTI E QUALI, perche' "campo pulito" e "campo con
// dentro qualcosa che non si vede" a schermo sono la stessa immagine. La lista la dice la lavagna:
// la pagina non si tiene un proprio elenco di tipi, che e' il modo in cui due elenchi divergono il
// giorno che si aggiunge uno strumento. Non finisce nel payload: e' una fotografia della UI
const nonRiconosciutiPerIndice = ref({})
function setNonRiconosciuti(idx, tipi) {
  const lista = (Array.isArray(tipi) ? tipi : []).filter(t => typeof t === 'string' && t)
  if (lista.length === 0) {
    delete nonRiconosciutiPerIndice.value[idx]
    return
  }
  nonRiconosciutiPerIndice.value[idx] = lista
}
function avvisoNonRiconosciuti(idx) {
  const lista = nonRiconosciutiPerIndice.value[idx] || []
  if (!lista.length) return ''
  const nomi = [...new Set(lista)]
  const resto = nomi.length > 3 ? ` +${nomi.length - 3}` : ''
  const unita = lista.length === 1 ? 'elemento' : 'elementi'
  return `⚠ ${lista.length} ${unita} che la lavagna non sa dipingere: ${nomi.slice(0, 3).join(', ')}${resto}. ` +
    'Restano salvati, ma non si vedono e non escono nel PDF.'
}

function handleFieldModeChange(ex, mode) {
  const idx = esercizi.value.findIndex(e => e.id === ex.id)
  if (idx !== -1) {
    esercizi.value[idx].campo_con_righe = mode
  }
  markDirty()
  debouncedSave()
}

function debouncedSave() {
  if (saveDebounceTimer) {
    clearTimeout(saveDebounceTimer)
  }
  saveDebounceTimer = setTimeout(() => {
    saveDataToServer()
  }, 800)
}

let saveRevision = 0

function markDirty() {
  hasChanges.value = true
  saveRevision++
}

function saveDataToServer() {
  if (!selectedDay.value) return

  if (saveLoading.value) {
    markDirty()
    return
  }

  saveLoading.value = true
  const revisionAtStart = saveRevision

  const payload = {
    categoria_id: categoriaId,
    data: selectedDay.value.data,
    esercizi: esercizi.value.map((e, idx) => {
      return {
        ordine: idx + 1,
        titolo: e.titolo || '',
        descrizione: e.descrizione || '',
        focus: e.focus || '',
        spazio: e.spazio || '',
        tempo: e.tempo || '',
        campo_con_righe: e.campo_con_righe,
        elementi: (e.elementi || []).map(el => ({
          tipo:      el.tipo      ?? el.type   ?? '',
          x:         el.x        ?? null,
          y:         el.y        ?? null,
          rotazione: el.rotazione ?? 0,
          colore:    el.colore    ?? el.color  ?? null,
          numero:    el.numero    ?? el.num    ?? null,
          size:      el.size      ?? null,
          w:         el.w        ?? null,
          h:         el.h        ?? null,
          scaleX:    el.scaleX   ?? null,
          scaleY:    el.scaleY   ?? null,
          x1:        el.x1       ?? null,
          y1:        el.y1       ?? null,
          x2:        el.x2       ?? null,
          y2:        el.y2       ?? null,
          points:    el.points   ?? null,
          text:      el.text     ?? null,
          length:    el.length   ?? null,
          wavy:      el.wavy     ?? false,
        }))
      }
    })
  }

  saveAllenamenti(categoriaId, payload)
    .then(() => {
      if (saveRevision === revisionAtStart) {
        hasChanges.value = false
      }
      saveError.value = ''
    })
    .catch(err => {
      saveError.value = err.response?.data?.detail || 'Errore durante il salvataggio. Riprova.'
    })
    .finally(() => {
      saveLoading.value = false
      if (saveRevision !== revisionAtStart) {
        saveDataToServer()
      }
    })
}

function openSaveToCatalogoDialog() {
  const exercisesWithTitles = esercizi.value.filter(e => e.titolo && e.titolo.trim())
  if (exercisesWithTitles.length === 0) {
    toast.warning('Non ci sono esercizi con titolo da condividere')
    return
  }
  exercisesWithTitles.forEach(ex => {
    if (selectedForCatalogo.value[ex.id] === undefined) {
      selectedForCatalogo.value[ex.id] = true
    }
  })
  showCatalogoSelectDialog.value = true
}

function closeCatalogoSelectDialog() {
  showCatalogoSelectDialog.value = false
  selectedForCatalogo.value = {}
}

function confirmSaveSelectedToCatalogo() {
  const selectedExercises = esercizi.value.filter(ex => selectedForCatalogo.value[ex.id])
  if (selectedExercises.length === 0) {
    toast.warning('Seleziona almeno un esercizio')
    return
  }
  
  closeCatalogoSelectDialog()
  saveLoading.value = true
  
  let savedCount = 0
  let failedCount = 0
  const failedTitles = []
  const promises = selectedExercises.map(ex => {
    if (!ex.titolo || !ex.titolo.trim()) {
      return Promise.resolve()
    }
    return saveEsercizioToCatalogo({
      titolo: ex.titolo,
      focus: ex.focus || '',
      spazio: ex.spazio || '',
      tempo: ex.tempo || '',
      descrizione: ex.descrizione || '',
      campo_con_righe: ex.campo_con_righe,
      visibilita: catalogoVisibilita.value,
      elementi: (ex.elementi || []).map(el => ({
        tipo: el.tipo ?? el.type ?? '',
        x: el.x ?? null,
        y: el.y ?? null,
        rotazione: el.rotazione ?? 0,
        colore: el.colore ?? el.color ?? null,
        numero: el.numero ?? el.num ?? null,
        size: el.size ?? null,
        w: el.w ?? null,
        h: el.h ?? null,
        scaleX: el.scaleX ?? null,
        scaleY: el.scaleY ?? null,
        x1: el.x1 ?? null,
        y1: el.y1 ?? null,
        x2: el.x2 ?? null,
        y2: el.y2 ?? null,
        points: el.points ?? null,
        text: el.text ?? null,
        length: el.length ?? null,
        wavy: el.wavy ?? false,
      }))
    }).then(() => {
      savedCount++
    }).catch(e => {
      failedCount++
      failedTitles.push(ex.titolo)
      console.error('Errore salvataggio catalogo:', e)
    })
  })
  
  Promise.all(promises).then(() => {
    saveLoading.value = false
    let msg = `Condivisi ${savedCount} esercizi!`
    if (failedCount > 0) {
      msg += `\n\nFalliti: ${failedTitles.join(', ')}`
      toast.warning(msg)
    } else {
      toast.success(msg)
    }
  })
}

onMounted(async () => {
  currentMonth.value = currentDate.getMonth() + 1
  currentYear.value = currentDate.getFullYear()
  
  if (!categoriaAttiva.value || categoriaAttiva.value.id !== categoriaId) {
    const societaId = (await import('../../store.js')).useStore().societaAttiva.value?.id
    const res = await getAllCategorie(societaId)
    const cats = res.data || []
    const cat = cats.find(c => c.id === categoriaId)
    if (cat) setCategoria(cat)
  }
  checkRotate()
  window.addEventListener('resize', checkRotate)
})

const checkRotate = () => {
  const isMobile = window.innerWidth <= 768
  const isPortrait = window.innerHeight > window.innerWidth
  showRotateMessage.value = isMobile && isPortrait
}

onBeforeRouteLeave(async () => {
  if (hasChanges.value) {
    // Recupera elementi freschi dall'iframe prima di salvare
    const selectedIndex = esercizi.value.findIndex(ex => ex.id === selectedExercise.value?.id)
    if (selectedIndex !== -1 && tacticalBoardRefs.value[selectedIndex]) {
      try {
        const elements = await tacticalBoardRefs.value[selectedIndex].requestElements()
        if (elements) {
          esercizi.value[selectedIndex].elementi = elements
        }
      } catch (err) {
        console.error('[Allenamenti] Errore recupero elementi:', err)
      }
    }
    // Cancella debounce e salva subito
    if (saveDebounceTimer) {
      clearTimeout(saveDebounceTimer)
      saveDebounceTimer = null
    }
    saveDataToServer()
  }
})

onUnmounted(() => {
  window.removeEventListener('resize', checkRotate)
  hideTopbar.value = false
})
</script>

<style scoped>
.allenamenti-page {
  position: relative;
  display: flex;
  flex-direction: column;
  height: 100vh;
  width: 100%;
  background: var(--color-bg);
  overflow: hidden;
}

.allenamenti-body {
  position: relative;
  z-index: 1;
  flex: 1;
  overflow-y: auto;
  padding: 1rem 1rem 2rem;
  width: 100%;
  box-sizing: border-box;
  display: flex;
  flex-direction: column;
  max-width: 100%;
  margin: 0;
}

/* ── Background Glows ── */
.bg-glow {
  position: fixed;
  border-radius: 50%;
  filter: blur(120px);
  pointer-events: none;
  z-index: 0;
}

.bg-glow-1 {
  width: 500px;
  height: 500px;
  top: -150px;
  right: -80px;
  background: radial-gradient(circle, rgba(168, 85, 247, 0.06) 0%, transparent 70%);
  animation: glowFloat 8s ease-in-out infinite;
}

.bg-glow-2 {
  width: 400px;
  height: 400px;
  bottom: -100px;
  left: -80px;
  background: radial-gradient(circle, rgba(59, 130, 246, 0.05) 0%, transparent 70%);
  animation: glowFloat 10s ease-in-out infinite reverse;
}

@keyframes glowFloat {
  0%, 100% { transform: translate(0, 0) scale(1); }
  33% { transform: translate(25px, -18px) scale(1.05); }
  66% { transform: translate(-18px, 12px) scale(0.95); }
}

/* ── Header ── */
.page-header {
  position: relative;
  z-index: 1;
  padding: 1.5rem 2rem 1rem;
  animation: fadeSlideIn 0.6s ease-out both;
}

.header-top {
  display: flex;
  gap: 0.5rem;
  margin-bottom: 1rem;
}

.btn-back-pill,
.btn-pill {
  display: inline-flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.4rem 0.4rem 0.4rem 1rem;
  background: var(--color-surface);
  backdrop-filter: blur(10px);
  border: 1px solid var(--color-border);
  border-radius: 100px;
  color: var(--color-text-secondary);
  font-family: var(--font-sans, system-ui, sans-serif);
  font-size: 0.8125rem;
  font-weight: 500;
  cursor: pointer;
  transition: all 0.2s;
}

.btn-pill {
  padding: 0.4rem 0.75rem;
}

.btn-back-pill svg,
.btn-pill svg {
  background: var(--color-bg);
  border-radius: 50%;
  width: 24px;
  height: 24px;
  padding: 3px;
}

.btn-back-pill:hover,
.btn-pill:hover {
  background: var(--color-bg);
  border-color: var(--color-border);
  color: var(--color-text);
}

.header-main {
  position: relative;
}

.category-name {
  font-size: clamp(2rem, 6vw, 3.5rem);
  font-weight: 800;
  letter-spacing: -0.04em;
  line-height: 1.05;
  margin-bottom: 0.25rem;
}

.name-gradient {
  background: linear-gradient(135deg, var(--color-text) 0%, var(--color-text) 40%, var(--color-primary) 100%);
  -webkit-background-clip: text;
  -webkit-text-fill-color: transparent;
  background-clip: text;
}

.header-subtitle {
  font-size: 1rem;
  color: var(--color-text-muted);
  font-weight: 400;
}

/* ── Month Navigation ── */
.month-nav-pill {
  display: inline-flex;
  align-items: center;
  gap: 1rem;
  padding: 0.5rem 0.5rem 0.5rem 1.25rem;
  background: var(--color-surface);
  backdrop-filter: blur(10px);
  border: 1px solid var(--color-border);
  border-radius: 100px;
  margin-bottom: 1.5rem;
  align-self: center;
}

.current-month {
  font-size: 0.9375rem;
  font-weight: 600;
  color: var(--color-text);
  min-width: 180px;
  text-align: center;
}

.btn-nav-mese {
  width: 32px;
  height: 32px;
  display: flex;
  align-items: center;
  justify-content: center;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 50%;
  color: var(--color-text-secondary);
  cursor: pointer;
  transition: all 0.2s;
  flex-shrink: 0;
}

.btn-nav-mese:hover {
  background: rgba(37, 99, 235, 0.08);
  border-color: rgba(37, 99, 235, 0.35);
  color: #2563eb;
}

/* ── Weeks Grid ── */
.weeks-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(280px, 1fr));
  gap: 1rem;
  margin-bottom: 1rem;
}

.week-card {
  position: relative;
  padding: 1.25rem;
  background: var(--color-surface);
  backdrop-filter: blur(10px);
  border: 1px solid var(--color-border);
  border-radius: 16px;
  cursor: pointer;
  transition: all 0.25s;
  overflow: hidden;
}

.week-card::before {
  content: '';
  position: absolute;
  inset: 0;
  border-radius: 16px;
  opacity: 0;
  transition: opacity 0.25s;
  background: linear-gradient(135deg, rgba(59, 130, 246, 0.06) 0%, transparent 60%);
  pointer-events: none;
}

.week-card:hover {
  border-color: var(--color-text-muted);
  transform: translateY(-2px);
}

.week-card:hover::before {
  opacity: 1;
}

.week-card.active {
  border-color: var(--color-primary, #dc2626);
  background: rgba(220, 38, 38, 0.04);
}

.week-card.active::before {
  opacity: 1;
  background: linear-gradient(135deg, rgba(220, 38, 38, 0.08) 0%, transparent 60%);
}

.week-header {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  font-weight: 700;
  color: var(--color-text);
  margin-bottom: 0.25rem;
  font-size: 0.9375rem;
  letter-spacing: -0.01em;
}

.week-header svg {
  color: var(--color-primary, #dc2626);
  flex-shrink: 0;
}

.week-dates {
  font-size: 0.8125rem;
  color: var(--color-text-muted);
  margin-bottom: 0.75rem;
  font-weight: 500;
}

.week-days {
  display: flex;
  gap: 0.35rem;
  flex-wrap: wrap;
}

.day-chip {
  width: 34px;
  height: 34px;
  display: flex;
  align-items: center;
  justify-content: center;
  background: var(--color-bg);
  border-radius: 10px;
  font-size: 0.85rem;
  color: var(--color-text-muted);
  cursor: not-allowed;
  border: 1px solid var(--color-border);
  transition: all 0.2s;
}

.day-chip.has-training {
  background: var(--color-primary, #dc2626);
  color: white;
  cursor: pointer;
  border: 1px solid var(--color-primary, #dc2626);
  font-weight: 600;
}

.day-chip.has-training:hover {
  transform: scale(1.1);
  filter: brightness(1.15);
}

.day-chip.today {
  border: 2px solid var(--color-text-secondary);
  box-shadow: 0 0 0 2px rgba(22, 24, 29, 0.08);
}

.day-chip.other-month {
  opacity: 0.3;
}

/* ── Day Detail ── */
.day-detail {
  background: var(--color-surface);
  backdrop-filter: blur(10px);
  border: 1px solid var(--color-border);
  border-radius: 20px;
  padding: 1.25rem;
  width: 100%;
  box-sizing: border-box;
  margin-top: 1rem;
}

.day-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 1rem;
  flex-wrap: wrap;
  gap: 0.5rem;
}

.day-header h3 {
  color: var(--color-text);
  margin: 0;
  font-size: 1rem;
  font-weight: 600;
}

.day-actions {
  display: flex;
  gap: 0.5rem;
  flex-wrap: wrap;
}

.btn-action {
  display: inline-flex;
  align-items: center;
  gap: 0.4rem;
  padding: 0.4rem 0.9rem;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 100px;
  color: var(--color-text-secondary);
  font-family: var(--font-sans, system-ui, sans-serif);
  font-size: 0.8125rem;
  font-weight: 500;
  cursor: pointer;
  transition: all 0.2s;
  white-space: nowrap;
}

.btn-action:hover {
  background: var(--color-bg);
  border-color: var(--color-border);
  color: var(--color-text);
}

/* ── Animations ── */
@keyframes fadeSlideIn {
  from { opacity: 0; transform: translateY(16px); }
  to { opacity: 1; transform: translateY(0); }
}
.esercizi-list { display: flex; flex-direction: column; gap: 2rem; }
.esercizio-card { background: var(--color-surface); border: 1px solid var(--color-border); border-radius: 12px; padding: 0; width: 100%; box-sizing: border-box; }
.esercizio-header { display: flex; align-items: center; gap: 0.75rem; margin-bottom: 0.75rem; flex-shrink: 0; }
.esercizio-num { width: 32px; height: 32px; display: flex; align-items: center; justify-content: center; background: var(--color-primary); border-radius: 50%; color: white; font-weight: bold; font-size: 1rem; flex-shrink: 0; }
.esercizio-titolo { flex: 1; min-width: 200px; background: var(--color-bg); border: 1px solid var(--color-border); border-radius: 8px; padding: 0.6rem 0.8rem; color: var(--color-text); font-size: 1rem; }
.btn-delete { width: 32px; height: 32px; display: flex; align-items: center; justify-content: center; background: #dc2626; border: none; border-radius: 8px; color: white; cursor: pointer; font-size: 1.25rem; flex-shrink: 0; }

.esercizio-meta { padding: 0 0 0.75rem 0; display: flex; flex-direction: row; align-items: flex-start; gap: 1rem; }
.esercizio-meta textarea { flex: 1; min-height: 60px; background: var(--color-bg); border: 1px solid var(--color-border); border-radius: 6px; padding: 0.5rem 0.75rem; color: var(--color-text); font-size: 0.85rem; resize: vertical; font-family: inherit; }
.esercizio-description { flex: 1; display: flex; flex-direction: column; }
.esercizio-description textarea { width: 100%; flex: 1; min-height: 150px; background: var(--color-bg); border: 1px solid var(--color-border); border-radius: 8px; padding: 0.75rem; color: var(--color-text); font-size: 0.9rem; resize: vertical; }

.focus-field { display: flex; align-items: center; gap: 0.5rem; flex-shrink: 0; }
.focus-field label { font-size: 0.75rem; color: var(--color-text-muted); font-weight: 500; white-space: nowrap; }
.focus-field select { max-width: 160px; padding: 0.3rem 0.5rem; background: var(--color-bg); border: 1px solid var(--color-border); border-radius: 6px; color: var(--color-text); font-size: 0.8rem; cursor: pointer; }
.focus-field select:focus { outline: none; border-color: var(--color-primary); }
.focus-field select option { background: var(--color-surface); color: var(--color-text); }
.meta-row { display: flex; gap: 1rem; margin: 0.5rem 0; }
.meta-field { display: flex; align-items: center; gap: 0.5rem; }
.meta-field label { font-size: 0.75rem; color: var(--color-text-muted); font-weight: 500; white-space: nowrap; }
.meta-field input { padding: 0.3rem 0.5rem; background: var(--color-bg); border: 1px solid var(--color-border); border-radius: 6px; color: var(--color-text); font-size: 0.8rem; width: 80px; }
.meta-field input:focus { outline: none; border-color: var(--color-primary); }
.meta-field input::placeholder { color: var(--color-text-muted); }

.board-area {
  margin-top: 0;
  overflow: hidden;
  width: 100%;
  max-width: 100%;
  padding: 0;
}

/* Gli elementi che la lavagna non sa dipingere: ambra, non rosso. Non e' un errore da correggere
   subito, e' un pezzo di disegno che c'e' ma non si vede -- in rosso suonerebbe "dati persi" e
   spingerebbe a premere Pulisci, che e' esattamente cio' che li perde davvero */
.board-avviso {
  margin: 0 0 6px;
  padding: 6px 10px;
  background: rgba(245, 158, 11, 0.12);
  border: 1px solid #f59e0b;
  border-radius: 8px;
  color: #92400e;
  font-size: 12px;
  line-height: 1.35;
}

.no-esercizi { text-align: center; padding: 2rem; color: var(--color-text-muted); }

.save-error-banner { display: flex; align-items: center; gap: 1rem; padding: 0.75rem 1rem; background: rgba(220, 38, 38, 0.08); border: 1px solid #dc2626; border-radius: 8px; margin-bottom: 1rem; color: #b91c1c; }
.save-error-banner button { background: none; border: none; color: #b91c1c; cursor: pointer; font-size: 1.1rem; padding: 0 0.5rem; }

.catalogo-overlay { position: fixed; top: 0; left: 0; right: 0; bottom: 0; background: rgba(22, 24, 29, 0.45); z-index: 1000; display: flex; align-items: center; justify-content: center; }
.catalogo-modal { background: var(--color-surface); border-radius: 12px; width: 90%; max-width: 800px; max-height: 80vh; display: flex; flex-direction: column; }
.catalogo-header { display: flex; justify-content: space-between; align-items: center; padding: 1rem 1.5rem; border-bottom: 1px solid var(--color-border); }
.catalogo-header h2 { margin: 0; color: var(--color-text); font-size: 1.25rem; }
.catalogo-close { width: 36px; height: 36px; display: flex; align-items: center; justify-content: center; background: #dc2626; border: none; border-radius: 8px; color: white; cursor: pointer; font-size: 1.5rem; }
.catalogo-close:hover { background: #b91c1c; }
.catalogo-filters { display: flex; align-items: center; gap: 1rem; padding: 1rem 1.5rem; border-bottom: 1px solid var(--color-border); }
.catalogo-filters select { flex: 1; max-width: 300px; padding: 0.5rem 0.75rem; background: var(--color-bg); border: 1px solid var(--color-border); border-radius: 8px; color: var(--color-text); font-size: 0.9rem; }
.catalogo-filters select:focus { outline: none; border-color: var(--color-primary); }
.catalogo-count { color: var(--color-text-muted); font-size: 0.85rem; }
.catalogo-list { flex: 1; overflow-y: auto; padding: 1rem 1.5rem; display: flex; flex-direction: column; gap: 0.75rem; }
.catalogo-item { background: var(--color-bg); border: 1px solid var(--color-border); border-radius: 8px; padding: 1rem; cursor: pointer; transition: all 0.2s; }
.catalogo-item:hover { border-color: var(--color-primary); background: var(--color-bg); }
.catalogo-item-header { display: flex; justify-content: space-between; align-items: center; margin-bottom: 0.5rem; }
.catalogo-item-title { color: var(--color-text); font-weight: 600; font-size: 1rem; }
.catalogo-item-focus { padding: 0.25rem 0.75rem; border-radius: 12px; font-size: 0.75rem; font-weight: 500; background: #374151; color: #fff; }
.catalogo-item-focus.focus-tecnica { background: #3b82f6; }
.catalogo-item-focus.focus-tattica { background: #8b5cf6; }
.catalogo-item-focus.focus-fisico { background: #ef4444; }
.catalogo-item-focus.focus-capacita-coordinativa { background: #f59e0b; }
.catalogo-item-focus.focus-palleggio { background: #10b981; }
.catalogo-item-focus.focus-passaggio { background: #06b6d4; }
.catalogo-item-focus.focus-conclusione { background: #f97316; }
.catalogo-item-focus.focus-difesa { background: #6366f1; }
.catalogo-item-focus.focus-attacco { background: #ec4899; }
.catalogo-item-focus.focus-possessione { background: #84cc16; }
.catalogo-item-focus.focus-set-piece { background: #a855f7; }
.catalogo-item-body { display: flex; gap: 0.75rem; align-items: flex-start; }
.catalogo-item-info { flex: 1; min-width: 0; }
.catalogo-item-desc { color: var(--color-text-muted); font-size: 0.85rem; line-height: 1.4; margin-bottom: 0.5rem; }
.catalogo-item-details { display: flex; gap: 0.75rem; flex-wrap: wrap; }
.catalogo-item-details .detail-item { color: var(--color-text-secondary); font-size: 0.8rem; }
.catalogo-item-preview { flex-shrink: 0; }
.catalogo-canvas {
  width: 200px;
  height: 125px;
  display: block;
  border-radius: 6px;
  border: 1px solid var(--color-border);
}

@media (max-width: 640px) {
  .catalogo-item-body {
    flex-direction: column-reverse;
    align-items: stretch;
  }
  .catalogo-item-preview {
    display: flex;
    justify-content: center;
  }
  .catalogo-canvas {
    width: 100%;
    max-width: 320px;
    height: auto;
    aspect-ratio: 400 / 250;
  }
}
.catalogo-item-footer { display: flex; justify-content: space-between; align-items: center; margin-top: 0.5rem; gap: 0.5rem; }
.catalogo-item-count { color: var(--color-text-muted); font-size: 0.75rem; flex: 1; }
.catalogo-item-already { color: #22c55e; font-size: 0.75rem; font-weight: 500; }
.catalogo-delete-btn { background: none; border: none; cursor: pointer; padding: 4px 8px; font-size: 0.9rem; opacity: 0.6; transition: opacity 0.2s; }
.catalogo-delete-btn:hover { opacity: 1; }
.catalogo-empty { text-align: center; padding: 2rem; color: var(--color-text-muted); }
/* ── modale "Copia da un altro giorno" ──
   Ricicla guscio e bottoni della modale catalogo (`.catalogo-overlay`/`.catalogo-modal`/`.btn-save-catalogo`)
   e aggiunge solo la riga-giorno: due modali con due CSS diversi e' il modo in cui una delle due smette di
   assomigliare all'app. */
.copia-modal { max-width: 620px; }
.copia-modal .catalogo-header h3 { margin: 0; color: var(--color-text); font-size: 1.15rem; }
.catalogo-body { flex: 1; overflow-y: auto; padding: 1rem 1.5rem; display: flex; flex-direction: column; gap: 0.6rem; }
.copia-spiegazione { margin: 0; color: var(--color-text-muted); font-size: 0.85rem; line-height: 1.45; }
.copia-errore { background: rgba(220, 38, 38, 0.1); border: 1px solid #dc2626; color: #b91c1c; border-radius: 8px; padding: 0.55rem 0.75rem; font-size: 0.85rem; }
.catalogo-loading { text-align: center; padding: 2rem; color: var(--color-text-muted); }
.copia-periodo { display: flex; align-items: center; gap: 0.5rem; font-size: 0.85rem; color: var(--color-text-muted); }
.copia-periodo select { padding: 0.35rem 0.5rem; background: var(--color-bg); border: 1px solid var(--color-border); border-radius: 8px; color: var(--color-text); font-size: 0.85rem; }
.copia-conta { margin-left: auto; }
.copia-giorno { display: grid; grid-template-columns: auto 1fr; grid-template-areas: "radio data" "radio conta" "radio titoli"; gap: 0.1rem 0.6rem; background: var(--color-bg); border: 1px solid var(--color-border); border-radius: 8px; padding: 0.65rem 0.8rem; cursor: pointer; transition: all 0.2s; }
.copia-giorno:hover { border-color: var(--color-primary); }
.copia-giorno.scelta { border-color: var(--color-primary); background: rgba(16, 185, 129, 0.08); }
.copia-giorno input { grid-area: radio; align-self: center; }
.copia-giorno-data { grid-area: data; font-weight: 600; color: var(--color-text); }
.copia-giorno-conta { grid-area: conta; color: var(--color-text-muted); font-size: 0.78rem; }
.copia-giorno-titoli { grid-area: titoli; color: var(--color-text-muted); font-size: 0.75rem; font-style: italic; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
/* "Sostituisci" e' rosso di proposito: e' l'unico pulsante della pagina che cancella lavoro gia' salvato */
.btn-copia-sostituisci { background: #b91c1c; }
.btn-copia-sostituisci:hover { background: #991b1b; }
.catalogo-item.already-added { opacity: 0.6; cursor: not-allowed; }
.catalogo-item.already-added:hover { border-color: var(--color-border); background: var(--color-bg); }
.catalogo-visibilita-badge { padding: 0.2rem 0.55rem; border-radius: 12px; font-size: 0.7rem; font-weight: 500; background: rgba(234, 179, 8, 0.15); color: #a16207; white-space: nowrap; }

.save-dialog-visibility { margin-top: 1.25rem; display: flex; align-items: center; gap: 0.75rem; padding-top: 1rem; border-top: 1px solid var(--color-border); }
.save-dialog-visibility label { color: var(--color-text-muted); font-size: 0.85rem; font-weight: 500; white-space: nowrap; }
.save-dialog-visibility select { flex: 1; padding: 0.5rem 0.75rem; background: var(--color-bg); border: 1px solid var(--color-border); border-radius: 8px; color: var(--color-text); font-size: 0.85rem; cursor: pointer; }
.save-dialog-visibility select:focus { outline: none; border-color: var(--color-primary); }



.save-dialog { background: var(--color-surface); border-radius: 12px; width: 90%; max-width: 450px; }
.save-dialog-header { padding: 1rem 1.5rem; border-bottom: 1px solid var(--color-border); }
.save-dialog-header h3 { margin: 0; color: var(--color-text); font-size: 1.1rem; }
.save-dialog-body { padding: 1.5rem; }
.save-dialog-body p { color: var(--color-text-secondary); margin-bottom: 1rem; line-height: 1.5; }
.save-dialog-titolo { display: flex; flex-direction: column; gap: 0.5rem; }
.save-dialog-titolo label { color: var(--color-text-muted); font-size: 0.85rem; }
.save-dialog-input { width: 100%; padding: 0.75rem; background: var(--color-bg); border: 1px solid var(--color-border); border-radius: 8px; color: var(--color-text); font-size: 0.95rem; box-sizing: border-box; }
.save-dialog-input:focus { outline: none; border-color: var(--color-primary); }
.save-dialog-warning { margin-top: 0.75rem; padding: 0.5rem; background: rgba(234, 179, 8, 0.2); border: 1px solid #a16207; border-radius: 6px; color: #a16207; font-size: 0.85rem; }
.save-dialog-actions { padding: 1rem 1.5rem; border-top: 1px solid var(--color-border); display: flex; gap: 0.75rem; justify-content: flex-end; }
.btn-save-private { padding: 0.5rem 1rem; background: #374151; border: none; border-radius: 8px; color: white; cursor: pointer; font-weight: 500; }
.btn-save-private:hover { background: #4b5563; }
.btn-save-catalogo { padding: 0.5rem 1rem; background: var(--color-primary); border: none; border-radius: 8px; color: white; cursor: pointer; font-weight: 500; }
.btn-save-catalogo:hover { background: #059669; }
.btn-save-catalogo:disabled { opacity: 0.5; cursor: not-allowed; }
.btn-cancel { padding: 0.5rem 1rem; background: transparent; border: 1px solid var(--color-text-muted); border-radius: 8px; color: var(--color-text-muted); cursor: pointer; }
.btn-cancel:hover { background: var(--color-bg); }
.esercizi-selezione { max-height: 300px; overflow-y: auto; margin-top: 1rem; }
.esercizio-checkbox { display: flex; align-items: center; gap: 0.75rem; padding: 0.5rem; border-radius: 6px; cursor: pointer; }
.esercizio-checkbox:hover { background: var(--color-bg); }
.esercizio-checkbox input[type="checkbox"] { width: 18px; height: 18px; cursor: pointer; }
.checkbox-titolo { color: var(--color-text-secondary); font-size: 0.95rem; }
.no-esercizi-selezione { color: var(--color-text-muted); text-align: center; padding: 1rem; }
.checkbox-titolo.no-titolo { color: var(--color-text-muted); font-style: italic; }

.rotate-device-overlay {
  position: fixed;
  top: 0;
  left: 0;
  right: 0;
  bottom: 0;
  background: rgba(0, 0, 0, 0.95);
  display: flex;
  align-items: center;
  justify-content: center;
  z-index: 9999;
  flex-direction: column;
  gap: 1rem;
}

.rotate-device-message {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 1rem;
  color: white;
  text-align: center;
  padding: 2rem;
}

.rotate-device-message svg {
  width: 80px;
  height: 80px;
  animation: rotate-hint 1.5s ease-in-out infinite;
}

.rotate-device-message span {
  font-size: 1.25rem;
  font-weight: 600;
}

@keyframes rotate-hint {
  0%, 100% { transform: rotate(0deg); }
  25% { transform: rotate(-20deg); }
  75% { transform: rotate(20deg); }
}

@media (max-width: 900px) {
  .allenamenti-body { padding: 0.75rem 1rem 2rem; }
  .page-header { padding: 1rem 1rem 0.75rem; }
  .weeks-grid { grid-template-columns: repeat(2, 1fr); gap: 0.75rem; }
  .week-card { padding: 0.75rem; }
  .day-chip { width: 32px; height: 32px; font-size: 0.8rem; }
  .day-header { flex-wrap: wrap; gap: 0.5rem; }
  .day-header h3 { width: 100%; font-size: 0.9rem; }
  .day-actions { width: 100%; }
}

@media (max-width: 768px) and (orientation: landscape) {
  .allenamenti-body { padding: 0.15rem; display: flex; flex-direction: column; }
  .page-header { padding: 0.5rem 0.75rem; }
  .category-name { font-size: 1.5rem; }
  .header-subtitle { font-size: 0.75rem; }
  .header-top { gap: 0.35rem; margin-bottom: 0.5rem; }
  .btn-back-pill, .btn-pill { padding: 0.3rem 0.3rem 0.3rem 0.6rem; font-size: 0.7rem; }
  .btn-back-pill svg, .btn-pill svg { width: 20px; height: 20px; }
  .weeks-grid { grid-template-columns: repeat(auto-fill, minmax(120px, 1fr)); gap: 0.3rem; }
  .week-card { padding: 0.5rem; }
  .week-header { font-size: 0.75rem; }
  .week-dates { font-size: 0.65rem; margin-bottom: 0.4rem; }
  .day-chip { width: 26px; height: 26px; font-size: 0.7rem; }
  .month-nav-pill { margin-bottom: 0.5rem; padding: 0.35rem 0.35rem 0.35rem 0.75rem; gap: 0.5rem; }
  .current-month { font-size: 0.8rem; min-width: 120px; }
}

</style>
