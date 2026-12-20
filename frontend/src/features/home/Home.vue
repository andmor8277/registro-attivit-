<template>
  <div class="home">
    <!-- Page head -->
    <div class="home-head">
      <div class="home-head-txt">
        <h1 class="society-name"><span class="name-gradient">{{ societaAttiva?.nome || 'Benvenuto' }}</span></h1>
        <p class="header-subtitle">Pannello di controllo · {{ oggiLabel }}</p>
      </div>
      <div class="home-head-actions">
        <span class="season-pill">{{ currentSeason }}</span>
        <button v-if="isSuperAdmin" class="btn-societa" @click="vaiSelezioneSocieta">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
            <path d="M7 16V4m0 0L3 8m4-4l4 4"/>
            <path d="M17 8v12m0 0l4-4m-4 4l-4-4"/>
          </svg>
          {{ societaAttiva?.nome || societaAttiva?.nome_breve || 'Cambia Società' }}
        </button>
      </div>
    </div>

    <div class="grid">
      <!-- Oggi al campo -->
      <section class="card span2">
        <div class="card-h">
          <h2>Oggi al campo</h2>
          <span class="card-date">{{ oggiLabel }}</span>
        </div>
        <div class="card-body">
          <div v-if="oggiCategorie.length" class="today-list">
            <div
              v-for="cat in oggiCategorie"
              :key="cat.id"
              class="today-row"
              :class="{ clickable: canApriCat(cat) }"
              @click="canApriCat(cat) ? apriRegistro(cat) : null"
              :title="canApriCat(cat) ? 'Clicca per aprire il registro presenze' : ''"
            >
              <span class="chip-dot" :class="{ portieri: cat.is_portieri }"></span>
              <span class="today-cat">{{ cat.nome }}</span>
              <span class="chip-badge">{{ cat.is_portieri ? 'POR' : (cat.anno || '') }}</span>
              <span v-if="cat.orario && cat.orario !== 'Senza orario'" class="chip-time">
                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="12" height="12"><circle cx="12" cy="12" r="10"/><path d="M12 6v6l4 2"/></svg>
                {{ cat.orario }}
              </span>
              <div v-if="(cat.spogliatoi && cat.spogliatoi.length) || (cat.campi && cat.campi.length)" class="today-assegnazioni">
                <span v-if="cat.spogliatoi && cat.spogliatoi.length" class="asseg-badge spogliatoio" :title="'Spogliatoio: ' + cat.spogliatoi.map(s => s.etichetta).join(', ')">
                  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="11" height="11"><path d="M3 9l9-7 9 7v11a2 2 0 01-2 2H5a2 2 0 01-2-2z"/></svg>
                  <span>{{ cat.spogliatoi.map(s => s.etichetta).join(', ') }}</span>
                </span>
                <span v-if="cat.campi && cat.campi.length" class="asseg-badge campo" :title="'Campo: ' + cat.campi.map(c => c.etichetta + (c.metacampo ? ' (' + getMetacampoLabel(c.metacampo) + ')' : '')).join(', ')">
                  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="11" height="11"><circle cx="12" cy="12" r="10"/><path d="M12 6v12M8 10l4-4 4 4M8 14l4 4 4-4"/></svg>
                  <span>{{ cat.campi.map(c => c.etichetta + (c.metacampo ? ' (' + getMetacampoLabel(c.metacampo) + ')' : '')).join(', ') }}</span>
                </span>
              </div>
            </div>
          </div>
          <p v-else class="empty-note">Nessun allenamento in programma oggi</p>
        </div>
      </section>

      <!-- Prossima gara -->
      <section class="card">
        <div class="card-h">
          <div class="card-h-left">
            <h2>Prossima gara</h2>
            <span v-if="isMister && vistaAltreCategorie" class="badge-cat-altre">Altre categorie</span>
          </div>
          <div class="card-h-right">
            <button
              v-if="isMister && (gareAltreCount > 0 || vistaAltreCategorie)"
              class="btn-toggle-altre"
              :class="{ active: vistaAltreCategorie }"
              @click="vistaAltreCategorie = !vistaAltreCategorie"
              title="Visualizza le gare previste per le altre categorie della società"
            >
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="13" height="13">
                <path d="M17 21v-2a4 4 0 00-4-4H5a4 4 0 00-4 4v2"/>
                <circle cx="9" cy="7" r="4"/>
                <path d="M23 21v-2a4 4 0 00-3-3.87"/>
                <path d="M16 3.13a4 4 0 010 7.75"/>
              </svg>
              {{ vistaAltreCategorie ? 'Le mie squadre' : 'Altre categorie (' + gareAltreCount + ')' }}
            </button>
            <span v-if="prossimaGara" class="pill pill-blue">{{ countdown }}</span>
          </div>
        </div>
        <div class="card-body">
          <div v-if="prossimeGare.length" class="match-groups">
            <!-- In casa -->
            <div class="match-group">
              <div class="match-group-header">
                <span class="match-group-badge casa">
                  <svg viewBox="0 0 24 24" fill="currentColor" width="13" height="13" class="badge-icon">
                    <path d="M10 20v-6h4v6h5v-8h3L12 3 2 12h3v8z"/>
                  </svg>
                  In casa
                </span>
                <span class="match-group-count" v-if="gareInCasa.length">({{ gareInCasa.length }})</span>
              </div>
              <div v-if="gareInCasa.length" class="match-box">
                <div v-for="(g, gi) in gareInCasa" :key="'casa-' + gi" class="match-row">
                  <div class="match-teams">
                    <span class="team">{{ partitaLabel(g) }}</span>
                    <span class="pill pill-violet" v-if="catNome(g.categoria_id) || g.source === 'convocazione'">{{ catNome(g.categoria_id) || badgeLabel(g) }}</span>
                  </div>
                  <div class="match-meta">
                    <span class="meta-item">
                      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14"><rect x="3" y="4" width="18" height="18" rx="2"/><path d="M16 2v4M8 2v4M3 10h18"/></svg>
                      {{ dataLabel(g.data) }}
                    </span>
                    <span v-if="g.ora" class="meta-item">
                      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 3"/></svg>
                      {{ senzaSecondi(g.ora) }}
                    </span>
                    <span v-if="g.campo" class="meta-item">
                      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14"><path d="M21 10c0 7-9 12-9 12s-9-5-9-12a9 9 0 0118 0z"/><circle cx="12" cy="10" r="3"/></svg>
                      {{ g.campo }}
                    </span>
                    <span v-if="g.livello" class="meta-item livello-badge">
                      Livello: {{ g.livello }}
                    </span>
                  </div>
                </div>
              </div>
              <p v-else class="match-group-empty">Nessuna gara in casa</p>
            </div>

            <!-- In trasferta -->
            <div class="match-group">
              <div class="match-group-header">
                <span class="match-group-badge fuori">
                  <svg viewBox="0 0 24 24" fill="currentColor" width="13" height="13" class="badge-icon">
                    <path d="M21 16v-2l-8-5V3.5c0-.83-.67-1.5-1.5-1.5S10 2.67 10 3.5V9l-8 5v2l8-2.5V19l-2 1.5V22l3.5-1 3.5 1v-1.5L13 19v-5.5l8 2.5z"/>
                  </svg>
                  In trasferta
                </span>
                <span class="match-group-count" v-if="gareInTrasferta.length">({{ gareInTrasferta.length }})</span>
              </div>
              <div v-if="gareInTrasferta.length" class="match-box">
                <div v-for="(g, gi) in gareInTrasferta" :key="'fuori-' + gi" class="match-row">
                  <div class="match-teams">
                    <span class="team">{{ partitaLabel(g) }}</span>
                    <span class="pill pill-violet" v-if="catNome(g.categoria_id) || g.source === 'convocazione'">{{ catNome(g.categoria_id) || badgeLabel(g) }}</span>
                  </div>
                  <div class="match-meta">
                    <span class="meta-item">
                      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14"><rect x="3" y="4" width="18" height="18" rx="2"/><path d="M16 2v4M8 2v4M3 10h18"/></svg>
                      {{ dataLabel(g.data) }}
                    </span>
                    <span v-if="g.ora" class="meta-item">
                      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 3"/></svg>
                      {{ senzaSecondi(g.ora) }}
                    </span>
                    <span v-if="g.campo" class="meta-item">
                      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14"><path d="M21 10c0 7-9 12-9 12s-9-5-9-12a9 9 0 0118 0z"/><circle cx="12" cy="10" r="3"/></svg>
                      {{ g.campo }}
                    </span>
                    <span v-if="g.livello" class="meta-item livello-badge">
                      Livello: {{ g.livello }}
                    </span>
                  </div>
                </div>
              </div>
              <p v-else class="match-group-empty">Nessuna gara in trasferta</p>
            </div>
          </div>
          <div v-else class="empty-note-wrap">
            <p class="empty-note">{{ vistaAltreCategorie ? 'Nessuna gara in programma per le altre categorie' : 'Nessuna gara in programma per le tue squadre' }}</p>
            <button
              v-if="isMister && !vistaAltreCategorie && gareAltreCount > 0"
              class="btn-toggle-altre inline"
              @click="vistaAltreCategorie = true"
            >
              Vedi altre categorie ({{ gareAltreCount }})
            </button>
          </div>
        </div>
      </section>

      <!-- Da controllare -->
      <section class="card">
        <div class="card-h">
          <h2>Da controllare</h2>
        </div>
        <div class="card-body">
          <div v-if="canInfermeria || canSegreteria" class="check-list">
            <button v-if="canInfermeria && infortuniCount > 0" class="check-row" @click="router.push('/infermeria')">
              <span class="check-ic red">
                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="18" height="18"><path d="M12 21C7 17 3 13.5 3 9.5A5.5 5.5 0 0113.6 6H12a5.5 5.5 0 018 3.5c0 4-4 7.5-8 11.5z"/></svg>
              </span>
              <span class="check-label"><strong>{{ infortuniCount }}</strong>&nbsp;{{ infortuniCount === 1 ? 'giocatore infortunato' : 'giocatori infortunati' }}</span>
              <svg class="check-arrow" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16"><path d="M9 18l6-6-6-6"/></svg>
            </button>
            <button v-if="canSegreteria && (certScaduti > 0 || certSenza > 0)" class="check-row" @click="router.push('/infermeria/certificati?filtro=scaduti')">
              <span class="check-ic amber">
                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="18" height="18"><path d="M14 3H6a2 2 0 00-2 2v14a2 2 0 002 2h12a2 2 0 002-2V9l-6-6z"/><path d="M14 3v6h6M9 15l2 2 4-4"/></svg>
              </span>
              <span class="check-label"><strong>{{ certScaduti + certSenza }}</strong>&nbsp;certificati da verificare ({{ certScaduti }} scaduti · {{ certSenza }} senza)</span>
              <svg class="check-arrow" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16"><path d="M9 18l6-6-6-6"/></svg>
            </button>
            <p v-if="!((canInfermeria && infortuniCount > 0) || (canSegreteria && (certScaduti > 0 || certSenza > 0)))" class="empty-note">Tutto in ordine</p>
          </div>
          <div v-else-if="isMister" class="check-list">
            <button v-if="certScaduti > 0 || certSenza > 0" class="check-row" @click="router.push('/infermeria/certificati?filtro=scaduti')">
              <span class="check-ic amber">
                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="18" height="18"><path d="M14 3H6a2 2 0 00-2 2v14a2 2 0 002 2h12a2 2 0 002-2V9l-6-6z"/><path d="M14 3v6h6M9 15l2 2 4-4"/></svg>
              </span>
              <span class="check-label"><strong>{{ certScaduti + certSenza }}</strong>&nbsp;certificati da verificare ({{ certScaduti }} scaduti · {{ certSenza }} senza)</span>
              <svg class="check-arrow" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16"><path d="M9 18l6-6-6-6"/></svg>
            </button>
            <p v-if="certScaduti === 0 && certSenza === 0" class="empty-note">Tutto in ordine</p>
          </div>
          <p v-else class="empty-note">Nessuna voce da controllare</p>
        </div>
      </section>

      <!-- Programmazione settimana -->
      <section class="card span2">
        <div class="card-h">
          <h2>Programmazione settimana</h2>
          <span class="card-date">{{ isMister ? 'Le tue categorie' : 'Tutte le categorie' }}</span>
        </div>
        <div class="card-body">
          <div class="week-list">
            <div
              v-for="giorno in planningSettimana"
              :key="giorno.val"
              class="week-row"
              :class="{ today: isToday(giorno.val), empty: giorno.categorie.length === 0 }"
            >
              <span class="day-name">{{ giorno.nome }}<span v-if="isToday(giorno.val)" class="today-tag">oggi</span></span>
              <div class="chips">
                <div
                  v-for="cat in giorno.categorie"
                  :key="cat.id"
                  class="cat-schedule-item"
                >
                  <span
                    class="cat-chip"
                    :class="{ portieri: cat.is_portieri }"
                    @click="apriRegistro(cat)"
                  >
                    <span class="chip-dot" :class="{ portieri: cat.is_portieri }"></span>
                    {{ cat.nome }}
                    <span class="chip-badge">{{ cat.is_portieri ? 'POR' : cat.anno }}</span>
                  </span>
                  <span v-if="cat.spogliatoi && cat.spogliatoi.length" class="asseg-badge spogliatoio" :title="'Spogliatoio: ' + cat.spogliatoi.map(s => s.etichetta).join(', ')">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="11" height="11"><path d="M3 9l9-7 9 7v11a2 2 0 01-2 2H5a2 2 0 01-2-2z"/></svg>
                    <span>{{ cat.spogliatoi.map(s => s.etichetta).join(', ') }}</span>
                  </span>
                  <span v-if="cat.campi && cat.campi.length" class="asseg-badge campo" :title="'Campo: ' + cat.campi.map(c => c.etichetta + (c.metacampo ? ' (' + getMetacampoLabel(c.metacampo) + ')' : '')).join(', ')">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="11" height="11"><circle cx="12" cy="12" r="10"/><path d="M12 6v12M8 10l4-4 4 4M8 14l4 4 4-4"/></svg>
                    <span>{{ cat.campi.map(c => c.etichetta + (c.metacampo ? ' (' + getMetacampoLabel(c.metacampo) + ')' : '')).join(', ') }}</span>
                  </span>
                </div>
                <span v-if="giorno.categorie.length === 0" class="no-cats">—</span>
              </div>
            </div>
          </div>
        </div>
      </section>
    </div>
  </div>
