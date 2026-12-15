<template>
  <div class="partite-page">
    <header class="page-header">
      <div class="header-content">
        <button class="btn-back" @click="router.push('/responsabili')">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
            <line x1="19" y1="12" x2="5" y2="12"/>
            <polyline points="12 19 5 12 12 5"/>
          </svg>
        </button>
        <div>
          <h1>Weekend di Gare</h1>
          <p class="page-subtitle">Gestione weekend e partite</p>
        </div>
      </div>
    </header>

  <div class="weekend-section">
    <div v-if="weekendSelezionato" class="weekend-detail">
      <div class="weekend-detail-header">
        <button class="btn-back-sm" @click="weekendSelezionato = null" title="Torna alla lista">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
            <line x1="19" y1="12" x2="5" y2="12"/>
            <polyline points="12 19 5 12 12 5"/>
          </svg>
        </button>
        <div>
          <h2>{{ weekendSelezionato.nome }}</h2>
          <p class="weekend-dates">{{ formatDate(weekendSelezionato.data_inizio) }} - {{ formatDate(weekendSelezionato.data_fine) }}</p>
        </div>
        <div class="weekend-actions">
          <button class="btn-secondary-sm" @click="apriModalWeekend(weekendSelezionato)" title="Modifica">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14">
              <path d="M11 4H4a2 2 0 00-2 2v14a2 2 0 002 2h14a2 2 0 002-2v-7"/>
              <path d="M18.5 2.5a2.121 2.121 0 013 3L12 15l-4 1 1-4 9.5-9.5z"/>
            </svg>
            Modifica
          </button>
          <button class="btn-secondary-sm" @click="esportaPDFWeekend()" :disabled="esportandoJpeg" title="Il calendario del weekend in PDF">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14">
              <path d="M14 2H6a2 2 0 00-2 2v16a2 2 0 002 2h12a2 2 0 002-2V8z"/>
              <polyline points="14 2 14 8 20 8"/>
              <line x1="12" y1="18" x2="12" y2="12"/>
              <polyline points="9 15 12 18 15 15"/>
            </svg>
            Calendario weekend (PDF)
          </button>
          <!-- Le JPEG sono L'IMMAGINE degli stessi PDF (nascono dai byte del documento, non da una
               seconda impaginazione): si aprono da sole in chat, dove il PDF va scaricato e aperto -->
          <button class="btn-secondary-sm" @click="esportaPDFWeekend('jpeg')" :disabled="esportandoJpeg"
                  :title="esportandoJpeg ? 'Sto preparando l\'immagine…' : 'Condividi il calendario come immagine (WhatsApp, messaggi). Si salva come .jpg'">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14">
              <rect x="3" y="3" width="18" height="18" rx="2"/>
              <circle cx="8.5" cy="8.5" r="1.5"/>
              <path d="m21 15-5-5L5 21"/>
            </svg>
            {{ esportandoJpeg ? 'Genero…' : 'Calendario weekend (immagine)' }}
          </button>
          <button class="btn-secondary-sm" @click="esportaPDFGenitori()" :disabled="esportandoJpeg" title="Le gare del weekend per i genitori, in PDF">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14">
              <path d="M14 2H6a2 2 0 00-2 2v16a2 2 0 002 2h12a2 2 0 002-2V8z"/>
              <polyline points="14 2 14 8 20 8"/>
              <line x1="12" y1="18" x2="12" y2="12"/>
              <polyline points="9 15 12 18 15 15"/>
            </svg>
            Gare genitori (PDF)
          </button>
          <button class="btn-secondary-sm" @click="esportaPDFGenitori(null, 'jpeg')" :disabled="esportandoJpeg"
                  :title="esportandoJpeg ? 'Sto preparando l\'immagine…' : 'Condividi le gare per i genitori come immagine (WhatsApp, messaggi). Si salva come .jpg'">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14">
              <rect x="3" y="3" width="18" height="18" rx="2"/>
              <circle cx="8.5" cy="8.5" r="1.5"/>
              <path d="m21 15-5-5L5 21"/>
            </svg>
            {{ esportandoJpeg ? 'Genero…' : 'Gare genitori (immagine)' }}
          </button>
          <button class="btn-add-sm" @click="apriModal(null, null, weekendSelezionato.id)">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14">
              <line x1="12" y1="5" x2="12" y2="19"/>
              <line x1="5" y1="12" x2="19" y2="12"/>
            </svg>
            Aggiungi Partita
          </button>
        </div>
      </div>
      <div v-if="weekendPartite.length > 0" class="categorie-grouped">
        <div v-for="group in weekendPartiteGrouped" :key="group.cat.id" class="categoria-section">
          <div class="categoria-section-header">
            <h2 class="categoria-title">{{ group.cat.anno }} - {{ group.cat.nome }}</h2>
            <button class="btn-secondary-sm" @click="esportaPDFGenitori(group)" :disabled="esportandoJpeg" title="Le gare di questa categoria per i genitori, in PDF">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14">
                <path d="M14 2H6a2 2 0 00-2 2v16a2 2 0 002 2h12a2 2 0 002-2V8z"/>
                <polyline points="14 2 14 8 20 8"/>
                <line x1="12" y1="18" x2="12" y2="12"/>
                <polyline points="9 15 12 18 15 15"/>
              </svg>
              Gare genitori (PDF)
            </button>
            <button class="btn-secondary-sm" @click="esportaPDFGenitori(group, 'jpeg')" :disabled="esportandoJpeg"
                    :title="esportandoJpeg ? 'Sto preparando l\'immagine…' : 'Condividi le gare di questa categoria come immagine (WhatsApp, messaggi). Si salva come .jpg'">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14">
                <rect x="3" y="3" width="18" height="18" rx="2"/>
                <circle cx="8.5" cy="8.5" r="1.5"/>
                <path d="m21 15-5-5L5 21"/>
              </svg>
              {{ esportandoJpeg ? 'Genero…' : 'Gare genitori (immagine)' }}
            </button>
          </div>
          <div class="partite-list">
            <div v-for="partita in group.partite" :key="partita.id" class="partita-card" :class="{ played: partita.risultato, 'is-domenica': isDomenica(partita.data_partite) }">
              <div class="partita-header">
                <div class="partita-actions">
                  <button class="btn-icon-sm" @click="apriModal(partita)" title="Modifica">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
                      <path d="M11 4H4a2 2 0 00-2 2v14a2 2 0 002 2h14a2 2 0 002-2v-7"/>
                      <path d="M18.5 2.5a2.121 2.121 0 013 3L12 15l-4 1 1-4 9.5-9.5z"/>
                    </svg>
                  </button>
                  <button class="btn-icon-sm btn-delete" @click="eliminaPartita(partita.id)" title="Elimina">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
                      <polyline points="3 6 5 6 21 6"/>
                      <path d="M19 6v14a2 2 0 01-2 2H7a2 2 0 01-2-2V6m3 0V4a2 2 0 012-2h4a2 2 0 012 2v2"/>
                    </svg>
                  </button>
                </div>
              </div>
              <div class="partita-body">
                <div class="partita-date">
                  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
                    <rect x="3" y="4" width="18" height="18" rx="2" ry="2"/>
                    <line x1="16" y1="2" x2="16" y2="6"/>
                    <line x1="8" y1="2" x2="8" y2="6"/>
                    <line x1="3" y1="10" x2="21" y2="10"/>
                  </svg>
                  {{ formatDate(partita.data_partite) }}
                  <span v-if="partita.ora" class="partita-time">Inizio Gara: {{ partita.ora.slice(0, 5) }}</span>
                </div>
                <div class="partita-match">
                  <template v-if="partita.casa_fuori === 'fuori'">
                    <span class="team-name">{{ partita.avversario || 'TBD' }}</span>
                    <span class="score" v-if="partita.risultato">{{ partita.goal_contro }} - {{ partita.goal_punti }}</span>
                    <span class="score" v-else>vs</span>
                    <span class="team-name">{{ societaNome }}</span>
                  </template>
                  <template v-else>
                    <span class="team-name">{{ societaNome }}</span>
                    <span class="score" v-if="partita.risultato">{{ partita.goal_punti }} - {{ partita.goal_contro }}</span>
                    <span class="score" v-else>vs</span>
                    <span class="team-name">{{ partita.avversario || 'TBD' }}</span>
                  </template>
                  <span class="casa-fuori-badge" :class="partita.casa_fuori || 'casa'">
                    <svg v-if="partita.casa_fuori === 'fuori'" viewBox="0 0 24 24" fill="currentColor" width="13" height="13" class="badge-icon">
                      <path d="M21 16v-2l-8-5V3.5c0-.83-.67-1.5-1.5-1.5S10 2.67 10 3.5V9l-8 5v2l8-2.5V19l-2 1.5V22l3.5-1 3.5 1v-1.5L13 19v-5.5l8 2.5z"/>
                    </svg>
                    <svg v-else viewBox="0 0 24 24" fill="currentColor" width="13" height="13" class="badge-icon">
                      <path d="M10 20v-6h4v6h5v-8h3L12 3 2 12h3v8z"/>
                    </svg>
                    {{ partita.casa_fuori === 'fuori' ? 'In trasferta' : 'In casa' }}
                  </span>
                </div>
                <div class="partita-meta">
                  <span v-if="partita.casa_fuori" class="meta-item giorno-badge" :class="{ 'domenica-badge': isDomenica(partita.data_partite) }">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14">
                      <rect x="3" y="4" width="18" height="18" rx="2" ry="2"/>
                      <line x1="16" y1="2" x2="16" y2="6"/>
                      <line x1="8" y1="2" x2="8" y2="6"/>
                      <line x1="3" y1="10" x2="21" y2="10"/>
                    </svg>
                    {{ getGiornoSettimana(partita.data_partite) }}
                  </span>
                  <span v-if="partita.campo" class="meta-item">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14">
                      <path d="M21 10c0 7-9 13-9 13s-9-6-9-13a9 9 0 0118 0z"/>
                      <circle cx="12" cy="10" r="3"/>
                    </svg>
                    {{ partita.campo }}{{ partita.indirizzo ? ' - ' + partita.indirizzo : '' }}
                  </span>
                  <span v-if="partita.mister_id || (partita.mister_manuale && partita.mister_manuale.trim())" class="meta-item mister-badge">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14">
                      <path d="M20 21v-2a4 4 0 00-4-4H8a4 4 0 00-4 4v2"/>
                      <circle cx="12" cy="7" r="4"/>
                    </svg>
                    {{ getMisterName(partita.categoria_id, partita.mister_id, partita.mister_manuale) }}
                  </span>
                  <span v-if="partita.livello" class="meta-item livello-badge">
                    Livello: {{ partita.livello }}
                  </span>
                  <span v-if="partita.risultato" class="meta-item risultato" :class="getRisultatoClass(partita.goal_punti, partita.goal_contro)">
                    {{ partita.risultato }}
                  </span>
                </div>
                <div v-if="partita.note" class="partita-note">{{ partita.note }}</div>
              </div>
            </div>
          </div>
        </div>
      </div>
      <div v-else class="empty-state">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="48" height="48">
          <circle cx="12" cy="12" r="10"/>
          <path d="M12 2a15.3 15.3 0 014 10 15.3 15.3 0 01-4 10 15.3 15.3 0 01-4-10 15.3 15.3 0 014-10z"/>
          <path d="M2 12h20"/>
        </svg>
        <p>Nessuna partita per questo weekend</p>
        <button class="btn-add-small" @click="apriModal(null, null, weekendSelezionato.id)">Aggiungi prima partita</button>
      </div>

      <div v-if="weekendGareTorneo.length > 0" class="categorie-grouped gare-torneo-section">
        <div class="gare-torneo-intro">
          <h2 class="categoria-title">Gare di torneo nel weekend</h2>
          <p class="gare-torneo-hint">Arrivano dal calendario dei tornei in queste date: si gestiscono dalla pagina Tornei, qui sono in sola lettura.</p>
        </div>
        <div v-for="group in weekendGareTorneoGrouped" :key="group.cat ? group.cat.id : 'senza-categoria'" class="categoria-section">
          <div class="categoria-section-header">
            <h2 class="categoria-title">{{ group.cat ? `${group.cat.anno} - ${group.cat.nome}` : 'Categoria non specificata' }}</h2>
          </div>
          <div class="partite-list">
            <div v-for="gara in group.gare" :key="gara.id" class="partita-card gara-torneo">
              <div class="partita-body">
                <div class="partita-date">
                  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
                    <rect x="3" y="4" width="18" height="18" rx="2" ry="2"/>
                    <line x1="16" y1="2" x2="16" y2="6"/>
                    <line x1="8" y1="2" x2="8" y2="6"/>
                    <line x1="3" y1="10" x2="21" y2="10"/>
                  </svg>
                  {{ formatDate(gara.data) }}
                  <span v-if="gara.ora" class="partita-time">Inizio Gara: {{ gara.ora }}</span>
                </div>
                <div class="partita-match">
                  <span class="team-name">{{ gara.avversario || 'Avversario da definire' }}</span>
                  <span class="score">vs</span>
                  <span class="team-name">{{ societaNome }}</span>
                </div>
                <div class="partita-meta">
                  <span class="meta-item torneo-badge" :title="'Torneo: ' + gara.torneo_nome">{{ gara.torneo_nome }}</span>
                  <span v-if="gara.numero" class="meta-item">Gara {{ gara.numero }}</span>
                  <span v-if="gara.ora_appuntamento" class="meta-item">Appuntamento: {{ gara.ora_appuntamento }}</span>
                  <span v-if="gara.campo" class="meta-item">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14">
                      <path d="M21 10c0 7-9 13-9 13s-9-6-9-13a9 9 0 0118 0z"/>
                      <circle cx="12" cy="10" r="3"/>
                    </svg>
                    {{ gara.campo }}{{ gara.indirizzo ? ' - ' + gara.indirizzo : '' }}
                  </span>
                </div>
                <div v-if="gara.note" class="partita-note">{{ gara.note }}</div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>

    <div v-else class="weekend-list">
      <div class="weekend-list-header">
        <h2>Weekend</h2>
        <button class="btn-add-sm" @click="apriModalWeekend(null)">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14">
            <line x1="12" y1="5" x2="12" y2="19"/>
            <line x1="5" y1="12" x2="19" y2="12"/>
          </svg>
          Nuovo Weekend
        </button>
      </div>
      <div v-if="weekend.length > 0" class="weekend-cards">
        <div v-for="w in weekend" :key="w.id" class="weekend-card" @click="weekendSelezionato = w">
          <div class="weekend-card-main">
            <h3>{{ w.nome }}</h3>
            <p>{{ formatDate(w.data_inizio) }} - {{ formatDate(w.data_fine) }}</p>
          </div>

          <button class="btn-icon-sm btn-delete" @click.stop="eliminaWeekendFn(w.id)" title="Elimina">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="14" height="14">
              <polyline points="3 6 5 6 21 6"/>
              <path d="M19 6v14a2 2 0 01-2 2H7a2 2 0 01-2-2V6m3 0V4a2 2 0 012-2h4a2 2 0 012 2v2"/>
            </svg>
          </button>
        </div>
      </div>
      <div v-else class="empty-state">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="48" height="48">
          <rect x="3" y="4" width="18" height="18" rx="2" ry="2"/>
          <line x1="16" y1="2" x2="16" y2="6"/>
          <line x1="8" y1="2" x2="8" y2="6"/>
          <line x1="3" y1="10" x2="21" y2="10"/>
        </svg>
        <p>Nessun weekend creato</p>
        <button class="btn-add-small" @click="apriModalWeekend(null)">Crea primo weekend</button>
      </div>
    </div>
  </div>

  <Teleport to="body">
      <div v-if="weekendModal.show" class="modal-overlay" @click.self="chiudiModalWeekend">
        <div class="modal">
          <div class="modal-header">
            <h3>{{ weekendModal.id ? 'Modifica Weekend' : 'Nuovo Weekend' }}</h3>
            <button class="modal-close" @click="chiudiModalWeekend">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                <line x1="18" y1="6" x2="6" y2="18"/>
                <line x1="6" y1="6" x2="18" y2="18"/>
              </svg>
            </button>
          </div>
          <div class="modal-body">
            <div class="form-group">
              <label>Nome</label>
              <input type="text" v-model="weekendModal.nome" placeholder="Es. Giornata 1, Finale ecc." />
            </div>
            <div class="form-row">
              <div class="form-group">
                <label>Data Inizio</label>
                <input type="date" v-model="weekendModal.data_inizio" />
              </div>
              <div class="form-group">
                <label>Data Fine</label>
                <input type="date" v-model="weekendModal.data_fine" />
              </div>
            </div>
            <div class="modal-actions">
              <button class="btn-cancel" @click="chiudiModalWeekend">Annulla</button>
              <button class="btn-save" @click="salvaWeekend">{{ weekendModal.id ? 'Salva' : 'Crea' }}</button>
            </div>
          </div>
        </div>
      </div>

      <div v-if="modal.show" class="modal-overlay" @click.self="chiudiModal">
        <div class="modal">
          <div class="modal-header">
            <h3>{{ modal.id ? 'Modifica Partita' : 'Nuova Partita' }}</h3>
            <button class="modal-close" @click="chiudiModal">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                <line x1="18" y1="6" x2="6" y2="18"/>
                <line x1="6" y1="6" x2="18" y2="18"/>
              </svg>
            </button>
          </div>
          <div class="modal-body">
            <div class="form-row">
              <div class="form-group">
                <label>Categoria</label>
                <select v-model="modal.categoria_id">
                  <option v-for="cat in categorieOperative" :key="cat.id" :value="cat.id">{{ cat.anno }} - {{ cat.nome }}</option>
                </select>
              </div>
              <div class="form-group">
                <label>Data</label>
                <input type="date" v-model="modal.data_partite" />
              </div>
            </div>
            <div class="form-row">
              <div class="form-group">
                <label>Inizio Gara</label>
                <input type="time" v-model="modal.ora" />
              </div>
              <div class="form-group">
                <label>In Casa / Fuori</label>
                <select v-model="modal.casa_fuori">
                  <option value="casa">🏠 In Casa</option>
                  <option value="fuori">✈️ In Trasferta</option>
                </select>
              </div>
            </div>
            <div class="form-row">
              <div class="form-group">
                <label>Ora Presentazione</label>
                <input
                  type="time"
                  v-model="modal.ora_presentazione"
                  @input="presentazioneModificata = true"
                  title="Precompilata automaticamente: 45 minuti prima in casa, 60 in trasferta. Modificabile liberamente."
                />
                <p class="field-hint">{{ hintPresentazione }}</p>
              </div>
            </div>
            <div class="form-row">
              <div class="form-group">
                <label>Avversario</label>
                <input type="text" v-model="modal.avversario" placeholder="Nome squadra" />
              </div>
              <div class="form-group">
                <label>Mister</label>
                <select v-model="misterSelection" @change="onMisterSelectionChange">
                  <option value="">— Nessuno / Predefinito —</option>
                  <option v-for="m in getMisterPerCategoria(modal.categoria_id)" :key="m.id" :value="String(m.id)">
                    {{ m.cognome }} {{ m.cellulare ? '(' + m.cellulare + ')' : '' }}
                  </option>
                  <option value="__manuale__">✏️ Inserisci manualmente (non censito)...</option>
                </select>
                <div v-if="misterSelection === '__manuale__'" class="mister-manuale-box">
                  <input
                    type="text"
                    v-model="modal.mister_manuale"
                    placeholder="Nome e cognome mister non censito (es. Mario Rossi)"
                    class="mister-manuale-input"
                  />
                </div>
              </div>
            </div>
            <div class="form-row">
              <div class="form-group">
                <label>Campo Sportivo</label>
                <input
                  type="text"
                  v-model="modal.campo"
                  placeholder="Nome campo"
                  @input="onCampoChange"
                  @change="onCampoChange"
                  @blur="onCampoChange"
                />
              </div>
              <div class="form-group">
                <label>Indirizzo Campo</label>
                <input type="text" v-model="modal.indirizzo" placeholder="Indirizzo completo" />
              </div>
            </div>
            <div class="form-row">
              <div class="form-group">
                <label>Weekend</label>
                <select v-model="modal.weekend_id">
                  <option :value="null">— Nessuno —</option>
                  <option v-for="w in weekend" :key="w.id" :value="w.id">{{ w.nome }} ({{ formatDate(w.data_inizio) }} - {{ formatDate(w.data_fine) }})</option>
                </select>
              </div>
              <div class="form-group">
                <label>Livello</label>
                <select v-model="modal.livello">
                  <option value="">— Seleziona livello —</option>
                  <option value="Alto">Alto</option>
                  <option value="Medio Alto">Medio Alto</option>
                  <option value="Medio">Medio</option>
                  <option value="Medio Basso">Medio Basso</option>
                  <option value="Basso">Basso</option>
                  <option value="Basso Basso">Basso Basso</option>
                  <option value="Bassissimo">Bassissimo</option>
                  <option value="Misto">Misto</option>
                </select>
              </div>
            </div>

            <div class="form-group">
              <label>Note</label>
              <textarea v-model="modal.note" rows="2" placeholder="Note aggiuntive..."></textarea>
            </div>
            <div class="modal-actions">
              <button class="btn-cancel" @click="chiudiModal">Annulla</button>
              <button class="btn-save" @click="salvaPartita">{{ modal.id ? 'Salva' : 'Crea' }}</button>
            </div>
          </div>
        </div>
      </div>
    </Teleport>
  </div>
