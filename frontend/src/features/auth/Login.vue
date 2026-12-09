<template>
  <div class="login-wrapper">
    <div class="login-bg"></div>
    <div class="login-card" :class="{ 'login-card--selection': showSocietaSelection }">
        <!-- Selezione Società (per super_admin) -->
        <div v-if="showSocietaSelection" class="soc-selection">
          <header class="soc-header">
            <span class="soc-eyebrow">SUPER ADMIN · PORTALE SOCIETÀ</span>
            <h1 class="soc-title">The Home of <span>Football</span></h1>
            <p class="soc-sub">Seleziona la società a cui accedere</p>
          </header>

          <!-- Società selezionata -->
          <div v-if="societaSelezionata" class="soc-preview">
            <img v-if="societaSelezionataObj?.logo" :src="getUploadUrl('/uploads/' + societaSelezionataObj.logo)" :alt="societaSelezionataObj.nome" class="soc-preview-logo" />
            <div v-else class="soc-preview-logo" :style="{ background: societaSelezionataObj?.colore_primario }">
              {{ societaSelezionataObj?.nome?.charAt(0) || 'S' }}
            </div>
            <div class="soc-preview-info">
              <h3>{{ societaSelezionataObj?.nome }}</h3>
              <p>{{ societaSelezionataObj?.nome_breve }}</p>
            </div>
            <span class="soc-preview-check">✓</span>
          </div>

          <div class="soc-grid">
            <div
              v-for="s in societaOptions"
              :key="s.id"
              :class="['soc-card', { selected: societaSelezionata === s.id }]"
              @click="societaSelezionata = s.id"
            >
              <div class="soc-logo" :style="{ background: s.colore_primario }">
                <img v-if="s.logo" :src="getUploadUrl('/uploads/' + s.logo)" :alt="s.nome" />
                <span v-else>{{ s.nome?.charAt(0) || 'S' }}</span>
              </div>
              <div class="soc-card-info">
                <h3>{{ s.nome }}</h3>
              </div>
              <span class="soc-arrow">→</span>
              <button type="button" v-if="isSuperAdmin" class="soc-edit" @click.stop="modificaSocieta(s)" title="Modifica">
                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                  <path d="M11 4H4a2 2 0 00-2 2v14a2 2 0 002 2h14a2 2 0 002-2v-7"/>
                  <path d="M18.5 2.5a2.121 2.121 0 013 3L12 15l-4 1 1-4 9.5-9.5z"/>
                </svg>
              </button>
            </div>
          </div>

          <button type="button" class="soc-continue" :disabled="!societaSelezionata" @click="confermaSocieta">
            Continua
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
              <line x1="5" y1="12" x2="19" y2="12"/>
              <polyline points="12 5 19 12 12 19"/>
            </svg>
          </button>

          <div v-if="isSuperAdmin" class="soc-actions">
            <button type="button" class="soc-action" @click="showCreateSocieta = true">
              <span class="soc-action-icon">＋</span>
              <span>Crea nuova società</span>
            </button>
            <button type="button" class="soc-action" @click="vaiGestioneSocieta">
              <span class="soc-action-icon">⚙</span>
              <span>Gestione Società</span>
            </button>
            <button type="button" class="soc-action" @click="vaiGestioneUtenti">
              <span class="soc-action-icon">✥</span>
              <span>Gestione Utenti</span>
            </button>
          </div>
        
        <!-- Modal creazione/modifica società -->
        <div v-if="showCreateSocieta" class="create-modal">
          <div class="create-modal-content">
            <h3>{{ isEditingSocieta ? 'Modifica società' : 'Crea nuova società' }}</h3>
            
            <div class="form-section">
              <h4>Dati Società</h4>
              <div class="form-group">
                <label>Nome Società *</label>
                <input v-model="newSocieta.nome" placeholder="Es. Nuova Società" />
              </div>
              <div class="form-group">
                <label>Colore Primario</label>
                <input type="color" v-model="newSocieta.colore_primario" />
              </div>
              <div class="form-group">
                <label>Colore Secondario</label>
                <input type="color" v-model="newSocieta.colore_secondario" />
              </div>
              <div class="form-group">
                <label>Logo</label>
                <input type="file" @change="handleLogoUpload" accept="image/*" />
              </div>
              <div class="form-group">
                <label>Logo Sponsor</label>
                <input type="file" @change="handleLogosponsorUpload" accept="image/*" />
              </div>
            </div>
            
            <div class="form-section" v-if="!isEditingSocieta">
              <h4>Invita Amministratore</h4>
              <div class="form-group">
                <label>Email Amministratore *</label>
                <input v-model="newAdmin.email" type="email" placeholder="email@esempio.com" />
              </div>
              <p style="color: #888; font-size: 0.8rem; margin-top: 0.5rem;">
                Verrà inviato un link di invito via email per accedere con Google.
              </p>
            </div>
            
            <div class="form-section" v-if="!isEditingSocieta">
              <h4>Stagione</h4>
              <div class="form-group">
                <label>Stagione *</label>
                <select v-model="newStagione">
                  <option :value="currentYear">{{ currentYear }}/{{ currentYear + 1 }}</option>
                  <option :value="currentYear - 1">{{ currentYear - 1 }}/{{ currentYear }}</option>
                  <option :value="currentYear + 1">{{ currentYear + 1 }}/{{ currentYear + 2 }}</option>
                </select>
              </div>
            </div>
            
            <div class="modal-actions">
              <button type="button" class="btn-secondary" @click="closeSocietaModal">Annulla</button>
              <button type="button" class="btn-primary" @click="creaSocieta">{{ isEditingSocieta ? 'Salva' : 'Crea' }}</button>
            </div>
          </div>
        </div>
      </div>
      
      <!-- Login Form -->
      <div v-else>
        <div class="login-header">
          <h1>The Home of <span class="home-text">Football</span></h1>
          <p class="subtitle">Accedi al tuo account</p>
        </div>

        <div v-if="route.query.session_expired === '1'" class="session-expired-notice">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="18" height="18">
            <circle cx="12" cy="12" r="10"/>
            <polyline points="12 6 12 12 16 14"/>
          </svg>
          <span>Sessione scaduta per inattività (30 minuti). Effettua nuovamente l'accesso.</span>
        </div>
        
        <!-- Accesso primario: Google. Le credenziali restano per admin e urgenze, richiamabili
             con un click (v-show e non v-if: i gestori di password riempiono i campi anche da
             nascosti, e il fallback DOM del login continua a leggere gli stessi id). -->
        <div class="invito-section invito-section--primario">
          <div v-if="invitoInfo" class="invito-info">
            <p>Invito per <strong>{{ invitoInfo.email }}</strong></p>
            <p>Società: <strong>{{ invitoInfo.societa_nome }}</strong> · Ruolo: <strong>{{ invitoInfo.ruolo }}</strong></p>
            <p v-if="invitoInfo.categoria_nome">Categoria: <strong>{{ invitoInfo.categoria_nome }}</strong></p>
          </div>
          <button @click="loginGoogle" class="btn-google">
            <svg viewBox="0 0 24 24" width="20" height="20">
              <path fill="#4285F4" d="M22.56 12.25c0-.78-.07-1.53-.2-2.25H12v4.26h5.92a5.06 5.06 0 01-2.2 3.32v2.77h3.57c2.08-1.92 3.28-4.74 3.28-8.1z"/>
              <path fill="#34A853" d="M12 23c2.97 0 5.46-.98 7.28-2.66l-3.57-2.77c-.98.66-2.23 1.06-3.71 1.06-2.86 0-5.29-1.93-6.16-4.53H2.18v2.84C3.99 20.53 7.7 23 12 23z"/>
              <path fill="#FBBC05" d="M5.84 14.09c-.22-.66-.35-1.36-.35-2.09s.13-1.43.35-2.09V7.07H2.18C1.43 8.55 1 10.22 1 12s.43 3.45 1.18 4.93l2.85-2.22.81-.62z"/>
              <path fill="#EA4335" d="M12 5.38c1.62 0 3.06.56 4.21 1.64l3.15-3.15C17.45 2.09 14.97 1 12 1 7.7 1 3.99 3.47 2.18 7.07l3.66 2.84c.87-2.6 3.3-4.53 6.16-4.53z"/>
            </svg>
            {{ invitoInfo ? 'Accedi con Google per completare l\'invito' : 'Accedi con Google' }}
          </button>
          <p v-if="invitoErrore" class="errore">{{ invitoErrore }}</p>
        </div>

        <template v-if="!invitoInfo">
          <div class="login-divider"><span>oppure</span></div>
          <button type="button" class="btn-credenziali" :aria-expanded="mostraCredenziali" @click="mostraCredenziali = !mostraCredenziali">
            <span>Accedi con username e password</span>
            <svg class="chevron" :class="{ aperto: mostraCredenziali }" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
              <polyline points="6 9 12 15 18 9"/>
            </svg>
          </button>
          <p class="credenziali-nota">Per amministratori e accessi di emergenza</p>

        <form v-show="mostraCredenziali" @submit.prevent="doLogin" class="login-form">
        <div class="form-group">
          <label for="username">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
              <circle cx="12" cy="8" r="4"/>
              <path d="M4 20c0-4 4-6 8-6s8 2 8 6"/>
            </svg>
            Username
          </label>
          <input 
            id="username"
            v-model="username" 
            type="text" 
            placeholder="Inserisci il tuo username"
            autocomplete="username"
            autocapitalize="none"
            autocorrect="off"
            spellcheck="false"
            required
          />
        </div>
        
        <div class="form-group">
          <label for="password">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
              <rect x="3" y="11" width="18" height="11" rx="2" ry="2"/>
              <path d="M7 11V7a5 5 0 0110 0v4"/>
            </svg>
            Password
          </label>
          <div class="input-wrapper">
            <input 
              id="password"
              v-model="password" 
              :type="showPassword ? 'text' : 'password'" 
              placeholder="Inserisci la password"
              autocomplete="current-password"
              required
            />
            <button type="button" class="toggle-password" @click="showPassword = !showPassword">
              <svg v-if="!showPassword" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                <path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z"/>
                <circle cx="12" cy="12" r="3"/>
              </svg>
              <svg v-else viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                <path d="M17.94 17.94A10.07 10.07 0 0112 20c-7 0-11-8-11-8a18.45 18.45 0 015.06-5.94M9.9 4.24A9.12 9.12 0 0112 4c7 0 11 8 11 8a18.5 18.5 0 01-2.16 3.19m-6.72-1.07a3 3 0 11-4.24-4.24"/>
                <line x1="1" y1="1" x2="23" y2="23"/>
              </svg>
            </button>
          </div>
        </div>
        
        <p v-if="errore" class="errore">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
            <circle cx="12" cy="12" r="10"/>
            <line x1="12" y1="8" x2="12" y2="12"/>
            <line x1="12" y1="16" x2="12.01" y2="16"/>
          </svg>
          {{ errore }}
        </p>
        
        <button type="submit" class="btn-login" :disabled="loading">
          <span v-if="loading" class="spinner"></span>
          <template v-else>
            Accedi
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
              <line x1="5" y1="12" x2="19" y2="12"/>
              <polyline points="12 5 19 12 12 19"/>
            </svg>
          </template>
        </button>
      </form>
        </template>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, computed, onMounted } from 'vue'
