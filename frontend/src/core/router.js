import { createRouter, createWebHistory } from 'vue-router'
import { useStore } from '../store.js'
import { getMe } from './api/auth.js'
import { isSessionExpired, clearActivity, recordActivity, sessionePresente } from '../composables/useInactivity.js'
import { scollegaSessioneRemota } from './api/client.js'
import { checkAppVersion } from './versionCheck.js'

const store = useStore()

const RUOLI = {
  segreteria: ['segreteria', 'admin', 'super_admin'],
  infermeria: ['infermeria', 'segreteria', 'admin', 'super_admin'],
  certificati: ['infermeria', 'segreteria', 'admin', 'super_admin', 'mister'],
  scouting: ['scouting', 'admin', 'super_admin'],
  responsabili: ['admin', 'super_admin'],
  gestioneSquadre: ['admin', 'super_admin'],
  admin: ['admin', 'super_admin'],
  superAdmin: ['super_admin']
}

let userPromise = null

export async function caricaUtente(force = false) {
  if (!force && store.utenteAttivo.value) return store.utenteAttivo.value
  if (!sessionePresente()) return null
  if (!userPromise) {
    userPromise = (async () => {
      let lastErr = null
      for (let attempt = 0; attempt < 2; attempt++) {
        try {
          const res = await getMe()
          store.setUtenteAttivo(res.data)
          return res.data
        } catch (err) {
          lastErr = err
          if (err.response?.status === 401) {
            throw err
          }
          if (attempt === 0) {
            await new Promise(r => setTimeout(r, 600))
          }
        }
      }
      throw lastErr
    })().finally(() => {
      userPromise = null
    })
  }
  return userPromise
}

function haRuolo(user, roles = []) {
  if (!roles || roles.length === 0) return true
  if (!user) return false
  const isSuperAdmin = user.is_super_admin || user.ruolo === 'super_admin'
  if (isSuperAdmin && roles.includes('super_admin')) return true
  if (user.is_admin && roles.includes('admin')) return true
  if (user.ruolo && roles.includes(user.ruolo)) return true
  return false
}