</template>

<script setup>
import { ref, computed, watch, onMounted } from "vue"
import { useRouter } from "vue-router"
import { useStore } from "../../store.js"
import { getSocieta, getCategorie, getAllCategorie, getInfortuni, getPartite, getPersone, getConvocazioni, getConvocazione, getLocalDateStr, getSpogliatoi, getCampi, getAssegnazioniSettimana, getCampiAssegnazioniSettimana, isParentCategory, senzaSecondi } from "../../api/index.js"
import { catAllenaGiorno, oraPerGiorno } from "../../composables/categoriaOrari.js"

const router = useRouter()
const { utenteAttivo, societaAttiva, setSocietaAttiva, categoriaAttiva, setCategoria } = useStore()
const isSuperAdmin = computed(() => utenteAttivo.value?.is_super_admin || utenteAttivo.value?.ruolo === 'super_admin')
const isMister = computed(() => utenteAttivo.value?.ruolo === 'mister')
const isAdminSocieta = computed(() => !!utenteAttivo.value?.is_admin && !isSuperAdmin.value)
const canInfermeria = computed(() => ['infermeria', 'admin', 'super_admin'].includes(utenteAttivo.value?.ruolo))
const canSegreteria = computed(() => ['segreteria', 'admin', 'super_admin'].includes(utenteAttivo.value?.ruolo))