import { useRouter, useRoute } from 'vue-router'
import { login, getMe, getSocieta, getSocietaById, createSocieta, updateSocieta, uploadSocietaFile, createUtente, createCategoria, getCategorie, verificaInvito, googleAuthorize, creaInvito, api, getUploadUrl } from '../../api/index.js'
import { useStore } from '../../store.js'
import { resetActivity } from '../../composables/useInactivity.js'
import { toast } from '../../composables/useToast.js'
import { msgErrore } from '../../core/utils/errori.js'

const username = ref('')
const password = ref('')
const errore = ref('')
const loading = ref(false)
const showPassword = ref(false)
// Le credenziali sono l'accesso secondario: chiuse di default, si aprono da sole quando
// la sessione e' scaduta per inattivita' (chi rientra vuole riloggarsi, non cercare il toggle).
const mostraCredenziali = ref(false)
const showSocietaSelection = ref(false)
const societaOptions = ref([])
const societaSelezionata = ref(null)
const societaSelezionataObj = computed(() => societaOptions.value.find(s => s.id === societaSelezionata.value))
const isSuperAdmin = computed(() => utenteAttivo.value?.is_super_admin || utenteAttivo.value?.ruolo === 'super_admin')
const showCreateSocieta = ref(false)
const newSocieta = ref({
  nome: '',
  nome_breve: null,
  colore_primario: '#dc2626',
  colore_secondario: '#1f2937',
  logo: '',
  logosponsor: ''
})
const logoFile = ref(null)
const logosponsorFile = ref(null)
const currentYear = new Date().getFullYear()
const newStagione = ref(new Date().getFullYear())
const societaInModifica = ref(null)
const isEditingSocieta = computed(() => societaInModifica.value !== null)
const newAdmin = ref({
  email: ''
})
const invitoToken = ref(null)
const invitoInfo = ref(null)
const invitoErrore = ref('')

