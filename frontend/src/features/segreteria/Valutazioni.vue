<template>
  <div class="valutazioni-page">
    <div class="bg-glow bg-glow-1"></div>
    <div class="bg-glow bg-glow-2"></div>

    <header class="page-header">
      <div class="header-top">
        <div class="header-nav-btns">
          <button class="btn-back-pill" @click="router.push('/scelta/' + categoriaId)">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
              <line x1="19" y1="12" x2="5" y2="12"/>
              <polyline points="12 19 5 12 12 5"/>
            </svg>
            <span>Indietro</span>
          </button>
          <button class="btn-back-pill" @click="router.push('/')">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
              <path d="M3 9l9-7 9 7v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>
              <polyline points="9 22 9 12 15 12 15 22"/>
            </svg>
            <span>Home</span>
          </button>
        </div>
      </div>
      <div class="header-main">
        <h1 class="page-title">
          <span class="title-gradient">Schede Valutative</span>
        </h1>
        <p class="header-subtitle">{{ categoria?.nome }} — Valutazione giocatori (1-3)</p>
      </div>
    </header>

    <div class="legend">
      <span class="legend-item"><span class="legend-dot dot-1"></span> 1 — Base</span>
      <span class="legend-item"><span class="legend-dot dot-2"></span> 2 — Intermedio</span>
      <span class="legend-item"><span class="legend-dot dot-3"></span> 3 — Avanzato</span>
    </div>

    <div class="toolbar">
      <!-- Il filtro e' client-side: GET /persone/ porta gia' gruppo_id in tutte le righe, e le voci
           senza id (stringhe legacy, come in Registro.vue) non sono filtrabili quindi non si offrono -->
      <div v-if="gruppi.length" class="filtro-gruppi">
        <label class="filtro-label" for="filtro-gruppo">Gruppo</label>
        <select id="filtro-gruppo" v-model="gruppoSelezionato" class="filtro-select">
          <option value="">Tutti i gruppi</option>
          <option v-for="g in gruppi" :key="g.id" :value="String(g.id)">{{ g.nome }}</option>
        </select>
      </div>
      <div class="toolbar-spacer"></div>
      <button class="btn-esporta" :disabled="esportando" @click="esportaValutazioni('pdf')"
              title="Esporta le valutazioni visibili in PDF (A4 orizzontale)">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
          <path d="M14 2H6a2 2 0 00-2 2v16a2 2 0 002 2h12a2 2 0 002-2V8z"/>
          <polyline points="14 2 14 8 20 8"/>
          <line x1="12" y1="18" x2="12" y2="12"/><polyline points="9 15 12 18 15 15"/>
        </svg>
        <span>{{ esportando ? 'Genero…' : 'Schede valutative (PDF)' }}</span>
      </button>
      <!-- La JPEG e' L'IMMAGINE dello stesso PDF: parte dai byte del documento, non da un secondo
           documento. Il bivio formato sta solo alla consegna, come in Tornei/Convocazioni -->
      <button class="btn-esporta secondario" :disabled="esportando" @click="esportaValutazioni('jpeg')"
              title="Esporta le valutazioni visibili come immagine (JPEG)">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
          <rect x="3" y="3" width="18" height="18" rx="2" ry="2"/>
          <circle cx="8.5" cy="8.5" r="1.5"/>
          <polyline points="21 15 16 10 5 21"/>
        </svg>
        <span>{{ esportando ? 'Genero…' : 'Schede valutative (immagine)' }}</span>
      </button>
    </div>

    <div v-if="loading" class="loading-wrap">
      <div class="spinner"></div>
      <span>Caricamento...</span>
    </div>

    <div class="table-container">
      <table class="val-table">
        <thead>
          <tr>
            <th class="th-player">Giocatore</th>
            <th v-for="col in colonne" :key="col.key" class="th-skill" :title="col.tipologia">
              {{ col.label }}
            </th>
            <th class="th-note">Note</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="(row, idx) in righeFiltrate" :key="row.persona_id" :class="{ 'row-empty': !row.valutazione_id }">
            <td class="td-player">
              <span class="player-cognome">{{ row.cognome }}</span>
              <span class="player-nome">{{ row.nome }}</span>
            </td>
            <td v-for="col in colonne" :key="col.key" class="td-skill">
              <div class="rating-group" @click.stop>
                <button
                  v-for="n in 3" :key="n"
                  class="rating-btn"
                  :class="{
                    active: row[col.key] === n,
                    ['level-' + n]: true
                  }"
                  @click="setValore(row, col.key, n)"
                >
                  {{ n }}
                </button>
              </div>
            </td>
            <td class="td-note">
              <input
                type="text"
                class="note-input"
                :value="row.note || ''"
                placeholder="..."
                @click.stop
                @input="setNote(row, $event.target.value)"
                @click="focusRow = row.persona_id"
              />
            </td>
          </tr>
        </tbody>
      </table>
    </div>

    <div v-if="righeFiltrate.length === 0 && !loading" class="empty-state">
      <span>{{ gruppoSelezionato ? 'Nessun giocatore nel gruppo selezionato' : 'Nessun giocatore trovato' }}</span>
    </div>
  </div>