const allCategories = ref([])
const tutteCategorieSocieta = ref([])
const vistaAltreCategorie = ref(false)
const partite = ref([])
const infortuniCount = ref(0)
const certScaduti = ref(0)
const certSenza = ref(0)
const convocazioniUpcoming = ref([])

// Assegnazioni spogliatoi e campi
const spogliatoi = ref([])
const campi = ref([])
// Gli impianti di casa della societa' (campi_da_gioco): servono a isTrasferta per classificare le
// gare che non hanno casa_fuori. Normalizzati come il campo della gara: minuscole, spazi collassati
const campiNostri = computed(() => new Set(
  (campi.value || [])
    .map(c => (c.etichetta || '').trim().toLowerCase().replace(/\s+/g, ' '))
    .filter(Boolean)
))
const assegSpogliatoioSettimanali = ref({})
const assegSpogliatoioWeekly = ref({})
const assegCampoSettimanali = ref({})
const assegCampoWeekly = ref({})
const assegnazioniCaricate = ref(false)

function getSettimanaInizio() {
  const oggi = new Date()
  const giorno = oggi.getDay()
  const diff = giorno === 0 ? -6 : 1 - giorno
  const lun = new Date(oggi)
  lun.setDate(oggi.getDate() + diff)
  return `${lun.getFullYear()}-${String(lun.getMonth() + 1).padStart(2, '0')}-${String(lun.getDate()).padStart(2, '0')}`
}

function getDateForDow(dow) {
  const lunStr = getSettimanaInizio()
  const [y, m, d] = lunStr.split('-').map(Number)
  const lunDate = new Date(y, m - 1, d)
  const offset = dow === 0 ? 6 : dow - 1
  const target = new Date(lunDate)
  target.setDate(target.getDate() + offset)
  return `${target.getFullYear()}-${String(target.getMonth() + 1).padStart(2, '0')}-${String(target.getDate()).padStart(2, '0')}`
}

async function loadSpogliatoiCampi() {
  const socId = societaAttiva.value?.id || null
  try {
    const [spRes, caRes] = await Promise.all([
      getSpogliatoi(socId),
      getCampi(socId)
    ])
    spogliatoi.value = spRes.data || []
    campi.value = caRes.data || []
  } catch (e) {
    console.error('Errore caricamento spogliatoi/campi:', e)
  }
}

async function loadAssegnazioniSettimana() {
  const dataInizio = getSettimanaInizio()
  const socId = societaAttiva.value?.id || null
  try {
    const [spRes, caRes] = await Promise.all([
      getAssegnazioniSettimana(dataInizio, socId),
      getCampiAssegnazioniSettimana(dataInizio, socId)
    ])
    const spDict = {}
    const spWeeklyDict = {}
    ;(spRes.data || []).forEach(a => {
      if (!a.data) {
        spWeeklyDict[`${a.categoria_id}_${a.spogliatoio_id}`] = a
        return
      }
      const key = `${a.categoria_id}_${a.spogliatoio_id}_${a.data}`
      spDict[key] = a
    })
    assegSpogliatoioSettimanali.value = spDict
    assegSpogliatoioWeekly.value = spWeeklyDict
    const caDict = {}
    const caWeeklyDict = {}
    ;(caRes.data || []).forEach(a => {
      if (!a.data) {
        caWeeklyDict[`${a.categoria_id}_${a.campo_id}`] = a
        return
      }
      const key = `${a.categoria_id}_${a.campo_id}_${a.data}`
      caDict[key] = a
    })
    assegCampoSettimanali.value = caDict
    assegCampoWeekly.value = caWeeklyDict
    assegnazioniCaricate.value = true
  } catch (e) {
    console.error('Errore caricamento assegnazioni:', e)
  }
}

function getSpogliatoioGiorno(catId, spId, dataStr) {
  const key = `${catId}_${spId}_${dataStr}`
  const keyWeekly = `${catId}_${spId}`
  return !!(assegSpogliatoioSettimanali.value[key] || assegSpogliatoioWeekly.value[keyWeekly])
}