</template>

<script setup>
import { ref, computed, onMounted, watch } from "vue"
import { useRouter } from "vue-router"
import { getAllCategorie, getCategoriaResponsabili, getCampiSportivi, creaPartita, aggiornaPartita, eliminaPartita as eliminaPartitaApi, getWeekend, getWeekendPartite, getWeekendGareTorneo, creaWeekend, aggiornaWeekend, eliminaWeekend as eliminaWeekendApi, exportPdf, exportJpeg, isParentCategory } from "../../api/index.js"
import { useStore } from "../../store.js"
import { jsPDF } from "jspdf"
import { toast } from "../../composables/useToast.js"
import { conferma } from "../../composables/useConfirm.js"
import { msgErrore } from "../../core/utils/errori.js"
import "jspdf-autotable"
// L'intestazione e lo stile di tabella sono condivisi con Programmazione Tornei: due copie del foglio
// di stile sono due documenti che il giorno dopo non si assomigliano piu', e qui la forma di
// riferimento e' proprio questa perche' e' quella che la societa' gia' usa e riconosce
import { intestazionePdf, BASE_TABELLA, barra, didParseCellBarra, coloraDomenica } from "../../core/utils/pdfTHOF.js"
const router = useRouter()
const { societaAttiva } = useStore()

const societaNome = computed(() => societaAttiva.value?.nome || societaAttiva.value?.nome_breve || 'Società')

