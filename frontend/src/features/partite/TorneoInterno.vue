<template>
  <div class="interno-page">
    <div class="page-header">
      <button class="btn-back" @click="goBack">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="20" height="20">
          <path d="M19 12H5M12 19l-7-7 7-7"/>
        </svg>
        Indietro
      </button>
      <div class="header-titolo">
        <h1>{{ torneo?.nome || 'Torneo interno' }}</h1>
        <p class="header-sub">
          {{ dataLabel }}<span v-if="categoriaNome"> · {{ categoriaNome }}</span><span v-if="torneo?.luogo"> · {{ torneo.luogo }}</span>
        </p>
      </div>
      <button v-if="puoModificare && torneo" class="btn-elimina" @click="elimina"
              title="Elimina il torneo con squadre, gare e classifica">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
          <polyline points="3 6 5 6 21 6"/><path d="M19 6v14a2 2 0 01-2 2H7a2 2 0 01-2-2V6m3 0V4a2 2 0 012-2h4a2 2 0 012 2v2"/>
        </svg>
        Elimina torneo
      </button>
    </div>

    <div v-if="msg" class="striscia-msg" :class="msgTipo">
      {{ msg }}
      <button class="btn-msg-chiudi" @click="msg = ''" title="Chiudi">✕</button>
    </div>

    <div v-if="caricamento" class="vuoto">Caricamento…</div>
    <div v-else-if="!torneo" class="vuoto">Torneo non trovato.</div>
    <div v-else-if="!torneo.is_interno" class="vuoto">
      <p>Questo non è un torneo interno: le squadre si sfidano fra categorie.</p>
      <button class="btn-pill" @click="router.push('/tornei/' + torneo.id)">Apri nella pagina Tornei</button>
    </div>

    <template v-else>
      <!-- ================================================== squadre -->
      <section class="sezione">
        <div class="sezione-titolo">
          <h2>Squadre</h2>
          <span class="sezione-sub">{{ squadreEdit.length }} squadre · {{ nGiocatori }} giocatori estratti</span>
          <button v-if="puoModificare && dirty" class="btn-pill btn-salva" @click="salvaSquadre">
            Salva squadre
          </button>
        </div>

        <div class="griglia-squadre">
          <div v-for="sq in squadreEdit" :key="sq.id" class="card-squadra">
            <div class="squadra-testa">
              <input v-if="puoModificare" v-model="sq.nome" class="input-nome" @input="dirty = true"
                     :aria-label="'Nome squadra ' + sq.nome" />
              <h3 v-else>{{ sq.nome }}</h3>
              <span class="squadra-count">{{ sq.giocatori.length }}</span>
            </div>
            <ul class="lista-giocatori">
              <li v-for="g in sq.giocatori" :key="g.persona_id" class="riga-giocatore">
                <span class="giocatore-nome">
                  {{ g.cognome }} {{ g.nome }}
                  <span v-if="g.e_portiere" class="badge badge-portiere" title="Portiere">🧤</span>
                  <span v-if="g.riserva" class="badge badge-riserva">riserva</span>
                </span>
                <span v-if="puoModificare" class="giocatore-azioni">
                  <select v-if="squadreEdit.length > 1" class="select-sposta"
                          :value="sq.id" @change="spostaGiocatore(sq, g, $event)"
                          :aria-label="'Sposta ' + g.cognome">
                    <option v-for="alt in squadreEdit" :key="alt.id" :value="alt.id">{{ alt.nome }}</option>
                  </select>
                  <button class="btn-mini" @click="toggleRiserva(sq, g)"
                          :title="g.riserva ? 'Torna titolare' : 'Metti in riserva'">
                    {{ g.riserva ? '↑' : '↓' }}
                  </button>
                  <button class="btn-mini btn-togli" @click="togliGiocatore(sq, g)" title="Togli dalla squadra">✕</button>
                </span>
              </li>
              <li v-if="sq.giocatori.length === 0" class="riga-vuota">Nessun giocatore</li>
            </ul>
            <div v-if="puoModificare" class="squadra-piede">
              <select class="select-aggiungi" @change="aggiungiGiocatore(sq, $event)" :value="''"
                      :aria-label="'Aggiungi giocatore a ' + sq.nome">
                <option :value="''" disabled>Aggiungi giocatore…</option>
                <option v-for="p in libere" :key="p.id" :value="p.id">
                  {{ p.cognome }} {{ p.nome }}<template v-if="ePortiereLibera(p)"> 🧤</template>
                </option>
              </select>
            </div>
          </div>
        </div>
        <p v-if="puoModificare && libere.length" class="nota-libere">
          {{ libere.length }} giocator{{ libere.length === 1 ? 'e' : 'i' }} della categoria fuori dalle squadre
        </p>
      </section>

      <!-- ================================================== calendario -->
      <section class="sezione">
        <div class="sezione-titolo">
          <h2>Calendario</h2>
          <span class="sezione-sub">{{ gare.length }} gare · andata, ogni coppia una volta</span>
        </div>
        <div class="lista-gare">
          <div v-for="gara in gare" :key="gara.id" class="riga-gara">
            <span class="gara-numero">{{ gara.numero }}</span>
            <span class="gara-avversario">{{ gara.avversario }}</span>
            <span v-if="puoModificare" class="gara-quando">
              <input v-model="gara.ora" type="time" class="input-ora" @change="salvaGara(gara)" :aria-label="'Ora gara ' + gara.numero" />
              <input v-model="gara.campo" type="text" class="input-campo" placeholder="Campo" @change="salvaGara(gara)" :aria-label="'Campo gara ' + gara.numero" />
            </span>
            <span v-else class="gara-quando">{{ gara.ora || '—' }}<template v-if="gara.campo"> · {{ gara.campo }}</template></span>
            <span v-if="puoModificare && haSquadre(gara)" class="gara-risultato">
              <input v-model.number="golEdit[gara.id].casa" type="number" min="0" class="input-gol"
                     :aria-label="'Gol ' + nomeCasa(gara)" />
              <span class="gol-sep">–</span>
              <input v-model.number="golEdit[gara.id].ospite" type="number" min="0" class="input-gol"
                     :aria-label="'Gol ' + nomeOspite(gara)" />
              <button class="btn-mini btn-salva-gol" @click="salvaRisultato(gara)"
                      :title="risultatoAttuale(gara) ? 'Aggiorna risultato' : 'Registra risultato'">✓</button>
            </span>
            <span v-else-if="risultatoAttuale(gara) !== null" class="gara-risultato-letto">
              {{ golEdit[gara.id]?.casa ?? '?' }} – {{ golEdit[gara.id]?.ospite ?? '?' }}
            </span>
          </div>
        </div>
      </section>

      <!-- ================================================== classifica -->
      <section class="sezione">
        <div class="sezione-titolo">
          <h2>Classifica</h2>
          <span class="sezione-sub">3 punti alla vittoria, 1 al pareggio · contano le gare con risultato</span>
        </div>
        <table class="tabella-classifica">
          <thead>
            <tr>
              <th class="col-pos">#</th>
              <th class="col-squadra">Squadra</th>
              <th>G</th><th>V</th><th>N</th><th>P</th>
              <th>GF</th><th>GS</th><th>DR</th>
              <th class="col-punti">Pt</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="(r, i) in torneo.classifica" :key="r.squadra_id">
              <td class="col-pos">{{ i + 1 }}</td>
              <td class="col-squadra">{{ r.nome }}</td>
              <td>{{ r.gare }}</td>
              <td>{{ r.vittorie }}</td>
              <td>{{ r.pareggi }}</td>
              <td>{{ r.sconfitte }}</td>
              <td>{{ r.gol_fatti }}</td>
              <td>{{ r.gol_subiti }}</td>
              <td>{{ r.differenza > 0 ? '+' : '' }}{{ r.differenza }}</td>
              <td class="col-punti"><strong>{{ r.punti }}</strong></td>
            </tr>
          </tbody>
        </table>
      </section>
    </template>
  </div>
