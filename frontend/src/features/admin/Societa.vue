<template>
  <div class="admin">
    <header class="page-header">
      <div class="header-content">
        <button class="btn-back" @click="goBack" title="Torna indietro">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
            <line x1="19" y1="12" x2="5" y2="12"/>
            <polyline points="12 19 5 12 12 5"/>
          </svg>
        </button>
        <div>
          <h1>{{ isSuperAdmin ? 'Gestione Società' : 'Modifica la tua Società' }}</h1>
          <p class="page-subtitle">{{ isSuperAdmin ? 'Crea e gestisci le società sportive' : 'Modifica logo e colori della tua società' }}</p>
        </div>
      </div>
    </header>

    <div class="card card-create">
      <div class="card-header">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
          <path d="M3 9l9-7 9 7v11a2 2 0 01-2 2H5a2 2 0 01-2-2z"/>
          <polyline points="9 22 9 12 15 12 15 22"/>
        </svg>
        <h3>{{ editing ? 'Modifica società' : 'Crea nuova società' }}</h3>
      </div>
      <div class="form-grid">
        <div class="input-group">
          <label>Nome Società *</label>
          <input v-model="nuovo.nome" placeholder="Es. RedTigers 1957" />
        </div>
        <div class="input-group">
          <label>Nome Breve / Sigla</label>
          <input v-model="nuovo.nome_breve" placeholder="Es. RedTigers 1957" />
        </div>
        <div class="input-group">
          <label>Colore Primario</label>
          <div class="color-input">
            <input type="color" v-model="nuovo.colore_primario" />
            <input v-model="nuovo.colore_primario" placeholder="#dc2626" />
          </div>
        </div>
        <div class="input-group">
          <label>Colore Secondario</label>
          <div class="color-input">
            <input type="color" v-model="nuovo.colore_secondario" />
            <input v-model="nuovo.colore_secondario" placeholder="#1f2937" />
          </div>
        </div>
      </div>
      
      <!-- Logo upload -->
      <div class="logo-upload-section">
        <div class="logo-upload-group">
          <label>Logo</label>
          <div class="logo-preview" v-if="nuovo.logo || logoPreview">
            <img v-if="logoPreview" :src="logoPreview" alt="Logo" />
            <img v-else-if="nuovo.logo" :src="getUploadUrl(nuovo.logo)" alt="Logo" />
          </div>
          <input type="file" @change="handleLogoUpload" accept="image/*" />
          <button v-if="nuovo.logo" type="button" class="btn-remove" @click="rimuoviLogo">Rimuovi logo</button>
        </div>
        
        <div class="logo-upload-group">
          <label>Logo Sponsor</label>
          <div class="logo-preview" v-if="nuovo.logosponsor || logosponsorPreview">
            <img v-if="logosponsorPreview" :src="logosponsorPreview" alt="Logo Sponsor" />
            <img v-else-if="nuovo.logosponsor" :src="getUploadUrl(nuovo.logosponsor)" alt="Logo Sponsor" />
          </div>
          <input type="file" @change="handleLogosponsorUpload" accept="image/*" />
          <button v-if="nuovo.logosponsor" type="button" class="btn-remove" @click="rimuoviLogosponsor">Rimuovi logo sponsor</button>
        </div>
      </div>
      
      <div class="form-actions">
        <button class="btn-secondary" @click="isSuperAdmin ? resetForm() : router.push('/')" v-if="editing">Annulla</button>
        <button class="btn-primary" @click="salva" :disabled="!isSuperAdmin && !editing">
          {{ editing ? 'Salva modifiche' : 'Crea società' }}
        </button>
      </div>
    </div>

    <div class="card" v-if="isSuperAdmin">
      <div class="card-header">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
          <path d="M3 9l9-7 9 7v11a2 2 0 01-2 2H5a2 2 0 01-2-2z"/>
          <polyline points="9 22 9 12 15 12 15 22"/>
        </svg>
        <h3>Società esistenti</h3>
      </div>
        <div class="table-scroll">
        <table class="data-table">
        <thead>
          <tr>
            <th>Logo</th>
            <th>Nome</th>
            <th>Colore</th>
            <th>Azioni</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="s in societa" :key="s.id">
            <td>
              <div class="logo-badge" :style="{ background: s.colore_primario }">
                <img v-if="s.logo" :src="getUploadUrl(s.logo)" :alt="s.nome" />
                <span v-else>{{ s.nome?.charAt(0) || 'S' }}</span>
              </div>
            </td>
            <td>{{ s.nome }}</td>
            <td>
              <div class="color-badge" :style="{ background: s.colore_primario }"></div>
            </td>
            <td>
              <div class="action-btns">
                <button class="btn-icon" @click="modifica(s)" title="Modifica">
                  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                    <path d="M11 4H4a2 2 0 00-2 2v14a2 2 0 002 2h14a2 2 0 002-2v-7"/>
                    <path d="M18.5 2.5a2.121 2.121 0 013 3L12 15l-4 1 1-4 9.5-9.5z"/>
                  </svg>
                </button>
                <button class="btn-icon btn-danger" @click="elimina(s.id)" title="Elimina">
                  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                    <polyline points="3 6 5 6 21 6"/>
                    <path d="M19 6v14a2 2 0 01-2 2H7a2 2 0 01-2-2V6m3 0V4a2 2 0 012-2h4a2 2 0 012 2v2"/>
                  </svg>
                </button>
              </div>
            </td>
          </tr>
        </tbody>
      </table>
        </div>
    </div>
  </div>
