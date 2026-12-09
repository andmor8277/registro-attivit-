<template>
  <div class="responsabili">
    <header class="page-header">
      <div class="header-content">
        <div>
          <h1>Responsabili</h1>
          <p class="page-subtitle">Gestione responsabili, programmazione partite e stagioni</p>
        </div>
        <button class="btn-back" @click="router.push('/')">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
            <line x1="19" y1="12" x2="5" y2="12"/>
            <polyline points="12 19 5 12 12 5"/>
          </svg>
        </button>
      </div>
    </header>

    <div class="hub-grid">
      <div class="hub-card categorie" @click="router.push('/responsabili/categorie')">
        <div class="card-icon">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
            <path d="M17 21v-2a4 4 0 00-4-4H5a4 4 0 00-4 4v2"/>
            <circle cx="9" cy="7" r="4"/>
            <path d="M23 21v-2a4 4 0 00-3-3.87"/>
            <path d="M16 3.13a4 4 0 010 7.75"/>
          </svg>
        </div>
        <div class="card-content">
          <span class="card-title">Responsabili per Categoria</span>
          <span class="card-desc">Assegna mister e dirigenti alle categorie</span>
        </div>
        <div class="card-arrow">→</div>
      </div>

      <div class="hub-card partite" @click="router.push('/responsabili/partite')">
        <div class="card-icon">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
            <circle cx="12" cy="12" r="10"/>
            <path d="M12 2a15.3 15.3 0 014 10 15.3 15.3 0 01-4 10 15.3 15.3 0 01-4-10 15.3 15.3 0 014-10z"/>
            <path d="M2 12h20"/>
          </svg>
        </div>
        <div class="card-content">
          <span class="card-title">Programmazione Partite</span>
          <span class="card-desc">Calendario partite fine settimana</span>
        </div>
        <div class="card-arrow">→</div>
      </div>

      <!-- Accanto a Programmazione Partite perche' e' la stessa attivita' con un contenitore
           diverso: li il calendario lo genera il weekend, qui lo inserisce il responsabile per i
           tornei di Natale/Pasqua, e dalla lista collegata si stampa il file da consegnare -->
      <div class="hub-card tornei" @click="router.push('/responsabili/tornei')">
        <div class="card-icon">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
            <path d="M8 21h8M12 17v4M7 4h10v4a5 5 0 01-10 0V4z"/>
            <path d="M17 5h2.5a1.5 1.5 0 010 4H17M7 5H4.5a1.5 1.5 0 000 4H7"/>
          </svg>
        </div>
        <div class="card-content">
          <span class="card-title">Programmazione Tornei</span>
          <span class="card-desc">Calendario tornei di stagione e liste da consegnare</span>
        </div>
        <div class="card-arrow">→</div>
      </div>

      <div class="hub-card spogliatoi" @click="router.push('/responsabili/spogliatoi')">
        <div class="card-icon">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
            <path d="M3 9l9-7 9 7v11a2 2 0 01-2 2H5a2 2 0 01-2-2z"/>
            <polyline points="9 22 9 12 15 12 15 22"/>
          </svg>
        </div>
        <div class="card-content">
          <span class="card-title">Spogliatoi e Campi</span>
          <span class="card-desc">Assegnazione settimanale e weekend</span>
        </div>
        <div class="card-arrow">→</div>
      </div>

      <div class="hub-card presenze-allenatori" @click="router.push('/responsabili/presenze-allenatori')">
        <div class="card-icon">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
            <path d="M17 21v-2a4 4 0 00-4-4H5a4 4 0 00-4 4v2"/>
            <circle cx="9" cy="7" r="4"/>
            <path d="M23 21v-2a4 4 0 00-3-3.87"/>
            <path d="M16 3.13a4 4 0 010 7.75"/>
          </svg>
        </div>
        <div class="card-content">
          <span class="card-title">Presenze Allenatori</span>
          <span class="card-desc">Registro presenze allenatori e collaboratori</span>
        </div>
        <div class="card-arrow">→</div>
      </div>

      <div v-if="utenteAttivo?.is_admin || isSuperAdmin" class="hub-card gestione-stagione" @click="apriGestioneStagione">
        <div class="card-icon">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
            <circle cx="12" cy="12" r="10"/>
            <path d="M12 6v6l4 2"/>
          </svg>
        </div>
        <div class="card-content">
          <span class="card-title">Gestione Stagione</span>
          <span class="card-desc">Inizializza o archivia una stagione</span>
        </div>
        <div class="card-arrow">→</div>
      </div>

      <div v-if="utenteAttivo?.is_admin || isSuperAdmin" class="hub-card nuovo-utente" @click="apriInvito">
        <div class="card-icon">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
            <path d="M4 4h16c1.1 0 2 .9 2 2v12c0 1.1-.9 2-2 2H4c-1.1 0-2-.9-2-2V6c0-1.1.9-2 2-2z"/>
            <polyline points="22,6 12,13 2,6"/>
          </svg>
        </div>
        <div class="card-content">
          <span class="card-title">Invita Utente</span>
          <span class="card-desc">Invia un link di invito con Google OAuth</span>
        </div>
        <span v-if="invitiAttivi.length" class="card-badge">{{ invitiAttivi.length }}</span>
        <div class="card-arrow">→</div>
      </div>
    </div>

    <Teleport to="body">
      <div v-if="gestioneStagioneModal.show" class="modal-overlay" @click.self="chiudiGestioneStagione">
        <div class="modal">
          <div class="modal-header">
            <h3>Gestione Stagione</h3>
            <button class="modal-close" @click="chiudiGestioneStagione">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                <line x1="18" y1="6" x2="6" y2="18"/>
                <line x1="6" y1="6" x2="18" y2="18"/>
              </svg>
            </button>
          </div>
          <div class="modal-menu-list">
            <button class="modal-menu-item" @click="selezionaAzione('inizializza')">
              <div class="modal-menu-icon" style="background: rgba(59, 130, 246, 0.15); color: #3b82f6;">
                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="20" height="20">
                  <circle cx="12" cy="12" r="10"/>
                  <path d="M12 6v6l4 2"/>
                </svg>
              </div>
              <div class="modal-menu-text">
                <span class="modal-menu-title">Inizializza Stagione</span>
                <span class="modal-menu-desc">Imposta stagione per tutte le categorie</span>
              </div>
            </button>
            <button v-if="stagioniDisponibili.length > 0" class="modal-menu-item" @click="selezionaAzione('archivia')">
              <div class="modal-menu-icon" style="background: rgba(245, 158, 11, 0.15); color: #f59e0b;">
                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="20" height="20">
                  <path d="M21 8v13H3V8M1 3h22v5H1z"/>
                </svg>
              </div>
              <div class="modal-menu-text">
                <span class="modal-menu-title">Archivia Stagione</span>
                <span class="modal-menu-desc">Archivia una stagione passata</span>
              </div>
            </button>
          </div>
        </div>
      </div>
    </Teleport>

    <Teleport to="body">
      <div v-if="stagioneModal.show" class="modal-overlay" @click.self="stagioneModal.show = false">
        <div class="modal">
          <div class="modal-header">
            <h3>Imposta Stagione per Tutte le Categorie</h3>
            <button class="modal-close" @click="stagioneModal.show = false">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                <line x1="18" y1="6" x2="6" y2="18"/>
                <line x1="6" y1="6" x2="18" y2="18"/>
              </svg>
            </button>
          </div>
          <div class="modal-body">
            <p class="modal-info">Questa operazione assegnerà la stessa stagione a tutte le categorie attive.</p>
            <div class="form-group">
              <label>Stagione Calcistica</label>
              <select v-model="stagioneModal.stagione">
                <option v-for="s in stagioniOptions" :key="s" :value="s">{{ s }}/{{ s + 1 }}</option>
              </select>
            </div>
            <div class="form-group">
              <label>Inizio Stagione</label>
              <input v-model="stagioneModal.data_inizio_stagione" type="date" />
            </div>
            <div class="form-group">
              <label>Fine Stagione</label>
              <input v-model="stagioneModal.data_fine_stagione" type="date" />
            </div>
          </div>
          <div class="modal-footer">
            <button class="btn-secondary" @click="stagioneModal.show = false">Annulla</button>
            <button class="btn-primary" @click="impostaStagioneTutte" :disabled="stagioneModal.loading">
              <span v-if="stagioneModal.loading" class="spinner-small"></span>
              <template v-else>Applica a Tutti</template>
            </button>
          </div>
          <p v-if="stagioneModal.errore" class="errore-msg">{{ stagioneModal.errore }}</p>
        </div>
      </div>
    </Teleport>

    <Teleport to="body">
      <div v-if="archiviaModal.show" class="modal-overlay" @click.self="archiviaModal.show = false">
        <div class="modal">
          <div class="modal-header">
            <h3>Archivia Stagione</h3>
            <button class="modal-close" @click="archiviaModal.show = false">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                <line x1="18" y1="6" x2="6" y2="18"/>
                <line x1="6" y1="6" x2="18" y2="18"/>
              </svg>
            </button>
          </div>
          <div class="modal-body">
            <p class="modal-info">Seleziona la stagione da archiviare. Le categorie diventeranno visibili solo nella sezione "Stagioni Passate".</p>
            <div class="form-group">
              <label>Stagione</label>
              <select v-model="archiviaModal.stagione">
                <option v-for="s in stagioniDisponibili" :key="s" :value="s">
                  {{ s }}/{{ s + 1 }}
                </option>
              </select>
            </div>
          </div>
          <div class="modal-footer">
            <button class="btn-secondary" @click="archiviaModal.show = false">Annulla</button>
            <button class="btn-archive" @click="confermaArchiviazione" :disabled="archiviaModal.loading">
              <span v-if="archiviaModal.loading" class="spinner-small"></span>
              <template v-else>Archivia</template>
            </button>
          </div>
        </div>
      </div>
    </Teleport>

    <Teleport to="body">
      <div v-if="invitoModal.show" class="modal-overlay" @click.self="invitoModal.show = false">
        <div class="modal modal-inviti">
          <div class="modal-header">
            <h3>Invita Utente con Google</h3>
            <button class="modal-close" @click="invitoModal.show = false">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                <line x1="18" y1="6" x2="6" y2="18"/>
                <line x1="6" y1="6" x2="18" y2="18"/>
              </svg>
            </button>
          </div>
          <div class="modal-body">
            <p class="modal-info">Inserisci l'email e il ruolo. Verrà inviato un link per l'accesso con Google OAuth.</p>
            <div class="form-group">
              <label>Email *</label>
              <input v-model="invitoModal.email" type="email" placeholder="email@esempio.com" />
            </div>
            <div class="form-group">
              <label>Ruolo *</label>
              <select v-model="invitoModal.ruolo">
                <option value="">Seleziona ruolo...</option>
                <option value="admin">Admin</option>
                <option value="mister">Mister</option>
                <option value="dirigente">Dirigente</option>
                <option value="segreteria">Segreteria</option>
                <option value="infermeria">Infermeria</option>
              </select>
            </div>
            <div v-if="invitoModal.ruolo === 'mister' || invitoModal.ruolo === 'dirigente'" class="form-group">
              <label>Categoria di appartenenza</label>
              <select v-model="invitoModal.categoria_id">
                <option value="">Nessuna (da assegnare dopo)</option>
                <option v-for="cat in categorieAssegnabili" :key="cat.id" :value="cat.id">
                  {{ cat.anno }} {{ cat.nome }}
                </option>
              </select>
            </div>
          </div>
          <div class="modal-footer">
            <button class="btn-secondary" @click="invitoModal.show = false">Annulla</button>
            <button class="btn-primary" @click="creaInvito" :disabled="invitoModal.loading">
              <span v-if="invitoModal.loading" class="spinner-small"></span>
              <template v-else>Invia Invito</template>
            </button>
          </div>
          <p v-if="invitoModal.msg" class="invito-msg success">{{ invitoModal.msg }}</p>
          <p v-if="invitoModal.errore" class="errore-msg">{{ invitoModal.errore }}</p>

          <div v-if="invitiAttivi.length" class="inviti-pendenti">
            <h4>Inviti in attesa di registrazione</h4>
            <p class="inviti-pendenti-info">Se l'utente ha perso il link, copialo o rinvia l'email.</p>
            <div v-for="inv in invitiAttivi" :key="inv.id" class="invito-pendente-row">
              <div class="invito-pendente-info">
                <span class="invito-pendente-email">{{ inv.email }}</span>
                <span class="invito-pendente-meta">
                  <span class="invito-pendente-ruolo">{{ inv.ruolo }}</span>
                  <span v-if="inv.categoria_nome" class="invito-pendente-ruolo">{{ inv.categoria_nome }}</span>
                  <span class="invito-pendente-scadenza">Scade {{ new Date(inv.scade).toLocaleDateString('it-IT') }}</span>
                </span>
              </div>
              <div class="invito-pendente-actions">
                <button class="btn-copia-link" @click="copiaLink(inv.link)" title="Copia il link di invito">
                  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                    <rect x="9" y="9" width="13" height="13" rx="2" ry="2"/>
                    <path d="M5 15H4a2 2 0 01-2-2V4a2 2 0 012-2h9a2 2 0 012 2v1"/>
                  </svg>
                  Copia link
                </button>
                <button class="btn-rinvia" @click="rinviaEmail(inv)" :disabled="inv.rinvio_in_corso" title="Rinvia l'email con il link">
                  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                    <path d="M4 4h16c1.1 0 2 .9 2 2v12c0 1.1-.9 2-2 2H4c-1.1 0-2-.9-2-2V6c0-1.1.9-2 2-2z"/>
                    <polyline points="22,6 12,13 2,6"/>
                  </svg>
                  <template v-if="inv.rinvio_in_corso">Invio...</template>
                  <template v-else>Rinvia email</template>
                </button>
              </div>
            </div>
          </div>
          <p v-if="invitiMsg" class="inviti-msg" :class="{ 'success': !invitiError, 'error': invitiError }">{{ invitiMsg }}</p>
        </div>
      </div>
    </Teleport>
  </div>