</template>

<script setup>
import { ref, computed, onMounted } from 'vue'
import { useRouter, useRoute } from 'vue-router'
import { getPersone, getCategorie, getValutazioni, updateValutazione, createValutazione, getGruppi, saveOrSharePdf, saveOrShareJpeg } from '../../api/index.js'
import { jsPDF } from 'jspdf'
// le pagine sono chunk caricati al bisogno, e senza questa riga doc.autoTable e' undefined. E' un
// side-effect: l'import registra il plugin sull'istanza jsPDF
import 'jspdf-autotable'
import { intestazionePdf, BASE_TABELLA } from '../../core/utils/pdfTHOF.js'
import { useStore } from '../../store.js'

const router = useRouter()
const route = useRoute()
const { setCategoria, societaAttiva } = useStore()
const categoriaId = computed(() => parseInt(route.params.id))
const categoria = ref(null)
const loading = ref(true)
const focusRow = ref(null)

const colonne = [
  { key: 'tecnica', label: 'Tecnica', tipologia: 'Controllo palla, primo tocco' },
  { key: 'velocita', label: 'Velocità', tipologia: 'Scatto, resistenza anaerobica' },
  { key: 'resistenza', label: 'Resistenza', tipologia: 'Condizione fisica, endurance' },
  { key: 'attitudine', label: 'Attitudine', tipologia: 'Impegno, voglia di migliorare' },
  { key: 'posizione', label: 'Posizione', tipologia: 'Letto di gioco, posizionamento' },
  { key: 'gioco_di_testa', label: 'Gioco aereo', tipologia: 'Colpo di testa, anticipo' },
  { key: 'tiro', label: 'Tiro', tipologia: 'Finalizzazione, potenza' },
  { key: 'passaggio', label: 'Passaggio', tipologia: 'Visione, precisione' },
  { key: 'dribbling', label: 'Dribbling', tipologia: 'Regate, cambi di direzione' },
  { key: 'disciplina', label: 'Disciplina', tipologia: 'Comportamento, rispetto regole' },
]

const righe = ref([])
const gruppi = ref([])
const gruppoSelezionato = ref('')
const esportando = ref(false)

// Il filtro gruppi e' tutta roba client-side: GET /persone/ include gia' gruppo_id in ogni riga,
// quindi filtrare qui non tocca il backend e l'export esporta cio' che c'e' a schermo.
// Le voci gruppo senza id (stringhe legacy, stesso pattern di Registro.vue) non sono filtrabili:
// escluse dal select invece di essere opzioni che non fanno nulla.
const righeFiltrate = computed(() => {
  if (!gruppoSelezionato.value) return righe.value
  const id = parseInt(gruppoSelezionato.value, 10)
  return righe.value.filter(r => r.gruppo_id === id)
})

const gruppoNome = computed(() => {
  const g = gruppi.value.find(x => String(x.id) === gruppoSelezionato.value)
  return g ? g.nome : ''
})

onMounted(async () => {
  await Promise.all([loadCategoria(), loadDati()])
})