const categorie = ref([])
const categorieOperative = computed(() => {
  // Ordine crescente per anno, come le categorie sono gia' mostrate a schermo nella stessa pagina
  // (weekendPartiteGrouped). Senza sort si eredita l'ordine dell'API, che e' anno DESC e Postgres
  // mette i NULL per primi: la prima voce del menu era "Portieri Scuola Calcio" (anno NULL)
  return (categorie.value || [])
    .filter(c => !isParentCategory(c, categorie.value))
    .slice()
    .sort((a, b) => (a.anno || 9999) - (b.anno || 9999))
})

// Preselezione del modal "Aggiungi Partita": la categoria dei piu' piccoli, cioe' l'anno di
// nascita piu' alto. Non categorieOperative[0]: dipendeva dall'ordine di una query e, con i NULL
// per primi, faceva aprire il modal su "Portieri Scuola Calcio", una categoria che il weekend
// non gioca. Un criterio scritto e' anche piu' leggibile di "[0]"
function categoriaPiuPiccola() {
  const conAnno = categorieOperative.value.filter(c => c.anno)
  if (!conAnno.length) return categorieOperative.value[0] || null
  return conAnno.reduce((max, c) => (c.anno > max.anno ? c : max), conAnno[0])
}
const misterPerCategoria = ref({})
const weekend = ref([])
const weekendSelezionato = ref(null)
const weekendPartite = ref([])
// Le gare di torneo che cadono nelle date del weekend: vivono in tornei_gare, arrivano dal
// calendario dei tornei e qui sono in sola lettura (si gestiscono dalla pagina Tornei).
const weekendGareTorneo = ref([])
const campiSportivi = ref([])

const modal = ref({
  show: false,
  id: null,
  categoria_id: null,
  data_partite: "",
  ora: "",
  avversario: "",
  campo: "",
  indirizzo: "",
  casa_fuori: "casa",
  mister_id: null,
  mister_manuale: "",
  risultato: "",
  goal_punti: 0,
  goal_contro: 0,
  note: "",
  weekend_id: null,
  livello: ""
})

const misterSelection = ref("")

function onMisterSelectionChange() {
  if (misterSelection.value === '__manuale__') {
    modal.value.mister_id = null
  } else if (misterSelection.value) {
    modal.value.mister_id = parseInt(misterSelection.value)
    modal.value.mister_manuale = ""
  } else {
    modal.value.mister_id = null
    modal.value.mister_manuale = ""
  }
}

const weekendModal = ref({
  show: false,
  id: null,
  nome: "",
  data_inizio: "",
  data_fine: ""
})

const weekendPartiteGrouped = computed(() => {
  const catMap = {}
  weekendPartite.value.forEach(p => {
    if (!catMap[p.categoria_id]) catMap[p.categoria_id] = []
    catMap[p.categoria_id].push(p)
  })
  const sortedCats = categorie.value
    .filter(c => catMap[c.id] && !isParentCategory(c, categorie.value))
    .sort((a, b) => (a.anno || 9999) - (b.anno || 9999))
  return sortedCats.map(cat => ({
    cat,
    partite: catMap[cat.id].sort((a, b) => (a.data_partite || '').localeCompare(b.data_partite || '') || (a.ora || '').localeCompare(b.ora || ''))
  }))
})

const weekendGareTorneoGrouped = computed(() => {
  // Stesso raggruppamento per categoria delle partite del weekend, ma le gare di torneo
  // possono avere categoria NULL (il router la deduce quando il torneo ha una sola iscritta):
  // quelle finiscono in un gruppo in fondo, senza categoria finta.
  const catMap = {}
  weekendGareTorneo.value.forEach(g => {
    const key = g.categoria_id || 0
    if (!catMap[key]) catMap[key] = []
    catMap[key].push(g)
  })
  const sortedCats = categorie.value
    .filter(c => catMap[c.id] && !isParentCategory(c, categorie.value))
    .sort((a, b) => (a.anno || 9999) - (b.anno || 9999))
  const groups = sortedCats.map(cat => ({
    cat,
    gare: catMap[cat.id].sort((a, b) => (a.data || '').localeCompare(b.data || '') || (a.ora || '').localeCompare(b.ora || ''))
  }))
  if (catMap[0]) {
    groups.push({
      cat: null,
      gare: catMap[0].sort((a, b) => (a.data || '').localeCompare(b.data || '') || (a.ora || '').localeCompare(b.ora || ''))
    })
  }
  return groups
})

function getCatName(catId) {
  const cat = categorie.value.find(c => c.id === catId)
  return cat ? `${cat.anno} - ${cat.nome}` : 'Sconosciuta'
}

function formatDate(dateStr) {
  if (!dateStr) return ''
  const [y, m, d] = dateStr.split('-')
  return `${d}/${m}/${y}`
}

function isDomenica(dataStr) {
  if (!dataStr) return false
  const parts = dataStr.split('-')
  if (parts.length !== 3) return false
  const dt = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]))
  return dt.getDay() === 0
}

function getRisultatoClass(punti, contro) {
  if (punti > contro) return 'win'
  if (punti < contro) return 'loss'
  return 'draw'
}

function getGiornoSettimana(dataStr) {
  if (!dataStr) return ''
  const giorni = ['Domenica', 'Lunedì', 'Martedì', 'Mercoledì', 'Giovedì', 'Venerdì', 'Sabato']
  const parts = dataStr.split('-')
  if (parts.length !== 3) return ''
  const d = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]))
  return giorni[d.getDay()]
}