function getCampoGiorno(catId, campoId, dataStr) {
  const key = `${catId}_${campoId}_${dataStr}`
  const keyWeekly = `${catId}_${campoId}`
  return assegCampoSettimanali.value[key] || assegCampoWeekly.value[keyWeekly] || null
}

function getSpogliatoiAssegnati(catId, dataStr) {
  return spogliatoi.value.filter(sp => getSpogliatoioGiorno(catId, sp.id, dataStr))
}

function getCampiAssegnati(catId, dataStr) {
  const risultati = []
  campi.value.forEach(campo => {
    const asseg = getCampoGiorno(catId, campo.id, dataStr)
    if (asseg) {
      risultati.push({ ...campo, metacampo: asseg.metacampo })
    }
  })
  return risultati
}

function getMetacampoLabel(metacampo) {
  if (metacampo === 'A') return 'Metà A'
  if (metacampo === 'B') return 'Metà B'
  return 'Tutto'
}

const m = new Date().getMonth() + 1
const currentSeason = ref(`${m >= 8 ? new Date().getFullYear() : new Date().getFullYear() - 1}/${m >= 8 ? new Date().getFullYear() + 1 : new Date().getFullYear()}`)

const tuttiGiorni = [
  { val: 1, nome: "Lunedì" },
  { val: 2, nome: "Martedì" },
  { val: 3, nome: "Mercoledì" },
  { val: 4, nome: "Giovedì" },
  { val: 5, nome: "Venerdì" },
  { val: 6, nome: "Sabato" },
  { val: 0, nome: "Domenica" }
]

const planningSettimana = computed(() => {
  return tuttiGiorni.map(g => {
    const dataGiorno = getDateForDow(g.val)
    const cats = allCategories.value.filter(c => {
      if (!c.giorni) return false
      const giorniCat = c.giorni.split(',').map(Number)
      return giorniCat.includes(g.val)
    }).map(c => {
      const spAssegnati = assegnazioniCaricate.value ? getSpogliatoiAssegnati(c.id, dataGiorno) : []
      const caAssegnati = assegnazioniCaricate.value ? getCampiAssegnati(c.id, dataGiorno) : []
      return {
        ...c,
        spogliatoi: spAssegnati,
        campi: caAssegnati
      }
    })
    return { ...g, data: dataGiorno, categorie: cats }
  })
})

const oggiCategorie = computed(() => {
  const dow = new Date().getDay()
  const source = tutteCategorieSocieta.value.length ? tutteCategorieSocieta.value : allCategories.value
  const list = source.filter(c => {
    if (!c.giorni) return false
    return catAllenaGiorno(c, dow)
  }).map(c => {
    const orario = oraPerGiorno(c, dow)
    const dataOggi = getLocalDateStr()
    const spAssegnati = assegnazioniCaricate.value ? getSpogliatoiAssegnati(c.id, dataOggi) : []
    const caAssegnati = assegnazioniCaricate.value ? getCampiAssegnati(c.id, dataOggi) : []
    return {
      ...c,
      orario,
      spogliatoi: spAssegnati,
      campi: caAssegnati
    }
  })

  return list.sort((a, b) => {
    if (a.orario === 'Senza orario' && b.orario === 'Senza orario') return a.nome.localeCompare(b.nome)
    if (a.orario === 'Senza orario') return 1
    if (b.orario === 'Senza orario') return -1
    return a.orario.localeCompare(b.orario) || a.nome.localeCompare(b.nome)
  })
})

const oggiLabel = computed(() => {
  const d = new Date()
  const nome = (tuttiGiorni.find(g => g.val === d.getDay()) || {}).nome || ''
  return `${nome} ${d.toLocaleDateString('it-IT', { day: 'numeric', month: 'long' })}`
})

function isToday(giornoVal) {
  return new Date().getDay() === giornoVal
}

function canApriCat(cat) {
  if (!cat?.id) return false
  if (!isMister.value) return true
  return allCategories.value.some(c => c.id === cat.id)
}

function apriRegistro(cat) {
  if (canApriCat(cat)) {
    setCategoria(cat)
    router.push("/registro/" + cat.id)
  }
}

function vaiSelezioneSocieta() {
  router.push('/login')
}

// ── Prossima gara ──
function todayStr() { return getLocalDateStr() }

function catNome(catId) {
  if (!catId) return ''
  const cat = tutteCategorieSocieta.value.find(c => c.id === catId) || allCategories.value.find(c => c.id === catId)
  if (!cat) return ''
  return cat.anno ? `${cat.nome} ${cat.anno}` : cat.nome
}

function dataLabel(ds) {
  if (!ds) return ''
  const d = new Date(ds + 'T12:00:00')
  if (isNaN(d)) return ''
  return d.toLocaleDateString('it-IT', { weekday: 'short', day: 'numeric', month: 'short' })
}

function partitaLabel(p) {
  const noi = societaAttiva.value?.nome || societaAttiva.value?.nome_breve || 'Noi'
  if (p.avversario) {
    const avv = p.avversario
    return p.casa_fuori === 'fuori' ? `${avv} vs ${noi}` : `${noi} vs ${avv}`
  }
  if (p.title || p.gara) return p.title || p.gara
  return 'Gara'
}

function badgeLabel(p) {
  if (p.casa_fuori === 'fuori') return 'Trasferta'
  if (p.casa_fuori === 'casa') return 'Casa'
  return isTrasferta(p) ? 'Trasferta' : 'Casa'
}