async function loadCategoria() {
  try {
    const res = await getCategorie()
    const cats = Array.isArray(res) ? res : (res?.data || [])
    categoria.value = cats.find(c => c.id === categoriaId.value) || null
    if (categoria.value) {
      setCategoria(categoria.value)
    }
  } catch (e) {
    console.error(e)
  }
}

async function loadDati() {
  loading.value = true
  try {
    const [personeRes, valutazioniRes, gruppiRes] = await Promise.all([
      getPersone(categoriaId.value),
      getValutazioni(categoriaId.value).catch(() => []),
      getGruppi(categoriaId.value).catch(() => [])
    ])

    const persone = Array.isArray(personeRes) ? personeRes : (personeRes?.data || [])
    const valutazioni = Array.isArray(valutazioniRes) ? valutazioniRes : (valutazioniRes?.data || [])
    const gs = Array.isArray(gruppiRes) ? gruppiRes : (gruppiRes?.data || [])
    // solo gruppi con id: una stringa legacy non ha nulla su cui filtrare
    gruppi.value = gs
      .filter(g => g && typeof g === 'object' && g.id != null)
      .map(g => ({ id: g.id, nome: g.nome }))

    const valMap = {}
    for (const v of valutazioni) {
      valMap[v.persona_id] = v
    }

    righe.value = persone.map(p => {
      const v = valMap[p.id] || {}
      const row = {
        persona_id: p.id,
        cognome: p.cognome,
        nome: p.nome,
        gruppo_id: p.gruppo_id ?? null,
        valutazione_id: v.id || null,
        note: v.note || '',
      }
      for (const col of colonne) {
        row[col.key] = v[col.key] || null
      }
      return row
    })
  } catch (e) {
    console.error(e)
  } finally {
    loading.value = false
  }
}

async function setValore(row, key, value) {
  const newVal = row[key] === value ? null : value
  row[key] = newVal

  const payload = {
    persona_id: row.persona_id,
    categoria_id: categoriaId.value,
  }
  for (const col of colonne) {
    payload[col.key] = row[col.key]
  }
  payload.note = row.note

  try {
    if (row.valutazione_id) {
      await updateValutazione(row.valutazione_id, payload)
    } else {
      const res = await createValutazione(payload)
      row.valutazione_id = res.data?.id || res.id
    }
  } catch (e) {
    console.error(e)
    row[key] = value === null ? null : value
  }
}

async function setNote(row, value) {
  row.note = value

  const payload = {
    persona_id: row.persona_id,
    categoria_id: categoriaId.value,
  }
  for (const col of colonne) {
    payload[col.key] = row[col.key]
  }
  payload.note = value

  try {
    if (row.valutazione_id) {
      await updateValutazione(row.valutazione_id, payload)
    } else {
      const res = await createValutazione(payload)
      row.valutazione_id = res.data?.id || res.id
    }
  } catch (e) {
    console.error(e)
  }
}

/**
 * L'export e' UN solo documento jsPDF: la JPEG e' L'IMMAGINE dello stesso PDF (stesso `doc`), il
 * bivio formato sta solo alla consegna, come in Tornei/Convocazioni. Esporta cio' che c'e' a schermo
 * (`righeFiltrate`), non una rilettura dal DB: se un filtro e' attivo il PDF lo dichiara da solo,
 * perche' il file parte in chat e chi lo riceve non ha visto lo schermo di chi l'ha generato.
 * La forma e' quella condivisa di pdfTHOF.js (intestazionePdf + BASE_TABELLA, landscape perche'
 * BASE_TABELLA.tableWidth=260 richiede i 297mm del foglio orizzontale).
 */
