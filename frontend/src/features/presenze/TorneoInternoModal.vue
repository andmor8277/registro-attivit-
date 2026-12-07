<!-- La modale del torneo interno: dalle presenze di OGGI alle squadre sul campo.

     Perche' e' un componente a parte e non roba dentro Registro.vue: il registro e' gia' 1900 righe
     e questa cosa ha un proprio ciclo di vita (carica presenti+valutazioni+gruppi, bilancia, crea
     torneo) che con il registro non condivide niente se non la categoria. Il registro le passa solo
     la categoria e resta fuori.

     Il flusso che il titolare ha chiesto:
       - i presenti sono le righe di registro di OGGI con codice X (chi ha R e' in un'altra
         categoria oggi, chi ha AG/AI/I non c'e'; le presenze dei portieri arrivano gia' nel mese
         per read-through dal backend, quindi contano come gli altri);
       - il numero di squadre lo propone l'app (quante ne riempiono i presenti con la modalita'
         scelta) ma lo decide il mister;
       - "Distribuisci automaticamente" bilancia con le schede valutative (media delle skill 1-3,
         chi non ha valutazioni prende la media della categoria) e mette un portiere per squadra
         quando possibile; da li' TUTTO e' modificabile a mano, perche' la composizione la sa il
         mister, non l'algoritmo;
       - la creazione e' UNA chiamata: il backend crea torneo, squadre e calendario andata insieme.