function processMatchesForSubset(filterFn) {
  const today = todayStr()
  const activeSocId = societaAttiva.value?.id

  const partiteFutureRaw = partite.value.filter(p => {
    if (!p.data_partite || p.risultato || p.data_partite < today) return false
    if (activeSocId && p.societa_id && p.societa_id !== activeSocId) return false
    return filterFn(p.categoria_id)
  })

  // Deduplica eventuali partite identiche dal programma gare (es. duplicati per stessa categoria, data, ora e avversario)
  const seenPartiteKeys = new Set()
  const partiteFuture = []
  for (const p of partiteFutureRaw) {
    const oraKey = (p.ora || '').slice(0, 5)
    const avvKey = (p.avversario || '').toLowerCase().trim()
    const pKey = `${p.categoria_id}_${p.data_partite}_${oraKey}_${avvKey}`
    if (seenPartiteKeys.has(pKey)) continue
    seenPartiteKeys.add(pKey)
    partiteFuture.push(p)
  }

  const convFuture = convocazioniUpcoming.value.filter(c => {
    if (!filterFn(c.categoria_id)) return false
    // Stessa regola di loadConvocazioni e di Convocazioni.vue: data_fine manca = il foglio resta
    // (le gare passate le filtra per data il ciclo delle gare, qui sotto)
    return !c.data_fine || c.data_fine >= today
  })

  const events = []
  const matchedGareKeys = new Set()

  // 1. Processa le partite dal programma gare del responsabile (fonte principale del calendario)
  for (const p of partiteFuture) {
    const d = new Date(p.data_partite + 'T' + (p.ora ? p.ora.slice(0, 5) : '00:00'))
    if (isNaN(d)) continue

    let matchedConv = null
    let matchedGara = null
    let matchedGaraKey = null

    for (const c of convFuture) {
      if (c.categoria_id !== p.categoria_id) continue
      const gare = c.gare || []
      for (let gi = 0; gi < gare.length; gi++) {
        const g = gare[gi]
        const gKey = `${c.id}_${g.id || gi}`
        if (matchedGareKeys.has(gKey)) continue

        const dataGara = g.data || c.data_inizio
        const matchByPartitaId = g.partita_id && g.partita_id === p.id
        const sameDate = dataGara === p.data_partite

        let matchByDetails = false
        if (sameDate) {
          const avvLower = (p.avversario || '').toLowerCase().trim()
          const gTitLower = (g.gara || '').toLowerCase().trim()
          const opponentMatch = avvLower && gTitLower && (gTitLower.includes(avvLower) || avvLower.includes(gTitLower))
          // Il taglio qui **resta**, ed e' la ragione per cui questa riga non e' stata messa su
          // `senzaSecondi()` come le tre di visualizzazione: non mostra niente, e' l'euristica che
          // accoppia la partita del calendario alla riga del foglio di convocazione. Il confronto
          // tollera proprio perche' taglia entrambi i lati: `partite.ora` arriva `14:15:00` (TIME) e
          // `convocazione_gara.inizio_gara` puo' essere `14:15 · spogliatoi` (varchar(50), testo
          // libero). Con `senzaSecondi()` da una parte e dall'altra si confronterebbero `14:15` e
          // `14:15 · spogliatoi`, che non sono uguali: l'accoppiamento si romperebbe e la home
          // mostrerebbe due card separate per la stessa gara. La normalizzazione di visualizzazione
          // si fa dopo, dove il valore viene dipinto
          const timeMatch = p.ora && g.inizio_gara && p.ora.slice(0, 5) === g.inizio_gara.slice(0, 5)
          const singleGame = gare.length === 1 && partiteFuture.filter(pf => pf.categoria_id === p.categoria_id && pf.data_partite === p.data_partite).length === 1

          if (opponentMatch || timeMatch || singleGame) {
            matchByDetails = true
          }
        }

        if (matchByPartitaId || matchByDetails) {
          matchedConv = c
          matchedGara = g
          matchedGaraKey = gKey
          break
        }
      }
      if (matchedGara) break
    }

    if (matchedGara) {
      matchedGareKeys.add(matchedGaraKey)
      events.push({
        ...p,
        ...matchedGara,
        data: p.data_partite,
        // `p.ora` e' una colonna TIME (Postgres la restituisce sempre HH:MM:SS, e una nota non puo'
        // esserci): li' il taglio e' giusto. `inizio_gara` invece e' varchar(50) di testo libero, e li'
        // il taglio a 5 cancellerebbe l'annotazione che l'organizzatore ha scritto insieme all'orario
        // ("13:45 · spogliatoi") — la stessa classe del difetto segnalato dal titolare il 25/11/2026
        ora: p.ora ? p.ora.slice(0, 5) : senzaSecondi(matchedGara.inizio_gara),
        avversario: p.avversario,
        casa_fuori: p.casa_fuori || 'casa',
        campo: p.campo || matchedGara.campo || '',
        indirizzo: p.indirizzo || matchedGara.indirizzo || '',
        categoria_id: p.categoria_id,
        convocazione_id: matchedConv.id,
        has_convocazione: true,
        _dt: d,
        source: 'partita'
      })
    } else {
      events.push({
        ...p,
        data: p.data_partite,
        ora: p.ora ? p.ora.slice(0, 5) : '',
        avversario: p.avversario,
        casa_fuori: p.casa_fuori || 'casa',
        campo: p.campo || '',
        indirizzo: p.indirizzo || '',
        categoria_id: p.categoria_id,
        has_convocazione: false,
        _dt: d,
        source: 'partita'
      })
    }
  }

  // 2. Aggiungi convocazioni non associate a partite del calendario (es. amichevoli o tornei inseriti solo dai mister)
  for (const c of convFuture) {
    const gare = c.gare || []
    for (let gi = 0; gi < gare.length; gi++) {
      const g = gare[gi]
      const gKey = `${c.id}_${g.id || gi}`
      if (matchedGareKeys.has(gKey)) continue

      const dataGara = g.data || c.data_inizio
      if (!dataGara) continue
      // Una gara gia' giocata dentro un foglio ancora aperto non e' una "prossima gara": il 20/12/2026
      // la gara del 18/12 dentro il foglio 18-23/12 diventava events[0], e con la finestra sulla
      // prima gara la Panoramica collassava su quel giorno nascondendo tutto il resto del programma
      // (difetto segnalato dal titolare: "non fa vedere tutte le partite in programma")
      if (dataGara < today) continue
      // QUI il taglio a 5 caratteri resta, ed e' voluto: questo valore non viene mostrato, finisce in
      // `new Date()` e le due righe sotto (`isNaN(d) continue`) **scartano l'evento** se la data non si
      // forma. Sostituirlo con `senzaSecondi()` sembrerebbe la stessa correzione delle altre e non lo e':
      // "14:15 · spogliatoi" passerebbe invariato, `new Date('...T14:15 · spogliatoi')` sarebbe Invalid
      // Date e la gara sparirebbe dalla home invece di mostrare i secondi. Per costruire un Date serve
      // esattamente HH:MM, e HH:MM e' cio' che esce dal taglio.
      const d = new Date(dataGara + 'T' + (g.inizio_gara ? g.inizio_gara.slice(0, 5) : '00:00'))
      if (isNaN(d)) continue

      events.push({
        ...g,
        categoria_id: c.categoria_id,
        convocazione_id: c.id,
        data: dataGara,
        // Il valore che viene **dipinto** (template, riga 113 e 152): qui `inizio_gara` e' testo libero
        // e i secondi li toglie la regola unica, non un taglio. `senzaSecondi` rende '' per null/'' e
        // quindi sostituisce anche il ternario che c'era
        ora: senzaSecondi(g.inizio_gara),
        title: g.gara || '',
        has_convocazione: true,
        _dt: d,
        source: 'convocazione'
      })
    }
  }

  events.sort((a, b) => a._dt - b._dt)

  // La Panoramica mostra TUTTE le gare in programma (future e senza risultato), non solo la
  // giornata della prima: la finestra "giornata/weekend della prima gara" nascondeva il resto --
  // con la prima gara di mezzo settimana la finestra era un giorno solo, e una gara gia' giocata
  // dentro un foglio aperto la restringeva al giorno passato (difetto del 20/12/2026: a schermo
  // restava una sola gara di torneo, etichettata pure "In casa"). Il titolo della sezione resta
  // "Prossima gara": la prima della lista e' la prossima, e il countdown e' su di lei
  return events
    .sort((a, b) => (a.data || '').localeCompare(b.data || '') || (a.ora || '').localeCompare(b.ora || ''))
}