onMounted(async () => {
  // Il rientro dopo scadenza mostra l'avviso (qui sopra) ma NON apre il form delle credenziali:
  // vuole restare chiuso e lo apre chi ne ha bisogno (richiesta del titolare, 09/12/2026). Con
  // Google come via primaria l'apertura automatica non serviva quasi mai, e di default copre
  // l'accesso che invece sta in cima.

  // Check for invitation token in URL
  const params = new URLSearchParams(window.location.search)
  const invToken = params.get('invito')
  if (invToken) {
    clearToken()
    invitoToken.value = invToken
    try {
      const res = await verificaInvito(invToken)
      invitoInfo.value = res.data
    } catch (e) {
      invitoErrore.value = e.response?.data?.detail || 'Invito non valido'
    }
    return
  }

  // Se utente già loggato. Il token in localStorage esiste solo sull'APK: nel browser la
  // sessione sta nel cookie httpOnly, quindi si chiede a /auth/me e si lascia al 401 il
  // compito di dire "non sei loggato" (qui il suo intercettore non reindirizza: siamo
  // gia' su /login). E' anche il percorso con cui una sessione con cookie valido si
  // riprende dopo che i dati del sito sono stati puliti.
  try {
    const me = await getMe()
    setUtenteAttivo(me.data)
    const isSuper = me.data.is_super_admin || me.data.ruolo === 'super_admin'
    if (isSuper) {
      const res = await getSocieta()
      societaOptions.value = res.data
      setListaSocieta(res.data)
      showSocietaSelection.value = true
      setSocietaAttiva(null)
    } else {
      // Reindirizza utente già autenticato
      if (me.data.societa_id && !societaAttiva.value?.id) {
        try {
          const societaRes = await getSocietaById(me.data.societa_id)
          setSocietaAttiva(societaRes.data)
        } catch {}
      }
      const ruolo = me.data.ruolo
      if (ruolo === 'segreteria') return router.push('/segreteria')
      if (ruolo === 'infermeria') return router.push('/infermeria')
      if (ruolo === 'scouting') return router.push('/scouting')
      return router.push('/')
    }
  } catch (e) {
    if (e.response?.status === 401) {
      clearToken()
    } else {
      console.warn('Verifica sessione iniziale:', e)
    }
  }
})

function handleLogoUpload(event) {
  const file = event.target.files[0]
  if (file) {
    logoFile.value = file
    newSocieta.value.logo = file.name
  }
}

function handleLogosponsorUpload(event) {
  const file = event.target.files[0]
  if (file) {
    logosponsorFile.value = file
    newSocieta.value.logosponsor = file.name
  }
}
const router = useRouter()
const route = useRoute()
const { setToken, clearToken, utenteAttivo, setUtenteAttivo, setSocietaAttiva, setListaSocieta, societaAttiva, setCategoria } = useStore()