function getMisterName(catId, misterId, misterManuale = null) {
  if (misterManuale && misterManuale.trim()) return misterManuale.trim()
  const lista = misterPerCategoria.value[catId] || []
  const m = lista.find(r => r.id === misterId)
  return m ? m.cognome : 'N/D'
}

function getMisterDisplay(catId, misterId, misterManuale = null, withPhone = false) {
  if (misterManuale && misterManuale.trim()) {
    return misterManuale.trim()
  }
  const lista = (misterPerCategoria.value[catId] || []).filter(r => r.ruolo !== 'dirigente')
  if (misterId) {
    const m = lista.find(r => r.id === misterId)
    if (m) {
      if (withPhone && m.cellulare) {
        return `${m.cognome} (${m.cellulare})`
      }
      return m.cognome || `${m.nome} ${m.cognome}`
    }
  }
  if (lista.length) {
    return lista.map(m => {
      if (withPhone && m.cellulare) {
        return `${m.cognome} (${m.cellulare})`
      }
      return m.cognome
    }).join(', ')
  }
  return '-'
}

function getMisterHeaderLabel(catId) {
  const lista = (misterPerCategoria.value[catId] || []).filter(r => r.ruolo !== 'dirigente')
  if (!lista.length) return ''
  return lista.map(m => {
    const nomeCompleto = [m.cognome, m.nome].filter(Boolean).join(' ')
    return m.cellulare ? `${nomeCompleto} (${m.cellulare})` : nomeCompleto
  }).join('  •  ')
}

function getMisterPerCategoria(catId) {
  return misterPerCategoria.value[catId] || []
}

// Presentazione precompilata dall'orario gara: 45' prima in casa, 60' in trasferta.
// Resta un campo libero del form: la ricalcoliamo solo finche' non viene toccata a mano,
// perche' altrimenti cambiare l'orario gara schiaccerebbe la scelta fatta dal Responsabile.
const MINUTI_PRESENTAZIONE = { casa: 45, fuori: 60 }
const presentazioneModificata = ref(false)
// La rasterizzazione di un calendario a 3x non e' istantanea: senza questa guardia un doppio tap
// condividerebbe due volte lo stesso foglio
const esportandoJpeg = ref(false)

function calcolaPresentazione(ora, casaFuori) {
  const m = String(ora || '').match(/^(\d{1,2}):(\d{2})/)
  if (!m) return ''
  const h = parseInt(m[1], 10)
  const mi = parseInt(m[2], 10)
  if (h > 23 || mi > 59) return ''
  const taglio = MINUTI_PRESENTAZIONE[casaFuori === 'fuori' ? 'fuori' : 'casa']
  let totale = h * 60 + mi - taglio
  if (totale < 0) totale = 0
  return String(Math.floor(totale / 60)).padStart(2, '0') + ':' + String(totale % 60).padStart(2, '0')
}

const hintPresentazione = computed(() => {
  if (!modal.value.ora) return "Inserisci l'orario gara: la presentazione viene calcolata da quello"
  const taglio = modal.value.casa_fuori === 'fuori' ? MINUTI_PRESENTAZIONE.fuori : MINUTI_PRESENTAZIONE.casa
  return `Predefinita ${taglio} minuti prima dell'inizio, comunque modificabile`
})

watch(() => [modal.value.ora, modal.value.casa_fuori], ([ora, casaFuori]) => {
  if (presentazioneModificata.value) return
  modal.value.ora_presentazione = calcolaPresentazione(ora, casaFuori)
})

function apriModal(partita, defaultCatId, defaultWeekendId) {
  if (partita) {
    let initialMisterSel = ""
    if (partita.mister_manuale && partita.mister_manuale.trim()) {
      initialMisterSel = "__manuale__"
    } else if (partita.mister_id) {
      initialMisterSel = String(partita.mister_id)
    }
    misterSelection.value = initialMisterSel
    // Se la partita ha gia' una presentazione e' una scelta fatta: non va ricalcolata.
    presentazioneModificata.value = !!(partita.ora_presentazione && String(partita.ora_presentazione).trim())
    modal.value = {
      show: true,
      id: partita.id,
      categoria_id: partita.categoria_id,
      data_partite: partita.data_partite || "",
      ora: partita.ora ? partita.ora.slice(0, 5) : "",
      // Prima qui il campo mancava del tutto: non finiva nel payload e il PUT della rotta,
      // che riscrive tutta la riga, lo azzerava a ogni salvataggio.
      ora_presentazione: partita.ora_presentazione ? String(partita.ora_presentazione).slice(0, 5) : "",
      avversario: partita.avversario || "",
      campo: partita.campo || "",
      indirizzo: partita.indirizzo || "",
      casa_fuori: partita.casa_fuori || "casa",
      mister_id: partita.mister_id || null,
      mister_manuale: partita.mister_manuale || "",
      risultato: partita.risultato || "",
      goal_punti: partita.goal_punti || 0,
      goal_contro: partita.goal_contro || 0,
      note: partita.note || "",
      weekend_id: partita.weekend_id || defaultWeekendId || weekendSelezionato.value?.id || null,
      livello: partita.livello || ""
    }
  } else {
    misterSelection.value = ""
    presentazioneModificata.value = false
    const defaultData = weekendSelezionato.value?.data_inizio || ""
    modal.value = {
      show: true,
      id: null,
      categoria_id: defaultCatId || categoriaPiuPiccola()?.id || null,
      data_partite: defaultData,
      ora: "",
      ora_presentazione: "",
      avversario: "",
      campo: "",
      indirizzo: "",
      casa_fuori: "casa",
      mister_id: null,
      mister_manuale: "",
      risultato: "",
      goal_punti: 0,
      goal_contro: 0,
      note: "",
      weekend_id: defaultWeekendId || weekendSelezionato.value?.id || null,
      livello: ""
    }
  }
}

function onCampoChange() {
  if (!modal.value.campo) return
  const cVal = modal.value.campo.trim().toLowerCase()
  if (!cVal) return
  let match = campiSportivi.value.find(
    cs => cs.nome && cs.nome.trim().toLowerCase() === cVal
  )
  if (!match && cVal.length >= 3) {
    const candidates = campiSportivi.value.filter(
      cs => cs.nome && cs.indirizzo && (
        cs.nome.trim().toLowerCase().includes(cVal) ||
        cVal.includes(cs.nome.trim().toLowerCase())
      )
    )
    if (candidates.length === 1) {
      match = candidates[0]
    }
  }
  if (match && match.indirizzo) {
    modal.value.indirizzo = match.indirizzo
  }
}

function chiudiModal() {
  modal.value.show = false
}

async function salvaPartita() {
  if (!modal.value.categoria_id) {
    toast.warning('Seleziona la categoria della partita')
    return
  }
  if (!modal.value.data_partite) {
    toast.warning('Inserisci la data della partita')
    return
  }
  if (misterSelection.value === '__manuale__') {
    modal.value.mister_id = null
    modal.value.mister_manuale = (modal.value.mister_manuale || '').trim()
  } else if (misterSelection.value) {
    modal.value.mister_id = parseInt(misterSelection.value)
    modal.value.mister_manuale = ""
  } else {
    modal.value.mister_id = null
    modal.value.mister_manuale = ""
  }
  const payload = {
    ...modal.value,
    ora: modal.value.ora ? modal.value.ora.slice(0, 5) : null,
    // mandato sempre, anche quando e' vuoto: svuotare il campo deve essere una scelta
    // espressa del Responsabile, non un effetto collaterale del form
    ora_presentazione: modal.value.ora_presentazione ? modal.value.ora_presentazione.slice(0, 5) : null,
    societa_id: societaAttiva.value?.id || null
  }
  try {
    if (modal.value.id) {
      await aggiornaPartita(modal.value.id, payload)
    } else {
      await creaPartita(payload)
    }
    loadCampiSportivi()
    chiudiModal()
    if (weekendSelezionato.value) {
      await caricaWeekendPartite(weekendSelezionato.value.id)
    }
  } catch (err) {
    console.error('Errore salvataggio partita:', err)
    toast.error(msgErrore(err, 'Errore durante il salvataggio della partita'))
  }
}

async function eliminaPartita(id) {
  if (!(await conferma({ titolo: 'Eliminare partita', confermaLabel: 'Elimina', pericoloso: true }))) return
  try {
    await eliminaPartitaApi(id)
  } catch (e) {
    console.error('Errore eliminazione partita:', e)
    toast.error(msgErrore(e, "Errore durante l'eliminazione della partita"))
    return
  }
  if (weekendSelezionato.value) {
    await caricaWeekendPartite(weekendSelezionato.value.id)
  }
}

async function loadCategorie() {
  const societaId = societaAttiva.value?.id || null
  try {
    categorie.value = (await getAllCategorie(societaId)).data || []
  } catch (e) {
    console.error('Errore caricamento categorie:', e)
    categorie.value = []
  }
  const misterPromises = categorie.value.map(async (cat) => {
    try {
      const res = await getCategoriaResponsabili(cat.id)
      misterPerCategoria.value[cat.id] = res.data.filter(r => r.ruolo !== 'dirigente')
    } catch (e) {
      // il menu dei mister uscirebbe VUOTO, e "non ce ne sono" e "la chiamata e' caduta" sono due
      // risposte diverse: il mister leggerebbe "nessun responsabile" per la sua categoria e chiamerebbe
      // la segreteria per un dato che invece c'e'. Il testo a schermo e' scelta del titolare; l'errore no
      console.error('ProgrammazionePartite: lettura responsabili fallita per la categoria', cat.id, e)
      misterPerCategoria.value[cat.id] = []
    }
  })
  await Promise.all(misterPromises)
}

