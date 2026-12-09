// Estrae un messaggio leggibile da un errore axios, in un solo posto.
// Prima ogni pagina faceva `e.response?.data?.detail || 'Errore generico'` a modo suo:
// dettagli oggetto stampavano "[object Object]" e i messaggi non erano uniformi.
export function msgErrore(e, fallback = 'Si è verificato un errore. Riprova.') {
  const dettaglio = e?.response?.data?.detail
  if (typeof dettaglio === 'string' && dettaglio) return dettaglio
  // Il 403 PASSWORD_DA_CAMBIARE viene riscritto dall'interceptor come stringa (coperto sopra);
  // altri dettagli strutturati espongono almeno `message`.
  if (dettaglio && typeof dettaglio === 'object' && dettaglio.message) return dettaglio.message
  const messaggio = e?.response?.data?.message
  if (typeof messaggio === 'string' && messaggio) return messaggio
  if (e?.message && !e?.response) return `Errore di connessione: ${e.message}`
  return fallback
}