</template>

<script setup>
import { ref, computed, onMounted } from "vue"
import { useRouter } from "vue-router"
import { useStore } from "../../store.js"
import { getAllCategorie, updateCategoria, archiviaStagione, creaInvito as apiCreaInvito, listaInviti, rinviaInvito } from "../../api/index.js"
import { toast } from "../../composables/useToast.js"
import { conferma } from "../../composables/useConfirm.js"
import { msgErrore } from "../../core/utils/errori.js"

const router = useRouter()
const { utenteAttivo, societaAttiva } = useStore()
const isSuperAdmin = computed(() => utenteAttivo.value?.is_super_admin || utenteAttivo.value?.ruolo === 'super_admin')

const categorie = ref([])
const categorieAssegnabili = computed(() => categorie.value.filter(c => c.parent_id != null))

const stagioniDisponibili = computed(() => {
  const stagioniSet = new Set()
  categorie.value.forEach(c => {
    if (c.stagione) stagioniSet.add(c.stagione)
  })
  return Array.from(stagioniSet).sort((a, b) => b - a)
})

const stagioniOptions = computed(() => {
  const currentYear = new Date().getFullYear()
  const options = []
  for (let y = currentYear + 1; y >= 2020; y--) {
    options.push(y)
  }
  return options
})

const gestioneStagioneModal = ref({ show: false })
const stagioneModal = ref({ show: false, stagione: new Date().getFullYear(), data_inizio_stagione: '', data_fine_stagione: '', loading: false, errore: '' })
const archiviaModal = ref({ show: false, loading: false, stagione: null })