function loginGoogle() {
  if (invitoToken.value) {
    sessionStorage.setItem('google_invito_token', invitoToken.value)
  }
  googleAuthorize(invitoToken.value)
}

async function doLogin() {
  if (loading.value) return
  loading.value = true
  errore.value = ''
  
  // Legge sia da ref Vue che direttamente dal DOM per gestire Android Autofill
  const userVal = (username.value || document.getElementById('username')?.value || '').trim()
  const passVal = password.value || document.getElementById('password')?.value || ''
  
  if (!userVal || !passVal) {
    errore.value = 'Inserisci username e password.'
    loading.value = false
    return
  }

  username.value = userVal
  password.value = passVal

  try {
    let res
    try {
      res = await login(userVal, passVal)
    } catch (firstErr) {
      // Se errore di rete / cold start su APK, riprova automaticamente una volta prima di fallire
      if (!firstErr.response || firstErr.code === 'ECONNABORTED') {
        await new Promise(r => setTimeout(r, 600))
        res = await login(userVal, passVal)
      } else {
        throw firstErr
      }
    }

    setToken(res.data.access_token)
    
    let meData = null
    try {
      const me = await getMe()
      meData = me.data
      setUtenteAttivo(meData)
    } catch (meErr) {
      console.warn('Errore getMe post login:', meErr)
    }

    const isSuper = meData?.is_super_admin || meData?.ruolo === 'super_admin'
    
    // Se è super_admin (ruolo o flag), mostra selezione società
    if (isSuper) {
      try {
        const resSoc = await getSocieta()
        societaOptions.value = resSoc.data
        setListaSocieta(resSoc.data)
      } catch {}
      showSocietaSelection.value = true
      loading.value = false
      return
    }
    
    // Admin locale: carica la società dell'utente
    if (meData?.societa_id) {
      try {
        const societaRes = await getSocietaById(meData.societa_id)
        setSocietaAttiva(societaRes.data)
      } catch (e) {
        console.warn('Errore caricamento dettagli società:', e)
        setSocietaAttiva({ id: meData.societa_id })
      }
    }

    // Redirect diretto per ruoli specifici
    const ruolo = meData?.ruolo
    if (ruolo === 'segreteria') {
      return router.push('/segreteria')
    }
    if (ruolo === 'infermeria') {
      return router.push('/infermeria')
    }
    if (ruolo === 'scouting') {
      return router.push('/scouting')
    }

    // Mister e Dirigente: imposta la categoria assegnata e va in Panoramica
    if (ruolo === 'mister' || ruolo === 'dirigente') {
      try {
        const catRes = await getCategorie(societaAttiva.value?.id)
        const cats = catRes.data || []
        if (cats.length) {
          setCategoria(cats[0])
        }
      } catch {}
      return router.push('/')
    }

    router.push('/')
  } catch (err) {
    if (err.response?.data?.detail) {
      errore.value = err.response.data.detail
    } else if (err.message && !err.response) {
      errore.value = `Errore di connessione: ${err.message}`
    } else {
      errore.value = 'Credenziali non valide. Riprova.'
    }
  } finally {
    loading.value = false
  }
}

async function confermaSocieta() {
  if (!societaSelezionata.value) {
    errore.value = 'Seleziona una società'
    return
  }
  const societa = societaOptions.value.find(s => s.id === societaSelezionata.value)
  setSocietaAttiva(societa)

  // Redirect diretto per ruoli specifici
  const ruolo = utenteAttivo.value?.ruolo
  if (ruolo === 'segreteria') {
    return router.push('/segreteria')
  }
  if (ruolo === 'infermeria') {
    return router.push('/infermeria')
  }

  // Mister e Dirigente: imposta la categoria assegnata e va in Panoramica
  if (ruolo === 'mister' || ruolo === 'dirigente') {
    try {
      const catRes = await getCategorie(societaAttiva.value?.id)
      const cats = catRes.data || []
      if (cats.length) {
        setCategoria(cats[0])
      }
      return router.push('/')
    } catch {}
  }

  router.push('/')
}

function vaiGestioneSocieta() {
  router.push('/admin/societa')
}

function vaiGestioneUtenti() {
  router.push('/admin')
}

function modificaSocieta(s) {
  // Popola il form con i dati della società esistente
  newSocieta.value = { 
    nome: s.nome, 
    nome_breve: s.nome_breve, 
    colore_primario: s.colore_primario, 
    colore_secondario: s.colore_secondario, 
    logo: s.logo || '', 
    logosponsor: s.logosponsor || '' 
  }
  newAdmin.value = { email: '' }
  logoFile.value = null
  logosponsorFile.value = null
  societaInModifica.value = s.id
  showCreateSocieta.value = true
}

function closeSocietaModal() {
  showCreateSocieta.value = false
  societaInModifica.value = null
}