async function esportaValutazioni(formato) {
  if (esportando.value) return
  esportando.value = true
  try {
    const jpeg = formato === 'jpeg'
    const nomeSocieta = societaAttiva.value?.nome || ''
    // Il nome della societa' in coda al titolo, come nel weekend e nei tornei: il file parte in chat
    // e arriva a persone di altre societa'
    const conSocieta = t => (nomeSocieta ? `${t} - ${nomeSocieta}` : t)
    const titolo = conSocieta('Schede Valutative')
    const oggi = new Date().toLocaleDateString('it-IT')
    const nomeCat = categoria.value
      ? (categoria.value.anno ? `${categoria.value.anno} - ${categoria.value.nome}` : categoria.value.nome)
      : ''
    const conFiltro = Boolean(gruppoSelezionato.value)
    const sottotitolo = [nomeCat, `Generato il ${oggi}`].filter(Boolean).join(' | ')
    const avviso = conFiltro ? `ATTENZIONE: solo il gruppo ${gruppoNome.value}, non tutta la categoria` : undefined

    const doc = new jsPDF({ orientation: 'landscape' })
    const y = intestazionePdf(doc, { titolo, sottotitolo, avviso })

    // 12 colonne in 260mm: Giocatore 34 + 10 skill da 16.8 + Note 58 = 260
    const columnStyles = { 0: { cellWidth: 34, fontStyle: 'bold' }, 11: { cellWidth: 58 } }
    colonne.forEach((c, i) => { columnStyles[i + 1] = { cellWidth: 16.8, halign: 'center' } })

    doc.autoTable({
      ...BASE_TABELLA,
      startY: y,
      head: [['Giocatore', ...colonne.map(c => c.label), 'Note']],
      body: righeFiltrate.value.map(r => [
        `${r.cognome} ${r.nome}`,
        ...colonne.map(c => r[c.key] ?? ''),
        r.note || ''
      ]),
      columnStyles
    })

    // Nome file che dice cosa c'e' dentro: la categoria, e il gruppo se il filtro era attivo.
    // Gli altri caratteri illegali li toglie sanitizeFilename dentro saveOrSharePdf
    const pulito = s => String(s || '').replace(/[^\w]+/g, '_').replace(/^_+|_+$/g, '')
    const nomeFile = `Schede_Valutative_${pulito(nomeCat)}${conFiltro ? '_' + pulito(gruppoNome.value) : ''}.pdf`
    if (jpeg) {
      await saveOrShareJpeg(doc, nomeFile, titolo)
    } else {
      await saveOrSharePdf(doc, nomeFile, titolo)
    }
  } catch (e) {
    console.error(e)
  } finally {
    esportando.value = false
  }
}
</script>

<style scoped>
.valutazioni-page {
  position: relative;
  padding: 2rem 2rem 4rem;
  max-width: 1400px;
  margin: 0 auto;
  overflow: hidden;
  min-height: 100vh;
}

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
  left: -100px;
  background: radial-gradient(circle, rgba(34, 197, 94, 0.1) 0%, transparent 70%);
}

.bg-glow-2 {
  width: 450px;
  height: 450px;
  bottom: -100px;
  right: -80px;
  background: radial-gradient(circle, rgba(168, 85, 247, 0.08) 0%, transparent 70%);
}

.page-header {
  position: relative;
  z-index: 1;
  margin-bottom: 1.5rem;
  animation: fadeSlideIn 0.6s ease-out both;
}

.header-top {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 1.25rem;
}

.header-nav-btns {
  display: flex;
  align-items: center;
  gap: 0.5rem;
}

.btn-back-pill {
  display: inline-flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.4rem 0.4rem 0.4rem 1rem;
  background: var(--color-surface);
  backdrop-filter: blur(10px);
  border: 1px solid var(--color-border);
  border-radius: 100px;
  color: var(--color-text-secondary);
  font-family: var(--font-sans);
  font-size: 0.8125rem;
  font-weight: 500;
  cursor: pointer;
  transition: all var(--transition-fast);
}

.btn-back-pill svg {
  background: var(--color-surface);
  border-radius: 50%;
  width: 24px;
  height: 24px;
  padding: 3px;
}

.btn-back-pill:hover {
  background: var(--color-slate-soft);
  border-color: var(--color-border-strong);
  color: var(--color-text);
}

.header-main {
  position: relative;
}

.page-title {
  font-size: clamp(2rem, 6vw, 3.5rem);
  font-weight: 800;
  letter-spacing: -0.04em;
  line-height: 1.05;
  margin-bottom: 0.375rem;
}