const invitoModal = ref({ show: false, email: '', ruolo: '', categoria_id: '', loading: false, errore: '', msg: '' })
const invitiAttivi = ref([])
const invitiMsg = ref('')
const invitiError = ref(false)

async function caricaInviti() {
  try {
    const socId = isSuperAdmin.value ? null : (societaAttiva.value?.id || null)
    const res = await listaInviti(socId)
    const now = new Date()
    invitiAttivi.value = (res.data || [])
      .filter(i => !i.usato && new Date(i.scade) > now)
      .map(i => ({ ...i, rinvio_in_corso: false }))
  } catch (e) {
    console.error('Errore caricamento inviti:', e)
  }
}

function apriInvito() {
  invitoModal.value = { show: true, email: '', ruolo: '', categoria_id: '', loading: false, errore: '', msg: '' }
  invitiMsg.value = ''
  invitiError.value = false
  caricaInviti()
}

async function creaInvito() {
  const m = invitoModal.value
  if (!m.email || !m.ruolo) {
    m.errore = 'Compila i campi obbligatori (*)'
    return
  }
  const targetSocieta = societaAttiva.value?.id || null
  if (!targetSocieta) {
    m.errore = 'Società non disponibile'
    return
  }
  m.loading = true
  m.errore = ''
  m.msg = ''
  try {
    const payload = {
      email: m.email,
      ruolo: m.ruolo,
      societa_id: targetSocieta
    }
    if (m.categoria_id) {
      payload.categoria_id = Number(m.categoria_id)
    }
    const res = await apiCreaInvito(payload)
    if (res.data?.email_inviata === false) {
      m.errore = res.data.avviso || "Invito creato ma invio email fallito. Usa 'Rinvia' per riprovare."
    } else {
      m.msg = 'Invito inviato con successo!'
      m.email = ''
      m.ruolo = ''
      m.categoria_id = ''
      setTimeout(() => { m.show = false }, 2000)
    }
    caricaInviti()
  } catch (e) {
    m.errore = e.response?.data?.detail || 'Errore nell\'invio dell\'invito'
  } finally {
    m.loading = false
  }
}