async function creaSocieta() {
  if (!newSocieta.value.nome) {
    toast.warning('Inserisci il nome della società')
    return
  }
  try {
    // Upload logo
    if (logoFile.value) {
      const uploadRes = await uploadSocietaFile('logo', logoFile.value)
      newSocieta.value.logo = uploadRes.data.filename
    }
    // Upload logosponsor
    if (logosponsorFile.value) {
      const uploadRes = await uploadSocietaFile('logosponsor', logosponsorFile.value)
      newSocieta.value.logosponsor = uploadRes.data.filename
    }
    
    if (isEditingSocieta.value) {
      // MODIFICA della società esistente
      const res = await updateSocieta(societaInModifica.value, newSocieta.value)
      const aggiornata = res.data
      const idx = societaOptions.value.findIndex(s => s.id === aggiornata.id)
      if (idx !== -1) societaOptions.value[idx] = aggiornata
      setListaSocieta(societaOptions.value)
      showCreateSocieta.value = false
      societaInModifica.value = null
      logoFile.value = null
      logosponsorFile.value = null
      return
    }
    
    if (!newAdmin.value.email) {
      toast.warning('Inserisci l\'email dell\'amministratore')
      return
    }

    // Crea società
    const res = await createSocieta(newSocieta.value)
    const nuova = res.data

    // Invita admin per la società
    await creaInvito({
      email: newAdmin.value.email,
      ruolo: 'admin',
      societa_id: nuova.id
    })

    // Crea la stagione come categoria attiva
    await createCategoria({
      nome: 'Stagione ' + newStagione.value + '/' + (newStagione.value + 1),
      anno: newStagione.value,
      stagione: newStagione.value,
      giorni: null,
      is_portieri: false,
      societa_id: nuova.id
    })

    societaOptions.value.push(nuova)
    societaSelezionata.value = nuova.id
    setListaSocieta(societaOptions.value)
    setSocietaAttiva(nuova)
    showCreateSocieta.value = false
    newSocieta.value = { nome: '', nome_breve: null, colore_primario: '#dc2626', colore_secondario: '#1f2937', logo: '', logosponsor: '' }
    newAdmin.value = { email: '' }
    newStagione.value = currentYear
    logoFile.value = null
    logosponsorFile.value = null
    router.push('/')
  } catch (e) {
    console.error('Errore nella creazione:', e)
    toast.error(msgErrore(e, 'Errore nella creazione della società'))
  }
}
</script>

<style scoped>
.login-wrapper {
  display: flex;
  justify-content: center;
  align-items: center;
  min-height: 100vh;
  background: linear-gradient(180deg, #f7f8fa 0%, #eef1f5 100%);
  padding: 2rem;
  position: relative;
  overflow: hidden;
}

.login-bg {
  position: absolute;
  inset: 0;
  background: radial-gradient(circle at 50% 30%, rgba(220, 38, 38, 0.15) 0%, transparent 50%),
              radial-gradient(circle at 80% 80%, rgba(220, 38, 38, 0.1) 0%, transparent 40%);
  pointer-events: none;
}

.login-card {
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-xl);
  padding: 2.5rem;
  width: 100%;
  max-width: 420px;
  box-shadow: 0 12px 40px rgba(22, 24, 29, 0.08);
  animation: scaleIn 0.4s ease-out, slideUp 0.4s ease-out;
  position: relative;
  z-index: 1;
}

.login-card--selection {
  max-width: 860px;
  padding: 3rem;
  border: 1px solid var(--color-border);
  background:
    radial-gradient(1200px 500px at 15% -10%, rgba(220, 38, 38, 0.05) 0%, transparent 60%),
    radial-gradient(900px 400px at 100% 110%, rgba(59, 130, 246, 0.04) 0%, transparent 55%),
    var(--color-surface);
}

.login-header {
  text-align: center;
  margin-bottom: 2rem;
}

h1 {
  font-size: 1.75rem;
  font-weight: 800;
  color: var(--color-text);
  margin-bottom: 0.25rem;
  letter-spacing: 0.02em;
}

.home-text {
  color: var(--color-primary);
}

.subtitle {
  color: var(--color-text-muted);
  font-size: 0.9375rem;
}

.login-form {
  display: flex;
  flex-direction: column;
  gap: 1.25rem;
}

.form-group {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}

.form-group label {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  font-size: 0.875rem;
  font-weight: 600;
  color: var(--color-text-secondary);
}

.form-group label svg {
  width: 16px;
  height: 16px;
  color: var(--color-text-muted);
}

.form-group input {
  padding: 0.875rem 1rem;
  border: 2px solid var(--color-border);
  border-radius: var(--radius-md);
  font-size: 1rem;
  color: var(--color-text);
  background: var(--color-surface);
  transition: all var(--transition-fast);
}

.form-group input:focus {
  outline: none;
  border-color: var(--color-primary);
  background: var(--color-surface);
  box-shadow: 0 0 0 3px rgba(220, 38, 38, 0.12);
}

.form-group input::placeholder {
  color: #9aa2af;
}

.input-wrapper {
  position: relative;
}

.input-wrapper input {
  width: 100%;
  padding-right: 3rem;
}

.toggle-password {
  position: absolute;
  right: 0.75rem;
  top: 50%;
  transform: translateY(-50%);
  background: none;
  border: none;
  color: var(--color-text-muted);
  padding: 0.25rem;
  cursor: pointer;
  transition: color var(--transition-fast);
}

.toggle-password:hover {
  color: var(--color-text-secondary);
}

.toggle-password svg {
  width: 20px;
  height: 20px;
}