</template>

<script setup>
import { ref, onMounted, computed } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { getSocieta, createSocieta, updateSocieta, deleteSocieta, uploadSocietaFile, getMe, getUploadUrl } from '../../api/index.js'
import { useStore } from '../../store.js'
import { toast } from '../../composables/useToast.js'
import { conferma } from '../../composables/useConfirm.js'
import { msgErrore } from '../../core/utils/errori.js'

const { setSocietaAttiva, societaAttiva } = useStore()

const route = useRoute()
const router = useRouter()

const isSuperAdmin = ref(false)

function goBack() {
  if (isSuperAdmin.value) {
    router.push('/admin')
  } else {
    router.push('/')
  }
}

const societa = ref([])
const editing = ref(null)
const logoFile = ref(null)
const logosponsorFile = ref(null)
const logoPreview = ref(null)
const logosponsorPreview = ref(null)
const nuovo = ref({
  nome: '',
  nome_breve: '',
  logo: '',
  logosponsor: '',
  colore_primario: '#dc2626',
  colore_secondario: '#1f2937'
})

function handleLogoUpload(event) {
  const file = event.target.files[0]
  if (file) {
    if (logoPreview.value) URL.revokeObjectURL(logoPreview.value)
    logoFile.value = file
    logoPreview.value = URL.createObjectURL(file)
  }
}

function handleLogosponsorUpload(event) {
  const file = event.target.files[0]
  if (file) {
    if (logosponsorPreview.value) URL.revokeObjectURL(logosponsorPreview.value)
    logosponsorFile.value = file
    logosponsorPreview.value = URL.createObjectURL(file)
  }
}

function rimuoviLogo() {
  if (logoPreview.value) URL.revokeObjectURL(logoPreview.value)
  logoFile.value = null
  logoPreview.value = null
  nuovo.value.logo = ''
}

function rimuoviLogosponsor() {
  if (logosponsorPreview.value) URL.revokeObjectURL(logosponsorPreview.value)
  logosponsorFile.value = null
  logosponsorPreview.value = null
  nuovo.value.logosponsor = ''
}

async function load() {
  const res = await getSocieta()
  societa.value = res.data
}

function resetForm() {
  editing.value = null
  if (logoPreview.value) URL.revokeObjectURL(logoPreview.value)
  if (logosponsorPreview.value) URL.revokeObjectURL(logosponsorPreview.value)
  logoFile.value = null
  logosponsorFile.value = null
  logoPreview.value = null
  logosponsorPreview.value = null
  nuovo.value = {
    nome: '',
    nome_breve: '',
    logo: '',
    logosponsor: '',
    colore_primario: '#dc2626',
    colore_secondario: '#1f2937'
  }
}

