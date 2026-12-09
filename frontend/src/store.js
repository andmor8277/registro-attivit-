import { ref } from 'vue'
import { isNativeApp } from './composables/useInactivity.js'

// Segnalacro di sessione del browser: dice alla guardia di rotta e al tracciante di
// inattivita' che c'e' una sessione, perche' il JWT vero sta nel cookie httpOnly e JS non
// puo' leggerlo. Non e' un segreto e non autentica niente da solo: la verifica vera resta
// il 401 del server. Sull'APK il token vero sta in localStorage ('token') perche' le sue
// chiamate sono cross-origin e il cookie SameSite=Lax non viaggerebbe.
const CHIAVE_AUTH = 'thof_auth'

const categoriaAttiva = ref(null)
const token = ref(localStorage.getItem('token') || (localStorage.getItem(CHIAVE_AUTH) ? 'sessione-cookie' : null))
const utenteAttivo = ref(null)
const stagioneCorrente = ref(null)
const societaAttiva = ref(null)
const listaSocieta = ref([])
const hideTopbar = ref(false)

function applySocietaColors(societa) {
  if (societa && societa.colore_primario) {
    document.documentElement.style.setProperty('--color-primary', societa.colore_primario)
    // Add dark and light variants
    const hex = societa.colore_primario.replace('#', '')
    const r = parseInt(hex.substring(0, 2), 16)
    const g = parseInt(hex.substring(2, 4), 16)
    const b = parseInt(hex.substring(4, 6), 16)
    const dark = `rgb(${Math.max(0, r-30)}, ${Math.max(0, g-30)}, ${Math.max(0, b-30)})`
    const light = `rgba(${r}, ${g}, ${b}, 0.3)`
    document.documentElement.style.setProperty('--color-primary-dark', dark)
    document.documentElement.style.setProperty('--color-primary-light', light)
  } else {
    // Default colors
    document.documentElement.style.setProperty('--color-primary', '#dc2626')
    document.documentElement.style.setProperty('--color-primary-dark', '#b91c1c')
    document.documentElement.style.setProperty('--color-primary-light', 'rgba(220, 38, 38, 0.3)')
  }
}

export function useStore() {
  function setCategoria(cat) {
    categoriaAttiva.value = cat
    if (cat && cat.id) {
      localStorage.setItem('categoria_id', cat.id)
      localStorage.setItem('categoria_data', JSON.stringify(cat))
    } else {
      localStorage.removeItem('categoria_id')
      localStorage.removeItem('categoria_data')
    }
  }
  function setToken(t) { 
    token.value = t; 
    if (isNativeApp()) {
      localStorage.setItem('token', t)
    } else {
      localStorage.setItem(CHIAVE_AUTH, '1')
    }
    localStorage.setItem('thof_last_activity', Date.now().toString())
  }
  function setStagioneCorrente(s) {
    stagioneCorrente.value = s
    if (s) {
      localStorage.setItem('stagione_corrente', s)
    } else {
      localStorage.removeItem('stagione_corrente')
    }
  }
  function setSocietaAttiva(s) { 
    societaAttiva.value = s 
    if (s && s.id) {
      localStorage.setItem('societa_id', s.id)
      localStorage.setItem('societa_data', JSON.stringify(s))
    } else {
      localStorage.removeItem('societa_id')
      localStorage.removeItem('societa_data')
    }
    applySocietaColors(s)
  }
  function setUtenteAttivo(u) {
    utenteAttivo.value = u
    if (u) {
      localStorage.setItem('utente_data', JSON.stringify(u))
      if (u.is_super_admin) localStorage.setItem('is_super_admin', '1')
      if (u.is_admin) localStorage.setItem('is_admin', '1')
    } else {
      localStorage.removeItem('utente_data')
      localStorage.removeItem('is_super_admin')
      localStorage.removeItem('is_admin')
    }
  }
  function setListaSocieta(list) { listaSocieta.value = list }
  function segnaUscita() {
    // Meta' di clearToken: solo cio' che la guardia di rotta vede. Svuotare anche lo store
    // reattivo mentre la pagina e' ancora montata fa ripartire i suoi watcher (es. Home su
    // societaAttiva) che rilanciano i caricamenti con la sessione gia' morta: 401 in
    // console a ogni uscita. Il resto lo pulisce clearToken, a navigazione finita.
    token.value = null
    localStorage.removeItem(CHIAVE_AUTH)
    localStorage.removeItem('token')
  }
  function clearToken() { 
    token.value = null; 
    utenteAttivo.value = null; 
    societaAttiva.value = null
    categoriaAttiva.value = null
    stagioneCorrente.value = null
    localStorage.removeItem('token')
    localStorage.removeItem(CHIAVE_AUTH)
    localStorage.removeItem('societa_id')
    localStorage.removeItem('societa_data')
    localStorage.removeItem('stagione_corrente')
    localStorage.removeItem('is_super_admin')
    localStorage.removeItem('is_admin')
    localStorage.removeItem('categoria_id')
    localStorage.removeItem('categoria_data')
    localStorage.removeItem('utente_data')
    localStorage.removeItem('thof_last_activity')
  }
  
  // ---- Ripristino da localStorage ----
  // Solo se il ref e' ancora vuoto: useStore() e' chiamato dal setup di ogni componente e
  // riscrivere qui (anche con lo stesso contenuto, ma oggetto fresco) ri-spara i watcher
  // di App.vue su utenteAttivo/societaAttiva, che rilanciano loadStagione/loadUserCategories:
  // richieste ridondanti a ogni pagina che si apre, e 401 in console quando la sessione e'
  // gia' morta (es. il ripristino che parte col montare del Login durante il logout).
  // I ref e localStorage sono comunque sempre in sync: li scrivono insieme le set*.
  if (!utenteAttivo.value) {
    const savedUtenteData = localStorage.getItem('utente_data')
    if (savedUtenteData) {
      try {
        utenteAttivo.value = JSON.parse(savedUtenteData)
      } catch {}
    }
  }

  if (!societaAttiva.value) {
    const savedSocietaData = localStorage.getItem('societa_data')
    if (savedSocietaData) {
      try {
        societaAttiva.value = JSON.parse(savedSocietaData)
        applySocietaColors(societaAttiva.value)
      } catch (e) {
        const savedSocietaId = localStorage.getItem('societa_id')
        if (savedSocietaId) {
          societaAttiva.value = { id: parseInt(savedSocietaId) }
        }
      }
    }
  }

  if (!stagioneCorrente.value) {
    const savedStagione = localStorage.getItem('stagione_corrente')
    if (savedStagione) {
      try {
        stagioneCorrente.value = parseInt(savedStagione)
      } catch {}
    }
  }

  if (!categoriaAttiva.value) {
    const savedCategoriaData = localStorage.getItem('categoria_data')
    if (savedCategoriaData) {
      try {
        categoriaAttiva.value = JSON.parse(savedCategoriaData)
      } catch (e) {
        const savedCatId = localStorage.getItem('categoria_id')
        if (savedCatId) {
          categoriaAttiva.value = { id: parseInt(savedCatId) }
        }
      }
    }
  }
  
  return { 
    categoriaAttiva, 
    token, 
    utenteAttivo, 
    stagioneCorrente, 
    societaAttiva,
    listaSocieta,
    hideTopbar,
    setCategoria, 
    setToken, 
    setUtenteAttivo,
    setStagioneCorrente, 
    setSocietaAttiva,
    setListaSocieta, 
    segnaUscita,
    clearToken 
  }
}