async function loadWeekend() {
  const societaId = societaAttiva.value?.id || null
  try {
    const res = await getWeekend(societaId)
    weekend.value = res.data || []
  } catch (e) {
    console.error('Errore caricamento weekend:', e)
    weekend.value = []
  }
}

async function loadCampiSportivi() {
  const societaId = societaAttiva.value?.id || null
  try {
    const res = await getCampiSportivi(societaId)
    campiSportivi.value = res.data || []
  } catch (e) {
    console.error('Errore caricamento campi sportivi:', e)
    campiSportivi.value = []
  }
}

async function caricaWeekendPartite(weekendId) {
  try {
    const res = await getWeekendPartite(weekendId)
    weekendPartite.value = res.data || []
  } catch (e) {
    console.error('Errore caricamento partite weekend:', e)
    weekendPartite.value = []
  }
  try {
    const res = await getWeekendGareTorneo(weekendId)
    weekendGareTorneo.value = res.data || []
  } catch (e) {
    console.error('Errore caricamento gare torneo del weekend:', e)
    weekendGareTorneo.value = []
  }
}

function apriModalWeekend(weekend) {
  if (weekend) {
    weekendModal.value = {
      show: true,
      id: weekend.id,
      nome: weekend.nome,
      data_inizio: weekend.data_inizio,
      data_fine: weekend.data_fine
    }
  } else {
    weekendModal.value = {
      show: true,
      id: null,
      nome: "",
      data_inizio: "",
      data_fine: ""
    }
  }
}

function chiudiModalWeekend() {
  weekendModal.value.show = false
}

async function salvaWeekend() {
  const payload = {
    ...weekendModal.value,
    societa_id: societaAttiva.value?.id || null
  }
  if (weekendModal.value.id) {
    await aggiornaWeekend(weekendModal.value.id, payload)
  } else {
    await creaWeekend(payload)
  }
  chiudiModalWeekend()
  await loadWeekend()
  if (weekendSelezionato.value && weekendModal.value.id === weekendSelezionato.value.id) {
    const w = weekend.value.find(x => x.id === weekendModal.value.id)
    if (w) weekendSelezionato.value = w
  }
}

async function eliminaWeekendFn(id) {
  if (!(await conferma({ titolo: 'Eliminare weekend', messaggio: 'Verranno eliminate anche le partite e le assegnazioni collegate.', confermaLabel: 'Elimina', pericoloso: true }))) return
  try {
    await eliminaWeekendApi(id)
  } catch (e) {
    console.error('Errore eliminazione weekend:', e)
    toast.error(msgErrore(e, "Errore durante l'eliminazione del weekend"))
    return
  }
  if (weekendSelezionato.value && weekendSelezionato.value.id === id) {
    weekendSelezionato.value = null
  }
  await loadWeekend()
}

function esc(s) {
  if (s == null) return ''
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;')
}

async function stampaWeekend() {
  if (!weekendSelezionato.value) return
  const win = window.open('', '_blank')
  if (!win) {
    return esportaPDFWeekend()
  }
  const sorted = weekendPartiteGrouped.value.map(g => ({
    cat: g.cat,
    partite: g.partite.sort((a, b) => a.data_partite.localeCompare(b.data_partite))
  }))
  const rows = []
  sorted.forEach(g => {
    const catLabel = `${esc(g.cat.anno)} - ${esc(g.cat.nome)}`
    rows.push(`<tr class="cat-divider"><td colspan="7">${catLabel}</td></tr>`)
    g.partite.forEach(p => {
      const data = esc(formatDate(p.data_partite))
      const ora = esc(p.ora ? p.ora.slice(0, 5) : '-')
      const cf = p.casa_fuori === 'fuori' ? '✈️ Trasferta' : '🏠 Casa'
      const campo = esc(p.campo || '-')
      const indirizzo = esc(p.indirizzo || '-')
      const mister = esc(getMisterDisplay(p.categoria_id, p.mister_id, p.mister_manuale, false))
      const aversario = esc(p.avversario || '-')
      rows.push(`<tr>
        <td>${data}</td><td>${ora}</td><td>${cf}</td><td>${aversario}</td><td>${campo}</td><td>${indirizzo}</td><td>${mister}</td>
      </tr>`)
    })
  })
  win.document.write(`<!DOCTYPE html><html><head><title>${esc(weekendSelezionato.value.nome)} - ${esc(societaNome.value)}</title>
    <style>
      body{font-family:Arial,sans-serif;margin:20px;font-size:12px;color:#1a1a1a}
      h1{margin:0 0 5px;font-size:20px}p.sub{color:#666;margin:0 0 15px}
      table{width:100%;border-collapse:collapse}
      th,td{border:1px solid #ddd;padding:6px 8px;text-align:left}
      th{background:#f3f4f6;font-weight:700}
      tr:nth-child(even) td{background:#fafafa}
      .cat-divider{background:#1e1e1e !important;color:#fff;font-weight:700;font-size:13px;padding:8px 10px !important}
    </style></head><body>
    <h1>${esc(weekendSelezionato.value.nome)} - ${esc(societaNome.value)}</h1><p class="sub">${esc(formatDate(weekendSelezionato.value.data_inizio))} - ${esc(formatDate(weekendSelezionato.value.data_fine))} | Stampato il ${new Date().toLocaleDateString('it-IT')}</p>
    <table><thead><tr><th>Data</th><th>Ora</th><th>Casa/Trasferta</th><th>Avversario</th><th>Campo</th><th>Indirizzo</th><th>Mister</th></tr></thead>
    <tbody>${rows.join('')}</tbody></table>
    <script>window.print()<\/script></body></html>`)
  win.document.close()
}

const HOUSE_ICON_PNG = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAABmJLR0QA/wD/AP+gvaeTAAACRElEQVR4nO3ZsWsTYRjH8d/z5BA00kFt3rlgXASXgtRNHCQXtaASQRMR/QMU/Qs6CDrp6iamp0NrEQptVKRkUnc3LSgoQrUoCJEKyT0SlIJFTbi8ubvc836mkHvvvdwzHN8kgOM4juM4WlFiVxaQCfwbINq+tnrwKmZmQjUD2D9X2fZ5o3UXhHO/31oY+yrV1cuNH5kfgKkfzQt58wD8LYdW2iQnv9Qa3zI7gMKDaUOd9pIAk/9Y8ir0vNL62cWPmRuAqZ+YEOo8BrCvx9K3YYjS+oXl13F8Lo7jInvuH5sU6rzo4+a7JpjluQn8qUwMwNT9IxzKSvdl/2fRbhF6Nh74W58TozWAwqxfFaIGgLEIp+dJaHE88C9hiHLD2tjMlq8AdAeAN8A2TKDp/KkitR69aWIkBiAgs9e/KaDrlh6y3T0O7zxd3NU6UH2KZlMs7PnH5sMMHNsWdrS/195dbG6kbgDmV+A8BFDCcFkNJoopcGyzFkwUY+DYZiWYOMbAsc1KMHG8gWPb4MHECQSObQMFUy6hwLEtcjDlEgwc2yIFE6UkcBILJkpR4CQSTJSywIk9mKhH4DwBUMRo+28wcY/AGfWb3wymwr3jh/52kKLsaILynAgqSBEizK/Vls+k8jfBNGMox1COoZwX47VeitCtfhYSyTUAU5kaABHefzq/1P1PsCcTlCsi8QyAoRxDOYZyDOUYyjGUYyjHUI6hHEM5hnIM5RjKMZTzopwkHb4tJH19td0U0oe07O84juM4juPAwU9Xm/HxBvzgWAAAAABJRU5ErkJggg=='