function modifica(s) {
  editing.value = s.id
  nuovo.value = { ...s }
}

async function salva() {
  if (!isSuperAdmin.value && !editing.value) return
  if (!nuovo.value.nome) {
    toast.warning('Inserisci il nome della società')
    return
  }
  
  try {
    // Upload logo if changed
    if (logoFile.value) {
      const uploadRes = await uploadSocietaFile('logo', logoFile.value)
      nuovo.value.logo = uploadRes.data.filename
    }
    
    // Upload logosponsor if changed
    if (logosponsorFile.value) {
      const uploadRes = await uploadSocietaFile('logosponsor', logosponsorFile.value)
      nuovo.value.logosponsor = uploadRes.data.filename
    }
    
    if (editing.value) {
      await updateSocieta(editing.value, nuovo.value)
    } else {
      await createSocieta(nuovo.value)
    }
    
    // Aggiorna i colori della società anche nel store
    if (!isSuperAdmin.value) {
      setSocietaAttiva(nuovo.value)
      router.push('/')
      return
    }
    
    await load()
    resetForm()
  } catch (e) {
    toast.error(msgErrore(e, 'Errore durante il salvataggio della società'))
  }
}

async function elimina(id) {
  if (!(await conferma({ titolo: 'Eliminare società', messaggio: 'Tutti i dati associati verranno eliminati!', confermaLabel: 'Elimina', pericoloso: true }))) return
  try {
    await deleteSocieta(id)
  } catch (e) {
    console.error('Errore eliminazione società:', e)
    toast.error(msgErrore(e, "Errore durante l'eliminazione della società"))
    return
  }
  await load()
}

onMounted(async () => {
  await load()
  try {
    const meRes = await getMe()
    const me = meRes.data
    isSuperAdmin.value = !!me.is_super_admin || me.ruolo === 'super_admin'

    if (!me.is_admin && !isSuperAdmin.value) {
      router.push('/')
      return
    }

    if (isSuperAdmin.value) {
      if (route.query.id) {
        const s = societa.value.find(s => s.id === parseInt(route.query.id))
        if (s) modifica(s)
      }
    } else {
      const own = societa.value.find(s => s.id === me.societa_id)
      if (own) modifica(own)
      else router.push('/')
    }
  } catch {
    router.push('/login')
  }
})
</script>

<style scoped>
.admin {
  padding: 2rem;
  max-width: 1200px;
  margin: 0 auto;
}

.page-header {
  margin-bottom: 2rem;
}

.header-content {
  display: flex;
  align-items: center;
  gap: 1rem;
}

.btn-back {
  width: 40px;
  height: 40px;
  display: flex;
  align-items: center;
  justify-content: center;
  background: var(--color-surface-elevated);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-md);
  cursor: pointer;
  transition: all var(--transition-fast);
  flex-shrink: 0;
}

.btn-back:hover {
  background: var(--color-primary);
  border-color: var(--color-primary);
}

.btn-back svg {
  width: 20px;
  height: 20px;
  color: var(--color-text);
}

.btn-back:hover svg {
  color: white;
}

.page-header h1 {
  font-size: 1.75rem;
  font-weight: 700;
  color: var(--color-text);
  margin-bottom: 0.5rem;
}

.page-subtitle {
  color: var(--color-text-muted);
  font-size: 0.9375rem;
}

.card {
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-lg);
  padding: 1.5rem;
  margin-bottom: 1.5rem;
}

.card-header {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  margin-bottom: 1.5rem;
  padding-bottom: 1rem;
  border-bottom: 1px solid var(--color-border);
}

.card-header svg {
  width: 24px;
  height: 24px;
  color: var(--color-primary);
}

.card-header h3 {
  font-size: 1.125rem;
  font-weight: 600;
  color: var(--color-text);
}

.form-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(200px, 1fr));
  gap: 1rem;
  margin-bottom: 1.5rem;
}

.input-group {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}

