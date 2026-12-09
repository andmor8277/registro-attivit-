import { ref } from 'vue'

// Modale di conferma condivisa (sostituisce i confirm() nativi del browser).
// Una sola istanza (ConfirmDialog.vue, montato in App.vue) legge questo stato;
// ogni pagina importa `conferma` e fa `if (!(await conferma({...}))) return`.
// E' asincrona perche' una modale non puo' essere sincrona come window.confirm:
// le funzioni che la chiamano devono quindi essere async (quasi tutte lo sono gia',
// perche' fanno chiamate API).

const stato = ref(null)

export function conferma(opzioni = {}) {
  return new Promise(resolve => {
    // Se una conferma era gia' aperta, la chiudiamo come "annullata": due modali
    // sovrapposte lascerebbero la prima promessa appesa per sempre.
    if (stato.value) {
      const vecchia = stato.value
      stato.value = null
      vecchia.resolve(false)
    }
    stato.value = {
      titolo: opzioni.titolo || 'Conferma',
      messaggio: opzioni.messaggio || '',
      confermaLabel: opzioni.confermaLabel || 'Conferma',
      annullaLabel: opzioni.annullaLabel || 'Annulla',
      pericoloso: !!opzioni.pericoloso,
      resolve,
    }
  })
}

export function rispondiConferma(si) {
  if (!stato.value) return
  const corrente = stato.value
  stato.value = null
  corrente.resolve(!!si)
}

export function usaStatoConferma() {
  return stato
}