export const router = createRouter({
  history: createWebHistory(),
  routes: [
    { path: '/login', component: () => import('../features/auth/Login.vue'), name: 'login', meta: { title: 'Accesso' } },
    { path: '/', component: () => import('../features/home/Home.vue'), name: 'home', meta: { requiresAuth: true, title: 'Panoramica' } },
    { path: '/allenatori', component: () => import('../features/allenatori/Allenatori.vue'), name: 'allenatori', meta: { requiresAuth: true, roles: RUOLI.gestioneSquadre, title: 'Allenatori' } },
    { path: '/responsabili', component: () => import('../features/allenatori/Responsabili.vue'), name: 'responsabili', meta: { requiresAuth: true, roles: RUOLI.responsabili, title: 'Responsabili' } },
    { path: '/responsabili/categorie', component: () => import('../features/allenatori/ResponsabiliCategoria.vue'), name: 'responsabili-categorie', meta: { requiresAuth: true, roles: RUOLI.responsabili, title: 'Categorie e responsabili' } },
    { path: '/responsabili/partite', component: () => import('../features/partite/ProgrammazionePartite.vue'), name: 'responsabili-partite', meta: { requiresAuth: true, roles: RUOLI.responsabili, title: 'Programmazione partite' } },
    { path: '/responsabili/spogliatoi', component: () => import('../features/partite/Spogliatoi.vue'), name: 'responsabili-spogliatoi', meta: { requiresAuth: true, roles: RUOLI.responsabili, title: 'Spogliatoi' } },
    // Tornei: la stessa componente Tornei.vue serve due ingressi. Qui il responsabile (admin)
    // crea tornei e calendari; la rotta /tornei/:id qui sotto e' l'ingresso dei mister.
    { path: '/responsabili/tornei', component: () => import('../features/partite/Tornei.vue'), name: 'responsabili-tornei', meta: { requiresAuth: true, roles: RUOLI.responsabili, title: 'Programmazione tornei' } },
    { path: '/responsabili/presenze-allenatori', component: () => import('../features/allenatori/PresenzeAllenatori.vue'), name: 'responsabili-presenze-allenatori', meta: { requiresAuth: true, roles: RUOLI.responsabili, title: 'Presenze allenatori' } },
    { path: '/scelta/:id', component: () => import('../features/home/Scelta.vue'), name: 'scelta', meta: { requiresAuth: true, title: 'Categoria' } },
    { path: '/registro/:id', component: () => import('../features/presenze/Registro.vue'), name: 'registro', meta: { requiresAuth: true, title: 'Registro presenze' } },
    { path: '/convocazioni/:id', component: () => import('../features/partite/Convocazioni.vue'), name: 'convocazioni', meta: { requiresAuth: true, title: 'Convocazioni' } },
    { path: '/dati/:id', component: () => import('../features/segreteria/DatiMatricole.vue'), name: 'dati-matricole', meta: { requiresAuth: true, title: 'Dati e matricole' } },
    { path: '/liste-tornei/:id', component: () => import('../features/partite/ListeTornei.vue'), name: 'liste-tornei', meta: { requiresAuth: true, title: 'Liste tornei' } },
    // "Convocazioni Tornei" per i mister: stessa componente di /responsabili/tornei, in sola
    // lettura perche' il livello di modifica lo decide il ruolo dentro Tornei.vue, non la rotta.
    // requiresAuth senza roles: come /convocazioni/:id, la visibilita' la da' la card in Scelta.vue
    // e il filtro di societa' lo fa il backend.
    { path: '/tornei/:id', component: () => import('../features/partite/Tornei.vue'), name: 'tornei-categoria', meta: { requiresAuth: true, title: 'Convocazioni tornei' } },
    // Il torneo interno ha una pagina sua: squadre estratte, risultati e classifica non hanno
    // niente a che vedere con l'interfaccia dei tornei esterni (iscrizioni, liste, sezioni).
    // Il backend distingue un interno con is_interno; qui entra chi arriva dal banner del
    // Registro o dalla striscia degli interni recenti.
    { path: '/torneo-interno/:id', component: () => import('../features/partite/TorneoInterno.vue'), name: 'torneo-interno', meta: { requiresAuth: true, title: 'Torneo interno' } },
    { path: '/allenamenti/:id', component: () => import('../features/allenamenti/Allenamenti.vue'), name: 'allenamenti', meta: { requiresAuth: true, title: 'Allenamenti' } },
    { path: '/scheda-allenamento/:id', component: () => import('../features/allenamenti/SchedaAllenamento.vue'), name: 'scheda-allenamento', meta: { requiresAuth: true, title: 'Scheda allenamento' } },
    { path: '/admin', component: () => import('../features/admin/Admin.vue'), name: 'admin', meta: { requiresAuth: true, roles: RUOLI.superAdmin, title: 'Gestione utenti' } },
    { path: '/admin/societa', component: () => import('../features/admin/Societa.vue'), name: 'societa', meta: { requiresAuth: true, roles: RUOLI.admin, title: 'Gestione società' } },
    { path: '/reportistica/:id', component: () => import('../features/reportistica/Reportistica.vue'), name: 'reportistica', meta: { requiresAuth: true, title: 'Reportistica' } },
    { path: '/segreteria', component: () => import('../features/segreteria/Segreteria.vue'), name: 'segreteria', meta: { requiresAuth: true, roles: RUOLI.segreteria, title: 'Segreteria' } },
    { path: '/segreteria/scheda/:id', component: () => import('../features/segreteria/SchedaGiocatore.vue'), name: 'scheda-giocatore', meta: { requiresAuth: true, roles: RUOLI.segreteria, title: 'Scheda giocatore' } },
    { path: '/segreteria/:id', component: () => import('../features/segreteria/SegreteriaCategoria.vue'), name: 'segreteria-categoria', meta: { requiresAuth: true, roles: RUOLI.segreteria, title: 'Segreteria categoria' } },
    { path: '/valutazioni/:id', component: () => import('../features/segreteria/Valutazioni.vue'), name: 'valutazioni', meta: { requiresAuth: true, title: 'Valutazioni' } },
    { path: '/infermeria', component: () => import('../features/infermeria/Infermeria.vue'), name: 'infermeria', meta: { requiresAuth: true, roles: RUOLI.infermeria, title: 'Infermeria' } },
    { path: '/infermeria/certificati', component: () => import('../features/infermeria/CertificatoMedico.vue'), name: 'certificati', meta: { requiresAuth: true, roles: RUOLI.certificati, title: 'Certificati medici' } },
    { path: '/infermeria/infortunati', component: () => import('../features/infermeria/Infortunati.vue'), name: 'infortunati', meta: { requiresAuth: true, roles: RUOLI.infermeria, title: 'Infortunati' } },
    { path: '/scouting', component: () => import('../features/scouting/Scouting.vue'), name: 'scouting', meta: { requiresAuth: true, roles: RUOLI.scouting, title: 'Scouting' } },
    { path: '/segreteria/openday', component: () => import('../features/segreteria/Openday.vue'), name: 'openday', meta: { requiresAuth: true, roles: RUOLI.segreteria, title: 'Open day' } },
    { path: '/segreteria/presenze', component: () => import('../features/segreteria/PresenzeSegreteria.vue'), name: 'presenze-segreteria', meta: { requiresAuth: true, roles: RUOLI.segreteria, title: 'Presenze segreteria' } },
    { path: '/form-iscrizione', component: () => import('../features/auth/FormOnlineIscrizione.vue'), name: 'form-iscrizione', meta: { title: 'Iscrizione online' } },
    { path: '/registrazione', component: () => import('../features/auth/Registrazione.vue'), name: 'registrazione', meta: { title: 'Registrazione' } }
  ]
})