-->
<template>
  <Teleport to="body">
    <div v-if="show" class="modal-overlay" @click.self="chiudi">
      <div class="modal modal-torneo-interno">
        <div class="modal-header">
          <h3>Torneo del giorno</h3>
          <span class="modal-date">{{ dataLabel }}</span>
          <button class="btn-close-modal" @click="chiudi" title="Chiudi">✕</button>
        </div>

        <div class="modal-body">
          <div v-if="caricamento" class="stato">Carico presenti, valutazioni e gruppi…</div>
          <div v-else-if="erroreCaricamento" class="pill-errore">{{ erroreCaricamento }}</div>

          <template v-else>
            <!-- i presenti: la premessa di tutto. Se oggi nessuno ha firmato, non c'e' torneo -->
            <div class="pill-riepilogo">
              <strong>{{ presenti.length }}</strong> presenti oggi con codice X
              <span v-if="nPortieri" class="portieri-count">· {{ nPortieri }} portier{{ nPortieri === 1 ? 'e' : 'i' }}</span>
            </div>
            <div v-if="!presenti.length" class="pill-errore">
              Nessun presente oggi: segna le presenze prima di creare il torneo
            </div>

            <div class="campo-riga">
              <label for="ti-nome">Nome del torneo</label>
              <input id="ti-nome" v-model="nome" type="text" maxlength="120" />
            </div>

            <div class="campo-riga">
              <label>Modalità (giocatori per squadra)</label>
              <div class="modalita-toggle" role="group" aria-label="Modalità del torneo">
                <button v-for="m in [7, 9, 11]" :key="m" type="button"
                        :class="{ attiva: perSquadra === m }" @click="cambiaModalita(m)">
                  {{ m }} contro {{ m }}
                </button>
              </div>
            </div>

            <div class="campo-riga due-colonne">
              <div>
                <label for="ti-squadre">Numero di squadre</label>
                <select id="ti-squadre" v-model.number="nSquadre">
                  <option v-for="opt in opzioniSquadre" :key="opt" :value="opt">
                    {{ opt }} squadre{{ opt === proposta.n ? ' — consigliate' : '' }}
                  </option>
                </select>
              </div>
              <div>
                <label for="ti-ora">Prima gara alle</label>
                <input id="ti-ora" v-model="oraInizio" type="time" />
              </div>
            </div>

            <div class="campo-riga due-colonne">
              <div>
                <label for="ti-scaglione">Minuti fra le gare</label>
                <input id="ti-scaglione" v-model.number="scaglione" type="number" min="5" max="240" step="5" />
              </div>
              <div>
                <label for="ti-campo">Campo (opzionale)</label>
                <input id="ti-campo" v-model="campo" type="text" maxlength="120" placeholder="es. Campo 1" />
              </div>
            </div>

            <div v-if="proposta.avviso" class="pill-avviso">{{ proposta.avviso }}</div>

            <div class="azioni-bilanciamento">
              <button class="btn-distribuisci" type="button" @click="distribuisci"
                      :disabled="!presenti.length">
                Distribuisci automaticamente (bilanciato con le valutazioni)
              </button>
              <span class="hint">Poi sposti chi vuoi a mano: la composizione la decidi tu</span>
            </div>

            <div v-if="avvisiDistribuzione.length || avvisiBilanciamento.length" class="avvisi">
              <div v-for="(a, i) in [...avvisiDistribuzione, ...avvisiBilanciamento]" :key="i" class="pill-avviso">{{ a }}</div>
            </div>

            <!-- i presenti, uno per riga: squadra di destinazione e riserva. E' la parte che rende
                 "scelgo io" vero: il bilanciamento precompila, qui si corregge -->
            <div v-if="presenti.length" class="lista-presenti">
              <div class="lista-titolo">Presenti di oggi</div>
              <div v-for="p in presenti" :key="p.id" class="riga-presente">
                <span class="nome">
                  {{ p.cognome }} {{ p.nome }}
                  <span v-if="ePortiere(p.id)" class="badge-portiere" title="Portiere">P</span>
                </span>
                <span class="punteggio" :class="{ neutro: punteggioDi(p.id).neutro }"
                      :title="punteggioDi(p.id).neutro ? 'Senza valutazioni: media della categoria' : 'Media delle valutazioni (1-3)'">
                  {{ punteggioTesto(p.id) }}
                </span>
                <select class="sel-squadra" :aria-label="'Squadra di ' + p.cognome"
                        v-model="assegnazioni[p.id].squadra">
                  <option :value="-1">Fuori</option>
                  <option v-for="(s, i) in nomiSquadre" :key="i" :value="i">{{ s }}</option>
                </select>
                <label class="riserva-toggle" v-if="assegnazioni[p.id].squadra >= 0">
                  <input type="checkbox" v-model="assegnazioni[p.id].riserva" /> ris.
                </label>
              </div>
            </div>

            <!-- l'anteprima: quello che il backend salvera'. Il punteggio medio per squadra e'
                 cio' che rende visibile l'equilibrio (o il suo assenza) PRIMA di premere Crea -->
            <div v-if="squadreAnteprima.length" class="anteprima">
              <div class="lista-titolo">Le squadre che verranno create</div>
              <div class="griglia-squadre">
                <div v-for="(s, i) in squadreAnteprima" :key="i" class="card-squadra"
                     :class="{ vuota: !s.giocatori.length }">
                  <div class="card-testata">
                    <input class="input-nome-squadra" v-model="nomiSquadre[i]" :aria-label="'Nome squadra ' + (i + 1)" />
                    <span class="media" :title="'Somma punteggi: ' + s.somma.toFixed(1)">{{ s.media.toFixed(1) }}</span>
                  </div>
                  <div v-if="!s.giocatori.length" class="squadra-vuota">nessun giocatore</div>
                  <div v-for="g in s.giocatori" :key="g.persona_id" class="giocatore"
                       :class="{ riserva: g.riserva }">
                    <span v-if="g.portiere" class="badge-portiere" title="Portiere">P</span>
                    <span class="g-nome">{{ nomeDi(g.persona_id) }}</span>
                    <span v-if="g.riserva" class="badge-riserva">ris.</span>
                  </div>
                </div>
              </div>
            </div>

            <div v-if="errore" class="pill-errore">{{ errore }}</div>
          </template>
        </div>

        <div class="modal-footer">
          <button class="btn-annulla" @click="chiudi" :disabled="salvataggio">Annulla</button>
          <button class="btn-crea" @click="crea" :disabled="salvataggio || !puoCreare">
            {{ salvataggio ? 'Creo il torneo…' : 'Crea torneo e calendario' }}
          </button>
        </div>
      </div>
    </div>
  </Teleport>
</template>

<script setup>
import { ref, computed, watch } from 'vue'
import { useStore } from '../../store.js'
import { getRegistroMese, getPersone, getGruppi } from '../../api/index.js'
import { getValutazioni } from '../../api/index.js'
import { creaTorneoInterno } from '../../api/index.js'
import { getLocalDateStr } from '../../core/utils/date.js'
import { bilanciaSquadre, punteggioValutazione, punteggioNeutro, propostaSquadre, nomiSquadreDefault } from '../../core/utils/bilanciamento.js'

const props = defineProps({
  show: { type: Boolean, default: false },
  categoriaId: { type: Number, required: true },
})
const emit = defineEmits(['close', 'creato'])
const { societaAttiva } = useStore()