function copiaLink(link) {
  navigator.clipboard.writeText(link).then(() => {
    invitiMsg.value = 'Link copiato negli appunti!'
    invitiError.value = false
  }).catch(() => {
    invitiError.value = true
    invitiMsg.value = 'Impossibile copiare il link'
  })
}

async function rinviaEmail(inv) {
  inv.rinvio_in_corso = true
  invitiMsg.value = ''
  invitiError.value = false
  try {
    await rinviaInvito(inv.id)
    invitiMsg.value = 'Email rinviata a ' + inv.email
    invitiError.value = false
  } catch (e) {
    invitiError.value = true
    invitiMsg.value = e.response?.data?.detail || 'Errore nel rinvio dell\'email'
  } finally {
    inv.rinvio_in_corso = false
  }
}

async function loadCategorie() {
  try {
    const societaId = societaAttiva.value?.id || null
    if (isSuperAdmin.value && !societaId) {
      categorie.value = []
      return
    }
    const res = await getAllCategorie(societaId)
    categorie.value = (res.data || []).filter(c => !societaId || c.societa_id === societaId)
  } catch (e) {
    console.error('Errore loadCategorie:', e)
  }
}

function apriGestioneStagione() {
  gestioneStagioneModal.value.show = true
}

function chiudiGestioneStagione() {
  gestioneStagioneModal.value.show = false
}