</template>

<script setup>
// La pagina del torneo interno. Perche' una pagina e non un pezzo della pagina Tornei: le
// squadre estratte dal bilanciamento, il risultato e la classifica non hanno niente a che
// vedere con iscrizioni, liste e sezioni per categoria — e mescolare le due interfacce e'
// quello che rendeva l'interno incomprensibile. Il backend la distingue con is_interno
// (ha righe in tornei_squadre), la rotta e' sua: /torneo-interno/:id.

import { ref, computed, onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { getTorneo, getTorneiInterni, salvaSquadreInterne, salvaRisultatoGara,
         modificaGaraTorneo, eliminaTorneo as eliminaTorneoApi,
         getPersone, getGruppi } from '../../api/index.js'
import { useStore } from '../../store.js'
import { conferma } from '../../composables/useConfirm.js'

const route = useRoute()
const router = useRouter()
// Destrutturato: utenteAttivo e' un ref, e il computed che lo wrappava lo teneva avvolto
// due volte (utenteAttivo.value?.is_admin guardava il REF, non l'utente) — i controlli di
// modifica risultavano sempre falsi
const { utenteAttivo } = useStore()

const torneo = ref(null)
const caricamento = ref(true)
const msg = ref('')
const msgTipo = ref('ok')
const dirty = ref(false)
const squadreEdit = ref([])
const golEdit = ref({})
const personeCategoria = ref([])
const idGruppiPortieri = ref(new Set())

const torneoId = computed(() => Number(route.params.id))
const puoModificare = computed(() =>
  !!(utenteAttivo.value?.is_admin || utenteAttivo.value?.is_super_admin
     || utenteAttivo.value?.ruolo === 'mister'))

const gare = computed(() => torneo.value?.gare || [])
const categoriaNome = computed(() => torneo.value?.categorie?.[0]?.nome || '')
const dataLabel = computed(() => {
  const d = torneo.value?.data_inizio
  if (!d) return ''
  const [a, m, g] = d.split('-')
  return `${g}/${m}/${a}`
})
const nGiocatori = computed(() =>
  squadreEdit.value.reduce((n, s) => n + s.giocatori.length, 0))
// Le persone della categoria che non stanno in nessuna squadra: il serbatoio per "aggiungi"
const assegnate = computed(() =>
  new Set(squadreEdit.value.flatMap(s => s.giocatori.map(g => g.persona_id))))
const libere = computed(() =>
  personeCategoria.value.filter(p => !assegnate.value.has(p.id)))

const ePortiereLibera = (p) => idGruppiPortieri.value.has(p.gruppo_id)
const nomeCasa = (gara) => gara.avversario?.split(' vs ')[0] || 'casa'
const nomeOspite = (gara) => gara.avversario?.split(' vs ')[1] || 'ospite'
// null = niente risultato (i due input restano vuoti); una coppia = il risultato registrato
const risultatoAttuale = (gara) =>
  (gara.gol_casa == null || gara.gol_ospite == null) ? null : [gara.gol_casa, gara.gol_ospite]
const haSquadre = (gara) => gara.squadra_casa_id != null && gara.squadra_ospite_id != null

function goBack() {
  if (window.history.length > 1) router.back()
  else if (torneo.value?.categoria_id) router.push('/registro/' + torneo.value.categoria_id)
  else router.push('/')
}

function mostraMsg(testo, tipo = 'ok') {
  msg.value = testo
  msgTipo.value = tipo
  setTimeout(() => { if (msg.value === testo) msg.value = '' }, 4000)
}

async function carica() {
  caricamento.value = true
  try {
    const res = await getTorneo(torneoId.value)
    torneo.value = res?.data || res
    // Copia editabile: le azioni toccano QUESTA copia, il dettaglio resta la verita' del server
    squadreEdit.value = (torneo.value.squadre || []).map(s => ({
      id: s.id, nome: s.nome,
      giocatori: s.giocatori.map(g => ({ ...g })),
    }))
    const gol = {}
    for (const gara of gare.value) {
      gol[gara.id] = {
        casa: gara.gol_casa ?? '',
        ospite: gara.gol_ospite ?? '',
      }
    }
    golEdit.value = gol
    dirty.value = false
  } catch (e) {
    torneo.value = null
    mostraMsg('Impossibile caricare il torneo: ' + (e?.response?.data?.detail || e.message), 'errore')
  } finally {
    caricamento.value = false
  }
}

async function caricaPersone() {
  // Le persone della categoria per "aggiungi giocatore", e i gruppi per sapere chi e'
  // portiere PRIMA di assegnarlo (stesso criterio del modal: gruppi che si chiamano portieri)
  try {
    const [personeRaw, gruppiRaw] = await Promise.all([
      getPersone(torneo.value.categoria_id),
      getGruppi(torneo.value.categoria_id).catch(() => []),
    ])
    personeCategoria.value = (Array.isArray(personeRaw) ? personeRaw : (personeRaw?.data || []))
      .sort((a, b) => (a.cognome || '').localeCompare(b.cognome || ''))
    const gruppi = (Array.isArray(gruppiRaw) ? gruppiRaw : (gruppiRaw?.data || []))
      .filter(g => g && String(g.nome || '').toLowerCase().includes('portier'))
    idGruppiPortieri.value = new Set(gruppi.map(g => g.id))
  } catch {
    // Senza persone la pagina resta in lettura: non e' un errore da bloccare
    personeCategoria.value = []
  }
}

// ---- squadre: le azioni toccano la copia editabile e marcando dirty; il salvataggio e'
// COLLETTIVO perche' spostare un giocatore tocca due squadre (il backend valida lo stato finale)
function spostaGiocatore(sq, g, ev) {
  const dest = squadreEdit.value.find(s => s.id === Number(ev.target.value))
  if (!dest || dest.id === sq.id) return
  sq.giocatori = sq.giocatori.filter(x => x.persona_id !== g.persona_id)
  dest.giocatori.push(g)
  dirty.value = true
}

function togliGiocatore(sq, g) {
  sq.giocatori = sq.giocatori.filter(x => x.persona_id !== g.persona_id)
  dirty.value = true
}

function toggleRiserva(sq, g) {
  g.riserva = !g.riserva
  dirty.value = true
}

function aggiungiGiocatore(sq, ev) {
  const p = personeCategoria.value.find(x => x.id === Number(ev.target.value))
  if (!p) return
  sq.giocatori.push({ persona_id: p.id, nome: p.nome, cognome: p.cognome,
                      riserva: false, e_portiere: ePortiereLibera(p) })
  dirty.value = true
}

async function salvaSquadre() {
  try {
    await salvaSquadreInterne(torneoId.value,
      squadreEdit.value.map(s => ({
        id: s.id,
        nome: (s.nome || '').trim(),
        giocatori: s.giocatori.map(g => ({ persona_id: g.persona_id, riserva: !!g.riserva })),
      })))
    mostraMsg('Squadre salvate')
    await carica()
  } catch (e) {
    mostraMsg(e?.response?.data?.detail || 'Salvataggio fallito', 'errore')
  }
}

// ---- gare: ora e campo si salvano con la gara COMPLETA, perche' il PUT del backend
// sovrascrive tutti i campi del payload (model_dump): mandarne uno solo azzererebbe gli altri
async function salvaGara(gara) {
  try {
    await modificaGaraTorneo(torneoId.value, gara.id, {
      categoria_id: gara.categoria_id,
      numero: gara.numero,
      avversario: gara.avversario,
      data: gara.data,
      ora: gara.ora || null,
      ora_appuntamento: gara.ora_appuntamento,
      campo: gara.campo || null,
      indirizzo: gara.indirizzo,
      note: gara.note,
    })
    mostraMsg('Gara aggiornata')
  } catch (e) {
    mostraMsg(e?.response?.data?.detail || 'Aggiornamento fallito', 'errore')
    await carica()
  }
}

async function salvaRisultato(gara) {
  const casa = golEdit.value[gara.id]?.casa
  const ospite = golEdit.value[gara.id]?.ospite
  // Entrambi o nessuno: una coppia incompleta e' un errore di battitura, non uno stato
  if ((casa === '' || casa == null) && (ospite === '' || ospite == null)) {
    mostraMsg('Scrivi entrambi i gol, o lascia vuoto per non registrare il risultato', 'errore')
    return
  }
  if (casa === '' || casa == null || ospite === '' || ospite == null) {
    mostraMsg('Servono entrambi i gol', 'errore')
    return
  }
  try {
    await salvaRisultatoGara(torneoId.value, gara.id, casa, ospite)
    mostraMsg('Risultato registrato')
    await carica()
  } catch (e) {
    mostraMsg(e?.response?.data?.detail || 'Registrazione fallita', 'errore')
  }
}

// L'eliminazione e' la via per "rifarlo da casa": squadre, gare e classifica se ne vanno col
// torneo (cascade), e si torna al registro della categoria da cui era nato. Il gate vero lo
// fa il backend (chi puo' crearlo lo puo' eliminare); qui il confirm protegge dal click di troppo
async function elimina() {
  if (!(await conferma({ titolo: `Eliminare "${torneo.value?.nome}"?`, messaggio: 'Squadre, gare e classifica si cancellano con lui.', confermaLabel: 'Elimina', pericoloso: true }))) return
  try {
    await eliminaTorneoApi(torneoId.value)
    router.push('/registro/' + torneo.value.categoria_id)
  } catch (e) {
    mostraMsg(e?.response?.data?.detail || 'Eliminazione fallita', 'errore')
  }
}

onMounted(async () => {
  await carica()
  if (torneo.value?.is_interno) await caricaPersone()
})
</script>

<style scoped>
.interno-page {
  max-width: 1100px;
  margin: 0 auto;
  padding: 1.5rem 1rem 3rem;
}

.page-header {
  display: flex;
  align-items: center;
  gap: 1rem;
  margin-bottom: 1.25rem;
}

.header-titolo h1 {
  font-size: 1.5rem;
  font-weight: 700;
  color: var(--color-text, #f3f4f6);
  margin: 0;
}

.header-sub {
  margin: 0.15rem 0 0;
  font-size: 0.85rem;
  color: var(--color-text-muted, #9ca3af);
}

.btn-back {
  display: inline-flex;
  align-items: center;
  gap: 0.375rem;
  padding: 0.5rem 0.875rem;
  border: 1px solid var(--color-border, rgba(255,255,255,0.1));
  border-radius: 10px;
  background: var(--color-surface);
  color: var(--color-text, #f3f4f6);
  cursor: pointer;
  font-size: 0.875rem;
  transition: all 0.15s;
}

.btn-back:hover {
  background: var(--color-slate-soft);
}

.btn-elimina {
  display: inline-flex;
  align-items: center;
  gap: 0.4rem;
  margin-left: auto;
  padding: 0.45rem 0.85rem;
  border: 1px solid rgba(239, 68, 68, 0.4);
  border-radius: 10px;
  background: rgba(239, 68, 68, 0.1);
  color: #f87171;
  cursor: pointer;
  font-size: 0.85rem;
  transition: all 0.15s;
  flex-shrink: 0;
}

.btn-elimina:hover {
  background: rgba(239, 68, 68, 0.2);
}

.striscia-msg {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  padding: 0.6rem 0.9rem;
  border-radius: 10px;
  margin-bottom: 1rem;
  font-size: 0.875rem;
}

.striscia-msg.ok {
  background: rgba(34, 197, 94, 0.12);
  color: #4ade80;
  border: 1px solid rgba(34, 197, 94, 0.3);
}

.striscia-msg.errore {
  background: rgba(239, 68, 68, 0.12);
  color: #f87171;
  border: 1px solid rgba(239, 68, 68, 0.3);
}

.btn-msg-chiudi {
  background: none;
  border: none;
  color: inherit;
  cursor: pointer;
  font-size: 0.8rem;
}

.vuoto {
  padding: 2.5rem 1rem;
  text-align: center;
  color: var(--color-text-muted, #9ca3af);
  background: var(--color-surface);
  border: 1px solid var(--color-border, rgba(255,255,255,0.1));
  border-radius: 14px;
}

.btn-pill {
  display: inline-flex;
  align-items: center;
  gap: 0.4rem;
  padding: 0.45rem 0.9rem;
  border: 1px solid var(--color-border, rgba(255,255,255,0.1));
  border-radius: 999px;
  background: var(--color-surface);
  color: var(--color-text, #f3f4f6);
  cursor: pointer;
  font-size: 0.85rem;
  transition: all 0.15s;
}

.btn-pill:hover {
  background: var(--color-slate-soft);
}

.sezione {
  margin-bottom: 2rem;
}

.sezione-titolo {
  display: flex;
  align-items: baseline;
  gap: 0.75rem;
  flex-wrap: wrap;
  margin-bottom: 0.85rem;
}

.sezione-titolo h2 {
  font-size: 1.1rem;
  font-weight: 700;
  color: var(--color-text, #f3f4f6);
  margin: 0;
}

.sezione-sub {
  font-size: 0.8rem;
  color: var(--color-text-muted, #9ca3af);
}

.btn-salva {
  margin-left: auto;
  background: rgba(34, 197, 94, 0.15);
  border-color: rgba(34, 197, 94, 0.4);
  color: #4ade80;
  font-weight: 600;
}

/* ---- squadre ---- */

.griglia-squadre {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(280px, 1fr));
  gap: 1rem;
}

.card-squadra {
  background: var(--color-surface);
  border: 1px solid var(--color-border, rgba(255,255,255,0.1));
  border-radius: 14px;
  padding: 0.9rem;
}

.squadra-testa {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  margin-bottom: 0.6rem;
}

.squadra-testa h3 {
  margin: 0;
  font-size: 1rem;
  color: var(--color-text, #f3f4f6);
  flex: 1;
}

.input-nome {
  flex: 1;
  min-width: 0;
  padding: 0.35rem 0.55rem;
  border: 1px solid var(--color-border, rgba(255,255,255,0.1));
  border-radius: 8px;
  background: var(--color-bg, rgba(0,0,0,0.2));
  color: var(--color-text, #f3f4f6);
  font-size: 0.95rem;
  font-weight: 700;
}

.squadra-count {
  font-size: 0.75rem;
  color: var(--color-text-muted, #9ca3af);
  background: var(--color-bg, rgba(0,0,0,0.2));
  border-radius: 999px;
  padding: 0.15rem 0.5rem;
}

.lista-giocatori {
  list-style: none;
  margin: 0;
  padding: 0;
}

.riga-giocatore {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
  padding: 0.3rem 0;
  border-bottom: 1px solid var(--color-border, rgba(255,255,255,0.06));
  font-size: 0.875rem;
  color: var(--color-text, #f3f4f6);
}

.riga-giocatore:last-child {
  border-bottom: none;
}

.riga-vuota {
  color: var(--color-text-muted, #9ca3af);
  font-style: italic;
}

.giocatore-nome {
  display: flex;
  align-items: center;
  gap: 0.35rem;
  min-width: 0;
}

.badge {
  font-size: 0.65rem;
  padding: 0.1rem 0.4rem;
  border-radius: 999px;
  white-space: nowrap;
}

.badge-portiere {
  background: rgba(59, 130, 246, 0.18);
  color: #93c5fd;
}

.badge-riserva {
  background: rgba(234, 179, 8, 0.15);
  color: #facc15;
}

.giocatore-azioni {
  display: flex;
  align-items: center;
  gap: 0.3rem;
  flex-shrink: 0;
}

.select-sposta {
  max-width: 110px;
  padding: 0.2rem 0.3rem;
  border: 1px solid var(--color-border, rgba(255,255,255,0.1));
  border-radius: 6px;
  background: var(--color-bg, rgba(0,0,0,0.2));
  color: var(--color-text, #f3f4f6);
  font-size: 0.72rem;
}

.btn-mini {
  padding: 0.2rem 0.45rem;
  border: 1px solid var(--color-border, rgba(255,255,255,0.1));
  border-radius: 6px;
  background: var(--color-bg, rgba(0,0,0,0.2));
  color: var(--color-text, #f3f4f6);
  cursor: pointer;
  font-size: 0.75rem;
  transition: all 0.15s;
}

.btn-mini:hover {
  background: var(--color-slate-soft);
}

.btn-togli:hover {
  background: rgba(239, 68, 68, 0.2);
  color: #f87171;
}

.squadra-piede {
  margin-top: 0.6rem;
}

.select-aggiungi {
  width: 100%;
  padding: 0.35rem 0.5rem;
  border: 1px dashed var(--color-border, rgba(255,255,255,0.15));
  border-radius: 8px;
  background: var(--color-bg, rgba(0,0,0,0.2));
  color: var(--color-text-muted, #9ca3af);
  font-size: 0.8rem;
}

.nota-libere {
  margin-top: 0.75rem;
  font-size: 0.8rem;
  color: var(--color-text-muted, #9ca3af);
}

/* ---- calendario ---- */

.lista-gare {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}

.riga-gara {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  flex-wrap: wrap;
  padding: 0.6rem 0.9rem;
  background: var(--color-surface);
  border: 1px solid var(--color-border, rgba(255,255,255,0.1));
  border-radius: 12px;
}

.gara-numero {
  width: 1.6rem;
  height: 1.6rem;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  border-radius: 999px;
  background: var(--color-bg, rgba(0,0,0,0.2));
  color: var(--color-text-muted, #9ca3af);
  font-size: 0.75rem;
  flex-shrink: 0;
}

.gara-avversario {
  flex: 1;
  min-width: 160px;
  font-weight: 600;
  color: var(--color-text, #f3f4f6);
  font-size: 0.9rem;
}

.gara-quando {
  display: flex;
  align-items: center;
  gap: 0.4rem;
  font-size: 0.85rem;
  color: var(--color-text-muted, #9ca3af);
}

.input-ora {
  padding: 0.25rem 0.4rem;
  border: 1px solid var(--color-border, rgba(255,255,255,0.1));
  border-radius: 6px;
  background: var(--color-bg, rgba(0,0,0,0.2));
  color: var(--color-text, #f3f4f6);
  font-size: 0.8rem;
}

.input-campo {
  width: 110px;
  padding: 0.25rem 0.45rem;
  border: 1px solid var(--color-border, rgba(255,255,255,0.1));
  border-radius: 6px;
  background: var(--color-bg, rgba(0,0,0,0.2));
  color: var(--color-text, #f3f4f6);
  font-size: 0.8rem;
}

.gara-risultato {
  display: flex;
  align-items: center;
  gap: 0.3rem;
}

.input-gol {
  width: 3rem;
  padding: 0.25rem 0.35rem;
  border: 1px solid var(--color-border, rgba(255,255,255,0.1));
  border-radius: 6px;
  background: var(--color-bg, rgba(0,0,0,0.2));
  color: var(--color-text, #f3f4f6);
  font-size: 0.85rem;
  text-align: center;
}

.gol-sep {
  color: var(--color-text-muted, #9ca3af);
}

.btn-salva-gol {
  border-color: rgba(34, 197, 94, 0.4);
  color: #4ade80;
}

.gara-risultato-letto {
  font-weight: 700;
  color: var(--color-text, #f3f4f6);
  font-size: 0.95rem;
  white-space: nowrap;
}

/* ---- classifica ---- */

.tabella-classifica {
  width: 100%;
  border-collapse: collapse;
  background: var(--color-surface);
  border: 1px solid var(--color-border, rgba(255,255,255,0.1));
  border-radius: 14px;
  overflow: hidden;
  font-size: 0.875rem;
}

.tabella-classifica th,
.tabella-classifica td {
  padding: 0.5rem 0.6rem;
  text-align: center;
  color: var(--color-text, #f3f4f6);
}

.tabella-classifica thead th {
  font-size: 0.72rem;
  text-transform: uppercase;
  letter-spacing: 0.04em;
  color: var(--color-text-muted, #9ca3af);
  background: var(--color-bg, rgba(0,0,0,0.2));
}

.tabella-classifica tbody tr {
  border-top: 1px solid var(--color-border, rgba(255,255,255,0.06));
}

.col-pos,
.col-squadra {
  text-align: left !important;
}

.col-squadra {
  font-weight: 600;
}

.col-punti {
  font-size: 0.95rem;
}

@media (max-width: 640px) {
  .riga-gara {
    align-items: flex-start;
  }

  .gara-avversario {
    flex-basis: 100%;
    order: 2;
  }

  .gara-numero {
    order: 1;
  }

  .gara-quando {
    order: 3;
  }

  .gara-risultato,
  .gara-risultato-letto {
    order: 4;
  }

  .tabella-classifica th,
  .tabella-classifica td {
    padding: 0.4rem 0.35rem;
    font-size: 0.78rem;
  }
}
</style>