.input-group label {
  font-size: 0.875rem;
  font-weight: 500;
  color: var(--color-text-secondary);
}

.input-group input, .input-group select {
  padding: 0.75rem 1rem;
  background: var(--color-surface);
  border: 2px solid var(--color-border);
  border-radius: var(--radius-md);
  color: var(--color-text);
  font-size: 0.9375rem;
}

.input-group input:focus {
  outline: none;
  border-color: var(--color-primary);
}

.color-input {
  display: flex;
  gap: 0.5rem;
}

.color-input input[type="color"] {
  width: 50px;
  padding: 0.25rem;
  cursor: pointer;
}

.logo-upload-section {
  display: flex;
  gap: 2rem;
  margin-bottom: 1.5rem;
  padding: 1rem;
  background: var(--color-slate-soft);
  border-radius: var(--radius-md);
}

.logo-upload-group {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  flex: 1;
}

.logo-upload-group label {
  font-size: 0.875rem;
  font-weight: 500;
  color: var(--color-text-secondary);
}

.logo-upload-group input[type="file"] {
  padding: 0.5rem;
  background: var(--color-surface);
  border: 2px solid var(--color-border);
  border-radius: var(--radius-md);
  color: var(--color-text-secondary);
  font-size: 0.875rem;
}

.logo-preview {
  width: 80px;
  height: 80px;
  border-radius: 50%;
  overflow: hidden;
  background: #fff;
  border: 2px solid var(--color-border);
}

.logo-preview img {
  width: 100%;
  height: 100%;
  object-fit: contain;
}

.btn-remove {
  padding: 0.375rem 0.75rem;
  background: transparent;
  border: 1px solid var(--color-primary);
  border-radius: var(--radius-md);
  color: var(--color-primary);
  font-size: 0.75rem;
  cursor: pointer;
  transition: all 0.2s;
}

.btn-remove:hover {
  background: var(--color-primary);
  color: white;
}

.form-actions {
  display: flex;
  gap: 1rem;
  justify-content: flex-end;
}

.btn-primary {
  padding: 0.75rem 1.5rem;
  background: var(--color-primary);
  border: none;
  border-radius: var(--radius-md);
  color: white;
  font-weight: 600;
  cursor: pointer;
}

.btn-secondary {
  padding: 0.75rem 1.5rem;
  background: var(--color-slate-soft);
  border: none;
  border-radius: var(--radius-md);
  color: var(--color-text);
  font-weight: 600;
  cursor: pointer;
}

.data-table {
  width: 100%;
  border-collapse: collapse;
  min-width: 400px;
}

.table-scroll {
  overflow-x: auto;
  -webkit-overflow-scrolling: touch;
}

.data-table th, .data-table td {
  padding: 1rem;
  text-align: left;
  border-bottom: 1px solid var(--color-border);
}

.data-table th {
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--color-text-muted);
  text-transform: uppercase;
}

.data-table td {
  color: var(--color-text);
  font-size: 0.9375rem;
}

.color-badge {
  width: 30px;
  height: 30px;
  border-radius: 50%;
  border: 2px solid var(--color-border);
}

.logo-badge {
  width: 40px;
  height: 40px;
  border-radius: 50%;
  border: 2px solid var(--color-border);
  display: flex;
  align-items: center;
  justify-content: center;
  overflow: hidden;
}

.logo-badge img {
  width: 100%;
  height: 100%;
  object-fit: contain;
}

.logo-badge span {
  font-weight: 700;
  color: white;
  font-size: 1rem;
}

.action-btns {
  display: flex;
  gap: 0.5rem;
}

.btn-icon {
  width: 36px;
  height: 36px;
  display: flex;
  align-items: center;
  justify-content: center;
  background: var(--color-slate-soft);
  border: none;
  border-radius: var(--radius-md);
  color: var(--color-text);
  cursor: pointer;
  transition: all 0.2s;
}

.btn-icon:hover {
  background: var(--color-border);
}

.btn-icon.btn-danger:hover {
  background: var(--color-primary);
}

.btn-icon svg {
  width: 18px;
  height: 18px;
}
</style>