.errore {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.75rem 1rem;
  background: rgba(220, 38, 38, 0.08);
  border: 1px solid rgba(220, 38, 38, 0.25);
  border-radius: var(--radius-md);
  color: #b91c1c;
  font-size: 0.875rem;
  font-weight: 500;
  animation: slideDown 0.2s ease-out;
}

.errore svg {
  width: 18px;
  height: 18px;
  flex-shrink: 0;
}

.btn-login {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 0.5rem;
  padding: 1rem 1.5rem;
  background: linear-gradient(135deg, var(--color-primary), var(--color-primary-dark));
  border: none;
  border-radius: var(--radius-md);
  color: white;
  font-size: 1rem;
  font-weight: 600;
  cursor: pointer;
  transition: all var(--transition-base);
  margin-top: 0.5rem;
}

.btn-login:hover:not(:disabled) {
  transform: translateY(-2px);
  box-shadow: 0 8px 24px rgba(220, 38, 38, 0.4);
}

.btn-login:active:not(:disabled) {
  transform: translateY(0);
}

.btn-login:disabled {
  opacity: 0.7;
  cursor: not-allowed;
}

.btn-login svg {
  width: 18px;
  height: 18px;
}

.spinner {
  width: 20px;
  height: 20px;
  border: 2px solid rgba(255,255,255,0.3);
  border-top-color: white;
  border-radius: 50%;
  animation: spin 0.8s linear infinite;
}

@keyframes spin {
  to { transform: rotate(360deg); }
}

@media (max-width: 768px) {
  .login-wrapper {
    padding: 1rem;
    align-items: flex-start;
    padding-top: 2rem;
  }

  .login-card {
    padding: 1.5rem;
    max-width: 100%;
    border-radius: var(--radius-lg);
  }

  h1 {
    font-size: 1.5rem;
  }

  .create-modal {
    align-items: flex-end;
    padding: 0;
  }

  .create-modal-content {
    max-width: 100%;
    max-height: 85vh;
    border-radius: var(--radius-lg) var(--radius-lg) 0 0;
  }

  .form-row {
    grid-template-columns: 1fr;
  }

  .modal-actions {
    flex-direction: column-reverse;
  }

  .btn-create,
  .btn-gestione {
    min-height: 44px;
  }
}

@media (max-width: 480px) {
  .login-wrapper {
    padding: 0.75rem;
    padding-top: 1rem;
  }

  .login-card {
    padding: 1.25rem;
  }

  h1 {
    font-size: 1.3rem;
  }

  .subtitle {
    font-size: 0.85rem;
  }
}

.create-societa {
  text-align: center;
  margin-top: 1rem;
}

.btn-create {
  background: transparent;
  border: 2px dashed var(--color-border);
  border-radius: var(--radius-md);
  color: var(--color-text-muted);
  padding: 0.75rem 1.5rem;
  font-size: 0.875rem;
  cursor: pointer;
  transition: all 0.2s;
  width: 100%;
}

.btn-create:hover {
  border-color: var(--color-primary);
  color: var(--color-primary);
}

.btn-gestione {
  margin-top: 0.5rem;
  background: var(--color-bg);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-md);
  color: var(--color-text-secondary);
  padding: 0.75rem 1.5rem;
  font-size: 0.875rem;
  font-weight: 600;
  cursor: pointer;
  width: 100%;
}

.btn-gestione:hover {
  background: var(--color-border-light);
  color: var(--color-text);
}

.create-modal {
  position: fixed;
  inset: 0;
  background: rgba(22, 24, 29, 0.45);
  display: flex;
  align-items: center;
  justify-content: center;
  z-index: 100;
  padding: 1rem;
  backdrop-filter: blur(4px);
}

.create-modal-content {
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-lg);
  padding: 1.5rem;
  width: 100%;
  max-width: 500px;
  max-height: 90vh;
  overflow-y: auto;
}

.create-modal-content h3 {
  color: var(--color-text);
  margin-bottom: 1rem;
  font-size: 1.25rem;
}

.create-modal-content .form-group {
  margin-bottom: 1rem;
}

.create-modal-content .form-group label {
  display: block;
  font-size: 0.875rem;
  color: var(--color-text-secondary);
  margin-bottom: 0.5rem;
}

.create-modal-content .form-group input[type="color"] {
  width: 50px;
  height: 40px;
  padding: 0.25rem;
  cursor: pointer;
}

.create-modal-content .form-group input[type="file"] {
  padding: 0.5rem;
  background: var(--color-bg);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-md);
  color: var(--color-text-secondary);
  font-size: 0.875rem;
}

.modal-actions {
  display: flex;
  gap: 1rem;
  margin-top: 1.5rem;
}

.modal-actions .btn-primary {
  flex: 1;
}

.modal-actions .btn-secondary {
  flex: 1;
  padding: 0.75rem;
  background: var(--color-bg);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-md);
  color: var(--color-text-secondary);
  cursor: pointer;
}

.form-section {
  margin-bottom: 1.5rem;
  padding-bottom: 1rem;
  border-bottom: 1px solid var(--color-border-light);
}

.form-section:last-of-type {
  border-bottom: none;
}

.form-section h4 {
  color: var(--color-text);
  font-size: 0.9rem;
  font-weight: 600;
  margin-bottom: 0.75rem;
  text-transform: uppercase;
  letter-spacing: 0.05em;
}

.form-row {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.75rem;
}

.form-section .form-group {
  margin-bottom: 0.75rem;
}