.title-gradient {
  background: linear-gradient(135deg, var(--color-text) 0%, var(--color-text) 40%, #22c55e 100%);
  -webkit-background-clip: text;
  -webkit-text-fill-color: transparent;
  background-clip: text;
}

.header-subtitle {
  font-size: 1rem;
  color: var(--color-text-muted);
  font-weight: 400;
}

.legend {
  position: relative;
  z-index: 1;
  display: flex;
  gap: 1.5rem;
  margin-bottom: 1.5rem;
  animation: fadeSlideIn 0.6s ease-out 0.1s both;
}

.legend-item {
  display: flex;
  align-items: center;
  gap: 0.4rem;
  font-size: 0.8125rem;
  font-weight: 500;
  color: var(--color-text-secondary);
}

.legend-dot {
  width: 24px;
  height: 24px;
  border-radius: 6px;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  font-weight: 700;
  font-size: 0.75rem;
  color: white;
}

.dot-1 { background: #ef4444; }
.dot-2 { background: #f59e0b; }
.dot-3 { background: #22c55e; }

/* Toolbar: il filtro gruppi a sinistra, i due pulsanti di export a destra. Stessi stili dei
   pulsanti di Tornei/Convocazioni (.btn-esporta): la stessa azione deve sembrare la stessa azione */
.toolbar {
  position: relative;
  z-index: 1;
  display: flex;
  align-items: center;
  gap: 0.5rem;
  flex-wrap: wrap;
  margin-bottom: 1rem;
  animation: fadeSlideIn 0.6s ease-out 0.15s both;
}

.toolbar-spacer { flex: 1 1 auto; }

.filtro-gruppi {
  display: flex;
  align-items: center;
  gap: 0.5rem;
}

.filtro-label {
  font-size: 0.75rem;
  font-weight: 600;
  text-transform: uppercase;
  letter-spacing: 0.04em;
  color: var(--color-text-muted);
}

.filtro-select {
  padding: 0.375rem 0.625rem;
  border: 1px solid var(--color-border);
  border-radius: 8px;
  background: var(--color-surface);
  color: var(--color-text);
  font-size: 0.8125rem;
  font-family: inherit;
  cursor: pointer;
}

.filtro-select:focus {
  outline: none;
  border-color: var(--color-primary);
}

.btn-esporta {
  display: inline-flex; align-items: center; gap: 0.3125rem;
  padding: 0.3125rem 0.625rem; border-radius: var(--radius-md, 8px);
  border: 1px solid var(--color-border-strong); background: var(--color-surface);
  color: var(--color-text-secondary); font-size: 0.75rem; font-weight: 600; cursor: pointer;
}
.btn-esporta:hover:not(:disabled) { border-color: var(--color-primary); color: var(--color-primary); background: var(--color-primary-soft); }
.btn-esporta:disabled { opacity: 0.5; cursor: not-allowed; }
/* La JPEG e' l'immagine dello stesso PDF: bordo tratteggiato come le altre pagine, per dire
   "stesso documento, altra consegna" */
.btn-esporta.secondario { border-style: dashed; }

.loading-wrap {
  position: relative;
  z-index: 1;
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 1rem;
  padding: 4rem;
  color: var(--color-text-muted);
  font-size: 0.875rem;
}

.spinner {
  width: 32px;
  height: 32px;
  border: 3px solid var(--color-border);
  border-top-color: var(--color-primary);
  border-radius: 50%;
  animation: spin 0.6s linear infinite;
}

@keyframes spin {
  to { transform: rotate(360deg); }
}

.table-container {
  position: relative;
  z-index: 1;
  /* Scroll orizzontale (12 colonne) E verticale: la testa e la colonna Giocatore restano fisse,
     scorre solo il corpo. Il tetto lascia spazio a header + legend + toolbar */
  overflow: auto;
  max-height: calc(100vh - 330px);
  background: var(--color-surface);
  backdrop-filter: blur(10px);
  border: 1px solid var(--color-border);
  border-radius: 20px;
  animation: fadeSlideIn 0.6s ease-out 0.2s both;
}

.val-table {
  width: 100%;
  /* separate, non collapse: i bordi delle celle sticky (th-player/td-player) con collapse vengono
     persi durante lo scroll e la colonna fissa sembra senza fondo */
  border-collapse: separate;
  border-spacing: 0;
  min-width: 1100px;
}

.val-table th {
  padding: 0.75rem 0.5rem;
  font-size: 0.625rem;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.04em;
  color: var(--color-text-muted);
  border-bottom: 1px solid var(--color-border);
  background: var(--color-surface);
  text-align: center;
  white-space: nowrap;
  position: sticky;
  top: 0;
  z-index: 1;
}

.val-table th.th-player {
  text-align: left;
  padding-left: 1rem;
  min-width: 160px;
  /* Colonna fissa a sinistra: sticky su ENTRAMBI gli assi (top ereditato dalla regola th),
     z-index sopra le celle skill e background opaco, o il corpo scorre sotto. La specificita'
     conta: .val-table th (0,1,1) batte .th-player (0,1,0) e il suo z-index verrebbe ignorato */
  position: sticky;
  left: 0;
  z-index: 3;
  border-right: 1px solid var(--color-border);
}

.th-skill {
  min-width: 100px;
}

.th-note {
  min-width: 140px;
}

.val-table td {
  padding: 0.5rem;
  border-bottom: 1px solid var(--color-border);
  text-align: center;
  vertical-align: middle;
}

.val-table td.td-player {
  text-align: left;
  padding-left: 1rem;
  position: sticky;
  left: 0;
  z-index: 2;
  background: var(--color-surface);
  border-right: 1px solid var(--color-border);
}

/* L'hover della riga deve arrivare anche sulla cella fissa: con background proprio opaco,
   altrimenti resta bianca mentre il resto della riga si colora */
.val-table tbody tr:hover .td-player {
  background: var(--color-slate-soft);
}

.player-cognome {
  font-weight: 700;
  color: var(--color-text);
  font-size: 0.875rem;
}

.player-nome {
  font-weight: 400;
  color: var(--color-text-secondary);
  font-size: 0.8rem;
  margin-left: 0.25rem;
}

.rating-group {
  display: flex;
  gap: 3px;
  justify-content: center;
}

.rating-btn {
  width: 28px;
  height: 28px;
  border: 1px solid var(--color-border);
  border-radius: 6px;
  background: transparent;
  color: var(--color-text-muted);
  font-size: 0.75rem;
  font-weight: 600;
  cursor: pointer;
  transition: all 0.15s;
  font-family: inherit;
  padding: 0;
}

.rating-btn:hover {
  border-color: var(--color-border-strong);
  color: var(--color-text);
}

.rating-btn.active {
  border-color: transparent;
  color: white;
  transform: scale(1.05);
}

.rating-btn.level-1.active {
  background: #ef4444;
  box-shadow: 0 2px 8px rgba(239, 68, 68, 0.4);
}

.rating-btn.level-2.active {
  background: #f59e0b;
  box-shadow: 0 2px 8px rgba(245, 158, 11, 0.4);
}

.rating-btn.level-3.active {
  background: #22c55e;
  box-shadow: 0 2px 8px rgba(34, 197, 94, 0.4);
}

.note-input {
  width: 100%;
  padding: 0.375rem 0.5rem;
  border: 1px solid transparent;
  border-radius: 6px;
  background: transparent;
  color: var(--color-text);
  font-size: 0.8rem;
  font-family: inherit;
  transition: all 0.15s;
  text-align: center;
}

.note-input:focus {
  outline: none;
  border-color: var(--color-border);
  background: var(--color-surface);
}

.note-input::placeholder {
  color: var(--color-text-muted);
  opacity: 0.4;
}

.row-empty:hover {
  background: var(--color-slate-soft);
}

.val-table tbody tr:hover {
  background: var(--color-slate-soft);
}

.empty-state {
  position: relative;
  z-index: 1;
  text-align: center;
  padding: 4rem;
  color: var(--color-text-muted);
  font-size: 0.875rem;
}

@keyframes fadeSlideIn {
  from { opacity: 0; transform: translateY(16px); }
  to { opacity: 1; transform: translateY(0); }
}

@media (max-width: 768px) {
  .valutazioni-page {
    padding: 1.5rem 1rem 3rem;
  }
  .legend {
    flex-wrap: wrap;
    gap: 0.75rem;
  }
  /* Su mobile la header e' piu' compatta: il container puo' avere piu' altezza */
  .table-container {
    max-height: calc(100vh - 280px);
  }
}
</style>