const prossimeGareMister = computed(() => {
  const myCatIds = new Set(allCategories.value.map(c => c.id))
  return processMatchesForSubset((catId) => catId && myCatIds.has(catId))
})

const prossimeGareAltre = computed(() => {
  const myCatIds = new Set(allCategories.value.map(c => c.id))
  return processMatchesForSubset((catId) => !catId || !myCatIds.has(catId))
})

const prossimeGareTutte = computed(() => {
  return processMatchesForSubset(() => true)
})

const prossimeGare = computed(() => {
  if (!isMister.value) return prossimeGareTutte.value
  return vistaAltreCategorie.value ? prossimeGareAltre.value : prossimeGareMister.value
})

const gareAltreCount = computed(() => prossimeGareAltre.value.length)

function isTrasferta(g) {
  if (g.casa_fuori === 'fuori') return true
  if (g.casa_fuori === 'casa') return false
  // Le gare prese dal foglio del weekend (gare di torneo, amichevoli) non hanno casa_fuori: finivano
  // tutte "In casa" perche' il fallback sotto guarda solo il titolo, e un titolo senza " vs "
  // ("ROCCA DI PAPA (FM 10)") non dice niente. Il campo decide: se la gara si gioca su uno degli
  // impianti della societa' (campi_da_gioco, gia' caricati per le assegnazioni) e' in casa, altrimenti
  // e' in trasferta. Il 20/12/2026 la gara del torneo FM 10 alla RUSTICA -- campo di nessuno dei
  // nostri -- finiva "In casa" in Panoramica, e il titolare l'ha vista sbagliata
  const campo = (g.campo || '').trim().toLowerCase().replace(/\s+/g, ' ')
  if (campo && campiNostri.value.size) {
    for (const et of campiNostri.value) {
      if (campo === et || campo.includes(et) || et.includes(campo)) return false
    }
    return true
  }
  const title = (g.title || g.gara || '').toLowerCase()
  const noiBreve = (societaAttiva.value?.nome_breve || '').trim().toLowerCase()
  const noi = (societaAttiva.value?.nome || '').trim().toLowerCase()
  if (title.includes(' vs ')) {
    const parts = title.split(' vs ')
    const teamCasa = (parts[0] || '').trim()
    const teamOspite = (parts[1] || '').trim()
    if ((noiBreve && teamOspite.includes(noiBreve)) || (noi && teamOspite.includes(noi)) || teamOspite.includes('noi')) return true
    if ((noiBreve && teamCasa.includes(noiBreve)) || (noi && teamCasa.includes(noi)) || teamCasa.includes('noi')) return false
  }
  if (title.includes('trasferta')) return true
  return false
}

const gareInCasa = computed(() => prossimeGare.value.filter(g => !isTrasferta(g)))
const gareInTrasferta = computed(() => prossimeGare.value.filter(g => isTrasferta(g)))

const prossimaGara = computed(() => prossimeGare.value[0] || null)

const countdown = computed(() => {
  if (!prossimaGara.value?._dt) return ''
  const diff = prossimaGara.value._dt - new Date()
  const days = Math.floor(diff / 86400000)
  const hours = Math.floor((diff % 86400000) / 3600000)
  if (days > 0) return `Tra ${days}g ${hours}h`
  if (hours > 0) return `Tra ${hours}h`
  return 'Oggi'
})

// ── Certificati scaduti ──
function isCertScaduto(dateStr) {
  if (!dateStr) return false
  const d = new Date(dateStr)
  const today = new Date(); today.setHours(0, 0, 0, 0)
  return !isNaN(d) && d < today
}

async function loadPlanning() {
  const societaId = societaAttiva.value?.id || null
  try {
    const [userRes, tutteRes] = await Promise.all([
      getCategorie(societaId),
      getAllCategorie(societaId)
    ])
    const rawUserCats = userRes.data || []
    const rawTutteCats = tutteRes.data || []
    allCategories.value = rawUserCats.filter(c => !isParentCategory(c, rawUserCats))
    tutteCategorieSocieta.value = rawTutteCats.filter(c => !isParentCategory(c, rawTutteCats))

    // Se mister e nessuna categoria attiva impostata, imposta la prima assegnata
    if (isMister.value && allCategories.value.length > 0) {
      const exists = categoriaAttiva.value && allCategories.value.some(c => c.id === categoriaAttiva.value.id)
      if (!exists) {
        setCategoria(allCategories.value[0])
      }
    }

    const activeCat = allCategories.value.find(c => c.parent_id !== null && c.stagione) || tutteCategorieSocieta.value.find(c => c.stagione)
    currentSeason.value = activeCat ? `${activeCat.stagione}/${activeCat.stagione + 1}` : currentSeason.value
  } catch (e) {
    console.error('Errore loadPlanning:', e)
  }
}

async function loadPartite() {
  const societaId = societaAttiva.value?.id || null
  try {
    const res = await getPartite(null, societaId)
    partite.value = res.data || []
  } catch (e) {
    console.error('Errore caricamento partite:', e)
  }
}

async function loadConvocazioni() {
  const today = todayStr()
  const upcoming = []
  try {
    const listRes = await getConvocazioni()
    // Stessa regola di Convocazioni.vue: un foglio vale finche' dura, e se data_fine manca non lo
    // scarto per la data di inizio -- le sue gare gia' giocate le esclude il filtro per data della
    // singola gara in processMatchesForSubset, quelle future devono restare in programma
    const list = (listRes.data || []).filter(cc => !cc.data_fine || cc.data_fine >= today)
    for (const cc of list) {
      try {
        const detRes = await getConvocazione(cc.id)
        upcoming.push(detRes.data)
      } catch (e) { /* ignora convocazione non accessibile */ }
    }
  } catch (e) {
    console.error('Errore caricamento convocazioni:', e)
  }
  convocazioniUpcoming.value = upcoming
}

async function loadInfortuni() {
  if (!canInfermeria.value) return
  const societaId = societaAttiva.value?.id || null
  try {
    const res = await getInfortuni({ attivi: true, societa_id: societaId })
    infortuniCount.value = (res.data || []).length
  } catch (e) {
    console.error('Errore caricamento infortuni:', e)
  }
}

