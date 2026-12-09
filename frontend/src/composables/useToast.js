import { ref } from 'vue'

// Notifiche non bloccanti condivise da tutta l'app (sostituiscono gli alert() nativi,
// che fermano la pagina e hanno l'aspetto del browser e non dell'app).
// Un solo host (ToastHost.vue, montato in App.vue) legge questa lista; ogni pagina
// importa solo `toast` e chiama toast.success / toast.error / toast.info / toast.warning.
const toasts = ref([])
let prossimoId = 1

const DURATA_DEFAULT = { success: 3500, info: 4000, warning: 5000, error: 6000 }

function aggiungi(tipo, messaggio, durata) {
  if (!messaggio) return
  const id = prossimoId++
  toasts.value.push({ id, tipo, messaggio: String(messaggio) })
  // Tengo al massimo 4 notifiche a schermo: le piu' vecchie escono da sole, cosi'
  // una raffica di errori non copre tutto lo schermo.
  if (toasts.value.length > 4) toasts.value.splice(0, toasts.value.length - 4)
  const ms = durata ?? DURATA_DEFAULT[tipo] ?? 4000
  setTimeout(() => rimuovi(id), ms)
}

function rimuovi(id) {
  const i = toasts.value.findIndex(t => t.id === id)
  if (i !== -1) toasts.value.splice(i, 1)
}

export const toast = {
  success: (messaggio, durata) => aggiungi('success', messaggio, durata),
  error: (messaggio, durata) => aggiungi('error', messaggio, durata),
  info: (messaggio, durata) => aggiungi('info', messaggio, durata),
  warning: (messaggio, durata) => aggiungi('warning', messaggio, durata),
}

export function useToasts() {
  return toasts
}

export function rimuoviToast(id) {
  rimuovi(id)
}