function selezionaAzione(azione) {
  gestioneStagioneModal.value.show = false
  if (azione === 'inizializza') {
    apriImpostaStagione()
  } else if (azione === 'archivia') {
    apriArchiviazione()
  }
}

function apriImpostaStagione() {
  const categorieConStagione = categorie.value.filter(c => c.stagione)
  const primaCat = categorieConStagione.length > 0 ? categorieConStagione[0] : null
  stagioneModal.value = {
    show: true,
    stagione: primaCat?.stagione || new Date().getFullYear(),
    data_inizio_stagione: primaCat?.data_inizio_stagione || '',
    data_fine_stagione: primaCat?.data_fine_stagione || '',
    loading: false,
    errore: ''
  }
}

async function impostaStagioneTutte() {
  if (!stagioneModal.value.stagione) {
    stagioneModal.value.errore = 'Inserisci la stagione'
    return
  }
  const societaId = societaAttiva.value?.id || null
  if (!societaId) {
    stagioneModal.value.errore = 'Seleziona prima la società'
    return
  }

  if (!(await conferma({ titolo: 'Impostare la stagione', messaggio: `Stagione ${stagioneModal.value.stagione}/${stagioneModal.value.stagione + 1} per tutte le ${categorie.value.length} categorie.`, confermaLabel: 'Imposta' }))) {
    return
  }

  stagioneModal.value.loading = true
  stagioneModal.value.errore = ''

  try {
    for (const cat of categorie.value) {
      await updateCategoria(cat.id, {
        nome: cat.nome,
        anno: cat.anno,
        stagione: parseInt(stagioneModal.value.stagione),
        giorni: cat.giorni,
        ora_allenamento: cat.ora_allenamento || null,
        orari_giorni: cat.orari_giorni || null,
        is_portieri: cat.is_portieri === 1,
        parent_id: cat.parent_id || null,
        data_inizio_stagione: stagioneModal.value.data_inizio_stagione || null,
        data_fine_stagione: stagioneModal.value.data_fine_stagione || null
      })
    }
    stagioneModal.value.show = false
    await loadCategorie()
  } catch (e) {
    stagioneModal.value.errore = e.response?.data?.detail || 'Errore durante il salvataggio'
  } finally {
    stagioneModal.value.loading = false
  }
}

function apriArchiviazione() {
  if (stagioniDisponibili.value.length === 0) {
    toast.warning('Nessuna stagione da archiviare. Le categorie devono avere una stagione assegnata.')
    return
  }

  archiviaModal.value = {
    show: true,
    loading: false,
    stagione: stagioniDisponibili.value[0]
  }
}