const caricamento = ref(false)
const erroreCaricamento = ref('')
const errore = ref('')
const salvataggio = ref(false)

const nome = ref('')
const perSquadra = ref(7)
const nSquadre = ref(2)
const oraInizio = ref('15:00')
const scaglione = ref(40)
const campo = ref('')

const presenti = ref([])          // [{id, cognome, nome, gruppo_id}]
const punteggi = ref({})          // persona_id -> { valore, neutro }
const portieriIds = ref([])
const assegnazioni = ref({})      // persona_id -> { squadra: -1..n-1, riserva: bool }
// Gli avvisi dell'ultima distribuzione (portieri che non bastano, squadre incomplete): senza,
// una squadra resterebbe senza portiere SILENZIOSAMENTE, che e' esattamente cio' che il
// titolare ha chiesto di non fare ("casomai l'avviso lo dice")
const avvisiDistribuzione = ref([])

// La data del torneo e' OGGI (il torneo del giorno), in data LOCALE: toISOString sarebbe UTC e
// la sera conterebbe il giorno dopo
const dataGiorno = getLocalDateStr()
const dataLabel = computed(() => {
  const [a, m, g] = dataGiorno.split('-')
  return `${g}/${m}/${a}`
})

const proposta = computed(() => propostaSquadre(presenti.value.length, perSquadra.value))
const opzioniSquadre = computed(() => {
  const max = Math.max(2, Math.floor(presenti.value.length / 2))
  const lista = []
  for (let i = 2; i <= Math.max(proposta.value.n, Math.min(max, proposta.value.n + 2)); i++) lista.push(i)
  return lista
})
const nomiSquadre = ref([])

watch(nSquadre, n => {
  // I nomi seguono il numero di squadre, ma un nome scritto a mano non si perde: si tengono i
  // primi n, e quelli in piu' tornano al default
  const attuali = nomiSquadre.value.slice(0, n)
  nomiSquadre.value = [...attuali, ...nomiSquadreDefault(n).slice(attuali.length)]
  // Le assegnazioni che puntano a squadre che non esistono piu' tornano "Fuori", non spariscono
  for (const id of Object.keys(assegnazioni.value)) {
    if (assegnazioni.value[id].squadra >= n) assegnazioni.value[id].squadra = -1
  }
})

function cambiaModalita(m) {
  perSquadra.value = m
  nSquadre.value = proposta.value.n
}

const ePortiere = id => portieriIds.value.includes(id)
const punteggioDi = id => punteggi.value[id] || { valore: 0, neutro: true }
const punteggioTesto = id => {
  const p = punteggioDi(id)
  return p.neutro ? `${p.valore.toFixed(1)}?` : p.valore.toFixed(1)
}
const nomeDi = id => {
  const p = presenti.value.find(x => x.id === id)
  return p ? `${p.cognome} ${p.nome}` : `#${id}`
}

const nPortieri = computed(() => portieriIds.value.length)

const avvisiBilanciamento = computed(() => {
  const avvisi = []
  const n = nSquadre.value
  const conSquadra = presenti.value.filter(p => assegnazioni.value[p.id]?.squadra >= 0)
  const portieriFuori = portieriIds.value.filter(id => (assegnazioni.value[id]?.squadra ?? -1) < 0)
  if (portieriFuori.length) {
    avvisi.push(`${portieriFuori.length} portier${portieriFuori.length === 1 ? 'e e' : 'i sono'} fuori dalle squadre`)
  }
  const vuote = []
  for (let i = 0; i < n; i++) {
    const titolari = conSquadra.filter(p => assegnazioni.value[p.id].squadra === i && !assegnazioni.value[p.id].riserva)
    if (!titolari.length) vuote.push(nomiSquadre.value[i] || `Squadra ${i + 1}`)
  }
  if (vuote.length && conSquadra.length) {
    avvisi.push(`Squadre senza nessun titolare: ${vuote.join(', ')}`)
  }
  if (conSquadra.length && conSquadra.length < 2) {
    avvisi.push('Servono almeno due squadre con un giocatore ciascuna')
  }
  return avvisi
})

const puoCreare = computed(() => {
  const conSquadra = presenti.value.filter(p => assegnazioni.value[p.id]?.squadra >= 0)
  if (conSquadra.length < 2) return false
  const usate = new Set(conSquadra.map(p => assegnazioni.value[p.id].squadra))
  return usate.size >= 2
})