.create-modal-content .form-group input[type="file"] {
  padding: 0.5rem;
  background: var(--color-bg);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-md);
  color: var(--color-text-secondary);
  font-size: 0.875rem;
}

.create-modal-content .form-group select {
  padding: 0.75rem 1rem;
  border: 2px solid var(--color-border);
  border-radius: var(--radius-md);
  font-size: 1rem;
  color: var(--color-text);
  background: var(--color-surface);
  cursor: pointer;
}

.create-modal-content .form-group select:focus {
  outline: none;
  border-color: var(--color-primary);
}

.soc-selection {
  animation: scaleIn 0.4s ease-out;
}

/* ── Header ── */
.soc-header {
  text-align: left;
  margin-bottom: 2rem;
  position: relative;
  padding-bottom: 1.25rem;
}

.soc-header::after {
  content: "";
  position: absolute;
  left: 0;
  bottom: 0;
  width: 72px;
  height: 3px;
  background: linear-gradient(90deg, var(--color-primary), transparent);
  border-radius: 2px;
}

.soc-eyebrow {
  display: inline-block;
  font-family: var(--font-mono);
  font-size: 0.7rem;
  font-weight: 600;
  letter-spacing: 0.22em;
  color: var(--color-primary);
  margin-bottom: 0.75rem;
  text-transform: uppercase;
}

.soc-title {
  font-size: 2rem;
  font-weight: 800;
  color: var(--color-text);
  letter-spacing: -0.03em;
  margin-bottom: 0.4rem;
}

.soc-title span {
  color: var(--color-primary);
}

.soc-sub {
  color: var(--color-text-muted);
  font-size: 0.95rem;
}

/* ── Preview società selezionata ── */
.soc-preview {
  display: flex;
  align-items: center;
  gap: 1rem;
  padding: 0.9rem 1.1rem;
  background: linear-gradient(90deg, rgba(220, 38, 38, 0.07), rgba(220, 38, 38, 0.02));
  border: 1px solid rgba(220, 38, 38, 0.25);
  border-radius: var(--radius-lg);
  margin-bottom: 1.25rem;
  animation: slideUp 0.3s ease-out;
}

.soc-preview-logo {
  width: 46px;
  height: 46px;
  border-radius: 12px;
  object-fit: contain;
  background: white;
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 1.35rem;
  font-weight: 800;
  color: var(--color-primary);
  flex-shrink: 0;
  box-shadow: 0 0 0 1px rgba(255,255,255,0.12);
}

.soc-preview-info {
  flex: 1;
  min-width: 0;
}

.soc-preview-info h3 {
  font-size: 1rem;
  font-weight: 700;
  color: var(--color-text);
  margin-bottom: 0.15rem;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}

.soc-preview-info p {
  font-size: 0.8rem;
  color: var(--color-text-secondary);
}

.soc-preview-check {
  width: 26px;
  height: 26px;
  border-radius: 50%;
  background: var(--color-primary);
  color: #fff;
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 0.8rem;
  font-weight: 700;
  flex-shrink: 0;
}

/* ── Griglia società ── */
.soc-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(230px, 1fr));
  gap: 0.9rem;
  margin: 0 0 1.5rem;
}

.soc-card {
  position: relative;
  display: flex;
  align-items: center;
  gap: 0.9rem;
  padding: 1rem;
  background: var(--color-bg);
  border: 1.5px solid var(--color-border);
  border-radius: var(--radius-lg);
  cursor: pointer;
  transition: transform var(--transition-base), border-color var(--transition-base), background var(--transition-base), box-shadow var(--transition-base);
}

.soc-card:hover {
  border-color: rgba(220, 38, 38, 0.5);
  transform: translateY(-3px);
  background: rgba(220, 38, 38, 0.04);
  box-shadow: 0 12px 30px rgba(22, 24, 29, 0.1);
}

.soc-card.selected {
  border-color: var(--color-primary);
  background: rgba(220, 38, 38, 0.1);
  box-shadow: 0 0 0 1px rgba(220, 38, 38, 0.4), 0 10px 28px rgba(220, 38, 38, 0.12);
}

.soc-logo {
  width: 44px;
  height: 44px;
  border-radius: 10px;
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 1.3rem;
  font-weight: 800;
  color: white;
  overflow: hidden;
  flex-shrink: 0;
  box-shadow: inset 0 0 0 1px rgba(255,255,255,0.15);
}

.soc-logo img {
  width: 100%;
  height: 100%;
  object-fit: contain;
  background: white;
}

.soc-card-info {
  flex: 1;
  min-width: 0;
}

.soc-card-info h3 {
  font-size: 0.95rem;
  font-weight: 600;
  color: var(--color-text);
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}

.soc-arrow {
  color: var(--color-text-muted);
  font-size: 1.15rem;
  transition: transform var(--transition-base), color var(--transition-base);
  flex-shrink: 0;
}

.soc-card:hover .soc-arrow {
  transform: translateX(3px);
  color: var(--color-primary);
}

.soc-edit {
  position: absolute;
  top: 0.45rem;
  right: 0.45rem;
  width: 30px;
  height: 30px;
  display: flex;
  align-items: center;
  justify-content: center;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 8px;
  color: var(--color-text-muted);
  cursor: pointer;
  transition: all var(--transition-fast);
  opacity: 0;
}

.soc-card:hover .soc-edit {
  opacity: 1;
}