router.beforeEach(async (to, from, next) => {
  // Nel browser il JWT sta nel cookie httpOnly: qui si guarda il segnalacro thof_auth
  // (o il token dell'APK). La verifica vera resta il 401 del server.
  const loggato = sessionePresente()

  if (loggato && isSessionExpired()) {
    // Anche qui si aspetta il server: la navigazione e' SPA, il Login montato subito dopo
    // interroga /auth/me e senza l'attesa vincerebbe la corsa col cookie ancora vivo. Qui
    // basta il marker: il 401 che il Login ricevera' fa gia' clearToken (svuotamento
    // completo a smontaggio della pagina precedente avvenuto).
    await scollegaSessioneRemota()
    store.segnaUscita()
    clearActivity()
    return next('/login?session_expired=1')
  }

  if (loggato) {
    recordActivity()
  }

  let user = store.utenteAttivo.value
  const isSuperAdmin = user?.is_super_admin || user?.ruolo === 'super_admin'

  if (to.meta.requiresAuth && !loggato) return next('/login')
  if (to.path === '/login' && loggato && !isSuperAdmin && !to.query.selezione && !to.query.invito) return next('/')

  if (to.meta.requiresAuth && loggato && !user) {
    try {
      user = await caricaUtente()
    } catch (err) {
      if (err?.response?.status === 401) {
        store.clearToken()
        return next('/login')
      }
      // Se è un errore di rete o temporaneo e abbiamo utente in cache, usalo
      if (store.utenteAttivo.value) {
        user = store.utenteAttivo.value
      } else {
        return next('/login')
      }
    }
  }

  if (!haRuolo(user, to.meta.roles)) return next('/')

  if (to.path === '/') {
    if (user?.ruolo === 'segreteria') return next('/segreteria')
    if (user?.ruolo === 'infermeria') return next('/infermeria')
    if (user?.ruolo === 'scouting') return next('/scouting')
  }

  // Controllo automatico nuova versione ad ogni cambio rotta
  checkAppVersion()

  next()
})

// Titolo del tab del browser per rotta: con dieci schede aperte "THOF - The Home of Football"
// non dice quale pagina e' quale.
router.afterEach((to) => {
  document.title = to.meta?.title ? `${to.meta.title} · THOF` : 'THOF - The Home of Football'
})

// Gestione trasparente dei nuovi deploy (evita errori di chunk mancanti ricaricando l'app)
router.onError((error, to) => {
  const isChunkError = error?.message && (
    error.message.includes('Failed to fetch dynamically imported module') ||
    error.message.includes('Importing a module script failed') ||
    error.message.includes('error loading dynamically imported module') ||
    error.message.includes('Loading chunk')
  )
  if (isChunkError) {
    console.warn('[THOF] Modulo non trovato a seguito di deploy. Ricarico la pagina...', error)
    window.location.href = to.fullPath
  }
})