const squadreAnteprima = computed(() => {
  const n = nSquadre.value
  const out = []
  for (let i = 0; i < n; i++) {
    const giocatori = presenti.value
      .filter(p => assegnazioni.value[p.id]?.squadra === i)
      .map(p => ({
        persona_id: p.id,
        riserva: !!assegnazioni.value[p.id].riserva,
        portiere: ePortiere(p.id),
      }))
    const valori = giocatori.filter(g => !g.riserva).map(g => punteggioDi(g.persona_id).valore)
    const somma = valori.reduce((a, b) => a + b, 0)
    out.push({ giocatori, somma, media: valori.length ? somma / valori.length : 0 })
  }
  return out
})

const nomiSquadrePayload = computed(() =>
  squadreAnteprima.value.map((s, i) => (nomiSquadre.value[i] || '').trim() || nomiSquadreDefault(nSquadre.value)[i]))

async function carica() {
  caricamento.value = true
  erroreCaricamento.value = ''
  errore.value = ''
  try {
    const [anno, mese] = dataGiorno.split('-').map(Number)
    const [righe, personeRaw, valutazioniRaw, gruppiRaw] = await Promise.all([
      getRegistroMese(props.categoriaId, anno, mese),
      getPersone(props.categoriaId),
      getValutazioni(props.categoriaId),
      getGruppi(props.categoriaId).catch(() => []),
    ])
    const righeGiorno = (Array.isArray(righe) ? righe : (righe?.data || []))
      .filter(r => String(r.data).startsWith(dataGiorno) && r.codice === 'X')
    const idPresenti = new Set(righeGiorno.map(r => r.persona_id))

    const persone = (Array.isArray(personeRaw) ? personeRaw : (personeRaw?.data || []))
      .filter(p => idPresenti.has(p.id))
      .sort((a, b) => (a.cognome || '').localeCompare(b.cognome || ''))
    presenti.value = persone

    // Il punteggio: media delle skill compilate; chi non ha valutazioni prende la media dei
    // valutati della categoria, e lo dico con il "?" accanto al numero
    const valutazioni = Array.isArray(valutazioniRaw) ? valutazioniRaw : (valutazioniRaw?.data || [])
    const neutro = punteggioNeutro(valutazioni)
    const mappa = {}
    for (const p of persone) {
      const v = punteggioValutazione(valutazioni.find(v => v.persona_id === p.id))
      mappa[p.id] = v == null ? { valore: neutro, neutro: true } : { valore: v, neutro: false }
    }
    punteggi.value = mappa

    // I portieri: il gruppo che si chiama "portieri" (stesso criterio del read-through del
    // backend, che confronta LOWER(nome) = 'portieri')
    const gruppi = (Array.isArray(gruppiRaw) ? gruppiRaw : (gruppiRaw?.data || []))
      .filter(g => g && g.id != null && String(g.nome || '').toLowerCase().includes('portier'))
    const idGruppi = new Set(gruppi.map(g => g.id))
    portieriIds.value = persone.filter(p => idGruppi.has(p.gruppo_id)).map(p => p.id)

    nome.value = `Torneo interno ${dataLabel.value}`
    nSquadre.value = proposta.value.n
    nomiSquadre.value = nomiSquadreDefault(nSquadre.value)
    const a = {}
    for (const p of persone) a[p.id] = { squadra: -1, riserva: false }
    assegnazioni.value = a
  } catch (e) {
    erroreCaricamento.value = 'Caricamento fallito: ' + (e?.response?.data?.detail || e.message)
  } finally {
    caricamento.value = false
  }
}

watch(() => props.show, s => { if (s) carica() })

function distribuisci() {
  const esito = bilanciaSquadre({
    persone: presenti.value,
    punteggi: punteggi.value,
    portieriIds: portieriIds.value,
    nSquadre: nSquadre.value,
    perSquadra: perSquadra.value,
    nomi: nomiSquadre.value,
  })
  const a = {}
  for (const p of presenti.value) a[p.id] = { squadra: -1, riserva: false }
  esito.squadre.forEach((s, i) => {
    for (const g of s.giocatori) a[g.persona_id] = { squadra: i, riserva: !!g.riserva }
  })
  assegnazioni.value = a
  avvisiDistribuzione.value = esito.avvisi
}

function chiudi() {
  if (!salvataggio.value) emit('close')
}