const PLANE_ICON_PNG = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAABmJLR0QA/wD/AP+gvaeTAAAD3UlEQVR4nO2bX4gbRRzHP7/JJjmxIFZ7hVLBFi6XU4qg14e+HSIU8aRFKfhgqaAPRUGoiEl80CJoktZSSwVFEaQKIgfFmiKCtVLwwAcF8cFc71QK+qBcLSKcl+wm+5O9a/HUay57yW7+bD6wL7Mz85vfd4fv7kwmMGDAgAERRsIO+MOzG4brMfsJhTsF/VWVD9JHnK+JggDlTGKHQc6D3rqiWBU5lC5WT9DPAnxxGGvLYsJ70netctvROuPpV+3vCBkTVqCtVWvndZL3iEtMD9ABTFiBVM2WxjVkK/0sgLtGLOmAIYcqQLdiiDiGiGOIOIaIY4g4hohjiDiGiGOIOIaIY4g4hogjYQQpZ4cmjLpvAOkG1SoIRbNg50dOUqUfBPjp+Rs3O65zFOXRZmMJzLliDqYLlfNBjm1FvPajILOZ+H4wx/6z/9d8F8L7OPYzo8e4TC8JUM4lU8b1prvc24burohobqTgvC1LunaxAD8f4oa/kokMShZI0kZU5IKIHhzN2zN0owDl5kyuVQIxSQnb5Fql3SYpHTK5VmmbSUqHTa7jJindYHKdNEnxYXJvAqN0L+sySWnS5PbTI/g1SQnY5BYRPhe0pGrioK83qHsa3OOiZhLhIYWRMEzSWq1wNhM/CfLU+nxF5r2EBfloyK6eu+04i17pTDaxTxp0J1BPFWtfAt6VLWfj98SQParsBXb4HcTSrLXiu8HZ7FsAQYZ9pn5JRT82xEp/XqlcGH8LhxYZKzjfAN71Qjk7dLuo7hHcSZCJ6437/8jwWjWsFsb4vSglFfdsqlibXn4NtZz3qowVKpcA7wDFiXKOW4wbf0CQSYX7gQ2t9G35qFtH5Ss1WnLrcvqOo9U5OsBYnt/BOQWc8l7NlUTyPleZRNy9zTxxvwIsXjMxyyTObH9l4Te6iGV/qZaAku7jydnt1i6/JmqtWir6iVHz3koTC2p6twuZog7LJqqQm8nG7xYVz0D9C5AqOO/Swyz50T8m2hBDxDFEHEPEMUQcQ8QxRBwTWiDVjY3uK7rRW4USMhJ0AC+pi5nk04IeARJrjOasK/Zjy5+7fSDAjxlucki8I/Cwj2a/qHEfSedr0/SyABez8Z2ofAhsW0fzGsLLqSH7JTnsnbLtMQ+YeS7+OCrT60zew0J5cbaSOEPAmEA6FdntHYFvuSNvmdtfr0GZF5gCPUDN3uSKjquQvTpbAvnxM8gdoWaoC3yLcu7fO0fXcC5fXbEV53JsqmtiQuBBUbzdnpvpVQFc0U+9FXqyYn+27TX+aKbNSJ55sKeAqaW/1yxYu4gZb8trwIABAwYQEH8D5aqF+5cuhlAAAAAASUVORK5CYII='

function drawCasaTrasfertaCell(data) {
  if (data.section === 'body' && data.column.index === 2 && data.cell.raw && !data.cell.raw.colSpan) {
    const isFuori = String(data.cell.raw).toLowerCase().includes('trasferta')
    const iconImg = isFuori ? PLANE_ICON_PNG : HOUSE_ICON_PNG
    const text = isFuori ? 'Trasferta' : 'Casa'

    const cellX = data.cell.x
    const cellY = data.cell.y
    const cellW = data.cell.width
    const cellH = data.cell.height

    const iconSize = 3.6
    data.doc.setFontSize(8.5)
    data.doc.setFont(undefined, 'bold')
    const textW = data.doc.getTextWidth(text)
    const spacing = 1.4
    const totalW = iconSize + spacing + textW

    const startX = cellX + (cellW - totalW) / 2
    const iconY = cellY + (cellH - iconSize) / 2

    data.doc.addImage(iconImg, 'PNG', startX, iconY, iconSize, iconSize)

    if (isFuori) {
      data.doc.setTextColor(217, 119, 6)
    } else {
      data.doc.setTextColor(22, 163, 74)
    }
    data.doc.text(text, startX + iconSize + spacing, cellY + cellH / 2 + 1.1)
    data.doc.setTextColor(0)
  }
}

/**
 * Consegna il documento gia' costruito. Il `formato` sceglie solo **come** viene consegnato, non cosa
 * c'e' dentro: `doc` e' lo stesso oggetto jsPDF, quindi la JPEG esce dai byte stessi del PDF e non da
 * una seconda impaginazione. E' l'unico punto in cui i due percorsi si separano.
 */
async function consegna(doc, filename, titolo, formato) {
  if (formato !== 'jpeg') {
    await exportPdf(doc, filename, titolo)
    return
  }
  if (esportandoJpeg.value) return
  esportandoJpeg.value = true
  try {
    await exportJpeg(doc, filename, titolo)
  } finally {
    esportandoJpeg.value = false
  }
}

async function esportaPDFWeekend(formato = 'pdf') {
  if (!weekendSelezionato.value) return
  const doc = new jsPDF({ orientation: 'landscape' })
  const nome = societaNome.value
  const startY = intestazionePdf(doc, {
    titolo: `${weekendSelezionato.value.nome} - ${nome}`,
    sottotitolo: `${formatDate(weekendSelezionato.value.data_inizio)} - ${formatDate(weekendSelezionato.value.data_fine)} | Generato il ${new Date().toLocaleDateString('it-IT')}`
  })
  const sorted = weekendPartiteGrouped.value.map(g => ({
    cat: g.cat,
    partite: g.partite.slice().sort((a, b) => (a.data_partite || '').localeCompare(b.data_partite || '') || (a.ora || '').localeCompare(b.ora || ''))
  }))
  const headers = [['Data', 'Ora', 'C/T', 'Avversario', 'Livello', 'Campo', 'Indirizzo', 'Mister']]
  const body = []
  sorted.forEach(g => {
    const catLabel = `${g.cat.anno} - ${g.cat.nome}`
    body.push(barra(catLabel, 8))
    g.partite.forEach(p => {
      const isDom = isDomenica(p.data_partite)
      const data = formatDate(p.data_partite) + (isDom ? ' (DOM)' : '')
      const ora = p.ora ? p.ora.slice(0, 5) : '-'
      const cf = p.casa_fuori === 'fuori' ? 'Trasferta' : 'Casa'
      const campo = p.campo || '-'
      const indirizzo = p.indirizzo || '-'
      const mister = getMisterDisplay(p.categoria_id, p.mister_id, p.mister_manuale, false)
      const aversario = p.avversario || '-'
      const livello = p.livello || '-'
      body.push([data, ora, cf, aversario, livello, campo, indirizzo, mister])
    })
  })
  // Le gare di torneo cadute nelle date del weekend: senza di loro il calendario non e'
  // completo (chi stampa il PDF non vede le gare di Natale che cadono nel weekend). Barra
  // grigia 'torneo' per distinguerle dalle categorie delle partite normali.
  weekendGareTorneoGrouped.value.forEach(g => {
    const catLabel = g.cat ? `${g.cat.anno} - ${g.cat.nome}` : 'Gare di torneo'
    body.push(barra(catLabel, 8, 'torneo'))
    g.gare.forEach(gara => {
      const isDom = isDomenica(gara.data)
      const data = formatDate(gara.data) + (isDom ? ' (DOM)' : '')
      const ora = gara.ora || '-'
      const campo = gara.campo || '-'
      const indirizzo = gara.indirizzo || '-'
      const avversario = gara.avversario || '-'
      const torneo = `Torneo: ${gara.torneo_nome}`
      body.push([data, ora, '', avversario, torneo, campo, indirizzo, ''])
    })
  })
  doc.autoTable({
    ...BASE_TABELLA,
    head: headers,
    body: body,
    startY,
    columnStyles: {
      0: { cellWidth: 26, halign: 'center' },
      1: { cellWidth: 15, halign: 'center' },
      2: { cellWidth: 26, halign: 'center' },
      3: { cellWidth: 'wrap' },
      4: { cellWidth: 24, halign: 'center' },
      5: { cellWidth: 'wrap' },
      6: { cellWidth: 'wrap' },
      7: { cellWidth: 'wrap' }
    },
    didParseCell: function(d) {
      didParseCellBarra(d)
      if (d.section === 'body' && d.cell && !d.raw?.colSpan) {
        coloraDomenica(d, 0)
        if (d.column.index === 2) {
          d.cell.text = []
        }
      }
    },
    didDrawCell: function(d) {
      drawCasaTrasfertaCell(d)
    }
  })
  const filename = `${weekendSelezionato.value.nome.replace(/\s+/g, '_').toLowerCase()}_${nome.replace(/\s+/g, '_').toLowerCase()}.pdf`
  await consegna(doc, filename, `Partite ${weekendSelezionato.value.nome}`, formato)
}

async function esportaPDFGenitori(group = null, formato = 'pdf') {
  if (!weekendSelezionato.value) return
  const doc = new jsPDF({ orientation: 'landscape' })
  const nome = societaNome.value
  const startY = intestazionePdf(doc, {
    titolo: `${weekendSelezionato.value.nome} - ${nome}`,
    sottotitolo: `${formatDate(weekendSelezionato.value.data_inizio)} - ${formatDate(weekendSelezionato.value.data_fine)} | Generato il ${new Date().toLocaleDateString('it-IT')}`
  })

  const groupsToExport = group ? [group] : weekendPartiteGrouped.value
  const sorted = groupsToExport.map(g => ({
    cat: g.cat,
    partite: (g.partite || []).slice().sort((a, b) => (a.data_partite || '').localeCompare(b.data_partite || '') || (a.ora || '').localeCompare(b.ora || ''))
  }))

  const headers = [['Data', 'Ora', 'C/T', 'Avversario', 'Campo', 'Indirizzo', 'Mister']]
  const body = []
  sorted.forEach(g => {
    const catLabel = `${g.cat.anno} - ${g.cat.nome}`
    body.push(barra(catLabel, 7))
    g.partite.forEach(p => {
      const isDom = isDomenica(p.data_partite)
      const data = formatDate(p.data_partite) + (isDom ? ' (DOM)' : '')
      const ora = p.ora ? p.ora.slice(0, 5) : '-'
      const cf = p.casa_fuori === 'fuori' ? 'Trasferta' : 'Casa'
      const campo = p.campo || '-'
      const indirizzo = p.indirizzo || '-'
      const mister = getMisterDisplay(p.categoria_id, p.mister_id, p.mister_manuale, true)
      const aversario = p.avversario || '-'
      body.push([data, ora, cf, aversario, campo, indirizzo, mister])
    })
  })

  doc.autoTable({
    ...BASE_TABELLA,
    head: headers,
    body: body,
    startY,
    columnStyles: {
      0: { cellWidth: 26, halign: 'center' },
      1: { cellWidth: 15, halign: 'center' },
      2: { cellWidth: 26, halign: 'center' },
      3: { cellWidth: 'wrap' },
      4: { cellWidth: 'wrap' },
      5: { cellWidth: 'wrap' },
      6: { cellWidth: 'wrap' }
    },
    didParseCell: function(d) {
      didParseCellBarra(d)
      if (d.section === 'body' && d.cell && !d.raw?.colSpan) {
        coloraDomenica(d, 0)
        if (d.column.index === 2) {
          d.cell.text = []
        }
      }
    },
    didDrawCell: function(d) {
      drawCasaTrasfertaCell(d)
    }
  })

  const filename = group
    ? `gare_${(group.cat.anno + '_' + group.cat.nome).replace(/[\s\/-]+/g, '_').toLowerCase()}_genitori.pdf`
    : `${weekendSelezionato.value.nome.replace(/\s+/g, '_').toLowerCase()}_${nome.replace(/\s+/g, '_').toLowerCase()}_genitori.pdf`
  const title = group
    ? `Gare ${group.cat.anno} - ${group.cat.nome} - Genitori`
    : `Partite ${weekendSelezionato.value.nome} - Genitori`
  await consegna(doc, filename, title, formato)
}