async function confermaArchiviazione() {
  if (!archiviaModal.value.stagione) return

  const societaId = societaAttiva.value?.id || null
  if (!societaId) {
    toast.warning('Seleziona prima la società')
    return
  }

  archiviaModal.value.loading = true
  try {
    await archiviaStagione(archiviaModal.value.stagione, societaId)
    archiviaModal.value.show = false
    await loadCategorie()
  } catch (e) {
    toast.error(msgErrore(e, 'Errore durante l\'archiviazione'))
  } finally {
    archiviaModal.value.loading = false
  }
}

onMounted(() => {
  loadCategorie()
  if (utenteAttivo.value?.is_admin || isSuperAdmin.value) {
    caricaInviti()
  }
})
</script>

<style scoped>
.responsabili {
  padding: 2rem;
  max-width: 900px;
  margin: 0 auto;
}

.page-header {
  margin-bottom: 2rem;
  animation: slideUp 0.4s ease-out;
}

.header-content {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
}

.header-content h1 {
  font-size: 1.75rem;
  font-weight: 700;
  color: var(--color-text);
  letter-spacing: -0.02em;
  margin-bottom: 0.25rem;
}

.page-subtitle {
  color: var(--color-text-muted);
  font-size: 1rem;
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

.hub-grid {
  display: grid;
  grid-template-columns: 1fr;
  gap: 1.25rem;
}

.hub-card {
  position: relative;
  display: flex;
  align-items: center;
  gap: 1rem;
  border-radius: var(--radius-lg);
  padding: 1.5rem;
  cursor: pointer;
  transition: all var(--transition-base);
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  animation: slideUp 0.4s ease-out both;
}

.hub-card:hover {
  transform: translateY(-4px);
  border-color: transparent;
}

.hub-card.categorie .card-icon { background: rgba(245, 158, 11, 0.15); }
.hub-card.categorie .card-icon svg { color: #f59e0b; }
.hub-card.categorie:hover { border-color: rgba(245, 158, 11, 0.3); box-shadow: 0 8px 20px rgba(245, 158, 11, 0.12); }

.hub-card.partite .card-icon { background: rgba(34, 197, 94, 0.15); }
.hub-card.partite .card-icon svg { color: #22c55e; }
.hub-card.partite:hover { border-color: rgba(34, 197, 94, 0.3); box-shadow: 0 8px 20px rgba(34, 197, 94, 0.12); }

.hub-card.stagione .card-icon { background: rgba(59, 130, 246, 0.15); }
.hub-card.stagione .card-icon svg { color: #3b82f6; }
.hub-card.stagione:hover { border-color: rgba(59, 130, 246, 0.3); box-shadow: 0 8px 20px rgba(59, 130, 246, 0.12); }

.hub-card.spogliatoi .card-icon { background: rgba(139, 92, 246, 0.15); }
.hub-card.spogliatoi .card-icon svg { color: #8b5cf6; }
.hub-card.spogliatoi:hover { border-color: rgba(139, 92, 246, 0.3); box-shadow: 0 8px 20px rgba(139, 92, 246, 0.12); }

.hub-card.presenze-allenatori .card-icon { background: rgba(6, 182, 212, 0.15); }
.hub-card.presenze-allenatori .card-icon svg { color: #06b6d4; }
.hub-card.presenze-allenatori:hover { border-color: rgba(6, 182, 212, 0.3); box-shadow: 0 8px 20px rgba(6, 182, 212, 0.12); }

.hub-card.tornei .card-icon { background: rgba(239, 68, 68, 0.15); }
.hub-card.tornei .card-icon svg { color: #ef4444; }
.hub-card.tornei:hover { border-color: rgba(239, 68, 68, 0.3); box-shadow: 0 8px 20px rgba(239, 68, 68, 0.12); }

.hub-card.gestione-stagione .card-icon { background: rgba(59, 130, 246, 0.15); }
.hub-card.gestione-stagione .card-icon svg { color: #3b82f6; }
.hub-card.gestione-stagione:hover { border-color: rgba(59, 130, 246, 0.3); box-shadow: 0 8px 20px rgba(59, 130, 246, 0.12); }

.hub-card.nuovo-utente .card-icon { background: rgba(16, 185, 129, 0.15); }
.hub-card.nuovo-utente .card-icon svg { color: #10b981; }
.hub-card.nuovo-utente:hover { border-color: rgba(16, 185, 129, 0.3); box-shadow: 0 8px 20px rgba(16, 185, 129, 0.12); }

.hub-card .card-icon {
  width: 56px;
  height: 56px;
  border-radius: var(--radius-md);
  display: flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
}

.hub-card .card-icon svg {
  width: 28px;
  height: 28px;
}

.hub-card .card-content {
  flex: 1;
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}

.hub-card .card-title {
  font-size: 1.125rem;
  font-weight: 700;
  color: var(--color-text);
}

.hub-card .card-desc {
  font-size: 0.875rem;
  color: var(--color-text-muted);
}

.hub-card .card-arrow {
  font-size: 1.5rem;
  color: var(--color-primary);
  transition: transform var(--transition-base);
}

.hub-card:hover .card-arrow {
  transform: translateX(4px);
}

/* ── Modals ── */
.modal-overlay {
  position: fixed;
  inset: 0;
  background: rgba(0, 0, 0, 0.6);
  backdrop-filter: blur(4px);
  display: flex;
  align-items: center;
  justify-content: center;
  z-index: 1000;
  animation: fadeIn 0.2s ease-out;
}

.modal {
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-lg);
  padding: 1.5rem;
  width: 90%;
  max-width: 440px;
  animation: slideUp 0.3s ease-out;
}

.modal-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 1.25rem;
}

.modal-header h3 {
  font-size: 1.125rem;
  font-weight: 700;
  color: var(--color-text);
}

.modal-close {
  width: 32px;
  height: 32px;
  display: flex;
  align-items: center;
  justify-content: center;
  background: none;
  border: none;
  cursor: pointer;
  color: var(--color-text-muted);
  border-radius: var(--radius-sm);
  transition: all var(--transition-fast);
}

.modal-close:hover {
  background: var(--color-border);
  color: var(--color-text);
}

.modal-close svg {
  width: 18px;
  height: 18px;
}

.modal-body {
  display: flex;
  flex-direction: column;
  gap: 1rem;
  margin-bottom: 1.25rem;
}

.modal-info {
  font-size: 0.875rem;
  color: var(--color-text-secondary);
  line-height: 1.5;
}

.form-group {
  display: flex;
  flex-direction: column;
  gap: 0.375rem;
}

.form-group label {
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--color-text-muted);
  text-transform: uppercase;
  letter-spacing: 0.05em;
}

.form-group select,
.form-group input {
  padding: 0.625rem 0.75rem;
  background: var(--color-bg);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-md);
  color: var(--color-text);
  font-size: 0.875rem;
  font-family: inherit;
  transition: border-color var(--transition-fast);
}

.form-group select:focus,
.form-group input:focus {
  outline: none;
  border-color: var(--color-primary);
}

.modal-footer {
  display: flex;
  justify-content: flex-end;
  gap: 0.75rem;
}

.btn-primary,
.btn-secondary,
.btn-archive {
  padding: 0.625rem 1.25rem;
  border-radius: var(--radius-md);
  font-size: 0.875rem;
  font-weight: 600;
  cursor: pointer;
  transition: all var(--transition-fast);
  font-family: inherit;
  display: flex;
  align-items: center;
  gap: 0.5rem;
}

.btn-primary {
  background: var(--color-primary);
  color: white;
  border: none;
}

.btn-primary:hover {
  opacity: 0.9;
}

.btn-primary:disabled {
  opacity: 0.5;
  cursor: not-allowed;
}

.btn-secondary {
  background: var(--color-bg);
  color: var(--color-text-secondary);
  border: 1px solid var(--color-border);
}

.btn-secondary:hover {
  background: var(--color-border);
  color: var(--color-text);
}

.btn-archive {
  background: rgba(245, 158, 11, 0.1);
  border: 1px solid rgba(245, 158, 11, 0.3);
  color: #f59e0b;
}

.btn-archive:hover {
  background: rgba(245, 158, 11, 0.2);
}

.btn-archive:disabled {
  opacity: 0.5;
  cursor: not-allowed;
}

.spinner-small {
  width: 16px;
  height: 16px;
  border: 2px solid rgba(255, 255, 255, 0.3);
  border-top-color: white;
  border-radius: 50%;
  animation: spin 0.6s linear infinite;
}

.errore-msg {
  margin-top: 0.75rem;
  font-size: 0.8125rem;
  color: #ef4444;
}

.invito-msg.success {
  margin-top: 0.75rem;
  font-size: 0.8125rem;
  color: #22c55e;
}

/* ── Badge inviti pendenti ── */
.card-badge {
  position: absolute;
  top: 0.75rem;
  right: 2.75rem;
  min-width: 22px;
  height: 22px;
  padding: 0 6px;
  border-radius: 11px;
  background: #10b981;
  color: white;
  font-size: 0.75rem;
  font-weight: 700;
  display: flex;
  align-items: center;
  justify-content: center;
}

/* ── Modale inviti ── */
.modal-inviti {
  max-width: 520px;
}

.inviti-pendenti {
  margin-top: 1.25rem;
  padding-top: 1rem;
  border-top: 1px solid var(--color-border);
}

.inviti-pendenti h4 {
  font-size: 0.875rem;
  font-weight: 700;
  color: var(--color-text);
  margin-bottom: 0.25rem;
}

.inviti-pendenti-info {
  font-size: 0.75rem;
  color: var(--color-text-muted);
  margin-bottom: 0.75rem;
}

.invito-pendente-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  padding: 0.625rem 0.75rem;
  background: var(--color-bg);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-md);
  margin-bottom: 0.5rem;
}

.invito-pendente-info {
  display: flex;
  flex-direction: column;
  gap: 0.125rem;
  min-width: 0;
}

.invito-pendente-email {
  font-size: 0.875rem;
  font-weight: 600;
  color: var(--color-text);
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.invito-pendente-meta {
  display: flex;
  gap: 0.5rem;
  align-items: center;
}

.invito-pendente-ruolo {
  font-size: 0.6875rem;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.04em;
  color: #10b981;
  background: rgba(16, 185, 129, 0.12);
  padding: 0.125rem 0.375rem;
  border-radius: 4px;
}

.invito-pendente-scadenza {
  font-size: 0.75rem;
  color: var(--color-text-muted);
}

.invito-pendente-actions {
  display: flex;
  gap: 0.375rem;
  flex-shrink: 0;
}

.btn-copia-link,
.btn-rinvia {
  display: flex;
  align-items: center;
  gap: 0.375rem;
  padding: 0.375rem 0.625rem;
  border-radius: var(--radius-sm);
  font-size: 0.75rem;
  font-weight: 600;
  cursor: pointer;
  transition: all var(--transition-fast);
  font-family: inherit;
  white-space: nowrap;
}

.btn-copia-link {
  background: var(--color-bg);
  color: var(--color-text-secondary);
  border: 1px solid var(--color-border);
}

.btn-copia-link:hover {
  background: var(--color-border);
  color: var(--color-text);
}

.btn-rinvia {
  background: rgba(16, 185, 129, 0.12);
  color: #10b981;
  border: 1px solid rgba(16, 185, 129, 0.35);
}

.btn-rinvia:hover {
  background: rgba(16, 185, 129, 0.22);
}

.btn-rinvia:disabled {
  opacity: 0.5;
  cursor: not-allowed;
}

.btn-copia-link svg,
.btn-rinvia svg {
  width: 14px;
  height: 14px;
}

.inviti-msg {
  margin-top: 0.75rem;
  font-size: 0.8125rem;
}

.inviti-msg.success {
  color: #22c55e;
}

.inviti-msg.error {
  color: #ef4444;
}

@media (max-width: 640px) {
  .invito-pendente-row {
    flex-direction: column;
    align-items: stretch;
  }

  .invito-pendente-actions {
    justify-content: flex-end;
  }
}

@keyframes slideUp {
  from { opacity: 0; transform: translateY(12px); }
  to { opacity: 1; transform: translateY(0); }
}

@keyframes fadeIn {
  from { opacity: 0; }
  to { opacity: 1; }
}

@keyframes spin {
  to { transform: rotate(360deg); }
}

.modal-menu-list {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  margin-bottom: 0.5rem;
}

.modal-menu-item {
  display: flex;
  align-items: center;
  gap: 1rem;
  padding: 1rem;
  background: var(--color-bg);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-md);
  cursor: pointer;
  transition: all var(--transition-fast);
  text-align: left;
  font-family: inherit;
}

.modal-menu-item:hover {
  border-color: var(--color-primary);
  background: var(--color-slate-soft);
  transform: translateX(4px);
}

.modal-menu-icon {
  width: 44px;
  height: 44px;
  border-radius: var(--radius-md);
  display: flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
}

.modal-menu-text {
  flex: 1;
  display: flex;
  flex-direction: column;
  gap: 0.125rem;
}

.modal-menu-title {
  font-size: 1rem;
  font-weight: 700;
  color: var(--color-text);
}

.modal-menu-desc {
  font-size: 0.8125rem;
  color: var(--color-text-muted);
}

@media (max-width: 640px) {
  .responsabili {
    padding: 1.25rem;
  }
}
</style>