async function crea() {
  errore.value = ''
  const squadre = squadreAnteprima.value
    .map((s, i) => ({
      nome: nomiSquadrePayload.value[i],
      giocatori: s.giocatori.map(g => ({ persona_id: g.persona_id, riserva: g.riserva })),
    }))
    .filter(s => s.giocatori.length)
  if (squadre.length < 2) {
    errore.value = 'Servono almeno due squadre con un giocatore ciascuna'
    return
  }
  salvataggio.value = true
  try {
    const descrizione = `Torneo interno a ${perSquadra.value} generato dalle presenze del ${dataLabel.value}`
    const res = await creaTorneoInterno({
      nome: (nome.value || '').trim(),
      categoria_id: props.categoriaId,
      societa_id: societaAttiva.value?.id,
      data: dataGiorno,
      ora_inizio: oraInizio.value || null,
      scaglione_minuti: scaglione.value,
      campo: (campo.value || '').trim() || null,
      descrizione,
      squadre,
    })
    emit('creato', res?.data || res)
  } catch (e) {
    errore.value = 'Creazione fallita: ' + (e?.response?.data?.detail || e.message)
  } finally {
    salvataggio.value = false
  }
}
</script>

<style scoped>
/* L'overlay e il box: DEVONO stare qui e non in Registro.vue, perche' la modale e' Teleportata
   fuori dall'albero del registro e gli stili scoped di Registro non la raggiungono (l'elemento
   teleported porta il data-v di QUESTO componente). Senza queste regole la modale si rende come
   blocco in fondo al body, sotto tutta la pagina: il click "non fa niente" anche se nel DOM c'e'.
   E' lo stesso pattern di SchedaAllenamento.vue e Allenatori.vue, che definiscono entrambe qui. */
.modal-overlay {
  position: fixed;
  inset: 0;
  background: rgba(0, 0, 0, 0.6);
  display: flex;
  align-items: center;
  justify-content: center;
  z-index: 1000;
  padding: 1rem;
  animation: ti-fadeIn 0.2s ease-out;
  backdrop-filter: blur(8px);
}

@keyframes ti-fadeIn {
  from { opacity: 0; }
  to { opacity: 1; }
}

@keyframes ti-scaleIn {
  from { opacity: 0; transform: scale(0.9) translateY(10px); }
  to { opacity: 1; transform: scale(1) translateY(0); }
}

.modal {
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 24px;
  width: 100%;
  box-shadow: 0 25px 60px rgba(22, 24, 29, 0.25);
  animation: ti-scaleIn 0.3s ease-out;
  overflow: hidden;
}

.modal-torneo-interno { max-width: 640px; max-height: 90vh; display: flex; flex-direction: column; }
.modal-header { display: flex; align-items: center; gap: 10px; padding: 14px 18px; border-bottom: 1px solid var(--color-border); }
.modal-header h3 { margin: 0; font-size: 1.05rem; }
.modal-date { color: var(--color-text-secondary); font-size: 0.9rem; }
.btn-close-modal { margin-left: auto; background: none; border: none; font-size: 1rem; cursor: pointer; color: var(--color-text-secondary); }
.modal-body { padding: 14px 18px; overflow-y: auto; flex: 1; min-height: 0; }
.modal-footer { display: flex; justify-content: flex-end; gap: 10px; padding: 12px 18px; border-top: 1px solid var(--color-border); }

.stato { color: var(--color-text-secondary); padding: 20px 0; text-align: center; }
.pill-riepilogo { background: var(--color-info-soft); color: var(--color-info); border-radius: 999px; padding: 6px 14px; font-size: 0.88rem; display: inline-block; margin-bottom: 12px; }
.portieri-count { color: var(--color-text-secondary); }
.pill-avviso { background: var(--color-warning-soft); color: var(--color-warning); border-radius: 8px; padding: 7px 12px; font-size: 0.85rem; margin: 8px 0; }
.pill-errore { background: var(--color-primary-soft); color: var(--color-error); border-radius: 8px; padding: 7px 12px; font-size: 0.85rem; margin: 8px 0; }

.campo-riga { display: flex; flex-direction: column; gap: 4px; margin: 10px 0; }
.campo-riga label { font-size: 0.8rem; color: var(--color-text-secondary); font-weight: 600; }
.campo-riga input, .campo-riga select { border: 1px solid var(--color-border-strong); border-radius: 8px; padding: 8px 10px; font-size: 0.92rem; background: var(--color-surface); color: var(--color-text); }
.campo-riga.due-colonne { flex-direction: row; gap: 12px; }
.campo-riga.due-colonne > div { flex: 1; display: flex; flex-direction: column; gap: 4px; }