onMounted(() => {
  loadCategorie()
  loadWeekend()
  loadCampiSportivi()
})

watch(weekendSelezionato, (newVal) => {
  if (newVal) {
    caricaWeekendPartite(newVal.id)
  }
})


</script>

<style scoped>
.partite-page {
  padding: 2rem;
  max-width: 1000px;
  margin: 0 auto;
}

.page-header {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
  margin-bottom: 1.5rem;
  animation: slideUp 0.4s ease-out;
}

.header-content {
  display: flex;
  align-items: flex-start;
  gap: 1rem;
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

.btn-add {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.625rem 1rem;
  background: var(--color-primary);
  border: none;
  border-radius: var(--radius-md);
  color: white;
  font-size: 0.875rem;
  font-weight: 600;
  cursor: pointer;
  transition: all var(--transition-fast);
}

.btn-add:hover {
  opacity: 0.9;
  transform: translateY(-1px);
}

.btn-add svg {
  width: 18px;
  height: 18px;
}

.header-actions {
  display: flex;
  gap: 0.5rem;
  align-items: center;
}

.btn-secondary {
  display: flex;
  align-items: center;
  gap: 0.375rem;
  padding: 0.625rem 0.875rem;
  background: var(--color-surface-elevated, #1e1e1e);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-md);
  color: var(--color-text);
  font-size: 0.8125rem;
  font-weight: 600;
  cursor: pointer;
  transition: all var(--transition-fast);
}

.btn-secondary:hover {
  border-color: var(--color-primary);
  color: var(--color-primary);
}

.filters-bar {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  margin-bottom: 1.5rem;
  flex-wrap: wrap;
  padding: 1rem;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-lg);
}

.filter-select {
  padding: 0.5rem 0.75rem;
  background: var(--color-bg);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-sm);
  color: var(--color-text);
  font-size: 0.875rem;
}

.filter-group {
  display: flex;
  align-items: center;
  gap: 0.375rem;
}

.filter-group label {
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--color-text-muted);
}

.filter-group input {
  padding: 0.5rem 0.625rem;
  background: var(--color-bg);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-sm);
  color: var(--color-text);
  font-size: 0.875rem;
}

.btn-filter {
  padding: 0.5rem 0.75rem;
  background: rgba(220, 38, 38, 0.1);
  border: 1px solid var(--color-primary);
  border-radius: var(--radius-sm);
  color: var(--color-primary);
  font-size: 0.8125rem;
  font-weight: 600;
  cursor: pointer;
  transition: all var(--transition-fast);
}

.btn-filter:hover {
  background: var(--color-primary);
  color: white;
}

.partite-list {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}

.categorie-grouped {
  display: flex;
  flex-direction: column;
  gap: 2rem;
}

.categoria-section {
  animation: slideUp 0.3s ease-out both;
}

.categoria-section-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 0.75rem;
  margin-bottom: 1rem;
  padding-bottom: 0.75rem;
  border-bottom: 2px solid var(--color-primary);
}

.categoria-title {
  font-size: 1.25rem;
  font-weight: 700;
  color: var(--color-text);
  margin: 0;
  letter-spacing: -0.01em;
}

.btn-add-cat {
  width: 32px;
  height: 32px;
  display: flex;
  align-items: center;
  justify-content: center;
  background: rgba(220, 38, 38, 0.1);
  border: 1px solid transparent;
  border-radius: var(--radius-sm);
  cursor: pointer;
  transition: all var(--transition-fast);
  color: var(--color-primary);
  flex-shrink: 0;
}

.btn-add-cat:hover {
  background: var(--color-primary);
  color: white;
}

.partita-card {
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-lg);
  padding: 1rem 1.25rem;
  animation: slideUp 0.3s ease-out both;
  transition: all var(--transition-fast);
}

.partita-card:hover {
  border-color: var(--color-primary);
  box-shadow: 0 4px 12px rgba(0, 0, 0, 0.08);
}

.partita-card.played {
  border-left: 3px solid #10b981;
}

.partita-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 0.75rem;
}

.partita-cat {
  font-size: 0.75rem;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.05em;
  color: var(--color-primary);
  background: rgba(220, 38, 38, 0.1);
  padding: 0.25rem 0.5rem;
  border-radius: 4px;
}

.partita-actions {
  display: flex;
  gap: 0.375rem;
}

.btn-icon-sm {
  width: 28px;
  height: 28px;
  display: flex;
  align-items: center;
  justify-content: center;
  background: transparent;
  border: 1px solid var(--color-border);
  border-radius: var(--radius-sm);
  cursor: pointer;
  transition: all var(--transition-fast);
  color: var(--color-text-muted);
}

.btn-icon-sm:hover {
  background: var(--color-primary);
  border-color: var(--color-primary);
  color: white;
}

.btn-icon-sm.btn-delete:hover {
  background: #dc2626;
  border-color: #dc2626;
}

.partita-body {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}

.partita-date {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  font-size: 0.875rem;
  color: var(--color-text-muted);
}

.partita-date svg {
  color: var(--color-primary);
}

.partita-time {
  font-weight: 600;
  color: var(--color-text);
}

.partita-match {
  display: flex;
  align-items: center;
  gap: 1rem;
  font-size: 1rem;
  font-weight: 600;
}

.team-name {
  color: var(--color-text);
  flex: 1;
}

.team-name:last-of-type {
  text-align: right;
}

.score {
  font-weight: 800;
  color: var(--color-primary);
  font-size: 1.125rem;
  min-width: 60px;
  text-align: center;
}

.partita-meta {
  display: flex;
  gap: 0.75rem;
  flex-wrap: wrap;
}

.meta-item {
  display: flex;
  align-items: center;
  gap: 0.375rem;
  font-size: 0.8125rem;
  color: var(--color-text-muted);
}

.meta-item.risultato {
  font-weight: 700;
  padding: 0.125rem 0.5rem;
  border-radius: 4px;
  font-size: 0.75rem;
}

.meta-item.risultato.win {
  background: rgba(16, 185, 129, 0.15);
  color: #10b981;
}

.meta-item.risultato.loss {
  background: rgba(220, 38, 38, 0.15);
  color: #dc2626;
}

.meta-item.risultato.draw {
  background: rgba(245, 158, 11, 0.15);
  color: #f59e0b;
}

.casa-fuori-badge {
  display: inline-flex;
  align-items: center;
  gap: 0.35rem;
  font-size: 0.7rem;
  font-weight: 700;
  padding: 0.125rem 0.5rem;
  border-radius: 4px;
  text-transform: uppercase;
  letter-spacing: 0.03em;
}

.casa-fuori-badge .badge-icon {
  flex-shrink: 0;
}

.casa-fuori-badge.casa {
  background: rgba(16, 185, 129, 0.15);
  color: #10b981;
}

.casa-fuori-badge.fuori {
  background: rgba(245, 158, 11, 0.15);
  color: #f59e0b;
}

.giorno-badge {
  background: rgba(59, 130, 246, 0.1);
  color: #3b82f6;
  font-weight: 600;
  padding: 0.125rem 0.5rem;
  border-radius: 4px;
}

.giorno-badge.domenica-badge {
  background: rgba(245, 158, 11, 0.15) !important;
  color: #d97706 !important;
  border: 1px solid rgba(245, 158, 11, 0.35) !important;
  font-weight: 700 !important;
}

.partita-card.is-domenica {
  border-left: 4px solid #f59e0b;
}

.partita-card.is-domenica .partita-date {
  color: #d97706;
  font-weight: 700;
}

.mister-badge {
  background: rgba(139, 92, 246, 0.1);
  color: #8b5cf6;
  font-weight: 600;
  padding: 0.125rem 0.5rem;
  border-radius: 4px;
}

.livello-badge {
  background: rgba(59, 130, 246, 0.1);
  color: #3b82f6;
  font-weight: 600;
  padding: 0.125rem 0.5rem;
  border-radius: 4px;
}