async function loadCertificati() {
  if (!canSegreteria.value && !isMister.value) return
  const societaId = societaAttiva.value?.id || null
  try {
    const res = await getPersone(null, societaId)
    const list = res.data || []
    // Solo giocatori della stagione in corso (categorie non archiviate)
    const currentCatIds = new Set(
      allCategories.value.filter(c => c.parent_id !== null && !c.is_archiviata).map(c => c.id)
    )
    const current = list.filter(p => currentCatIds.has(p.categoria_id))
    certScaduti.value = current.filter(p => isCertScaduto(p.scadenza_certificato)).length
    certSenza.value = current.filter(p => !p.scadenza_certificato).length
  } catch (e) {
    console.error('Errore caricamento certificati:', e)
  }
}

watch(() => societaAttiva.value?.id, async (newId, oldId) => {
  if (newId !== oldId) {
    await loadPlanning()
    loadSpogliatoiCampi()
    loadAssegnazioniSettimana()
    loadPartite()
    loadInfortuni()
    loadCertificati()
    loadConvocazioni()
  }
})

onMounted(async () => {
  if (!societaAttiva.value) {
    try {
      const res = await getSocieta()
      const data = res.data || []
      if (isSuperAdmin.value && data.length > 0) {
        setSocietaAttiva(data[0])
      } else if (data.length === 1) {
        setSocietaAttiva(data[0])
      }
    } catch (e) {
      console.error('Errore caricamento società:', e)
    }
  }

  await loadPlanning()
  loadSpogliatoiCampi()
  loadAssegnazioniSettimana()
  loadPartite()
  loadInfortuni()
  loadCertificati()
  loadConvocazioni()
})
</script>

<style scoped>
.home {
  position: relative;
  padding: 1.25rem 1.5rem 3rem;
  max-width: 1180px;
  margin: 0 auto;
}

/* ── Head ── */
.home-head {
  display: flex;
  align-items: flex-end;
  justify-content: space-between;
  gap: 14px;
  flex-wrap: wrap;
  margin-bottom: 1.1rem;
}

.society-name {
  font-size: clamp(2rem, 6vw, 3.5rem);
  font-weight: 800;
  letter-spacing: -0.04em;
  line-height: 1.05;
}

.name-gradient {
  background: linear-gradient(135deg, var(--color-text) 0%, var(--color-text) 40%, var(--color-primary) 100%);
  -webkit-background-clip: text;
  -webkit-text-fill-color: transparent;
  background-clip: text;
}

.header-subtitle {
  font-size: 0.86rem;
  color: var(--color-text-secondary);
  font-weight: 500;
  margin-top: 3px;
}

.home-head-actions {
  display: flex;
  align-items: center;
  gap: 10px;
}

.season-pill {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  font-family: var(--font-mono);
  font-size: 0.72rem;
  font-weight: 700;
  color: var(--color-primary-dark);
  background: var(--color-primary-soft);
  border-radius: 999px;
  padding: 5px 12px;
}

.btn-societa {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.5rem 0.9rem;
  background: var(--color-surface);
  border: 1px solid var(--color-border-strong);
  border-radius: 10px;
  color: var(--color-text);
  font-size: 0.8125rem;
  font-weight: 600;
  cursor: pointer;
  transition: all var(--transition-fast);
}

.btn-societa:hover {
  border-color: var(--color-primary);
  color: var(--color-primary-dark);
}

/* ── Grid ── */
.grid {
  display: grid;
  grid-template-columns: 1fr;
  gap: 16px;
}

@media (min-width: 900px) {
  .grid {
    grid-template-columns: 2fr 1fr;
  }
  .span2 {
    grid-column: span 2;
  }
}

.card {
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: var(--radius);
  box-shadow: var(--shadow);
  min-width: 0;
}

.card-h {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
  padding: 14px 18px;
  border-bottom: 1px solid var(--color-border);
}

.card-h h2 {
  font-size: 0.95rem;
  font-weight: 700;
  letter-spacing: -0.01em;
}

.card-date {
  font-size: 0.76rem;
  color: var(--color-text-muted);
  font-weight: 600;
}

.card-body {
  padding: 16px 18px;
}

.empty-note {
  color: var(--color-text-muted);
  font-size: 0.85rem;
  padding: 6px 0;
}

/* ── Oggi al campo ── */
.today-list {
  display: flex;
  flex-direction: column;
  gap: 8px;
}

.today-row {
  display: flex;
  align-items: center;
  gap: 10px;
  padding: 10px 13px;
  background: var(--color-slate-soft);
  border: 1px solid var(--color-border);
  border-radius: 11px;
}

.today-row.clickable {
  cursor: pointer;
  transition: all var(--transition-fast);
}

.today-row.clickable:hover {
  background: var(--color-surface);
  border-color: var(--color-primary);
  transform: translateY(-1px);
}

.chip-dot {
  width: 9px;
  height: 9px;
  border-radius: 50%;
  background: var(--color-primary);
  flex-shrink: 0;
}

.chip-dot.portieri {
  background: var(--color-violet);
}

.today-cat {
  font-weight: 700;
  font-size: 0.9rem;
  color: var(--color-text);
}

.chip-badge {
  font-family: var(--font-mono);
  font-size: 0.66rem;
  font-weight: 700;
  color: var(--color-text-muted);
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 6px;
  padding: 2px 7px;
}

.chip-time {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  font-family: var(--font-mono);
  font-size: 0.72rem;
  font-weight: 700;
  color: var(--color-blue);
  background: rgba(59, 130, 246, 0.12);
  border: 1px solid rgba(59, 130, 246, 0.25);
  border-radius: 6px;
  padding: 2px 8px;
}

.today-assegnazioni {
  margin-left: auto;
  display: inline-flex;
  align-items: center;
  gap: 6px;
  flex-wrap: wrap;
}

.card-h-left,
.card-h-right {
  display: flex;
  align-items: center;
  gap: 8px;
}

.btn-toggle-altre {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  background: var(--color-slate-soft);
  color: var(--color-text-muted);
  border: 1px solid var(--color-border);
  border-radius: 8px;
  padding: 4px 10px;
  font-size: 0.75rem;
  font-weight: 600;
  cursor: pointer;
  transition: all var(--transition-fast);
}

.btn-toggle-altre:hover {
  background: var(--color-surface);
  color: var(--color-text);
  border-color: var(--color-primary);
}

.btn-toggle-altre.active {
  background: rgba(245, 158, 11, 0.15);
  color: #f59e0b;
  border-color: rgba(245, 158, 11, 0.4);
}