.soc-edit:hover {
  background: rgba(220, 38, 38, 0.35);
  color: #fff;
}

.soc-edit svg {
  width: 15px;
  height: 15px;
}

/* ── Continua ── */
.soc-continue {
  width: 100%;
  padding: 1rem;
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 0.6rem;
  background: linear-gradient(135deg, var(--color-primary), var(--color-primary-dark));
  border: none;
  border-radius: var(--radius-lg);
  color: #fff;
  font-size: 1rem;
  font-weight: 700;
  cursor: pointer;
  transition: opacity var(--transition-fast), transform var(--transition-fast), box-shadow var(--transition-base);
  box-shadow: 0 8px 24px rgba(220, 38, 38, 0.3);
  margin-bottom: 1.25rem;
}

.soc-continue:hover:not(:disabled) {
  opacity: 0.92;
  transform: translateY(-1px);
  box-shadow: 0 12px 30px rgba(220, 38, 38, 0.4);
}

.soc-continue:disabled {
  opacity: 0.35;
  cursor: not-allowed;
  box-shadow: none;
}

.soc-continue svg {
  width: 18px;
  height: 18px;
}

/* ── Azioni super admin ── */
.soc-actions {
  display: grid;
  grid-template-columns: repeat(3, 1fr);
  gap: 0.75rem;
}

.soc-action {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 0.5rem;
  padding: 1rem 0.75rem;
  background: var(--color-bg);
  border: 1px dashed var(--color-border);
  border-radius: var(--radius-lg);
  color: var(--color-text-secondary);
  font-size: 0.8rem;
  font-weight: 600;
  cursor: pointer;
  transition: all var(--transition-base);
  font-family: inherit;
}

.soc-action:hover {
  border-color: var(--color-primary);
  border-style: solid;
  color: var(--color-primary);
  background: rgba(220, 38, 38, 0.06);
  transform: translateY(-2px);
}

.soc-action-icon {
  width: 34px;
  height: 34px;
  border-radius: 10px;
  background: rgba(220, 38, 38, 0.14);
  color: var(--color-primary-light);
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 1.1rem;
}

/* ── Responsive ── */
@media (max-width: 560px) {
  .login-card--selection {
    padding: 1.75rem;
  }
  .soc-title {
    font-size: 1.5rem;
  }
  .soc-grid {
    grid-template-columns: 1fr;
  }
  .soc-actions {
    grid-template-columns: 1fr;
  }
  .soc-action {
    flex-direction: row;
    justify-content: flex-start;
  }
}

.invito-section {
  margin-top: 1.5rem;
  text-align: center;
}

.invito-section--primario {
  margin-top: 0;
  margin-bottom: 0.25rem;
}

.login-divider {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  margin: 1.25rem 0 0.75rem;
  color: var(--color-text-muted);
  font-size: 0.72rem;
  font-weight: 600;
  text-transform: uppercase;
  letter-spacing: 0.1em;
}

.login-divider::before,
.login-divider::after {
  content: "";
  flex: 1;
  height: 1px;
  background: var(--color-border);
}

.btn-credenziali {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 0.4rem;
  width: 100%;
  padding: 0.65rem 1rem;
  background: transparent;
  border: 1px dashed var(--color-border-strong, var(--color-border));
  border-radius: var(--radius-md);
  color: var(--color-text-secondary);
  font-size: 0.9rem;
  font-weight: 600;
  font-family: inherit;
  cursor: pointer;
  min-height: 44px;
  transition: border-color 0.15s, color 0.15s;
}

.btn-credenziali:hover {
  border-color: var(--color-primary);
  border-style: solid;
  color: var(--color-primary);
}

.btn-credenziali .chevron {
  width: 16px;
  height: 16px;
  transition: transform 0.2s;
}

.btn-credenziali .chevron.aperto {
  transform: rotate(180deg);
}

.credenziali-nota {
  text-align: center;
  color: var(--color-text-muted);
  font-size: 0.78rem;
  margin-top: 0.45rem;
}

.invito-info {
  background: rgba(220, 38, 38, 0.1);
  border: 1px solid rgba(220, 38, 38, 0.3);
  border-radius: 8px;
  padding: 0.75rem 1rem;
  margin-bottom: 1rem;
  color: var(--color-text-secondary);
  font-size: 0.85rem;
}

.invito-info strong {
  color: var(--color-text);
}

.btn-google {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 0.5rem;
  width: 100%;
  padding: 0.75rem 1.5rem;
  background: #fff;
  color: #333;
  border: none;
  border-radius: 8px;
  font-size: 0.95rem;
  font-weight: 600;
  cursor: pointer;
  transition: background 0.2s, transform 0.1s;
}

.btn-google:hover {
  background: #f0f0f0;
  transform: translateY(-1px);
}

.btn-google:active {
  transform: translateY(0);
}

.session-expired-notice {
  display: flex;
  align-items: center;
  gap: 10px;
  background: rgba(234, 179, 8, 0.12);
  border: 1px solid rgba(234, 179, 8, 0.4);
  color: #facc15;
  padding: 10px 14px;
  border-radius: 8px;
  margin-bottom: 1.25rem;
  font-size: 0.85rem;
  font-weight: 500;
  line-height: 1.35;
  text-align: left;
}

.session-expired-notice svg {
  flex-shrink: 0;
  color: #facc15;
}
</style>