.torneo-badge {
  background: rgba(139, 92, 246, 0.1);
  color: #8b5cf6;
  font-weight: 600;
  padding: 0.125rem 0.5rem;
  border-radius: 4px;
}

/* Le gare di torneo nel weekend: stessa card delle partite ma con accento viola, per
   distinguere a colpo d'occhio cio' che viene dal calendario dei tornei. */
.partita-card.gara-torneo {
  border-left: 4px solid #8b5cf6;
}

.gare-torneo-section {
  margin-top: 2rem;
}

.gare-torneo-hint {
  font-size: 0.8125rem;
  color: var(--color-text-muted);
  margin-top: 0.25rem;
}

.partita-note {
  font-size: 0.8125rem;
  color: var(--color-text-muted);
  font-style: italic;
  padding: 0.5rem 0.75rem;
  background: var(--color-bg);
  border-radius: var(--radius-sm);
  margin-top: 0.25rem;
}

.empty-state {
  text-align: center;
  padding: 4rem 2rem;
  color: var(--color-text-muted);
}

.empty-state svg {
  margin-bottom: 1rem;
  opacity: 0.3;
}

.empty-state p {
  margin-bottom: 1rem;
  font-size: 1rem;
}

.btn-add-small {
  padding: 0.5rem 1rem;
  background: var(--color-primary);
  border: none;
  border-radius: var(--radius-md);
  color: white;
  font-size: 0.875rem;
  font-weight: 600;
  cursor: pointer;
}

.modal-overlay {
  position: fixed;
  inset: 0;
  background: rgba(0,0,0,0.5);
  display: flex;
  align-items: center;
  justify-content: center;
  z-index: 1000;
  padding: 1rem;
  backdrop-filter: blur(4px);
}

.modal {
  background: var(--color-surface);
  border-radius: var(--radius-xl);
  width: 100%;
  max-width: 520px;
  max-height: 90vh;
  display: flex;
  flex-direction: column;
  box-shadow: 0 25px 50px -12px rgba(0, 0, 0, 0.25);
  overflow: hidden;
}

.modal-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  padding: 1.25rem 1.5rem;
  border-bottom: 1px solid var(--color-border);
}

.modal-header h3 {
  font-size: 1.1rem;
  font-weight: 700;
  margin: 0;
}

.modal-close {
  width: 32px;
  height: 32px;
  display: flex;
  align-items: center;
  justify-content: center;
  background: transparent;
  border: none;
  cursor: pointer;
}

.modal-close svg {
  width: 20px;
  height: 20px;
}

.modal-body {
  padding: 1.25rem 1.5rem 1.5rem;
  overflow-y: auto;
  flex: 1;
}

.form-row {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.75rem;
  margin-bottom: 0.75rem;
}

.form-group {
  margin-bottom: 0;
}

.form-group label {
  display: block;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--color-text-muted);
  margin-bottom: 0.375rem;
  text-transform: uppercase;
  letter-spacing: 0.03em;
}

.field-hint {
  margin: 0.3rem 0 0;
  font-size: 0.68rem;
  color: var(--color-text-muted);
}

.form-group input,
.form-group select,
.form-group textarea {
  width: 100%;
  padding: 0.625rem 0.75rem;
  background: var(--color-bg);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-sm);
  color: var(--color-text);
  font-size: 0.875rem;
  transition: border-color var(--transition-fast);
}

.form-group input:focus,
.form-group select:focus,
.form-group textarea:focus {
  outline: none;
  border-color: var(--color-primary);
}

.mister-manuale-box {
  margin-top: 0.5rem;
}

.mister-manuale-input {
  width: 100%;
  padding: 0.625rem 0.75rem;
  background: var(--color-bg);
  border: 1px dashed var(--color-primary);
  border-radius: var(--radius-sm);
  color: var(--color-text);
  font-size: 0.875rem;
  transition: border-color var(--transition-fast);
}

.mister-manuale-input:focus {
  outline: none;
  border-style: solid;
  border-color: var(--color-primary);
}

.modal-actions {
  display: flex;
  justify-content: flex-end;
  gap: 0.75rem;
  margin-top: 1.25rem;
  padding-top: 1rem;
  border-top: 1px solid var(--color-border);
}

.btn-cancel {
  padding: 0.625rem 1rem;
  background: transparent;
  border: 1px solid var(--color-border);
  border-radius: var(--radius-md);
  color: var(--color-text);
  font-size: 0.875rem;
  font-weight: 600;
  cursor: pointer;
  transition: all var(--transition-fast);
}

.btn-cancel:hover {
  background: var(--color-bg);
}

.btn-save {
  padding: 0.625rem 1.5rem;
  background: var(--color-primary);
  border: none;
  border-radius: var(--radius-md);
  color: white;
  font-size: 0.875rem;
  font-weight: 600;
  cursor: pointer;
  transition: all var(--transition-fast);
}

.btn-save:hover {
  opacity: 0.9;
}

@media (max-width: 640px) {
  .partite-page {
    padding: 1.25rem;
  }
  .page-header {
    flex-direction: column;
    gap: 1rem;
  }
  .filters-bar {
    flex-direction: column;
    align-items: stretch;
  }
  .form-row {
    grid-template-columns: 1fr;
  }
  .partita-match {
    flex-direction: column;
    gap: 0.25rem;
    text-align: center;
  }
  .team-name:last-of-type {
    text-align: center;
  }
  .categoria-title {
    font-size: 1rem;
  }
}

/* Tabs */
.tabs-bar {
  display: flex;
  gap: 0.5rem;
  margin-bottom: 1.5rem;
}

.tab-btn {
  padding: 0.5rem 1.25rem;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-md);
  color: var(--color-text-muted);
  font-size: 0.875rem;
  font-weight: 600;
  cursor: pointer;
  transition: all var(--transition-fast);
}

.tab-btn:hover {
  color: var(--color-text);
  border-color: var(--color-text-muted);
}

.tab-btn.active {
  background: var(--color-primary);
  border-color: var(--color-primary);
  color: white;
}

/* Weekend section */
.weekend-section {
  animation: slideUp 0.3s ease-out;
}

.weekend-list-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 1.25rem;
}

.weekend-list-header h2 {
  font-size: 1.25rem;
  font-weight: 700;
  color: var(--color-text);
  margin: 0;
}

.weekend-cards {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}

.weekend-card {
  display: flex;
  align-items: center;
  padding: 1rem 1.25rem;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-lg);
  cursor: pointer;
  transition: all var(--transition-fast);
  position: relative;
}

.weekend-card:hover {
  border-color: var(--color-primary);
  transform: translateY(-1px);
}

.weekend-card-main {
  flex: 1;
}

.weekend-card-main h3 {
  margin: 0 0 0.25rem;
  font-size: 1rem;
  font-weight: 600;
  color: var(--color-text);
}

.weekend-card-main p {
  margin: 0;
  font-size: 0.8125rem;
  color: var(--color-text-muted);
}

.weekend-card-count {
  font-size: 0.8125rem;
  color: var(--color-text-muted);
  margin-right: 1rem;
}

.count-badge {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-width: 24px;
  height: 24px;
  padding: 0 6px;
  background: var(--color-primary);
  color: white;
  border-radius: 12px;
  font-size: 0.75rem;
  font-weight: 700;
  margin-right: 4px;
}

/* Weekend detail */
.weekend-detail-header {
  display: flex;
  align-items: center;
  gap: 1rem;
  margin-bottom: 1.5rem;
  flex-wrap: wrap;
}

.weekend-detail-header h2 {
  font-size: 1.25rem;
  font-weight: 700;
  color: var(--color-text);
  margin: 0;
}

.weekend-dates {
  font-size: 0.875rem;
  color: var(--color-text-muted);
  margin: 0;
}

.weekend-actions {
  display: flex;
  gap: 0.5rem;
  margin-left: auto;
  flex-wrap: wrap;
}

.btn-back-sm {
  width: 32px;
  height: 32px;
  display: flex;
  align-items: center;
  justify-content: center;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-sm);
  cursor: pointer;
  transition: all var(--transition-fast);
  flex-shrink: 0;
}

.btn-back-sm:hover {
  background: var(--color-primary);
  border-color: var(--color-primary);
}

.btn-back-sm svg {
  color: var(--color-text);
}

.btn-secondary-sm {
  display: flex;
  align-items: center;
  gap: 0.375rem;
  padding: 0.4rem 0.75rem;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-sm);
  color: var(--color-text);
  font-size: 0.8125rem;
  font-weight: 600;
  cursor: pointer;
  transition: all var(--transition-fast);
}

.btn-secondary-sm:hover {
  border-color: var(--color-primary);
  color: var(--color-primary);
}

.btn-add-sm {
  display: flex;
  align-items: center;
  gap: 0.375rem;
  padding: 0.4rem 0.75rem;
  background: var(--color-primary);
  border: none;
  border-radius: var(--radius-sm);
  color: white;
  font-size: 0.8125rem;
  font-weight: 600;
  cursor: pointer;
  transition: all var(--transition-fast);
}

.btn-add-sm:hover {
  opacity: 0.9;
}

.btn-add-sm svg {
  width: 14px;
  height: 14px;
}

@media (max-width: 640px) {
  .weekend-detail-header {
    flex-direction: column;
    align-items: flex-start;
  }
  .weekend-actions {
    margin-left: 0;
    width: 100%;
  }
  .weekend-card {
    flex-direction: column;
    align-items: flex-start;
    gap: 0.5rem;
  }
  .weekend-card-count {
    margin-right: 0;
  }
}
</style>