.btn-toggle-altre.inline {
  margin-top: 6px;
}

.badge-cat-altre {
  font-size: 0.68rem;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.04em;
  padding: 2px 7px;
  border-radius: 6px;
  background: rgba(245, 158, 11, 0.15);
  color: #f59e0b;
  border: 1px solid rgba(245, 158, 11, 0.3);
}

.empty-note-wrap {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 4px;
}

/* ── Prossima gara ── */
.match-groups {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 14px;
  align-items: stretch;
}

@media (max-width: 680px) {
  .match-groups {
    grid-template-columns: 1fr;
  }
}

.match-group {
  display: flex;
  flex-direction: column;
  gap: 10px;
  background: var(--color-slate-soft);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-md);
  padding: 12px 14px;
  min-width: 0;
}

.match-group-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  padding-bottom: 8px;
  border-bottom: 1px solid var(--color-border);
}

.match-group-badge {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  font-size: 0.72rem;
  font-weight: 800;
  text-transform: uppercase;
  letter-spacing: 0.04em;
  padding: 3px 8px;
  border-radius: 6px;
}

.match-group-badge .badge-icon {
  flex-shrink: 0;
}

.match-group-badge.casa {
  background: rgba(16, 185, 129, 0.15);
  color: #10b981;
}

.match-group-badge.fuori {
  background: rgba(245, 158, 11, 0.15);
  color: #f59e0b;
}

.match-group-count {
  font-size: 0.75rem;
  font-weight: 700;
  color: var(--color-text-muted);
}

.match-group-empty {
  font-size: 0.8rem;
  color: var(--color-text-muted);
  font-style: italic;
  padding: 14px 0;
  margin: 0;
  text-align: center;
}

.match-box {
  display: flex;
  flex-direction: column;
  gap: 10px;
}

.match-row {
  padding-bottom: 10px;
  border-bottom: 1px solid var(--color-border-light);
}

.match-row:last-child {
  border-bottom: none;
  padding-bottom: 0;
}

.match-teams {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: 8px;
  margin-bottom: 5px;
}

.match-row .match-teams .team {
  text-align: left;
  font-weight: 800;
  font-size: 0.88rem;
  color: var(--color-text);
  line-height: 1.3;
}

.match-row .match-teams .pill {
  flex-shrink: 0;
  font-size: 0.68rem;
  padding: 2px 7px;
}

.match-meta {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
}

.meta-item {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--color-text-secondary);
}

.meta-item.livello-badge {
  background: rgba(59, 130, 246, 0.1);
  color: #3b82f6;
  padding: 0.1rem 0.45rem;
  border-radius: 4px;
}

/* ── Da controllare ── */
.check-list {
  display: flex;
  flex-direction: column;
  gap: 8px;
}

.check-row {
  display: flex;
  align-items: center;
  gap: 11px;
  width: 100%;
  text-align: left;
  padding: 11px 13px;
  background: var(--color-slate-soft);
  border: 1px solid var(--color-border);
  border-radius: 11px;
  cursor: pointer;
  transition: border-color var(--transition-fast), background var(--transition-fast);
}

.check-row:hover {
  border-color: var(--color-border-strong);
  background: var(--color-border-light);
}

.check-ic {
  width: 34px;
  height: 34px;
  border-radius: 9px;
  display: flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
}

.check-ic.red {
  background: var(--color-primary-soft);
  color: var(--color-primary-dark);
}

.check-ic.amber {
  background: var(--color-warning-soft);
  color: var(--color-warning);
}

.check-ic.green {
  background: var(--color-success-soft);
  color: var(--color-success);
}

.check-ic.violet {
  background: var(--color-violet-soft);
  color: var(--color-violet);
}

.check-label {
  font-size: 0.85rem;
  font-weight: 600;
  color: var(--color-text);
  flex: 1;
  display: flex;
  align-items: center;
  gap: 8px;
}

.check-label strong {
  font-weight: 800;
}

.check-sub {
  font-size: 0.72rem;
  font-weight: 600;
  color: var(--color-text-muted);
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 6px;
  padding: 1px 6px;
}

.check-arrow {
  color: var(--color-text-muted);
  flex-shrink: 0;
}


/* ── Programmazione settimana ── */
.week-list {
  display: flex;
  flex-direction: column;
}

.week-row {
  display: grid;
  grid-template-columns: 108px 1fr;
  gap: 12px;
  align-items: center;
  padding: 10px 4px;
  border-bottom: 1px solid var(--color-border);
}

.week-row:last-child {
  border-bottom: none;
}

.week-row.today {
  background: var(--color-primary-soft);
  border-radius: 9px;
  padding: 10px 8px;
  border-bottom-color: transparent;
}

.week-row.empty {
  opacity: 0.55;
}

.day-name {
  font-weight: 700;
  font-size: 0.84rem;
  color: var(--color-text-secondary);
  display: flex;
  align-items: center;
  gap: 6px;
}

.week-row.today .day-name {
  color: var(--color-primary-dark);
}

.today-tag {
  font-size: 0.6rem;
  font-weight: 800;
  text-transform: uppercase;
  letter-spacing: 0.04em;
  color: #fff;
  background: var(--color-primary);
  border-radius: 999px;
  padding: 2px 7px;
}

.chips {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}

.cat-chip {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  font-size: 0.78rem;
  font-weight: 600;
  color: var(--color-text);
  background: var(--color-slate-soft);
  border: 1px solid var(--color-border);
  border-radius: 999px;
  padding: 5px 11px;
  cursor: pointer;
  transition: border-color var(--transition-fast), background var(--transition-fast);
}

.cat-schedule-item {
  display: inline-flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 6px;
}

.asseg-badge {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  font-size: 0.72rem;
  font-weight: 600;
  padding: 3px 8px;
  border-radius: 6px;
  line-height: 1.2;
}

.asseg-badge svg {
  flex-shrink: 0;
}

.asseg-badge.spogliatoio {
  background: var(--color-violet-soft, #f1ebfd);
  color: var(--color-violet, #7c3aed);
  border: 1px solid rgba(124, 58, 237, 0.25);
}

.asseg-badge.campo {
  background: var(--color-success-soft, #ebfbf3);
  color: var(--color-success, #16a34a);
  border: 1px solid rgba(22, 163, 74, 0.25);
}

.cat-chip:hover {
  border-color: var(--color-primary);
  background: var(--color-primary-soft);
}

.cat-chip .chip-badge {
  background: transparent;
  border: none;
  padding: 0;
}

.no-cats {
  color: var(--color-text-muted);
  font-size: 0.8rem;
}

@media (max-width: 600px) {
  .week-row {
    grid-template-columns: 1fr;
    gap: 6px;
  }
}
</style>