.modalita-toggle { display: flex; gap: 6px; }
.modalita-toggle button { flex: 1; border: 1px solid var(--color-border-strong); background: var(--color-surface); border-radius: 8px; padding: 8px 4px; cursor: pointer; font-size: 0.88rem; color: var(--color-text); }
.modalita-toggle button.attiva { background: var(--color-primary); border-color: var(--color-primary); color: #fff; font-weight: 600; }

.azioni-bilanciamento { margin: 12px 0 4px; display: flex; flex-direction: column; gap: 4px; }
.btn-distribuisci { background: var(--color-secondary); color: #fff; border: none; border-radius: 8px; padding: 10px 14px; font-size: 0.9rem; cursor: pointer; font-weight: 600; }
.btn-distribuisci:disabled { opacity: 0.5; cursor: not-allowed; }
.hint { font-size: 0.78rem; color: var(--color-text-muted); }
.avvisi { margin-top: 6px; }

.lista-presenti { margin-top: 14px; border: 1px solid var(--color-border); border-radius: 10px; max-height: 260px; overflow-y: auto; }
.lista-titolo { padding: 8px 12px; font-size: 0.8rem; font-weight: 700; color: var(--color-text-secondary); text-transform: uppercase; letter-spacing: 0.04em; position: sticky; top: 0; background: var(--color-surface); border-bottom: 1px solid var(--color-border); }
.riga-presente { display: flex; align-items: center; gap: 8px; padding: 6px 12px; border-bottom: 1px solid var(--color-border-light); }
.riga-presente:last-child { border-bottom: none; }
.riga-presente .nome { flex: 1; font-size: 0.9rem; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.punteggio { font-family: var(--font-mono); font-size: 0.82rem; color: var(--color-text-secondary); min-width: 34px; text-align: right; }
.punteggio.neutro { color: var(--color-warning); }
.badge-portiere { display: inline-block; background: var(--color-violet-soft); color: var(--color-violet); border-radius: 4px; padding: 0 5px; font-size: 0.72rem; font-weight: 700; }
.sel-squadra { border: 1px solid var(--color-border-strong); border-radius: 6px; padding: 4px 6px; font-size: 0.85rem; background: var(--color-surface); color: var(--color-text); max-width: 130px; }
.riserva-toggle { font-size: 0.8rem; color: var(--color-text-secondary); display: flex; align-items: center; gap: 3px; white-space: nowrap; }

.anteprima { margin-top: 14px; }
.griglia-squadre { display: grid; grid-template-columns: repeat(auto-fill, minmax(180px, 1fr)); gap: 10px; }
.card-squadra { border: 1px solid var(--color-border); border-radius: 10px; padding: 8px 10px; }
.card-squadra.vuota { opacity: 0.55; border-style: dashed; }
.card-testata { display: flex; align-items: center; gap: 8px; margin-bottom: 6px; }
.input-nome-squadra { flex: 1; min-width: 0; border: 1px solid transparent; border-radius: 6px; padding: 3px 6px; font-size: 0.88rem; font-weight: 700; background: transparent; color: var(--color-text); }
.input-nome-squadra:hover, .input-nome-squadra:focus { border-color: var(--color-border-strong); background: var(--color-surface); }
.media { font-family: var(--font-mono); font-size: 0.82rem; background: var(--color-slate-soft); border-radius: 6px; padding: 2px 7px; color: var(--color-text-secondary); }
.squadra-vuota { font-size: 0.8rem; color: var(--color-text-muted); font-style: italic; }
.giocatore { display: flex; align-items: center; gap: 6px; font-size: 0.85rem; padding: 2px 0; }
.giocatore.riserva .g-nome { color: var(--color-text-muted); }
.g-nome { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.badge-riserva { font-size: 0.7rem; color: var(--color-text-muted); border: 1px solid var(--color-border); border-radius: 4px; padding: 0 4px; }

.btn-annulla { background: var(--color-slate-soft); color: var(--color-text); border: none; border-radius: 8px; padding: 9px 16px; cursor: pointer; }
.btn-crea { background: var(--color-primary); color: #fff; border: none; border-radius: 8px; padding: 9px 16px; cursor: pointer; font-weight: 600; }
.btn-crea:disabled { opacity: 0.5; cursor: not-allowed; }
</style>
