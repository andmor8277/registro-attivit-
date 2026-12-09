import axios from 'axios'
import { Capacitor } from '@capacitor/core'
import { isSessionExpired, recordActivity, clearActivity } from '../../composables/useInactivity.js'

const DEFAULT_PROD_API = 'https://thof.crickethouse.mywire.org/api'

export function getApiBaseUrl() {
  if (import.meta.env.VITE_API_URL) {
    return import.meta.env.VITE_API_URL
  }
  if (Capacitor.isNativePlatform()) {
    return DEFAULT_PROD_API
  }
  return '/api'
}

export const api = axios.create({ baseURL: getApiBaseUrl(), timeout: 15000 })

// Chiede al server di cancellare il cookie di sessione. Da chiamare PRIMA di ogni
// reindirizzamento verso /login (logout volontario, scadenza per inattivita'): il browser
// non ha piu' il JWT in localStorage da togliere, il cookie httpOnly lo cancella solo il
// server. Restituisce la promessa (mai reject): chi puo' aspettare la aspetti — se il
// push verso /login parte prima che la cancellazione sia processata, il getMe del Login
// montato dopo trova il cookie ancora vivo, si crede "gia' loggato" e rispedisce in Home
// dove i caricamenti partono col cookie ormai morto (misurato: 4 x 401 in console).
// fetch e non l'istanza `api` perche' il suo intercettore sul 401 reindirizzerebbe a sua
// volta, e un logout con sessione gia' morta non deve produrre nessun effetto a schermo.
export function scollegaSessioneRemota() {
  try {
    return fetch(`${getApiBaseUrl()}/auth/logout`, { method: 'POST', keepalive: true }).catch(() => {})
  } catch (e) {
    return Promise.resolve()
  }
}

api.interceptors.request.use(config => {
  if (isSessionExpired()) {
    scollegaSessioneRemota()
    localStorage.removeItem('token')
    localStorage.removeItem('thof_auth')
    localStorage.removeItem('societa_id')
    localStorage.removeItem('societa_data')
    localStorage.removeItem('utente_data')
    clearActivity()
    if (!window.location.pathname.includes('/login')) {
      window.location.href = '/login?session_expired=1'
    }
    return Promise.reject(new Error('Sessione scaduta per inattività'))
  }
  // Bearer solo sull'APK: il suo WebView chiama l'API cross-origin e il cookie SameSite=Lax
  // non viaggerebbe. Nel browser nessun header: il cookie thof_session parte da solo sulle
  // richieste same-origin, ed e' l'unica copia del JWT che lo script non puo' leggere.
  if (Capacitor.isNativePlatform()) {
    const token = localStorage.getItem('token')
    if (token) config.headers.Authorization = `Bearer ${token}`
  }
  const activeSocietaId = localStorage.getItem('societa_id')
  if (activeSocietaId) {
    config.headers['X-Societa-Id'] = activeSocietaId
  }
  recordActivity()
  return config
})

api.interceptors.response.use(
  response => response,
  error => {
    if (error.response?.status === 401) {
      localStorage.removeItem('token')
      localStorage.removeItem('thof_auth')
      localStorage.removeItem('societa_id')
      localStorage.removeItem('societa_data')
      localStorage.removeItem('utente_data')
      clearActivity()
      if (!window.location.pathname.includes('/login')) {
        window.location.href = '/login'
      }
    }
    // Il backend blocca ogni rotta con 403 finche' la password temporanea non e' sostituita.
    // Due motivi per gestirlo qui e non pagina per pagina: le schermate che mostrano
    // e.response.data.detail stamperebbero "[object Object]", e il modal dovrebbe aprirsi solo
    // se il flag era gia' nel profilo caricato, cosa che non succede a chi aveva la sessione
    // aperta prima del reset.
    const dettaglio = error.response?.status === 403 ? error.response.data?.detail : null
    if (dettaglio && dettaglio.code === 'PASSWORD_DA_CAMBIARE') {
      error.response.data.detail = dettaglio.message || 'Devi cambiare la password prima di continuare.'
      window.dispatchEvent(new CustomEvent('thof:password-da-cambiare'))
    }
    return Promise.reject(error)
  }
)

export const apiPublic = axios.create({ baseURL: getApiBaseUrl(), timeout: 15000 })

export function getUploadUrl(path) {
  if (!path) return ''
  if (path.startsWith('http://') || path.startsWith('https://')) return path
  let cleanPath = path.startsWith('/') ? path : `/${path}`
  if (!cleanPath.startsWith('/uploads/')) {
    cleanPath = `/uploads${cleanPath}`
  }
  if (Capacitor.isNativePlatform()) {
    return `https://thof.crickethouse.mywire.org${cleanPath}`
  }
  return cleanPath
}
