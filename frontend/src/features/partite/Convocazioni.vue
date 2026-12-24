<template>
  <div class="conv-page">
    <header class="page-header">
      <div class="header-left">
        <button class="btn-back-pill" @click="router.push('/scelta/' + (route.params.id || categoriaAttiva?.id))" title="Torna alla Scelta">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
            <line x1="19" y1="12" x2="5" y2="12"/>
            <polyline points="12 19 5 12 12 5"/>
          </svg>
          <span>Indietro</span>
        </button>
        <button class="icon-btn" @click="router.push('/')" aria-label="Home" title="Torna alla Home">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M3 9l9-7 9 7v11a2 2 0 01-2 2H5a2 2 0 01-2-2z"/><polyline points="9 22 9 12 15 12 15 22"/></svg>
        </button>
      </div>
      <div class="header-center">
        <span class="header-label">CONVOCAZIONI</span>
        <span class="header-category">{{ categoriaAttiva?.nome }} {{ categoriaAttiva?.anno }}</span>
      </div>
      <div class="header-right">
        <button class="btn btn-primary" @click="nuovaConvocazione()">+ Nuova</button>
      </div>
    </header>

    <div class="conv-body">
      <main class="editor">
        <!-- WEEKEND CHIPS -->
        <div class="weekend-chips">
          <button v-for="c in convocazioniAttive" :key="'a-' + c.id" :class="['wk', { active: convocazioneId === c.id }]" @click="caricaConvocazione(c.id)">
            {{ c.weekend_nome ? c.weekend_nome + ' · ' : '' }}{{ formatDataShort(c.data_inizio) }}{{ c.data_fine ? ' \u2013 ' + formatDataShort(c.data_fine) : '' }}
          </button>
          <button v-for="w in weekendDisponibili" :key="'w-' + w.id" class="wk wk-new" @click="creaConvocazioneDaWeekend(w)" :title="'Crea convocazione per ' + (w.nome || 'weekend') + (w.partite && w.partite.length ? ' (' + w.partite.map(p => (p.avversario || 'Gara') + (p.livello ? ' [' + p.livello + ']' : '')).join(', ') + ')' : '')">
            + {{ w.nome || (formatDataShort(w.data_inizio) + ' \u2013 ' + formatDataShort(w.data_fine)) }}
          </button>
          <span v-if="convocazioniAttive.length === 0 && weekendDisponibili.length === 0" class="no-weekend-text">
            Nessun weekend programmato dal Responsabile
          </span>
        </div>

        <!-- STORICO -->
        <div v-if="convocazioniStorico.length > 0" class="storico-section">
          <div class="storico-title">Storico</div>
          <div class="storico-chips">
            <button v-for="c in convocazioniStorico" :key="'s-' + c.id" :class="['wk', 'wk-storico', { active: convocazioneId === c.id }]" @click="caricaConvocazione(c.id)">
              {{ c.weekend_nome ? c.weekend_nome + ' · ' : '' }}{{ formatDataShort(c.data_inizio) }}{{ c.data_fine ? ' \u2013 ' + formatDataShort(c.data_fine) : '' }}
            </button>
          </div>
        </div>

        <!-- MISTER -->
        <div v-if="responsabili.length > 0" class="mister-section">
          <div class="mister-title">Responsabili</div>
          <div class="mister-list">
            <div v-for="r in responsabili" :key="r.id" class="mister-row">
              <span class="mister-name">{{ r.cognome }} {{ r.nome }}</span>
              <span class="mister-tel">{{ r.cellulare }}</span>
            </div>
          </div>
        </div>

        <!-- PAGAMENTI NON IN REGOLA -->
        <div class="alert-box pagamenti-box" :class="{ 'ok': giocatoriNonInRegola.length === 0 }">
          <span class="alert-icon">{{ giocatoriNonInRegola.length ? '⚠️' : '✅' }}</span>
          <span class="alert-label">PAGAMENTI</span>
          <span v-for="p in giocatoriNonInRegola" :key="p.id" class="alert-tag tag-non-regola">{{ p.cognome }} {{ p.nome }}</span>
          <span v-if="giocatoriNonInRegola.length === 0" class="alert-none">Tutti in regola</span>
        </div>

        <template v-if="convocazione">
          <!-- TOPBAR: date + azioni -->
          <div class="editor-topbar">
            <div class="date-pickers">
              <div class="date-field">
                <label>Weekend Programmato</label>
                <div class="weekend-locked-badge" :title="'Weekend programmato dal Responsabile: ' + (convocazione.weekend_nome || '')">
                  <span class="locked-icon">🔒</span>
                  <span class="locked-text">{{ convocazione.weekend_nome ? convocazione.weekend_nome + ' · ' : '' }}{{ formatDataShort(convocazione.data_inizio) }} &ndash; {{ formatDataShort(convocazione.data_fine) }}</span>
                </div>
              </div>
              <div class="date-field">
                <label>Gare</label>
                <input type="number" min="1" max="7" v-model.number="numPartite" @change="aggiustaGare" class="num-input" />
              </div>
            </div>
            <div class="editor-actions">
              <button class="btn btn-ghost" @click="allineaConProgrammaGare(true)" title="Sincronizza orari, campi e gare con il programma del responsabile mantenendo i giocatori convocati">Sincronizza Programma</button>
              <button class="btn btn-danger" @click="elimina">Elimina</button>
              <button class="btn btn-primary" @click="salva">Salva</button>
            </div>
          </div>

          <!-- NON CONVOCABILI -->
          <div class="alert-box">
            <span class="alert-icon">&#9888;&#65039;</span>
            <span class="alert-label">NON CONVOCABILI</span>
            <span class="alert-period" v-if="convocazione.data_inizio">(Lun-Ven {{ getSettimanaLabel(convocazione.data_inizio) }})</span>
            <span v-for="p in nonConvocabili" :key="p.id" class="alert-tag" :class="{ 'tag-cert': p.motivi.includes('cert_scaduto') || p.motivi.includes('senza_cert') }" :title="labelMotivi(p.motivi)">{{ p.cognome }} {{ p.nome }}<small v-if="p.motivi.includes('cert_scaduto')">cert. scaduto</small><small v-else-if="p.motivi.includes('senza_cert')">senza cert.</small></span>
            <span v-if="nonConvocabili.length === 0" class="alert-none">Nessuno</span>
          </div>

          <!-- ESCLUSIONI MANUALI -->
          <div class="esclusioni-grid">
            <div class="esclusione-panel" v-for="tipo in ['no_sabato_mattina', 'no_sabato_pomeriggio', 'no_domenica']" :key="tipo">
              <div class="esclusione-panel-header">
                <span class="esclusione-panel-title">{{ tipo.replace(/_/g, ' ').toUpperCase() }}</span>
                <select @change="toggleEsclusione(tipo, $event)" class="esclusione-select">
                  <option value="">+ Aggiungi</option>
                  <option v-for="p in getGiocatoriDisponibili(tipo)" :key="p.id" :value="p.id">{{ p.cognome }} {{ p.nome }}</option>
                </select>
              </div>
              <div class="esclusioni-tags-wrap esclusione-tags">
                <span v-for="p in getEsclusiPerTipo(tipo)" :key="p.id" class="esclusione-tag" @click="toggleEsclusione(tipo, p.id)">{{ p.cognome }} {{ p.nome }} &times;</span>
                <span v-if="getEsclusiPerTipo(tipo).length === 0" class="esclusione-none">&mdash;</span>
              </div>
            </div>
          </div>

          <!-- PAGE HEAD -->
          <div class="page-head">
            <div>
              <h1>Convocazioni</h1>
              <p class="sub">Attiva o disattiva i giocatori con un tocco &middot; l'elenco va in PDF pronto da stampare</p>
            </div>
            <button v-if="puoScouting" class="btn btn-ghost" :disabled="!convocazioneId || !garaAttiva?.id" @click="apriScouting" title="Crea segnalazione scouting per questa gara">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="11" cy="11" r="7"/><path d="m21 21-4.3-4.3"/></svg>
              Scouting
            </button>
            <button class="btn btn-primary" @click="esportaPDF()" :disabled="esportandoJpeg"
                    title="Esporta TUTTO il foglio (tutte le gare del weekend) in PDF. Per la singola partita usa i bottoni PDF/JPG nel pannello della gara">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M6 9V6a6 6 0 0112 0v3"/><rect x="4" y="9" width="16" height="12" rx="2"/><path d="M12 14v3"/></svg>
              Foglio convocazione (PDF)
            </button>
            <!-- La JPEG e' L'IMMAGINE dello stesso PDF, non un secondo foglio: parte dai byte del
                 documento costruito per il PDF. Serve perche' in chat una immagine si apre da sola,
                 mentre il PDF va scaricato e aperto. Il PDF resta il file giusto per stampare -->
            <button class="btn btn-ghost" @click="esportaJPEG()" :disabled="esportandoJpeg"
                    :title="esportandoJpeg ? 'Sto preparando l\'immagine…' : 'Condividi TUTTO il foglio come immagine (WhatsApp, messaggi): e\' l\'immagine del PDF. Si salva come .jpg. Per la singola partita usa i bottoni PDF/JPG nel pannello della gara'">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="3" width="18" height="18" rx="2"/><circle cx="8.5" cy="8.5" r="1.5"/><path d="m21 15-5-5L5 21"/></svg>
              {{ esportandoJpeg ? 'Genero…' : 'Foglio convocazione (immagine)' }}
            </button>
          </div>

          <!-- GARE TABS -->
          <div class="gara-tabs-container" v-if="convocazione && convocazione.gare && convocazione.gare.length > 0">
            <div class="gara-tabs">
              <button v-for="(g, gi) in (convocazione.gare || [])" :key="'t-' + gi" :class="['gtab', { active: gi === activeGaraIdx }]" @click="activeGaraIdx = gi">
                Gara {{ gi + 1 }}<span v-if="g.gara" class="gtab-label"> &middot; {{ g.gara }}</span>
                <span v-if="g.livello" class="gtab-livello-badge" :title="'Livello avversario: ' + g.livello">{{ g.livello }}</span>
              </button>
            </div>
            <button class="btn-add-gara" @click="aggiungiNuovaGara" title="Aggiungi una nuova partita a questo weekend">
              + Aggiungi Gara
            </button>
          </div>

          <!-- CONV GRID -->
          <div class="conv-grid" v-if="garaAttiva">
            <div class="card">
              <div class="card-h">
                <div class="gara-title-row">
                  <h2><input v-model="garaAttiva.gara" class="gara-title-inline" :placeholder="nomeSocieta + ' vs Avversario'" /></h2>
                  <span v-if="garaAttiva.livello" class="livello-badge" :title="'Livello avversario: ' + garaAttiva.livello">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="13" height="13">
                      <polygon points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"/>
                    </svg>
                    Livello: {{ garaAttiva.livello }}
                  </span>
                </div>
                <div class="card-header-actions">
                  <span class="conv-count">{{ countAssigned(garaAttiva) }} convocati</span>
                  <!-- Export della SINGOLA gara: NON e' una seconda impaginazione, e' la stessa
                       esportaFoglioConvocazione con una sola gara dentro — lo stesso documento che
                       produce il modal di Tornei per il suo foglio a gara singola. La JPEG resta
                       l'immagine degli stessi byte del PDF. -->
                  <button class="btn-export-gara" @click="esportaGara('pdf')" :disabled="esportandoJpeg"
                          title="Esporta SOLO questa partita in PDF (il bottone in alto esporta tutto il foglio)">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="11" height="11"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><polyline points="14 2 14 8 20 8"/></svg>
                    PDF
                  </button>
                  <button class="btn-export-gara" @click="esportaGara('jpeg')" :disabled="esportandoJpeg"
                          :title="esportandoJpeg ? 'Sto preparando l\'immagine…' : 'Esporta SOLO questa partita come immagine, per WhatsApp e messaggi: e\' l\'immagine del suo PDF'">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="11" height="11"><rect x="3" y="3" width="18" height="18" rx="2"/><circle cx="8.5" cy="8.5" r="1.5"/><path d="m21 15-5-5L5 21"/></svg>
                    JPG
                  </button>
                  <button v-if="convocazione?.gare?.length > 1" class="btn-remove-gara" @click="rimuoviGara(activeGaraIdx)" title="Rimuovi questa partita dal weekend">Rimuovi Gara</button>
                </div>
              </div>
              <ul class="roster">
                <li v-for="(pid, pos) in garaAttiva.giocatori" :key="'r-' + pos" :class="[pid ? (garaAttiva.nonPresenti && garaAttiva.nonPresenti.has(pid) ? 'off' : 'on') : 'empty']">
                  <template v-if="pid">
                    <span class="pnum">{{ pos + 1 }}</span>
                    <div class="slot-info" @click="openPicker(activeGaraIdx, pos)" title="Clicca per cambiare giocatore">
                      <div class="slot-name-row">
                        <span class="pname">{{ getPlayerFullName(pid) }}</span>
                        <span v-if="getPlayerRuolo(pid)" class="slot-badge badge-role">{{ getPlayerRuolo(pid) }}</span>
                        <span v-if="getPlayerGruppo(pid)" class="slot-badge badge-group">{{ getPlayerGruppo(pid) }}</span>
                        <span
                          class="slot-badge badge-presenze"
                          :class="'presenze-' + getPlayerWarningSeverity(pid, activeGaraIdx)"
                          :title="getPlayerWarningTitle(pid, activeGaraIdx)"
                        >{{ getPlayerWarning(pid, activeGaraIdx) }}</span>
                        <span
                          v-if="getConvocatoBadge(pid, activeGaraIdx)"
                          class="slot-badge badge-convocato"
                          :title="getConvocatoBadge(pid, activeGaraIdx).title"
                        >{{ getConvocatoBadge(pid, activeGaraIdx).label }}</span>
                        <span
                          v-if="getPlayerCertificatoBadge(pid)"
                          class="slot-badge badge-cert"
                          :title="getPlayerCertificatoBadge(pid).title"
                        >{{ getPlayerCertificatoBadge(pid).label }}</span>
                      </div>
                    </div>
                    <button class="toggle" aria-label="attiva/disattiva" @click="switchNonPresente(activeGaraIdx, pid)" title="Segna presente o assente in gara"></button>
                    <button class="slot-x" title="Rimuovi" @click.stop="rimuoviGiocatore(activeGaraIdx, pos)">&times;</button>
                  </template>
                  <template v-else>
                    <span class="pnum">{{ pos + 1 }}</span>
                    <button class="slot-add" @click="openPicker(activeGaraIdx, pos)">+ Seleziona giocatore</button>
                  </template>
                </li>
              </ul>
              <div class="roster-foot">
                <button class="link-btn" @click="aggiungiSlot(activeGaraIdx)">+ Aggiungi riga</button>
              </div>
            </div>

            <div class="conv-side">
              <div class="card">
                <div class="card-h"><h2>Dettagli gara</h2></div>
                <ul class="info-dl">
                  <li><span class="k">Data</span><span class="v"><input type="date" v-model="garaAttiva.data" :min="convocazione.data_inizio" :max="convocazione.data_fine || convocazione.data_inizio" /></span></li>
                  <li>
                    <span class="k">Livello avversario</span>
                    <span class="v">
                      <select v-model="garaAttiva.livello" class="livello-select">
                        <option value="">— Non specificato —</option>
                        <option value="Alto">Alto</option>
                        <option value="Medio Alto">Medio Alto</option>
                        <option value="Medio">Medio</option>
                        <option value="Medio Basso">Medio Basso</option>
                        <option value="Basso">Basso</option>
                      </select>
                    </span>
                  </li>
                  <li><span class="k">Campo</span><span class="v">
                    <input
                      v-model="garaAttiva.campo"
                      placeholder="Comunale n.1"
                      @input="onCampoChangeGara"
                      @change="onCampoChangeGara"
                      @blur="onCampoChangeGara"
                    />
                  </span></li>
                  <li><span class="k">Indirizzo</span><span class="v"><input v-model="garaAttiva.indirizzo" placeholder="&mdash;" /></span></li>
                  <li><span class="k">Orario Appuntamento</span><span class="v"><input v-model="garaAttiva.appuntamento" placeholder="13:45 &middot; spogliatoi" /></span></li>
                  <li><span class="k">Inizio gara</span><span class="v"><input v-model="garaAttiva.inizio_gara" placeholder="15:00" /></span></li>
                  <li><span class="k">Mister</span>
                    <span class="v mister-v">
                      <div class="mister-checkboxes">
                        <label class="mister-option" v-for="r in responsabili" :key="r.id">
                          <input type="checkbox" :checked="garaAttiva.allenatori.includes(r.id)" @change="toggleAllenatore(garaAttiva, r.id)" />
                          <span>{{ r.cognome }} &middot; {{ r.cellulare }}</span>
                        </label>
                        <span v-if="responsabili.length === 0" class="mister-empty">&mdash;</span>
                      </div>
                      <div class="mister-manuale-box">
                        <span class="mister-manuale-tag" v-if="garaAttiva.mister_manuale" title="Mister non censito inserito dal Responsabile o manuale">
                          Non censito:
                        </span>
                        <input
                          v-model="garaAttiva.mister_manuale"
                          placeholder="Mister non censito (es. Mario Rossi)"
                          class="mister-manuale-input"
                        />
                      </div>
                    </span>
                  </li>
                </ul>
              </div>
              <div class="card note-card">
                <div class="note-box">
                  <label>Note per la convocazione</label>
                  <textarea v-model="convocazione.note" rows="5"></textarea>
                  <div class="note-actions">
                    <button class="btn btn-primary" @click="salva">Salva</button>
                  </div>
                </div>
              </div>
            </div>
          </div>

          <!-- GIOCATORI NON CONVOCATI -->
          <div class="card non-conv-card" v-if="garaAttiva">
            <div class="non-conv-header">
              <div class="non-conv-title-group">
                <div class="non-conv-title">
                  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" class="non-conv-icon"><path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M23 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/></svg>
                  <span>Giocatori Non Convocati</span>
                </div>
                <span class="non-conv-count-badge">{{ giocatoriNonConvocati.length }} non convocati</span>
              </div>

              <div class="non-conv-controls">
                <div class="non-conv-mode-toggle">
                  <button
                    type="button"
                    class="mode-btn"
                    :class="{ active: nonConvocatiMode === 'weekend' }"
                    @click="nonConvocatiMode = 'weekend'"
                    title="Mostra chi non è convocato in nessuna gara del weekend"
                  >
                    Tutto il weekend ({{ countNonConvocatiTotali('weekend') }})
                  </button>
                  <button
                    type="button"
                    class="mode-btn"
                    :class="{ active: nonConvocatiMode === 'gara' }"
                    @click="nonConvocatiMode = 'gara'"
                    :title="'Mostra chi non è convocato in Gara ' + (activeGaraIdx + 1)"
                  >
                    Gara {{ activeGaraIdx + 1 }} ({{ countNonConvocatiTotali('gara') }})
                  </button>
                </div>

                <div class="non-conv-search">
                  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="11" cy="11" r="8"/><line x1="21" y1="21" x2="16.65" y2="16.65"/></svg>
                  <input v-model="nonConvocatiSearch" placeholder="Cerca non convocato..." />
                  <button v-if="nonConvocatiSearch" class="non-conv-clear-btn" @click="nonConvocatiSearch = ''" title="Cancella">&times;</button>
                </div>
              </div>
            </div>

            <!-- GROUP FILTER PILLS -->
            <div class="non-conv-groups" v-if="gruppiDisponibili.length > 0">
              <button
                type="button"
                class="pill-btn"
                :class="{ active: nonConvocatiGruppoFilter === '' }"
                @click="nonConvocatiGruppoFilter = ''"
              >
                Tutti ({{ countNonConvocatiPerGruppo('') }})
              </button>
              <button
                v-for="g in gruppiDisponibili"
                :key="'ncg-' + g"
                type="button"
                class="pill-btn"
                :class="{ active: nonConvocatiGruppoFilter === g }"
                @click="nonConvocatiGruppoFilter = g"
              >
                {{ g }} ({{ countNonConvocatiPerGruppo(g) }})
              </button>
            </div>

            <!-- PLAYERS LIST -->
            <div class="non-conv-body">
              <div v-if="giocatoriNonConvocati.length === 0" class="non-conv-empty">
                <span v-if="nonConvocatiSearch || nonConvocatiGruppoFilter">Nessun giocatore non convocato corrisponde ai filtri selezionati.</span>
                <span v-else-if="nonConvocatiMode === 'weekend'">Tutti i giocatori della categoria sono stati convocati nel weekend! &#127881;</span>
                <span v-else>Tutti i giocatori della categoria sono convocati per Gara {{ activeGaraIdx + 1 }}! &#127881;</span>
              </div>

              <div v-else class="non-conv-grid">
                <div
                  v-for="p in giocatoriNonConvocati"
                  :key="'nc-' + p.id"
                  class="non-conv-item"
                >
                  <div class="non-conv-avatar">
                    {{ (p.cognome || '').charAt(0) }}{{ (p.nome || '').charAt(0) }}
                  </div>

                  <div class="non-conv-info">
                    <div class="non-conv-name-row">
                      <span class="non-conv-name">{{ p.cognome }} {{ p.nome }}</span>
                      <span v-if="p.ruolo" class="slot-badge badge-role">{{ p.ruolo.toUpperCase() }}</span>
                      <span v-if="p.gruppo_nome" class="slot-badge badge-group">{{ p.gruppo_nome }}</span>
                    </div>

                    <div class="non-conv-badges-row">
                      <span
                        class="slot-badge badge-presenze"
                        :class="'presenze-' + getPlayerWarningSeverity(p, activeGaraIdx)"
                        :title="getPlayerWarningTitle(p, activeGaraIdx)"
                      >
                        {{ getPlayerWarning(p, activeGaraIdx) }}
                      </span>

                      <span
                        v-for="(tag, ti) in getPlayerStatusTags(p)"
                        :key="'nctag-' + ti"
                        class="slot-badge"
                        :class="'status-' + tag.type"
                        :title="tag.title"
                      >
                        {{ tag.text }}
                      </span>
                    </div>
                  </div>

                  <button
                    type="button"
                    class="btn-convoca-quick"
                    @click="convocaInGaraAttiva(p.id)"
                    :title="'Aggiungi ' + p.cognome + ' a Gara ' + (activeGaraIdx + 1)"
                  >
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>
                    <span>Convoca</span>
                  </button>
                </div>
              </div>
            </div>
          </div>

          <!-- PLAYER PICKER MODAL -->
          <div v-if="pickerOpen && pickerPos !== null && garaAttiva" class="picker-overlay" @click.self="closePicker">
            <div class="picker-modal">
              <div class="picker-header">
                <div class="picker-title">
                  <span class="picker-pos">#{{ pickerPos + 1 }}</span>
                  <span>Seleziona Giocatore</span>
                </div>
                <!-- Gara di torneo con lista bloccata: la lista qui sotto e' PIU' CORTA del roster
                     e senza questa riga sembrerebbe un difetto dei dati invece che la regola -->
                <p v-if="listaDellaGaraAttiva" class="picker-lista-note">
                  Lista bloccata: {{ listaDellaGaraAttiva }}
                </p>
                <button class="picker-close" @click="closePicker">
                  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>
                </button>
              </div>
              <div class="picker-search">
                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="11" cy="11" r="8"/><line x1="21" y1="21" x2="16.65" y2="16.65"/></svg>
                <input v-model="pickerSearch" placeholder="Cerca giocatore per nome, ruolo o gruppo..." autofocus />
                <button v-if="pickerSearch" class="picker-clear-btn" @click="pickerSearch = ''" title="Cancella ricerca">&times;</button>
              </div>
              <div class="picker-group-pills" v-if="gruppiDisponibili.length > 0">
                <button
                  type="button"
                  class="pill-btn"
                  :class="{ active: pickerGruppoFilter === '' }"
                  @click="pickerGruppoFilter = ''"
                >
                  Tutti ({{ countPerGruppo('') }})
                </button>
                <button
                  v-for="g in gruppiDisponibili"
                  :key="g"
                  type="button"
                  class="pill-btn"
                  :class="{ active: pickerGruppoFilter === g }"
                  @click="pickerGruppoFilter = g"
                >
                  {{ g }} ({{ countPerGruppo(g) }})
                </button>
              </div>
              <div class="picker-list">
                <div class="picker-empty" v-if="filteredPickerPlayers.length === 0">Nessun giocatore trovato</div>
                <div v-for="p in filteredPickerPlayers" :key="p.id" class="picker-item" :class="{ selected: p.id === garaAttiva.giocatori[pickerPos] }" @click="selectPlayer(activeGaraIdx, pickerPos, p.id)">
                  <div class="picker-avatar">{{ (p.cognome || '').charAt(0) }}{{ (p.nome || '').charAt(0) }}</div>
                  <div class="picker-info">
                    <div class="picker-name-row">
                      <span class="picker-name">{{ p.cognome }} {{ p.nome }}</span>
                      <span v-if="p.ruolo" class="slot-badge badge-role">{{ p.ruolo.toUpperCase() }}</span>
                      <span v-if="p.gruppo_nome" class="slot-badge badge-group">{{ p.gruppo_nome }}</span>
                      <span
                        class="slot-badge badge-presenze"
                        :class="'presenze-' + getPlayerWarningSeverity(p, pickerGara)"
                        :title="getPlayerWarningTitle(p, pickerGara)"
                      >{{ getPlayerWarning(p, pickerGara) }}</span>
                      <span
                        v-if="getConvocatoBadge(p, pickerGara)"
                        class="slot-badge badge-convocato"
                        :title="getConvocatoBadge(p, pickerGara).title"
                      >{{ getConvocatoBadge(p, pickerGara).label }}</span>
                      <span
                        v-if="getPlayerCertificatoBadge(p)"
                        class="slot-badge badge-cert"
                        :title="getPlayerCertificatoBadge(p).title"
                      >{{ getPlayerCertificatoBadge(p).label }}</span>
                    </div>
                  </div>
                  <div class="picker-check" v-if="p.id === garaAttiva.giocatori[pickerPos]">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3"><polyline points="20 6 9 17 4 12"/></svg>
                  </div>
                </div>
              </div>
            </div>
          </div>

          <!-- SCOUTING MODAL -->
          <div v-if="scoutingModal.open" class="scout-overlay" @click.self="scoutingModal.open = false">
            <div class="scout-modal">
              <div class="scout-header">
                <h3>Segnalazione Scouting</h3>
                <button class="scout-close" @click="scoutingModal.open = false">&times;</button>
              </div>
              <div class="scout-form">
                <div class="scout-field">
                  <label>Titolo</label>
                  <input v-model="scoutingModal.titolo" placeholder="Es. Rilevamento attaccanti" />
                </div>
                <div class="scout-row">
                  <div class="scout-field">
                    <label>Data osservazione</label>
                    <input type="date" v-model="scoutingModal.data_osservazione" />
                  </div>
                  <div class="scout-field">
                    <label>Squadra avversaria</label>
                    <input v-model="scoutingModal.squadra_avversaria" placeholder="Avversario" />
                  </div>
                </div>
                <div class="scout-field">
                  <label>Note</label>
                  <textarea v-model="scoutingModal.note" rows="3" placeholder="Note generali sulla squadra avversaria..."></textarea>
                </div>
                <div class="scout-players">
                  <div class="scout-players-header">
                    <span>Giocatori da segnalare</span>
                    <button type="button" class="btn btn-ghost btn-sm" @click="aggiungiGiocatoreScouting">+ Aggiungi</button>
                  </div>
                  <div v-for="(g, gi) in scoutingModal.giocatori" :key="'sg-' + gi" class="scout-player-row">
                    <input v-model="g.nome" placeholder="Nome" class="scout-nome" />
                    <input v-model="g.cognome" placeholder="Cognome" class="scout-cognome" />
                    <input v-model="g.ruolo" placeholder="Ruolo" class="scout-ruolo" />
                    <input v-model.number="g.numero_maglia" type="number" min="1" max="99" placeholder="N°" class="scout-num" />
                    <button type="button" class="scout-remove" @click="rimuoviGiocatoreScouting(gi)" title="Rimuovi">&times;</button>
                  </div>
                  <p v-if="scoutingModal.giocatori.length === 0" class="scout-empty">Nessun giocatore aggiunto</p>
                </div>
                <div class="scout-actions">
                  <button class="btn btn-ghost" @click="scoutingModal.open = false">Annulla</button>
                  <button class="btn btn-primary" :disabled="scoutingModal.loading" @click="inviaScouting">
                    {{ scoutingModal.loading ? 'Invio...' : 'Invia a Scouting' }}
                  </button>
                </div>
              </div>
            </div>
          </div>
        </template>

        <div v-if="!convocazione" class="empty-state">
          <div class="empty-icon">&#9917;</div>
          <div class="empty-title">Nessuna convocazione attiva</div>
          <div class="empty-sub" v-if="weekendDisponibili.length > 0">
            Seleziona uno dei weekend programmati dal Responsabile in alto per compilare le convocazioni.
          </div>
          <div class="empty-sub" v-else>
            Non ci sono weekend programmati dal Responsabile. Attendi che il Responsabile crei il weekend prima di compilare le convocazioni.
          </div>
          <button v-if="weekendDisponibili.length > 0" class="btn btn-primary" @click="creaConvocazioneDaWeekend(weekendDisponibili[0])">
            + Convocazione per {{ weekendDisponibili[0].nome || 'prossimo weekend' }}
          </button>
        </div>
      </main>
    </div>
  </div>
</template>


<script setup>
import { ref, computed, onMounted } from 'vue'
import { useRouter, useRoute } from 'vue-router'
import { useStore } from '../../store.js'
import {
  getPersone,
  getGruppi,
  getRegistroMese,
  getPartite,
  getCategoriaResponsabili,
  getWeekend,
  getWeekendPartite,
  getWeekendGareTorneo,
  getCampiSportivi,
  creaSegnalazioneScouting,
  getLocalDateStr,
  getConvocazioni,
  getConvocazione,
  createConvocazione,
  updateConvocazione,
  deleteConvocazione,
  getListeTorneo,
  getGiocatoriLista
} from '../../api/index.js'
import { esportaFoglioConvocazione } from '../../core/utils/pdfConvocazione.js'
import { categoriaDellaGara } from '../../core/utils/tornei.js'
import { senzaSecondi, parseLocalDate } from '../../core/utils/date.js'
import { toast } from '../../composables/useToast.js'
import { conferma } from '../../composables/useConfirm.js'
import { msgErrore } from '../../core/utils/errori.js'
import { contaPresenzeAssenze, etichettaSettimana, titoloSettimana, severitaSettimana, garePrecedenti, badgeGiaConvocato } from '../../core/utils/convocazioni.js'
import { rangeSettimanaGara as getWeekDateRange } from '../../core/utils/convocazioni.js'

const router = useRouter()
const route = useRoute()
const { categoriaAttiva, societaAttiva, stagioneCorrente, utenteAttivo } = useStore()
const categoriaId = parseInt(route.params.id)

const nomeSocieta = computed(() => societaAttiva.value?.nome || societaAttiva.value?.nome_breve || 'Noi')

const storico = ref([])
const convocazioneId = ref(null)
const convocazione = ref(null)
const persone = ref([])
const gruppiList = ref([])
const responsabili = ref([])
const numPartite = ref(1)
const registro = ref([])
const weekendDisponibili = ref([])
const campiSportivi = ref([])
const pickerOpen = ref(false)
const pickerGara = ref(null)
const pickerPos = ref(null)
const pickerSearch = ref('')
const pickerGruppoFilter = ref('')
// Le liste bloccate dei tornei con gare dentro questo foglio: mappa torneo_id -> { nome, ids }.
// Per quelle righe il selettore propone SOLO chi e' in lista: la lista e' il file consegnato
// all'organizzatore, e prima del 20/12/2026 qui si pescava da tutto il tesserato della categoria
const listeTorneoFoglio = ref({})
const nonConvocatiMode = ref('weekend')
const nonConvocatiGruppoFilter = ref('')
const nonConvocatiSearch = ref('')
const activeGaraIdx = ref(0)
const scoutingModal = ref({ open: false, loading: false, titolo: '', data_osservazione: '', squadra_avversaria: '', note: '', giocatori: [] })

const garaAttiva = computed(() => convocazione.value?.gare?.[activeGaraIdx.value] || null)
const puoScouting = computed(() => ['mister', 'admin', 'super_admin'].includes(utenteAttivo.value?.ruolo))

function todayStr() { return getLocalDateStr() }

const convocazioniAttive = computed(() =>
  storico.value
    .filter(c => !c.data_fine || c.data_fine >= todayStr())
    .sort((a, b) => a.data_inizio.localeCompare(b.data_inizio))
)

const convocazioniStorico = computed(() =>
  storico.value
    .filter(c => c.data_fine && c.data_fine < todayStr())
    .sort((a, b) => b.data_inizio.localeCompare(a.data_inizio))
)

async function loadGruppi() {
  try {
    const res = await getGruppi(categoriaId)
    gruppiList.value = res.data || []
    const idToGruppo = {}
    gruppiList.value.forEach(g => { idToGruppo[g.id] = g })
    persone.value.forEach(p => {
      const g = idToGruppo[p.gruppo_id]
      p.gruppo_nome = g ? g.nome : (p.gruppo_id ? `Gruppo ${p.gruppo_id}` : '')
      p.gruppo_is_misto = g ? (g.is_misto || false) : false
    })
  } catch (e) {
    console.warn('Errore caricamento gruppi per convocazioni', e)
    gruppiList.value = []
  }
}

const gruppiDisponibili = computed(() => {
  const nomi = new Set()
  persone.value.forEach(p => {
    if (p.gruppo_nome) nomi.add(p.gruppo_nome)
  })
  gruppiList.value.forEach(g => {
    if (g.nome) nomi.add(g.nome)
  })
  const list = Array.from(nomi).filter(Boolean).sort()
  const hasSenzaGruppo = persone.value.some(p => !p.gruppo_nome)
  if (hasSenzaGruppo && list.length > 0) {
    list.push('Senza gruppo')
  }
  return list
})

function countPerGruppo(gruppo) {
  const gara = pickerGara.value !== null ? convocazione.value?.gare?.[pickerGara.value] : null
  const currentId = gara && pickerPos.value !== null ? gara.giocatori[pickerPos.value] : null
  const assignedInGara = new Set((gara?.giocatori || []).filter(Boolean))
  const pool = persone.value.filter(p => p.id === currentId || !assignedInGara.has(p.id))
  if (!gruppo) return pool.length
  if (gruppo === 'Senza gruppo') return pool.filter(p => !p.gruppo_nome || p.gruppo_nome === 'Senza gruppo').length
  return pool.filter(p => p.gruppo_nome === gruppo).length
}

// Il nome della lista bloccata della gara attiva, per l'etichetta nel picker: vuoto se la riga
// non e' di torneo o il torneo non ha lista per la categoria del foglio
const listaDellaGaraAttiva = computed(() => {
  const gara = pickerGara.value !== null ? convocazione.value?.gare?.[pickerGara.value] : null
  if (!gara?.tornei_gara_id || !gara.torneo_id) return ''
  return listeTorneoFoglio.value[gara.torneo_id]?.nome || ''
})

const filteredPickerPlayers = computed(() => {
  const gara = pickerGara.value !== null ? convocazione.value?.gare?.[pickerGara.value] : null
  const currentId = gara && pickerPos.value !== null ? gara.giocatori[pickerPos.value] : null
  const assignedInGara = new Set((gara?.giocatori || []).filter(Boolean))
  let available = persone.value
    .filter(p => p.id === currentId || !assignedInGara.has(p.id))
    .sort((a, b) => (a.cognome || '').localeCompare(b.cognome || ''))

  // Le gare di torneo convocano DENTRO la lista bloccata del torneo: la lista e' il file consegnato
  // all'organizzatore, la fonte ufficiale di chi partecipa. Fino al 20/12/2026 qui si pescava da
  // tutto il tesserato della categoria e l'iscrizione al torneo era rispettata solo a mano. Se il
  // torneo non ha lista (o la riga non e' di torneo) nessun filtro: com'era.
  if (gara?.tornei_gara_id && gara.torneo_id) {
    const lista = listeTorneoFoglio.value[gara.torneo_id]
    if (lista) available = available.filter(p => lista.ids.includes(p.id))
  }

  if (pickerGruppoFilter.value) {
    if (pickerGruppoFilter.value === 'Senza gruppo') {
      available = available.filter(p => !p.gruppo_nome || p.gruppo_nome === 'Senza gruppo')
    } else {
      available = available.filter(p => p.gruppo_nome === pickerGruppoFilter.value)
    }
  }

  if (!pickerSearch.value) return available
  const s = pickerSearch.value.toLowerCase().trim()
  return available.filter(p =>
    (p.cognome && p.cognome.toLowerCase().includes(s)) ||
    (p.nome && p.nome.toLowerCase().includes(s)) ||
    (p.ruolo && p.ruolo.toLowerCase().includes(s)) ||
    (p.gruppo_nome && p.gruppo_nome.toLowerCase().includes(s))
  )
})

const giocatoriNonInRegola = computed(() =>
  persone.value
    .filter(p => p.pagamenti_in_regola === false)
    .sort((a, b) => a.cognome.localeCompare(b.cognome))
)

const oggi = new Date()
const annoCorrente = oggi.getFullYear()
const meseCorrente = oggi.getMonth() + 1
const registroMesiCaricate = new Set()

function getGaraReferenceDate(garaIdx = null) {
  const idx = garaIdx !== null ? garaIdx : (pickerGara.value !== null ? pickerGara.value : activeGaraIdx.value)
  const gara = convocazione.value?.gare?.[idx]
  return gara?.data || convocazione.value?.data_inizio || null
}

// Le regole di conteggio/avviso stanno in core/utils/convocazioni.js (testate da node):
// qui resta solo la risoluzione dei refs del componente
function getPlayerStatsForGara(playerId, garaIdx = null) {
  const range = getWeekDateRange(getGaraReferenceDate(garaIdx))
  if (!range) return { presenze: 0, assenze: 0, hasData: false }
  return contaPresenzeAssenze(
    registro.value.filter(r => r.persona_id === playerId && r.data >= range.monday && r.data <= range.friday))
}

function getPlayerWarning(player, garaIdx = null) {
  const pId = typeof player === 'object' ? player?.id : player
  if (!pId) return ''
  return etichettaSettimana(getPlayerStatsForGara(pId, garaIdx))
}

function getPlayerWarningTitle(player, garaIdx = null) {
  const pId = typeof player === 'object' ? player?.id : player
  if (!pId) return ''
  return titoloSettimana(getPlayerStatsForGara(pId, garaIdx))
}

function getPlayerWarningSeverity(player, garaIdx = null) {
  const pId = typeof player === 'object' ? player?.id : player
  if (!pId) return 'normal'
  return severitaSettimana(getPlayerStatsForGara(pId, garaIdx))
}

function getOtherGareForPlayer(playerId, currentGaraIdx = null) {
  const curIdx = currentGaraIdx !== null ? currentGaraIdx : (pickerGara.value !== null ? pickerGara.value : activeGaraIdx.value)
  return garePrecedenti(convocazione.value?.gare, playerId, curIdx)
}

function getConvocatoBadge(player, currentGaraIdx = null) {
  const pId = typeof player === 'object' ? player?.id : player
  if (!pId) return null
  const curIdx = currentGaraIdx !== null ? currentGaraIdx : (pickerGara.value !== null ? pickerGara.value : activeGaraIdx.value)
  return badgeGiaConvocato(convocazione.value?.gare, pId, curIdx)
}

function getPlayerFullName(playerId) {
  const p = typeof playerId === 'object' ? playerId : persone.value.find(x => x.id === playerId)
  if (!p) return ''
  return `${p.cognome} ${p.nome}`.trim()
}

function getPlayerGruppo(playerId) {
  const p = typeof playerId === 'object' ? playerId : persone.value.find(x => x.id === playerId)
  return p?.gruppo_nome || ''
}

function getPlayerCertificatoBadge(player) {
  const p = typeof player === 'object' ? player : persone.value.find(x => x.id === player)
  if (!p) return null
  const stato = statoCertificato(p)
  if (stato === 'cert_scaduto') {
    return { label: 'Cert. Scaduto', title: 'Certificato medico scaduto per la data gara' }
  }
  if (stato === 'senza_cert') {
    return { label: 'Senza Cert.', title: 'Certificato medico non presente' }
  }
  return null
}

async function caricaRegistroMese(anno, mese) {
  const key = `${anno}-${String(mese).padStart(2, '0')}`
  if (registroMesiCaricate.has(key)) return
  const res = await getRegistroMese(categoriaId, anno, mese)
  const existing = new Set(registro.value.map(r => r.id ?? `${r.persona_id}|${r.data}|${r.categoria_id}`))
  registro.value = [
    ...registro.value,
    ...(res.data || []).filter(r => !existing.has(r.id ?? `${r.persona_id}|${r.data}|${r.categoria_id}`))
  ]
  registroMesiCaricate.add(key)
}

async function ensureRegistroPerData(dataStr) {
  if (!dataStr) return
  const range = getWeekDateRange(dataStr)
  if (!range) return
  const months = new Set([range.monday, range.friday].map(ds => {
    const [y, m] = ds.split('-').map(Number)
    return `${y}-${m}`
  }))
  for (const monthKey of months) {
    const [y, m] = monthKey.split('-').map(Number)
    try {
      await caricaRegistroMese(y, m)
    } catch (e) {
      console.warn('Registro mese non caricato per avviso presenze', e)
    }
  }
}

function getSettimanaLabel(dataGara) {
  const range = getWeekDateRange(dataGara)
  if (!range) return ''
  return `${range.mondayLabel} - ${range.fridayLabel}`
}

function getAllEsclusi() {
  if (!convocazione.value || !convocazione.value.data_inizio) return []
  const range = getWeekDateRange(convocazione.value.data_inizio)
  if (!range) return []
  const assenzeCount = {}
  registro.value.filter(r => r.data >= range.monday && r.data <= range.friday && ['I', 'AI', 'AG'].includes(r.codice)).forEach(r => {
    assenzeCount[r.persona_id] = (assenzeCount[r.persona_id] || 0) + 1
  })
  return persone.value.filter(p => assenzeCount[p.id] >= 2).sort((a, b) => a.cognome.localeCompare(b.cognome))
}

function dateRiferimentoCertificato() {
  if (!convocazione.value) return []
  const dateGare = (convocazione.value.gare || [])
    .map(g => g.data)
    .filter(Boolean)
    .map(d => String(d).slice(0, 10))
  if (dateGare.length > 0) return [...new Set(dateGare)]
  return [convocazione.value.data_inizio, convocazione.value.data_fine]
    .filter(Boolean)
    .map(d => String(d).slice(0, 10))
}

function statoCertificato(p) {
  const dates = dateRiferimentoCertificato()
  if (dates.length === 0) return null
  const scadenza = p.scadenza_certificato ? String(p.scadenza_certificato).slice(0, 10) : null
  if (!scadenza) return 'senza_cert'
  if (dates.some(d => scadenza < d)) return 'cert_scaduto'
  return null
}

function labelMotivi(motivi) {
  return (motivi || [])
    .map(m => {
      if (m === 'assenze') return 'Almeno 2 assenze Lun-Ven'
      if (m === 'cert_scaduto') return 'Certificato medico scaduto per la data gara/convocazione'
      if (m === 'senza_cert') return 'Certificato medico non presente'
      return m
    })
    .join(' · ')
}

const nonConvocabili = computed(() => {
  const map = new Map()
  for (const p of getAllEsclusi()) {
    map.set(p.id, { ...p, motivi: ['assenze'] })
  }
  for (const p of persone.value) {
    const stato = statoCertificato(p)
    if (!stato) continue
    const existing = map.get(p.id)
    if (existing) {
      if (!existing.motivi.includes(stato)) existing.motivi.push(stato)
    } else {
      map.set(p.id, { ...p, motivi: [stato] })
    }
  }
  return [...map.values()].sort((a, b) => a.cognome.localeCompare(b.cognome))
})

function getEsclusiPerTipo(tipo) {
  if (!convocazione.value) return []
  const esclusioni = convocazione.value.esclusioni || []
  const ids = esclusioni.filter(e => e.tipo === tipo).map(e => e.persona_id)
  return persone.value.filter(p => ids.includes(p.id)).sort((a, b) => a.cognome.localeCompare(b.cognome))
}

function getGiocatoriDisponibili(tipo) {
  const esclusiIds = getEsclusiPerTipo(tipo).map(p => p.id)
  const nonConvocabiliIds = getAllEsclusi().map(p => p.id)
  const tuttiEsclusi = [...new Set([...esclusiIds, ...nonConvocabiliIds])]
  return persone.value.filter(p => !tuttiEsclusi.includes(p.id)).sort((a, b) => a.cognome.localeCompare(b.cognome))
}

function toggleEsclusione(tipo, eventOrId) {
  if (!convocazione.value) return
  if (!convocazione.value.esclusioni) convocazione.value.esclusioni = []
  let personaId
  if (typeof eventOrId === 'object') {
    personaId = parseInt(eventOrId.target.value)
    eventOrId.target.value = ''
  } else {
    personaId = parseInt(eventOrId)
  }
  if (!personaId) return
  const existingIdx = convocazione.value.esclusioni.findIndex(e => e.tipo === tipo && e.persona_id === personaId)
  if (existingIdx >= 0) convocazione.value.esclusioni.splice(existingIdx, 1)
  else convocazione.value.esclusioni.push({ tipo, persona_id: personaId })
}

function getCognomeDisplay(p) {
  const sameCognomi = persone.value.filter(x => x.cognome === p.cognome)
  if (sameCognomi.length > 1) return `${p.cognome} ${p.nome.charAt(0)}.`
  return p.cognome
}

function getPlayerCognome(id) {
  const p = persone.value.find(x => x.id === id)
  return p ? p.cognome : ''
}

function countAssigned(gara) {
  return gara.giocatori.filter(Boolean).length
}

function getPlayerLabel(id) {
  const p = persone.value.find(x => x.id === id)
  return p ? getCognomeDisplay(p) : ''
}

function getPlayerRuolo(id) {
  const p = persone.value.find(x => x.id === id)
  return (p && p.ruolo) ? p.ruolo.toUpperCase() : ''
}

const allConvocatiIds = computed(() => {
  const set = new Set()
  if (!convocazione.value?.gare) return set
  convocazione.value.gare.forEach(g => {
    (g.giocatori || []).forEach(pid => {
      if (pid != null && pid !== '') {
        set.add(pid)
        set.add(Number(pid))
        set.add(String(pid))
      }
    })
  })
  return set
})

const activeGaraConvocatiIds = computed(() => {
  const set = new Set()
  if (!garaAttiva.value?.giocatori) return set
  garaAttiva.value.giocatori.forEach(pid => {
    if (pid != null && pid !== '') {
      set.add(pid)
      set.add(Number(pid))
      set.add(String(pid))
    }
  })
  return set
})

function countNonConvocatiTotali(mode) {
  const convocati = mode === 'weekend' ? allConvocatiIds.value : activeGaraConvocatiIds.value
  return persone.value.filter(p => !convocati.has(p.id)).length
}

const unconvocatedPool = computed(() => {
  const convocati = nonConvocatiMode.value === 'weekend' ? allConvocatiIds.value : activeGaraConvocatiIds.value
  return persone.value.filter(p => !convocati.has(p.id))
})

function countNonConvocatiPerGruppo(gruppo) {
  if (!gruppo) return unconvocatedPool.value.length
  if (gruppo === 'Senza gruppo') {
    return unconvocatedPool.value.filter(p => !p.gruppo_nome || p.gruppo_nome === 'Senza gruppo').length
  }
  return unconvocatedPool.value.filter(p => p.gruppo_nome === gruppo).length
}

const giocatoriNonConvocati = computed(() => {
  let list = unconvocatedPool.value
  if (nonConvocatiGruppoFilter.value) {
    if (nonConvocatiGruppoFilter.value === 'Senza gruppo') {
      list = list.filter(p => !p.gruppo_nome || p.gruppo_nome === 'Senza gruppo')
    } else {
      list = list.filter(p => p.gruppo_nome === nonConvocatiGruppoFilter.value)
    }
  }
  if (nonConvocatiSearch.value) {
    const s = nonConvocatiSearch.value.toLowerCase().trim()
    list = list.filter(p =>
      (p.cognome && p.cognome.toLowerCase().includes(s)) ||
      (p.nome && p.nome.toLowerCase().includes(s)) ||
      (p.ruolo && p.ruolo.toLowerCase().includes(s)) ||
      (p.gruppo_nome && p.gruppo_nome.toLowerCase().includes(s))
    )
  }
  return [...list].sort((a, b) => (a.cognome || '').localeCompare(b.cognome || ''))
})

function getPlayerStatusTags(player) {
  const p = typeof player === 'object' ? player : persone.value.find(x => x.id === player)
  if (!p) return []
  const tags = []

  // Certificato medico
  const certBadge = getPlayerCertificatoBadge(p)
  if (certBadge) {
    tags.push({ text: certBadge.label, type: 'cert', title: certBadge.title })
  }

  // Assenze >= 2 nella settimana
  const stats = getPlayerStatsForGara(p.id, activeGaraIdx.value)
  if (stats.assenze >= 2) {
    tags.push({ text: `${stats.assenze} Assenze`, type: 'danger', title: 'Almeno 2 assenze negli allenamenti settimanali' })
  }

  // Esclusioni manuali per la convocazione
  if (convocazione.value?.esclusioni) {
    const escl = convocazione.value.esclusioni.filter(e => e.persona_id === p.id)
    escl.forEach(e => {
      let label = e.tipo
      if (e.tipo === 'no_sabato_mattina') label = 'No Sab. Matt.'
      else if (e.tipo === 'no_sabato_pomeriggio') label = 'No Sab. Pom.'
      else if (e.tipo === 'no_domenica') label = 'No Domenica'
      else label = e.tipo.replace(/_/g, ' ')
      tags.push({ text: label, type: 'esclusione', title: `Esclusione manuale: ${e.tipo.replace(/_/g, ' ')}` })
    })
  }

  // Pagamenti non in regola
  if (p.pagamenti_in_regola === false) {
    tags.push({ text: 'Pagamenti sospesi', type: 'warning', title: 'Quota di iscrizione o pagamenti non in regola' })
  }

  // Se in modalità gara ed è già convocato in un'altra gara
  if (nonConvocatiMode.value === 'gara') {
    const convBadge = getConvocatoBadge(p, activeGaraIdx.value)
    if (convBadge) {
      tags.push({ text: `In ${convBadge.label}`, type: 'convocato', title: convBadge.title })
    }
  }

  // Se nessun vincolo e disponibile
  if (tags.length === 0) {
    tags.push({ text: 'Disponibile', type: 'disponibile', title: 'Disponibile e idoneo alla convocazione' })
  }

  return tags
}

function convocaInGaraAttiva(personaId) {
  if (!garaAttiva.value) return
  const gara = garaAttiva.value
  if (!gara.giocatori) gara.giocatori = []
  const alreadyInGara = gara.giocatori.some(id => id === personaId || (id != null && Number(id) === Number(personaId)))
  if (alreadyInGara) return

  const emptyIdx = gara.giocatori.findIndex(id => id === null || id === undefined || id === '')
  if (emptyIdx !== -1) {
    gara.giocatori[emptyIdx] = personaId
  } else {
    gara.giocatori.push(personaId)
  }
}

function switchNonPresente(garaIdx, personaId) {
  const gara = convocazione.value.gare[garaIdx]
  if (!gara.nonPresenti) gara.nonPresenti = new Set()
  if (gara.nonPresenti.has(personaId)) gara.nonPresenti.delete(personaId)
  else gara.nonPresenti.add(personaId)
}

function toggleAllenatore(gara, personaId) {
  if (!Array.isArray(gara.allenatori)) gara.allenatori = []
  const idx = gara.allenatori.indexOf(personaId)
  if (idx >= 0) gara.allenatori.splice(idx, 1)
  else gara.allenatori.push(personaId)
}

async function openPicker(garaIdx, pos) {
  pickerGara.value = garaIdx
  pickerPos.value = pos
  pickerSearch.value = ''
  const gara = convocazione.value?.gare?.[garaIdx]
  await ensureRegistroPerData(gara?.data || convocazione.value?.data_inizio)
  pickerOpen.value = true
}

function closePicker() {
  pickerOpen.value = false
  pickerGara.value = null
  pickerPos.value = null
  pickerSearch.value = ''
}

function selectPlayer(garaIdx, pos, playerId) {
  const gara = convocazione.value.gare[garaIdx]
  const alreadyInOtherSlot = gara.giocatori.some((id, idx) => id === playerId && idx !== pos)
  if (playerId && alreadyInOtherSlot) return
  gara.giocatori[pos] = playerId
  closePicker()
}

function rimuoviGiocatore(garaIdx, pos) {
  const gara = convocazione.value.gare[garaIdx]
  const pid = gara.giocatori[pos]
  if (pid && gara.nonPresenti) gara.nonPresenti.delete(pid)
  gara.giocatori.splice(pos, 1)
}

function aggiungiSlot(garaIdx) {
  convocazione.value.gare[garaIdx].giocatori.push(null)
}

function toggleNonPresente(garaIdx, personaId, event) {
  const gara = convocazione.value.gare[garaIdx]
  if (!gara.nonPresenti) gara.nonPresenti = new Set()
  if (event.target.checked) {
    gara.nonPresenti.add(personaId)
  } else {
    gara.nonPresenti.delete(personaId)
  }
}

function aggiustaGare() {
  const n = numPartite.value
  const gare = convocazione.value.gare
  while (gare.length < n) gare.push(garaVuota(gare.length + 1))
   if (gare.length > n) gare.splice(n)
  if (activeGaraIdx.value >= gare.length) activeGaraIdx.value = Math.max(0, gare.length - 1)
}

function padGiocatori(arr) {
  while (arr.length < 10) arr.push(null)
  return arr
}

function formatData(d) {
  if (!d) return ''
  const [y, m, g] = d.split('-')
  return `${g}/${m}/${y}`
}

function formatDataShort(d) {
  if (!d) return ''
  const [y, m, g] = d.split('-')
  return `${g}/${m}/${y.slice(2)}`
}

function garaVuota(numero) {
  return { partita_id: null, numero, gara: '', data: '', campo: '', indirizzo: '', appuntamento: '', inizio_gara: '', allenatore: '', mister_manuale: '', allenatori: [], giocatori: Array(10).fill(null), nonPresenti: new Set(), livello: '' }
}

async function caricaPartiteWeekend(dataInizio, dataFine) {
  if (!dataInizio || !dataFine) return []
  try {
    const res = await getPartite(categoriaId)
    const partite = res.data || []
    return partite.filter(p => p.data_partite >= dataInizio && p.data_partite <= dataFine).sort((a, b) => (a.ora || '').localeCompare(b.ora || ''))
  } catch { return [] }
}

function getMisterCognome(misterId) {
  const m = responsabili.value.find(r => r.id === misterId)
  return m ? m.cognome : ''
}

function trovaResponsabileDaNome(nome) {
  const clean = String(nome || '').replace(/\(.*\)/g, '').replace(/[0-9]/g, '').trim().toLowerCase()
  if (!clean) return null
  return responsabili.value.find(r => {
    const c = (r.cognome || '').toLowerCase()
    const n = (r.nome || '').toLowerCase()
    return c === clean ||
      (n && `${c} ${n}`.trim() === clean) ||
      (n && `${n} ${c}`.trim() === clean) ||
      (clean.length >= 3 && (c.includes(clean) || clean.includes(c)))
  }) || null
}

function inferisciAllenatori(gara) {
  if (Array.isArray(gara?.allenatori) && gara.allenatori.length) return gara.allenatori
  if (Array.isArray(gara?.allenatori_dettagli) && gara.allenatori_dettagli.length) {
    return gara.allenatori_dettagli.map(d => d.id).filter(Boolean)
  }
  if (!gara?.allenatore) return []
  return gara.allenatore
    .split(',')
    .map(s => trovaResponsabileDaNome(s)?.id)
    .filter(Boolean)
}

function getAllenatoriLabel(gara) {
  const parts = []

  // 1. Dettagli direttamente allegati alla gara (da backend)
  if (Array.isArray(gara?.allenatori_dettagli) && gara.allenatori_dettagli.length) {
    gara.allenatori_dettagli.forEach(m => {
      const s = m.cellulare ? `${m.cognome} (${m.cellulare})` : m.cognome
      if (s && !parts.includes(s)) parts.push(s)
    })
  }

  // 2. Tramite ID in responsabili
  const ids = inferisciAllenatori(gara)
  if (ids.length) {
    ids.forEach(id => {
      const m = responsabili.value.find(r => r.id === id)
      if (m) {
        const s = m.cellulare ? `${m.cognome} (${m.cellulare})` : m.cognome
        if (s && !parts.includes(s)) parts.push(s)
      }
    })
  }

  // 3. Mister manuale / non censito
  const manuale = (gara?.mister_manuale || '').trim()
  if (manuale && !parts.some(p => p.toLowerCase().includes(manuale.toLowerCase()))) {
    parts.push(manuale)
  }

  // 4. Fallback sulla stringa gara.allenatore se parts e vuoto
  if (parts.length === 0 && gara?.allenatore) {
    if (/\d{6,}/.test(gara.allenatore)) {
      return gara.allenatore
    }
    const tokenParti = gara.allenatore.split(',').map(s => s.trim()).filter(Boolean)
    const arricchiti = tokenParti.map(p => {
      const resp = trovaResponsabileDaNome(p)
      if (resp && resp.cellulare) {
        return `${resp.cognome || p} (${resp.cellulare})`
      }
      return p
    })
    return arricchiti.join(', ')
  }

  return parts.join(', ')
}

function getAllenatoriLabelCompatta(gara) {
  return getAllenatoriLabel(gara)
}

async function nuovaConvocazione() {
  convocazioneId.value = null
  // Se c'è un weekend programmato dal responsabile disponibile, usalo
  if (weekendDisponibili.value.length > 0) {
    await creaConvocazioneDaWeekend(weekendDisponibili.value[0])
    return
  }
  toast.info("Nessun nuovo weekend programmato dal Responsabile. Le convocazioni possono essere create solo sui weekend programmati dal Responsabile in Programmazione Gare.")
}

// Le liste bloccate dei tornei presenti nel foglio: per le gare di torneo il selettore dei
// convocati propone SOLO chi e' in lista, perche' la lista e' il file consegnato all'organizzatore
// e prima del 20/12/2026 qui si pescava da tutto il tesserato della categoria. Un torneo senza
// lista per la categoria non aggiunge nulla: per quelle righe resta il roster della categoria.
async function caricaListeTorneo(righeTorneo, categoriaId) {
  const tornei = new Map()
  for (const g of righeTorneo) {
    if (g.torneo_id && !tornei.has(g.torneo_id)) tornei.set(g.torneo_id, g)
  }
  const mappa = {}
  for (const [tid] of tornei) {
    try {
      const resL = await getListeTorneo(categoriaId, null, tid)
      const lista = (resL.data || [])[0]
      if (!lista) continue
      const resG = await getGiocatoriLista(lista.id)
      mappa[tid] = { nome: lista.nome || '', ids: (resG.data || []).map(x => x.persona_id) }
    } catch (e) { console.error('Errore caricamento lista bloccata del torneo', tid, ':', e) }
  }
  listeTorneoFoglio.value = mappa
}

async function popolaConvocazione(dataInizio, dataFine, weekendId = null) {
  const partite = await caricaPartiteWeekend(dataInizio, dataFine)
  const nomeSocieta = societaAttiva.value?.nome || societaAttiva.value?.nome_breve || 'Noi'
  const gare = partite.length > 0 ? partite.map((p, idx) => {
    const misterManuale = (p.mister_manuale && p.mister_manuale.trim()) ? p.mister_manuale.trim() : ''
    const misterCognome = getMisterCognome(p.mister_id)
    return {
      partita_id: p.id,
      numero: idx + 1,
      gara: p.casa_fuori === 'fuori' ? `${p.avversario || 'TBD'} vs ${nomeSocieta}` : `${nomeSocieta} vs ${p.avversario || 'TBD'}`,
      data: p.data_partite,
      campo: p.campo || '',
      indirizzo: p.indirizzo || '',
      appuntamento: senzaSecondi(p.ora_presentazione),
      inizio_gara: p.ora ? p.ora.slice(0, 5) : '',
      allenatore: misterManuale || misterCognome,
      mister_manuale: misterManuale,
      allenatori: p.mister_id ? [p.mister_id] : [],
      giocatori: Array(10).fill(null),
      nonPresenti: new Set(),
      livello: p.livello || ''
    }
  }) : [garaVuota(1)]
  numPartite.value = gare.length
  activeGaraIdx.value = 0
  convocazione.value = {
    weekend_id: weekendId,
    data_inizio: dataInizio, data_fine: dataFine, esclusioni: [],
    note: `PRESENTARSI ALL'APPUNTAMENTO IN ORARIO STABILITO ED IN TENUTA DA RAPPRESENTANZA MACRON (NO GIA CAMBIATI).
SI GIOCA CON KIT GARA* (MAGLIA CALZONCINI E CALZETTONI) PORTARE FELPA D'ALLENAMENTO PER RISCALDAMENTO E K-WAY IN BORSA PER L'EVENIENZA.
AVVISARE TEMPESTIVAMENTE L'ALLENATORE PRESENTE IN GARA IN CASO DI RITARDO O ASSENZA.
*PORTARE COMUNQUE MAGLIA DI RICAMBIO, CALZONCINI E CALZETTONI PER MODIFICARE I COLORI IN BASE ALL'AVVERSARIO.`,
    gare
  }
}

async function allineaConProgrammaGare(manualAlert = false) {
  if (!convocazione.value || !convocazione.value.data_inizio) {
    if (manualAlert) toast.warning('Seleziona prima le date di inizio e fine convocazione')
    return
  }
  try {
    const dataInizio = convocazione.value.data_inizio
    const dataFine = convocazione.value.data_fine || dataInizio
    const partite = await caricaPartiteWeekend(dataInizio, dataFine)
    if (!partite || partite.length === 0) {
      if (manualAlert) toast.warning('Nessuna partita programmata trovata per questo weekend nel programma gare del responsabile.')
      return
    }

    const nomeSocieta = societaAttiva.value?.nome || societaAttiva.value?.nome_breve || 'Noi'
    const gare = convocazione.value.gare || []

    partite.forEach((p, idx) => {
      let targetGara = gare.find(g => g.partita_id && g.partita_id === p.id)
      if (!targetGara) {
        // Cerca per data e corrispondenza avversario
        targetGara = gare.find(g => g.data === p.data_partite && p.avversario && g.gara && g.gara.toLowerCase().includes(p.avversario.toLowerCase()))
      }
      if (!targetGara && idx < gare.length && !gare[idx].partita_id) {
        targetGara = gare[idx]
      }

      const title = p.casa_fuori === 'fuori' ? `${p.avversario || 'TBD'} vs ${nomeSocieta}` : `${nomeSocieta} vs ${p.avversario || 'TBD'}`
      const oraP = p.ora ? p.ora.slice(0, 5) : ''

      if (targetGara) {
        targetGara.partita_id = p.id
        if (p.livello && (!targetGara.livello || manualAlert)) targetGara.livello = p.livello
        if (!targetGara.data) targetGara.data = p.data_partite
        if (oraP && (!targetGara.inizio_gara || manualAlert)) targetGara.inizio_gara = oraP
        if (p.campo && (!targetGara.campo || manualAlert)) targetGara.campo = p.campo
        if (p.indirizzo && (!targetGara.indirizzo || manualAlert)) targetGara.indirizzo = p.indirizzo
        if (p.avversario && (!targetGara.gara || manualAlert)) targetGara.gara = title
        if (p.ora_presentazione && !targetGara.appuntamento) targetGara.appuntamento = senzaSecondi(p.ora_presentazione)
        if (p.mister_id && (!targetGara.allenatori || !targetGara.allenatori.length || manualAlert)) {
          targetGara.allenatori = [p.mister_id]
          targetGara.allenatore = getMisterCognome(p.mister_id)
          targetGara.mister_manuale = ''
        } else if (p.mister_manuale && p.mister_manuale.trim() && (!targetGara.mister_manuale || manualAlert)) {
          targetGara.mister_manuale = p.mister_manuale.trim()
          targetGara.allenatore = p.mister_manuale.trim()
          if (!targetGara.allenatori) targetGara.allenatori = []
        }
      } else {
        const misterManuale = (p.mister_manuale && p.mister_manuale.trim()) ? p.mister_manuale.trim() : ''
        const misterCognome = getMisterCognome(p.mister_id)
        gare.push({
          partita_id: p.id,
          numero: gare.length + 1,
          gara: title,
          data: p.data_partite,
          campo: p.campo || '',
          indirizzo: p.indirizzo || '',
          appuntamento: senzaSecondi(p.ora_presentazione),
          inizio_gara: oraP,
          allenatore: misterManuale || misterCognome,
          mister_manuale: misterManuale,
          allenatori: p.mister_id ? [p.mister_id] : [],
          giocatori: Array(10).fill(null),
          nonPresenti: new Set(),
          livello: p.livello || ''
        })
      }
    })

    convocazione.value.gare = gare
    numPartite.value = gare.length
    if (manualAlert) {
      toast.success('Gare sincronizzate con successo con il programma del responsabile! I giocatori convocati sono stati mantenuti.')
    }
  } catch (err) {
    console.error('Errore allineaConProgrammaGare:', err)
    if (manualAlert) toast.error('Errore durante la sincronizzazione con il programma gare')
  }
}

async function caricaPartiteEsistenti() {
  await allineaConProgrammaGare(true)
}

async function caricaConvocazione(id) {
  convocazioneId.value = id
  const res = await getConvocazione(id)
  const d = res?.data || {}
  const rawGare = Array.isArray(d.gare) ? d.gare : []
  const gareMappate = rawGare.map((g, idx) => {
    const giocatoriArr = (g.giocatori || []).sort((a, b) => a.posizione - b.posizione)
    const nonPresenti = new Set(giocatoriArr.filter(x => x.non_presente).map(x => x.persona_id))
    const ids = inferisciAllenatori(g)
    let misterManuale = (g.mister_manuale || '').trim()
    if (!misterManuale && g.allenatore) {
      const censitiNomi = responsabili.value.map(r => (r.cognome || '').toLowerCase())
      const parti = g.allenatore.split(',').map(s => s.trim()).filter(Boolean)
      const nonCensiti = parti.filter(p => !censitiNomi.includes(p.toLowerCase()))
      if (nonCensiti.length > 0) {
        misterManuale = nonCensiti.join(', ')
      }
    }
    return {
      ...g,
      partita_id: g.partita_id || null,
      numero: g.numero || idx + 1,
      data: g.data || '',
      livello: g.livello || '',
      // Orari normalizzati ANCHE qui, e non e' ridondanza con i cinque punti di popolaConvocazione.
      // Questo e' IL percorso che il titolare guarda: riaprire un foglio gia' salvato. `...g` sopra
      // porterebbe via il valore com'e' nel DB, e nel DB i secondi ci sono davvero -- misurato su
      // PROD il 25/11/2026, convocazione_gare: gara 713 `08:00:00`, 714 `14:15:00`, 715 `17:00:00`
      // (tutte del foglio 17 del 21/11), contro 47 righe pulite in forma HH:MM. Quelle tre righe le
      // ha scritte il vecchio codice, che popolava l'appuntamento da `partite.ora_presentazione`
      // (colonna TIME) e lo rimandava indietro identico nel payload di salvataggio.
      // Si sistema in LETTURA e non con un UPDATE sul DB: la colonna e' VARCHAR(50) di proposito
      // (registra l'orario come l'organizzatore lo comunica, e puo' contenere un'annotazione), quindi
      // un taglio a 5 caratteri sui dati avrebbe mangiato testo. `senzaSecondi` toglie solo `:SS`.
      appuntamento: senzaSecondi(g.appuntamento),
      inizio_gara: senzaSecondi(g.inizio_gara),
      allenatore: g.allenatore || '',
      mister_manuale: misterManuale,
      allenatori: ids,
      allenatori_dettagli: g.allenatori_dettagli || [],
      giocatori: padGiocatori(giocatoriArr.map(x => x.persona_id)),
      nonPresenti
    }
  })
  convocazione.value = {
    weekend_id: d.weekend_id || null,
    weekend_nome: d.weekend_nome || '',
    data_inizio: d.data_inizio || '',
    data_fine: d.data_fine || '',
    esclusioni: d.esclusioni || [],
    note: d.note || '',
    gare: gareMappate
  };
  // Le liste bloccate delle gare di torneo gia' nel foglio salvato: il selettore deve restare
  // limitato alla lista anche riaprendo il foglio, non solo quando il foglio nasce dal merge
  await caricaListeTorneo(gareMappate.filter(g => g.tornei_gara_id), d.categoria_id)
  // Integra eventuali mister dai dettagli della gara nei responsabili noti
  for (const g of gareMappate) {
    if (Array.isArray(g.allenatori_dettagli)) {
      for (const ad of g.allenatori_dettagli) {
        if (ad && ad.id && !responsabili.value.some(r => r.id === ad.id)) {
          responsabili.value.push(ad)
        }
      }
    }
  }
  // Allinea con il programma gare del responsabile se ci sono stati aggiornamenti
  await allineaConProgrammaGare(false)
  numPartite.value = (convocazione.value?.gare || []).length
  activeGaraIdx.value = 0
  const referenceDates = [...new Set([d.data_inizio, ...gareMappate.map(g => g.data)].filter(Boolean))]
  for (const referenceDate of referenceDates) {
    await ensureRegistroPerData(referenceDate)
  }
}

async function loadStorico() {
  const res = await getConvocazioni(categoriaId)
  storico.value = res.data
}

async function loadMisters() {
  try {
    const res = await getCategoriaResponsabili(categoriaId)
    responsabili.value = res.data.filter(r => r.ruolo !== 'dirigente')
  } catch (e) { responsabili.value = [] }
}

async function loadWeekendDisponibili() {
  try {
    const res = await getWeekend(societaAttiva.value?.id || null)
    const tuttiWeekend = res.data || []
    const convocazioneWeekendIds = new Set(storico.value.map(c => c.weekend_id).filter(Boolean))
    const convocazioneRanges = storico.value.map(c => ({ inizio: c.data_inizio, fine: c.data_fine || c.data_inizio }))
    const result = []
    for (const w of tuttiWeekend) {
      const giaConvocato = convocazioneWeekendIds.has(w.id) || convocazioneRanges.some(r => w.data_inizio >= r.inizio && w.data_inizio <= r.fine)
      if (giaConvocato) continue
      const partiteRes = await getWeekendPartite(w.id)
      const partite = (partiteRes.data || []).filter(p => p.categoria_id === categoriaId)
      result.push({ ...w, partite: partite.sort((a, b) => a.data_partite.localeCompare(b.data_partite) || (a.ora || '').localeCompare(b.ora || '')) })
    }
    weekendDisponibili.value = result.sort((a, b) => a.data_inizio.localeCompare(b.data_inizio))
  } catch (e) { weekendDisponibili.value = [] }
}

async function creaConvocazioneDaWeekend(weekend) {
  convocazioneId.value = null
  const dataInizio = weekend.data_inizio
  const dataFine = weekend.data_fine || dataInizio
  const nomeSocieta = societaAttiva.value?.nome || societaAttiva.value?.nome_breve || 'Noi'
  const gare = (weekend.partite || []).map((p) => {
    const misterManuale = (p.mister_manuale && p.mister_manuale.trim()) ? p.mister_manuale.trim() : ''
    const misterCognome = getMisterCognome(p.mister_id)
    return {
      partita_id: p.id,
      numero: 0,
      gara: p.casa_fuori === 'fuori' ? `${p.avversario || 'TBD'} vs ${nomeSocieta}` : `${nomeSocieta} vs ${p.avversario || 'TBD'}`,
      data: p.data_partite,
      campo: p.campo || '',
      indirizzo: p.indirizzo || '',
      appuntamento: senzaSecondi(p.ora_presentazione),
      inizio_gara: p.ora ? p.ora.slice(0, 5) : '',
      allenatore: misterManuale || misterCognome,
      mister_manuale: misterManuale,
      allenatori: p.mister_id ? [p.mister_id] : [],
      giocatori: Array(10).fill(null),
      nonPresenti: new Set(),
      livello: p.livello || ''
    }
  })
  // Le gare di torneo della categoria cadute nel weekend stanno DENTRO il foglio, come gare
  // aggiuntive (richiesta del titolare, 15/12/2026): un foglio per weekend, tutto quello che
  // succede in quei giorni. La riga porta tornei_gara_id: il backend non tocca `partite` (niente
  // partita inventata) e cancellando la gara dal calendario del torneo la riga sparisce dal
  // foglio senza portarsi dietro il weekend. La categoria si filtra con la stessa regola della
  // pagina Tornei (categoriaDellaGara deduce dalle iscritte quando la gara ce l'ha NULL).
  let gareTorneo = []
  try {
    const resT = await getWeekendGareTorneo(weekend.id)
    gareTorneo = (resT.data || []).filter(g => {
      const torneo = { id: g.torneo_id, nome: g.torneo_nome, categorie: (g.torneo_categorie || []).map(id => ({ id })) }
      return categoriaDellaGara(torneo, g) === categoriaId
    }).map(g => ({
      tornei_gara_id: g.id,
      // Il torneo della riga: serve a risalire alla lista bloccata e limitare il selettore a chi
      // e' iscritto. Senza, una riga di torneo sarebbe indistinguibile da una di campionato
      torneo_id: g.torneo_id,
      partita_id: null,
      numero: 0,
      gara: `${g.avversario || 'Gara'}${g.torneo_nome ? ' (' + g.torneo_nome + ')' : ''}`,
      data: g.data || '',
      campo: g.campo || '',
      indirizzo: g.indirizzo || '',
      appuntamento: senzaSecondi(g.ora_appuntamento),
      inizio_gara: senzaSecondi(g.ora),
      allenatore: '',
      mister_manuale: '',
      allenatori: [],
      giocatori: Array(10).fill(null),
      nonPresenti: new Set(),
      livello: ''
    }))
  } catch (e) { console.error('Errore caricamento gare torneo del weekend:', e) }
  // Le liste bloccate dei tornei con gare nel foglio: le righe di torneo convocranno solo chi e'
  // in lista, e il selettore deve saperlo PRIMA che il mister scelga
  await caricaListeTorneo(gareTorneo, categoriaId)
  // Un'unica lista cronologica: il foglio si legge dal primo all'ultimo giorno del weekend,
  // campionato e torneo insieme, e le gare si rinumerano dopo il merge.
  const tutte = [...gare, ...gareTorneo].sort((a, b) =>
    (a.data || '').localeCompare(b.data || '') || (a.inizio_gara || '').localeCompare(b.inizio_gara || ''))
  tutte.forEach((g, i) => { g.numero = i + 1 })
  const gareIniziali = tutte.length ? tutte : [garaVuota(1)]
  if (!gareIniziali[0].data) gareIniziali[0].data = dataInizio
  numPartite.value = gareIniziali.length
  activeGaraIdx.value = 0
  convocazione.value = {
    weekend_id: weekend.id,
    weekend_nome: weekend.nome || '',
    data_inizio: dataInizio, data_fine: dataFine, esclusioni: [],
    note: `PRESENTARSI ALL'APPUNTAMENTO IN ORARIO STABILITO ED IN TENUTA DA RAPPRESENTANZA MACRON (NO GIA CAMBIATI).
SI GIOCA CON KIT GARA* (MAGLIA CALZONCINI E CALZETTONI) PORTARE FELPA D'ALLENAMENTO PER RISCALDAMENTO E K-WAY IN BORSA PER L'EVENIENZA.
AVVISARE TEMPESTIVAMENTE L'ALLENATORE PRESENTE IN GARA IN CASO DI RITARDO O ASSENZA.
*PORTARE COMUNQUE MAGLIA DI RICAMBIO, CALZONCINI E CALZETTONI PER MODIFICARE I COLORI IN BASE ALL'AVVERSARIO.`,
    gare: gareIniziali
  }
  const referenceDates = [...new Set([dataInizio, ...convocazione.value.gare.map(g => g.data)].filter(Boolean))]
  for (const referenceDate of referenceDates) {
    await ensureRegistroPerData(referenceDate)
  }
}

function aggiungiNuovaGara() {
  if (!convocazione.value) return
  if (convocazione.value.gare.length >= 7) {
    toast.warning('Massimo 7 gare per weekend')
    return
  }
  const nextNum = convocazione.value.gare.length + 1
  const newG = garaVuota(nextNum)
  newG.data = convocazione.value.data_inizio
  convocazione.value.gare.push(newG)
  numPartite.value = convocazione.value.gare.length
  activeGaraIdx.value = convocazione.value.gare.length - 1
}

async function rimuoviGara(idx) {
  if (!convocazione.value || convocazione.value.gare.length <= 1) {
    toast.warning('Deve essere presente almeno una gara nel weekend')
    return
  }
  if (!(await conferma({ titolo: `Rimuovere Gara ${idx + 1}?`, confermaLabel: 'Rimuovi', pericoloso: true }))) return
  convocazione.value.gare.splice(idx, 1)
  convocazione.value.gare.forEach((g, i) => { g.numero = i + 1 })
  numPartite.value = convocazione.value.gare.length
  activeGaraIdx.value = Math.max(0, idx - 1)
}

function onCampoChangeGara() {
  if (!garaAttiva.value || !garaAttiva.value.campo) return
  const cVal = garaAttiva.value.campo.trim().toLowerCase()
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
    garaAttiva.value.indirizzo = match.indirizzo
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

async function salva() {
  try {
    const payload = {
      categoria_id: categoriaId,
      weekend_id: convocazione.value.weekend_id || null,
      data_inizio: convocazione.value.data_inizio,
      data_fine: convocazione.value.data_fine,
      esclusioni: convocazione.value.esclusioni || [],
      note: convocazione.value.note,
      gare: convocazione.value.gare.map((g, gi) => {
        const allenatori = g.allenatori || []
        const allenatoriNomi = allenatori
          .map(id => responsabili.value.find(r => r.id === id)?.cognome)
          .filter(Boolean)
        const misterMan = (g.mister_manuale || '').trim()
        if (misterMan && !allenatoriNomi.some(n => n.toLowerCase() === misterMan.toLowerCase())) {
          allenatoriNomi.push(misterMan)
        }
        const finalAllenatore = allenatoriNomi.length ? allenatoriNomi.join(', ') : (g.allenatore || '')
        return {
          partita_id: g.partita_id || null,
          // La riga nata da una gara di torneo del weekend: il backend la riconosce da questo campo
          // e non tocca `partite` (niente partita indovinata per data, niente partita inventata).
          tornei_gara_id: g.tornei_gara_id || null,
          numero: gi + 1,
          gara: g.gara,
          data: g.data || null,
          campo: g.campo,
          indirizzo: g.indirizzo,
          appuntamento: g.appuntamento,
          inizio_gara: g.inizio_gara,
          allenatore: finalAllenatore,
          mister_manuale: misterMan || null,
          allenatori,
          livello: g.livello || null,
          giocatori: g.giocatori.map((pid, i) => pid ? { persona_id: pid, posizione: i + 1, non_presente: g.nonPresenti?.has(pid) || false } : null).filter(Boolean)
        }
      })
    }
    if (convocazioneId.value) {
      await updateConvocazione(convocazioneId.value, payload)
    } else {
      const res = await createConvocazione(payload)
      convocazioneId.value = res.data.id
    }
    await loadCampiSportivi()
    await loadStorico()
    await loadWeekendDisponibili()
    if (convocazioneId.value) {
      await caricaConvocazione(convocazioneId.value)
    }
    toast.success('Salvato!')
  } catch (err) {
    console.error('Errore salvataggio convocazione:', err)
    toast.error(msgErrore(err, 'Errore durante il salvataggio'))
  }
}

function esc(s) {
  if (s == null) return ''
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;')
}

// La rasterizzazione di un foglio a 3x non e' istantanea: senza questa guardia un doppio tap
// condividerebbe due volte lo stesso foglio
const esportandoJpeg = ref(false)

async function esportaPDF(formato = 'pdf') {
  if (esportandoJpeg.value) return
  // Il foglio NON e' scritto qui: vive in core/utils/pdfConvocazione.js, perche' lo stesso identico
  // documento lo produce anche il modal convocazione di Tornei.vue. Qui passiamo solo cosa sa questa
  // pagina; il foglio di stile sta in un posto solo. Il `formato` non cambia il foglio: cambia solo
  // come viene consegnato, perche' l'immagine nasce dai byte di QUESTO documento
  if (formato === 'jpeg') esportandoJpeg.value = true
  try {
    await esportaFoglioConvocazione({
      convocazione: convocazione.value,
      persone: persone.value,
      societa: societaAttiva.value,
      categoria: categoriaAttiva.value,
      stagione: stagioneCorrente.value,
      etichettaAllenatori: getAllenatoriLabel,
      formato,
    })
  } finally {
    esportandoJpeg.value = false
  }
}

function esportaJPEG() {
  return esportaPDF('jpeg')
}

// L'export della SINGOLA gara, dal pannello della gara stessa. NON e' una seconda impaginazione:
// e' la stessa `esportaFoglioConvocazione` con una sola gara dentro — lo stesso documento che
// produce il modal di Tornei per il suo foglio a gara singola (portrait fino a 20 righe, tabelle
// a una colonna). Il nome del file dice QUALE gara: due export dello stesso weekend che si
// chiamano uguali finiscono in cartella con un (1) appeso e nessuno sa piu' qual e' quale.
async function esportaGara(formato = 'pdf') {
  if (esportandoJpeg.value) return
  const g = garaAttiva.value
  if (!g) return
  if (formato === 'jpeg') esportandoJpeg.value = true
  try {
    const categoriaNome = (categoriaAttiva.value?.nome || 'Categoria').replace(/[/\\?%*:|"<>]/g, '_')
    const dataGara = g.data || convocazione.value?.data_inizio || ''
    const dataNome = dataGara ? dataGara.split('-').reverse().join('-') : 'data'
    await esportaFoglioConvocazione({
      convocazione: { ...convocazione.value, gare: [g] },
      persone: persone.value,
      societa: societaAttiva.value,
      categoria: categoriaAttiva.value,
      stagione: stagioneCorrente.value,
      etichettaAllenatori: getAllenatoriLabel,
      nomeFile: `Convocazione_${categoriaNome}_${dataNome}.pdf`,
      formato,
    })
  } finally {
    esportandoJpeg.value = false
  }
}

async function elimina() {
  if (!convocazioneId.value) return
  if (!(await conferma({ titolo: 'Eliminare convocazione', messaggio: 'Il foglio di convocazione verrà eliminato.', confermaLabel: 'Elimina', pericoloso: true }))) return
  try {
    await deleteConvocazione(convocazioneId.value)
  } catch (e) {
    console.error('Errore eliminazione convocazione:', e)
    toast.error(msgErrore(e, "Errore durante l'eliminazione della convocazione"))
    return
  }
  convocazione.value = null
  convocazioneId.value = null
  await loadStorico()
  await loadWeekendDisponibili()
}

function estraiAvversario(testo) {
  if (!testo) return ''
  const parti = testo.split(' vs ')
  if (parti.length === 2) {
    return parti[0].trim() === nomeSocieta.value ? parti[1].trim() : parti[0].trim()
  }
  return ''
}

function nuovoGiocatoreScouting() {
  return { nome: '', cognome: '', ruolo: '', numero_maglia: null, squadra: scoutingModal.value.squadra_avversaria || null }
}

function apriScouting() {
  if (!convocazioneId.value || !garaAttiva.value?.id) {
    toast.warning('Salva prima la convocazione per poter creare una segnalazione scouting')
    return
  }
  scoutingModal.value = {
    open: true,
    loading: false,
    titolo: '',
    data_osservazione: garaAttiva.value.data || new Date().toISOString().slice(0, 10),
    squadra_avversaria: estraiAvversario(garaAttiva.value.gara),
    note: '',
    giocatori: [nuovoGiocatoreScouting()]
  }
}

function aggiungiGiocatoreScouting() {
  scoutingModal.value.giocatori.push(nuovoGiocatoreScouting())
}

function rimuoviGiocatoreScouting(idx) {
  scoutingModal.value.giocatori.splice(idx, 1)
}

async function inviaScouting() {
  const giocatori = scoutingModal.value.giocatori
    .map(g => ({ ...g, squadra: g.squadra || scoutingModal.value.squadra_avversaria || null }))
    .filter(g => g.nome || g.cognome)
  if (giocatori.length === 0) {
    toast.warning('Aggiungi almeno un giocatore con nome o cognome')
    return
  }
  scoutingModal.value.loading = true
  try {
    await creaSegnalazioneScouting({
      categoria_id: categoriaId,
      convocazione_id: convocazioneId.value,
      gara_id: garaAttiva.value?.id || null,
      titolo: scoutingModal.value.titolo || null,
      data_osservazione: scoutingModal.value.data_osservazione || null,
      squadra_avversaria: scoutingModal.value.squadra_avversaria || null,
      note: scoutingModal.value.note || null,
      giocatori
    })
    scoutingModal.value.open = false
    toast.success('Segnalazione inviata a Scouting')
  } catch (e) {
    toast.error(msgErrore(e, 'Errore durante l\'invio della segnalazione'))
  } finally {
    scoutingModal.value.loading = false
  }
}

onMounted(async () => {
  try {
    const res = await getPersone(categoriaId)
    const list = Array.isArray(res?.data) ? res.data : (Array.isArray(res) ? res : [])
    persone.value = list.sort((a, b) => (a.cognome || '').localeCompare(b.cognome || ''))
    await loadGruppi()
    const regRes = await getRegistroMese(categoriaId, annoCorrente, meseCorrente)
    registro.value = regRes?.data || []
    registroMesiCaricate.add(`${annoCorrente}-${String(meseCorrente).padStart(2, '0')}`)
    await loadStorico()
    await loadMisters()
    await loadWeekendDisponibili()
    await loadCampiSportivi()
    if (convocazioniAttive.value.length > 0) {
      await caricaConvocazione(convocazioniAttive.value[0].id)
    } else if (convocazioniStorico.value.length > 0) {
      await caricaConvocazione(convocazioniStorico.value[0].id)
    }
  } catch (err) {
    console.error('Errore inizializzazione convocazioni:', err)
  }
})
</script>

<style scoped>
/* ============================================
   DESIGN SYSTEM — Light operational theme (demo)
   ============================================ */

.conv-page {
  display: flex;
  flex-direction: column;
  height: 100vh;
  width: 100%;
  max-width: none;
  background: var(--color-bg);
  color: var(--color-text);
}

/* ---- PAGE HEADER ---- */
.page-header {
  display: flex;
  align-items: center;
  gap: 1rem;
  padding: 0.75rem 1.25rem;
  background: var(--color-surface);
  border-bottom: 1px solid var(--color-border);
  flex-shrink: 0;
}

.header-left { display: flex; align-items: center; gap: 0.5rem; }

.btn-back-pill {
  display: inline-flex;
  align-items: center;
  gap: 0.4rem;
  padding: 0.35rem 0.75rem;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 100px;
  color: var(--color-text-secondary);
  font-size: 0.8125rem;
  font-weight: 500;
  cursor: pointer;
  transition: all var(--transition-fast);
}
.btn-back-pill:hover {
  background: var(--color-bg);
  border-color: var(--color-text-muted);
  color: var(--color-text);
}
.btn-back-pill svg {
  width: 16px;
  height: 16px;
}

.icon-btn {
  width: 36px;
  height: 36px;
  display: flex;
  align-items: center;
  justify-content: center;
  border-radius: 8px;
  border: 1px solid var(--color-border);
  background: var(--color-surface);
  color: var(--color-text-secondary);
  cursor: pointer;
  transition: all 0.2s;
}
.icon-btn:hover { background: var(--color-bg); color: var(--color-text); }
.icon-btn svg { width: 18px; height: 18px; }

.header-center { flex: 1; display: flex; flex-direction: column; gap: 0; }

.header-label {
  font-size: 0.6rem;
  font-weight: 700;
  letter-spacing: 0.15em;
  text-transform: uppercase;
  color: #dc2626;
}
.header-category {
  font-size: 1.05rem;
  font-weight: 800;
  color: var(--color-text);
  letter-spacing: 0.02em;
  line-height: 1.2;
}

.header-right { display: flex; align-items: center; }

/* ---- BUTTONS ---- */
.btn {
  display: inline-flex;
  align-items: center;
  gap: 0.4rem;
  padding: 0.5rem 1rem;
  border-radius: 8px;
  font-size: 0.8rem;
  font-weight: 600;
  cursor: pointer;
  transition: all 0.2s;
  border: 1px solid transparent;
  white-space: nowrap;
}
.btn svg { width: 15px; height: 15px; }

.btn-primary { background: #dc2626; color: #fff; }
.btn-primary:hover { background: #b91c1c; transform: translateY(-1px); }

.btn-ghost {
  background: var(--color-surface);
  color: var(--color-text-secondary);
  border-color: var(--color-border);
}
.btn-ghost:hover { background: var(--color-bg); color: var(--color-text); }

.btn-danger {
  background: rgba(220, 38, 38, 0.08);
  color: #dc2626;
  border-color: rgba(220, 38, 38, 0.35);
}
.btn-danger:hover { background: #dc2626; color: #fff; }

/* ---- BODY LAYOUT ---- */
.conv-body { display: flex; flex: 1; overflow: hidden; min-height: 0; }

.editor {
  flex: 1;
  overflow-y: auto;
  padding: 1.25rem;
  background: var(--color-bg);
  min-width: 0;
}

/* ---- TOPBAR date + azioni ---- */
.editor-topbar {
  display: flex;
  align-items: center;
  gap: 1.5rem;
  flex-wrap: wrap;
  margin-bottom: 1rem;
  padding: 0.85rem 1rem;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 12px;
}

.date-pickers { display: flex; align-items: flex-end; gap: 0.75rem; }

.date-field { display: flex; flex-direction: column; gap: 0.25rem; }
.date-field label {
  font-size: 0.55rem;
  font-weight: 600;
  letter-spacing: 0.1em;
  text-transform: uppercase;
  color: var(--color-text-muted);
}
.date-field input {
  padding: 0.4rem 0.6rem;
  border: 1px solid var(--color-border);
  border-radius: 6px;
  background: var(--color-bg);
  color: var(--color-text);
  font-size: 0.8rem;
  outline: none;
  transition: border-color 0.2s;
}
.date-field input:focus { border-color: #dc2626; }

.num-input { width: 56px !important; text-align: center; }

.weekend-locked-badge {
  display: flex;
  align-items: center;
  gap: 0.4rem;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  padding: 0.4rem 0.65rem;
  border-radius: 6px;
  font-size: 0.78rem;
  font-weight: 600;
  color: var(--color-text);
  white-space: nowrap;
}
.locked-icon { font-size: 0.75rem; opacity: 0.8; }
.no-weekend-text {
  font-size: 0.75rem;
  color: var(--color-text-muted);
  font-style: italic;
  padding: 6px 12px;
}
.gara-tabs-container {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
  flex-wrap: wrap;
  margin-bottom: 14px;
}
.btn-add-gara {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  font-size: 0.75rem;
  font-weight: 600;
  padding: 6px 12px;
  border: 1px dashed rgba(220, 38, 38, 0.4);
  border-radius: 8px;
  color: #dc2626;
  background: rgba(220, 38, 38, 0.05);
  cursor: pointer;
  transition: all 0.2s;
}
.btn-add-gara:hover {
  background: rgba(220, 38, 38, 0.12);
  border-color: #dc2626;
}
.card-header-actions {
  display: flex;
  align-items: center;
  gap: 10px;
}
.btn-remove-gara {
  font-size: 0.7rem;
  font-weight: 600;
  padding: 3px 8px;
  border-radius: 6px;
  background: rgba(220, 38, 38, 0.08);
  color: #dc2626;
  border: 1px solid rgba(220, 38, 38, 0.2);
  cursor: pointer;
  transition: all 0.15s;
}
.btn-remove-gara:hover {
  background: #dc2626;
  color: #fff;
}

/* Export della singola gara: stesso formato di btn-remove-gara ma azzurro, per distinguerlo
   dall'azione distruttiva e dai bottoni del foglio intero in alto. */
.btn-export-gara {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  font-size: 0.7rem;
  font-weight: 600;
  padding: 3px 8px;
  border-radius: 6px;
  background: rgba(37, 99, 235, 0.08);
  color: #2563eb;
  border: 1px solid rgba(37, 99, 235, 0.2);
  cursor: pointer;
  transition: all 0.15s;
}
.btn-export-gara:hover {
  background: #2563eb;
  color: #fff;
}
.btn-export-gara:disabled {
  opacity: 0.5;
  cursor: wait;
}

.editor-actions { display: flex; gap: 0.5rem; margin-left: auto; }

/* ---- ALERT BOX (non convocabili) ---- */
.alert-box {
  background: rgba(245, 158, 11, 0.08);
  border: 1px solid rgba(245, 158, 11, 0.25);
  border-radius: 8px;
  padding: 0.75rem 1rem;
  margin-bottom: 1rem;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
}
.alert-icon { font-size: 0.9rem; }
.alert-label { font-size: 0.75rem; font-weight: 700; color: #92400e; letter-spacing: 0.05em; }
.alert-period { font-size: 0.7rem; color: #a16207; }
.alert-tag {
  background: rgba(220, 38, 38, 0.1);
  color: #b91c1c;
  padding: 3px 10px;
  border-radius: 12px;
  font-size: 0.7rem;
  font-weight: 600;
}
.alert-tag small {
  margin-left: 4px;
  font-size: 0.6rem;
  font-style: normal;
  font-weight: 700;
  opacity: 0.75;
}
.alert-tag.tag-cert {
  background: rgba(220, 38, 38, 0.16);
}
.alert-none { font-size: 0.75rem; color: var(--color-text-muted); }

.pagamenti-box.ok {
  background: rgba(22, 163, 74, 0.06);
  border-color: rgba(22, 163, 74, 0.25);
}

.tag-non-regola {
  background: #dc2626;
  color: #fff;
}

/* ---- ESCLUSIONI ---- */
.esclusioni-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
  gap: 0.75rem;
  margin-bottom: 1rem;
}
.esclusione-panel {
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 8px;
  padding: 0.75rem;
}
.esclusione-panel-header { display: flex; justify-content: space-between; align-items: center; margin-bottom: 0.5rem; }
.esclusione-panel-title { font-size: 0.6rem; font-weight: 700; letter-spacing: 0.08em; color: var(--color-text-muted); }
.esclusione-select {
  font-size: 0.7rem;
  padding: 3px 6px;
  border: 1px solid var(--color-border);
  border-radius: 4px;
  background: var(--color-surface);
  color: var(--color-text-secondary);
  max-width: 130px;
  outline: none;
}
.esclusione-tags { display: flex; flex-wrap: wrap; gap: 4px; }
.esclusione-tag {
  background: var(--color-bg);
  color: var(--color-text-secondary);
  padding: 2px 8px;
  border-radius: 10px;
  font-size: 0.65rem;
  font-weight: 600;
  cursor: pointer;
  transition: all 0.15s;
}
.esclusione-tag:hover { background: #dc2626; color: #fff; }
.esclusione-none { font-size: 0.65rem; color: var(--color-text-muted); }

/* ---- PAGE HEAD (demo) ---- */
.page-head {
  display: flex;
  align-items: end;
  justify-content: space-between;
  gap: 14px;
  flex-wrap: wrap;
  margin-bottom: 18px;
}
.page-head h1 { font-size: clamp(1.25rem, 2.6vw, 1.55rem); font-weight: 800; letter-spacing: -0.02em; }
.page-head .sub { color: var(--color-text-muted); font-size: 0.86rem; margin-top: 2px; }

/* ---- WEEKEND CHIPS (demo) ---- */
.weekend-chips {
  display: flex;
  gap: 8px;
  overflow-x: auto;
  padding-bottom: 4px;
  margin-bottom: 14px;
  -webkit-overflow-scrolling: touch;
  scrollbar-width: none;
}
.weekend-chips::-webkit-scrollbar { display: none; }
.wk {
  flex-shrink: 0;
  padding: 7px 14px;
  border-radius: 999px;
  border: 1px solid var(--color-border);
  background: var(--color-surface);
  font-family: var(--font-mono, monospace);
  font-size: 0.72rem;
  font-weight: 600;
  color: var(--color-text-secondary);
  cursor: pointer;
  transition: all 0.15s;
  white-space: nowrap;
}
.wk:hover { border-color: var(--color-text); color: var(--color-text); }
.wk.active { background: var(--color-text); border-color: var(--color-text); color: #fff; }
.wk-new { border-style: dashed; color: #dc2626; border-color: rgba(220, 38, 38, 0.4); background: transparent; }
.wk-new:hover { border-color: #dc2626; background: rgba(220, 38, 38, 0.05); color: #dc2626; }

/* ---- STORICO ---- */
.storico-section { margin-bottom: 14px; }
.storico-title {
  font-size: 0.6rem;
  font-weight: 700;
  letter-spacing: 0.15em;
  text-transform: uppercase;
  color: var(--color-text-muted);
  margin-bottom: 6px;
}
.storico-chips {
  display: flex;
  gap: 8px;
  overflow-x: auto;
  padding-bottom: 4px;
  -webkit-overflow-scrolling: touch;
  scrollbar-width: none;
}
.storico-chips::-webkit-scrollbar { display: none; }
.wk-storico { opacity: 0.6; }
.wk-storico:hover { opacity: 1; }
.wk-storico.active { opacity: 1; }

/* ---- MISTER ---- */
.mister-section { margin-bottom: 14px; }
.mister-title {
  font-size: 0.6rem;
  font-weight: 700;
  letter-spacing: 0.15em;
  text-transform: uppercase;
  color: var(--color-text-muted);
  margin-bottom: 6px;
}
.mister-list {
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 12px;
  overflow: hidden;
}
.mister-row {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 12px;
  padding: 0.6rem 0.9rem;
  border-bottom: 1px solid var(--color-border-light);
  font-size: 0.85rem;
}
.mister-row:last-child { border-bottom: none; }
.mister-row .mister-name { color: var(--color-text); font-weight: 600; }
.mister-row .mister-tel { color: var(--color-text-muted); font-family: var(--font-mono, monospace); }

/* ---- GARA TABS ---- */
.gara-tabs { display: flex; gap: 8px; flex-wrap: wrap; margin-bottom: 14px; }
.gtab {
  padding: 7px 16px;
  border-radius: 10px;
  border: 1px solid var(--color-border);
  background: var(--color-surface);
  font-size: 0.78rem;
  font-weight: 700;
  color: var(--color-text-secondary);
  cursor: pointer;
  transition: all 0.15s;
  max-width: 320px;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.gtab:hover { border-color: var(--color-text); color: var(--color-text); }
.gtab.active { background: #dc2626; border-color: #dc2626; color: #fff; }
.gtab-label { font-weight: 500; opacity: 0.85; }
.gtab-livello-badge {
  display: inline-block;
  margin-left: 6px;
  padding: 1px 6px;
  border-radius: 4px;
  font-size: 0.65rem;
  font-weight: 700;
  background: rgba(59, 130, 246, 0.12);
  color: #2563eb;
}
.gtab.active .gtab-livello-badge {
  background: rgba(255, 255, 255, 0.25);
  color: #ffffff;
}

/* ---- CONV GRID + CARD (demo) ---- */
.conv-grid { display: grid; grid-template-columns: minmax(0, 1.4fr) minmax(0, 1fr); gap: 14px; align-items: start; }

.card {
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 14px;
  overflow: hidden;
}
.card-h {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 12px;
  padding: 13px 18px;
  border-bottom: 1px solid var(--color-border-light);
}
.gara-title-row {
  display: flex;
  align-items: center;
  gap: 10px;
  flex: 1;
  min-width: 0;
  flex-wrap: wrap;
}
.gara-title-row h2 { font-size: 0.95rem; font-weight: 800; letter-spacing: -0.01em; min-width: 0; flex: 1; margin: 0; }

.livello-badge {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  padding: 3px 9px;
  border-radius: 6px;
  background: rgba(59, 130, 246, 0.12);
  border: 1px solid rgba(59, 130, 246, 0.28);
  color: #2563eb;
  font-size: 0.72rem;
  font-weight: 700;
  letter-spacing: 0.02em;
  white-space: nowrap;
  flex-shrink: 0;
}
.livello-badge svg {
  color: #2563eb;
}

.gara-title-inline {
  width: 100%;
  border: none;
  background: transparent;
  font-family: inherit;
  font-size: 0.95rem;
  font-weight: 800;
  color: var(--color-text);
  outline: none;
  padding: 4px 6px;
  border-radius: 6px;
}
.gara-title-inline:focus { background: var(--color-bg); box-shadow: inset 0 -2px 0 #dc2626; }

.conv-count {
  font-family: var(--font-mono, monospace);
  font-size: 0.72rem;
  font-weight: 700;
  background: rgba(220, 38, 38, 0.08);
  color: #b91c1c;
  border-radius: 999px;
  padding: 3px 10px;
  white-space: nowrap;
  flex-shrink: 0;
}

/* ---- ROSTER (demo) ---- */
.roster { list-style: none; margin: 0; padding: 0; }
.roster li {
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 8px 16px;
  border-bottom: 1px solid var(--color-border-light);
  transition: opacity 0.15s ease;
}
.roster li:last-child { border-bottom: none; }

.pnum {
  font-family: var(--font-mono, monospace);
  width: 24px;
  height: 24px;
  border-radius: 50%;
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 0.66rem;
  font-weight: 700;
  background: var(--color-bg);
  color: var(--color-text-muted);
  flex-shrink: 0;
}
li.on .pnum { background: #dc2626; color: #fff; }

.pname { font-weight: 700; font-size: 0.88rem; color: var(--color-text); cursor: pointer; }
.slot-info { flex: 1; min-width: 0; cursor: pointer; }
.slot-info:hover .pname { text-decoration: underline; text-decoration-color: var(--color-text-muted); color: #dc2626; }
.slot-name-row {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 4px 6px;
  min-width: 0;
}

.slot-badge {
  display: inline-flex;
  align-items: center;
  padding: 1px 6px;
  border-radius: 999px;
  font-size: 0.62rem;
  font-weight: 700;
  letter-spacing: 0.02em;
  white-space: nowrap;
  line-height: 1.3;
}
.slot-badge.badge-role {
  background: var(--color-bg);
  border: 1px solid var(--color-border);
  color: var(--color-text-secondary);
  font-family: var(--font-mono, monospace);
  font-size: 0.58rem;
  padding: 1px 5px;
  border-radius: 4px;
}
.slot-badge.badge-group {
  background: rgba(16, 185, 129, 0.1);
  border: 1px solid rgba(16, 185, 129, 0.25);
  color: #047857;
}
.slot-badge.badge-presenze.presenze-good {
  background: rgba(107, 114, 128, 0.1);
  border: 1px solid rgba(107, 114, 128, 0.25);
  color: var(--color-text-secondary);
}
.slot-badge.badge-presenze.presenze-warning {
  background: rgba(245, 158, 11, 0.12);
  border: 1px solid rgba(245, 158, 11, 0.28);
  color: #b45309;
}
.slot-badge.badge-presenze.presenze-danger {
  background: rgba(239, 68, 68, 0.12);
  border: 1px solid rgba(239, 68, 68, 0.28);
  color: #b91c1c;
}
.slot-badge.badge-convocato {
  background: rgba(59, 130, 246, 0.1);
  border: 1px solid rgba(59, 130, 246, 0.25);
  color: #1d4ed8;
}
.slot-badge.badge-cert {
  background: rgba(220, 38, 38, 0.12);
  border: 1px solid rgba(220, 38, 38, 0.3);
  color: #dc2626;
}

.prole {
  font-family: var(--font-mono, monospace);
  font-size: 0.6rem;
  font-weight: 600;
  letter-spacing: 0.06em;
  color: var(--color-text-muted);
}

.toggle {
  margin-left: auto;
  width: 36px;
  height: 20px;
  border-radius: 999px;
  background: #d3d9e3;
  border: none;
  position: relative;
  cursor: pointer;
  transition: background 0.2s;
  flex-shrink: 0;
}
.toggle::after {
  content: '';
  position: absolute;
  top: 2px;
  left: 2px;
  width: 16px;
  height: 16px;
  border-radius: 50%;
  background: #fff;
  box-shadow: 0 1px 3px rgba(22, 24, 29, 0.25);
  transition: left 0.2s;
}
li.on .toggle { background: #15803d; }
li.on .toggle::after { left: 18px; }
li.off .pname { color: var(--color-text-muted); text-decoration: line-through; }
li.off .pnum { background: rgba(220, 38, 38, 0.12); color: #b91c1c; }

.slot-x {
  border: none;
  background: transparent;
  color: var(--color-text-muted);
  font-size: 1rem;
  line-height: 1;
  cursor: pointer;
  padding: 2px 4px;
  border-radius: 6px;
  opacity: 0;
  transition: opacity 0.15s, all 0.15s;
}
.roster li:hover .slot-x { opacity: 1; }
.slot-x:hover { color: #dc2626; background: rgba(220, 38, 38, 0.08); }

.slot-add {
  border: 1px dashed var(--color-border);
  background: transparent;
  border-radius: 8px;
  padding: 4px 12px;
  font-size: 0.72rem;
  font-weight: 600;
  color: var(--color-text-muted);
  cursor: pointer;
  transition: all 0.15s;
}
.slot-add:hover { border-color: #dc2626; color: #dc2626; background: rgba(220, 38, 38, 0.04); }

.roster-foot { padding: 10px 16px; border-top: 1px solid var(--color-border-light); }
.link-btn {
  border: none;
  background: transparent;
  color: #dc2626;
  font-size: 0.75rem;
  font-weight: 700;
  cursor: pointer;
  padding: 2px 4px;
}
.link-btn:hover { text-decoration: underline; }

/* ---- DETTAGLI GARA (demo info-dl editabile) ---- */
.conv-side { display: flex; flex-direction: column; gap: 14px; }

.info-dl { list-style: none; margin: 0; padding: 0; }
.info-dl li {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 14px;
  padding: 9px 18px;
  border-bottom: 1px solid var(--color-border-light);
  font-size: 0.87rem;
}
.info-dl li:last-child { border-bottom: none; }
.info-dl .k { color: var(--color-text-muted); font-weight: 600; font-size: 0.8rem; flex: none; }
.info-dl .v { flex: 1; display: flex; justify-content: flex-end; min-width: 0; }
.info-dl .v input,
.info-dl .v select {
  width: 100%;
  max-width: 210px;
  border: none;
  border-bottom: 1px dashed transparent;
  background: transparent;
  text-align: right;
  font-family: inherit;
  font-size: 0.84rem;
  font-weight: 600;
  color: var(--color-text);
  padding: 3px 4px;
  outline: none;
  transition: border-color 0.15s, background 0.15s;
}
.info-dl .v input::placeholder { color: var(--color-text-muted); font-weight: 400; }
.info-dl .v input:focus,
.info-dl .v select:focus { border-bottom: 1px dashed #dc2626; background: var(--color-bg); }
.info-dl .v .mister-checkboxes {
  display: flex;
  flex-direction: column;
  gap: 6px;
  max-height: 132px;
  overflow-y: auto;
  border: 1px solid var(--color-border);
  border-radius: 6px;
  background: var(--color-surface);
  padding: 8px;
}
.info-dl .v .mister-option {
  display: flex;
  align-items: center;
  gap: 8px;
  font-weight: 500;
  cursor: pointer;
  user-select: none;
}
.info-dl .v .mister-option input[type="checkbox"] {
  width: 16px;
  height: 16px;
  margin: 0;
  accent-color: #dc2626;
  cursor: pointer;
}
.info-dl .v .mister-empty {
  color: var(--color-text-muted);
}
.info-dl .v.mister-v {
  flex-direction: column;
  align-items: stretch;
  gap: 8px;
}
.mister-manuale-box {
  display: flex;
  align-items: center;
  gap: 6px;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 6px;
  padding: 4px 8px;
  box-sizing: border-box;
}
.mister-manuale-tag {
  font-size: 0.72rem;
  font-weight: 700;
  color: #fbbf24;
  white-space: nowrap;
}
.mister-manuale-input {
  flex: 1;
  min-width: 0;
  max-width: 100% !important;
  border: none !important;
  border-bottom: 1px dashed transparent !important;
  background: transparent !important;
  color: var(--color-text) !important;
  /* Senza !important: su mobile (<=768px) la regola globale `input { font-size: 16px !important }`
     deve vincere, perche' iOS Safari zooma la pagina al focus di qualunque campo sotto i 16px
     (misurato: qui era 12.3px e Convocazioni era l'unica pagina del giro con un campo piccolo).
     Il resto degli override resta important per battere lo stile di base degli input. */
  font-size: 0.82rem;
  font-weight: 500 !important;
  text-align: left !important;
  padding: 2px 4px !important;
}
.mister-manuale-input:focus {
  outline: none;
  border-bottom: 1px dashed #dc2626 !important;
}

.note-card { margin-top: 0; }
.note-box { padding: 14px 18px; }
.note-box label {
  display: block;
  font-size: 0.76rem;
  font-weight: 700;
  color: var(--color-text-muted);
  margin-bottom: 7px;
}
.note-box textarea {
  width: 100%;
  box-sizing: border-box;
  border: 1px solid var(--color-border);
  border-radius: 10px;
  background: var(--color-bg);
  color: var(--color-text);
  padding: 10px 12px;
  font-family: inherit;
  font-size: 0.82rem;
  line-height: 1.45;
  resize: vertical;
  outline: none;
  transition: border-color 0.15s;
}
.note-box textarea:focus { border-color: #dc2626; }
.note-actions { display: flex; justify-content: flex-end; gap: 8px; margin-top: 10px; }

/* ---- EMPTY STATE ---- */
.empty-state {
  flex: 1;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 0.75rem;
  color: var(--color-text-muted);
}
.empty-icon { font-size: 3rem; opacity: 0.3; }
.empty-title { font-size: 1.25rem; font-weight: 700; color: var(--color-text-secondary); }
.empty-sub { font-size: 0.85rem; margin-bottom: 0.5rem; }

/* ---- PLAYER PICKER MODAL ---- */
.picker-overlay {
  position: fixed;
  inset: 0;
  background: rgba(22, 24, 29, 0.45);
  z-index: 300;
  display: flex;
  align-items: center;
  justify-content: center;
  animation: fadeIn 0.15s ease-out;
  backdrop-filter: blur(6px);
}
.picker-modal {
  width: 92vw;
  max-width: 500px;
  max-height: 85vh;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 16px;
  display: flex;
  flex-direction: column;
  animation: scaleIn 0.2s ease-out;
  overflow: hidden;
  box-shadow: 0 24px 48px rgba(22, 24, 29, 0.25);
}
.picker-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 1rem 1.25rem;
  border-bottom: 1px solid var(--color-border-light);
  background: var(--color-surface);
}
.picker-title { display: flex; align-items: center; gap: 0.5rem; }
/* L'etichetta della lista bloccata nel picker: verde come nel modal di Tornei, stessa regola */
.picker-lista-note {
  margin: 0.5rem 1rem 0;
  font-size: 0.72rem; color: var(--color-success); background: var(--color-success-soft);
  border-left: 2px solid var(--color-success); padding: 0.375rem 0.5rem;
  border-radius: 6px;
}
.picker-pos {
  background: #dc2626;
  color: #fff;
  font-size: 0.7rem;
  font-weight: 800;
  width: 24px;
  height: 24px;
  border-radius: 6px;
  display: flex;
  align-items: center;
  justify-content: center;
}
.picker-title span:last-child { font-size: 0.85rem; font-weight: 700; color: var(--color-text); }
.picker-close {
  width: 28px;
  height: 28px;
  display: flex;
  align-items: center;
  justify-content: center;
  border: none;
  background: var(--color-bg);
  border-radius: 6px;
  color: var(--color-text-muted);
  cursor: pointer;
  transition: all 0.15s;
}
.picker-close:hover { background: var(--color-border-light); color: var(--color-text); }
.picker-close svg { width: 14px; height: 14px; }
.picker-search {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.75rem 1.25rem;
  border-bottom: 1px solid var(--color-border-light);
}
.picker-search svg { width: 16px; height: 16px; color: var(--color-text-muted); flex-shrink: 0; }
.picker-search input {
  flex: 1;
  border: none;
  background: none;
  color: var(--color-text);
  font-size: 0.85rem;
  outline: none;
  font-family: inherit;
}
.picker-search input::placeholder { color: var(--color-text-muted); }
.picker-clear-btn {
  background: transparent;
  border: none;
  color: var(--color-text-muted);
  font-size: 1.15rem;
  line-height: 1;
  cursor: pointer;
  padding: 0 4px;
}
.picker-clear-btn:hover { color: var(--color-text); }

.picker-group-pills {
  display: flex;
  align-items: center;
  gap: 6px;
  padding: 8px 12px;
  border-bottom: 1px solid var(--color-border-light);
  background: var(--color-surface);
  overflow-x: auto;
  white-space: nowrap;
  -webkit-overflow-scrolling: touch;
}
.picker-group-pills::-webkit-scrollbar {
  height: 3px;
}
.picker-group-pills::-webkit-scrollbar-thumb {
  background: var(--color-border);
  border-radius: 3px;
}
.pill-btn {
  border: 1px solid var(--color-border);
  background: var(--color-bg);
  color: var(--color-text-secondary);
  padding: 3px 10px;
  border-radius: 999px;
  font-size: 0.72rem;
  font-weight: 600;
  cursor: pointer;
  transition: all 0.15s ease;
  flex-shrink: 0;
}
.pill-btn:hover {
  border-color: #dc2626;
  color: #dc2626;
}
.pill-btn.active {
  background: #dc2626;
  border-color: #dc2626;
  color: #ffffff;
}

.picker-list { flex: 1; overflow-y: auto; padding: 0.5rem; }
.picker-empty { text-align: center; padding: 2rem 1rem; color: var(--color-text-muted); font-size: 0.8rem; }
.picker-item {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  padding: 0.6rem 0.75rem;
  border-radius: 8px;
  cursor: pointer;
  transition: all 0.12s;
}
.picker-item:hover { background: var(--color-bg); }
.picker-item.selected { background: rgba(220, 38, 38, 0.08); }
.picker-avatar {
  width: 32px;
  height: 32px;
  border-radius: 8px;
  background: var(--color-bg);
  color: var(--color-text-secondary);
  font-size: 0.65rem;
  font-weight: 700;
  display: flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
  letter-spacing: 0.02em;
}
.picker-item.selected .picker-avatar { background: #dc2626; color: #fff; }
.picker-info { flex: 1; display: flex; flex-direction: column; min-width: 0; }
.picker-name-row {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 4px 6px;
  min-width: 0;
}
.picker-name { font-size: 0.84rem; font-weight: 700; color: var(--color-text); }
.picker-warning {
  flex-shrink: 0;
  padding: 0.05rem 0.3rem;
  border-radius: 999px;
  background: rgba(245, 158, 11, 0.12);
  border: 1px solid rgba(245, 158, 11, 0.25);
  color: #b45309;
  font-size: 0.58rem;
  font-weight: 700;
  letter-spacing: 0.02em;
  white-space: nowrap;
}
.picker-warning.picker-convocato {
  background: rgba(59, 130, 246, 0.1);
  border-color: rgba(59, 130, 246, 0.25);
  color: #1d4ed8;
}
.picker-surname { font-size: 0.7rem; color: var(--color-text-muted); }
.picker-check { color: #dc2626; flex-shrink: 0; }
.picker-check svg { width: 16px; height: 16px; }

/* ---- ANIMATIONS ---- */
@keyframes slideInLeft {
  from { transform: translateX(-100%); }
  to { transform: translateX(0); }
}
@keyframes fadeIn {
  from { opacity: 0; }
  to { opacity: 1; }
}
@keyframes scaleIn {
  from { opacity: 0; transform: scale(0.96); }
  to { opacity: 1; transform: scale(1); }
}

/* ---- SCOUTING MODAL ---- */
.scout-overlay {
  position: fixed;
  inset: 0;
  z-index: 1000;
  background: rgba(15, 23, 42, 0.45);
  backdrop-filter: blur(4px);
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 1rem;
  animation: fadeIn 0.18s ease-out;
}
.scout-modal {
  width: 100%;
  max-width: 640px;
  max-height: calc(100vh - 2rem);
  overflow-y: auto;
  background: var(--color-bg, #f8fafc);
  border: 1px solid var(--color-border, #e2e8f0);
  border-radius: 16px;
  box-shadow: 0 24px 64px rgba(0, 0, 0, 0.22);
  animation: scaleIn 0.2s ease-out;
}
.scout-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 1rem 1.25rem;
  border-bottom: 1px solid var(--color-border, #e2e8f0);
}
.scout-header h3 {
  margin: 0;
  font-size: 1.05rem;
  font-weight: 800;
  color: var(--color-text, #0f172a);
}
.scout-close {
  border: 0;
  background: transparent;
  font-size: 1.5rem;
  line-height: 1;
  color: var(--color-text-muted, #64748b);
  cursor: pointer;
}
.scout-form {
  padding: 1.25rem;
  display: flex;
  flex-direction: column;
  gap: 0.85rem;
}
.scout-row {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.85rem;
}
.scout-field {
  display: flex;
  flex-direction: column;
  gap: 0.35rem;
}
.scout-field label {
  font-size: 0.72rem;
  font-weight: 700;
  color: var(--color-text-muted, #64748b);
  text-transform: uppercase;
  letter-spacing: 0.03em;
}
.scout-field input,
.scout-field textarea {
  width: 100%;
  border: 1px solid var(--color-border, #e2e8f0);
  border-radius: 10px;
  background: var(--color-surface, #ffffff);
  color: var(--color-text, #0f172a);
  font-family: inherit;
  font-size: 0.9rem;
  padding: 0.55rem 0.75rem;
  outline: none;
}
.scout-field input:focus,
.scout-field textarea:focus {
  border-color: #dc2626;
  box-shadow: 0 0 0 3px rgba(220, 38, 38, 0.1);
}
.scout-players {
  border: 1px solid var(--color-border, #e2e8f0);
  border-radius: 12px;
  padding: 0.85rem;
  display: flex;
  flex-direction: column;
  gap: 0.65rem;
}
.scout-players-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  font-size: 0.82rem;
  font-weight: 700;
  color: var(--color-text, #0f172a);
}
.scout-player-row {
  display: grid;
  grid-template-columns: 1.1fr 1.1fr 0.8fr 0.45fr auto;
  gap: 0.5rem;
  align-items: center;
}
.scout-player-row input {
  border: 1px solid var(--color-border, #e2e8f0);
  border-radius: 8px;
  background: var(--color-surface, #ffffff);
  color: var(--color-text, #0f172a);
  font-size: 0.85rem;
  padding: 0.45rem 0.6rem;
  outline: none;
  width: 100%;
  min-width: 0;
}
.scout-player-row input:focus {
  border-color: #dc2626;
}
.scout-remove {
  border: 0;
  background: rgba(220, 38, 38, 0.08);
  color: #dc2626;
  width: 28px;
  height: 28px;
  border-radius: 8px;
  font-size: 1.1rem;
  line-height: 1;
  cursor: pointer;
}
.scout-empty {
  margin: 0;
  font-size: 0.82rem;
  color: var(--color-text-muted, #64748b);
  text-align: center;
  padding: 0.5rem 0;
}
.scout-actions {
  display: flex;
  justify-content: flex-end;
  gap: 0.6rem;
}
.btn-sm {
  padding: 0.4rem 0.7rem;
  font-size: 0.8rem;
}

/* ---- GIOCATORI NON CONVOCATI BOX ---- */
.non-conv-card {
  margin-top: 18px;
}
.non-conv-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 12px;
  padding: 12px 18px;
  border-bottom: 1px solid var(--color-border-light);
  background: var(--color-surface);
}
.non-conv-title-group {
  display: flex;
  align-items: center;
  gap: 10px;
}
.non-conv-title {
  display: flex;
  align-items: center;
  gap: 8px;
  font-size: 0.95rem;
  font-weight: 800;
  color: var(--color-text);
  letter-spacing: -0.01em;
}
.non-conv-icon {
  width: 18px;
  height: 18px;
  color: #64748b;
}
.non-conv-count-badge {
  font-family: var(--font-mono, monospace);
  font-size: 0.72rem;
  font-weight: 700;
  background: rgba(100, 116, 139, 0.12);
  color: var(--color-text-secondary);
  border-radius: 999px;
  padding: 3px 10px;
  white-space: nowrap;
}
.non-conv-controls {
  display: flex;
  align-items: center;
  gap: 10px;
  flex-wrap: wrap;
}
.non-conv-mode-toggle {
  display: flex;
  background: var(--color-bg);
  border-radius: 8px;
  padding: 3px;
  gap: 3px;
  border: 1px solid var(--color-border-light);
}
.mode-btn {
  border: none;
  background: transparent;
  color: var(--color-text-muted);
  font-size: 0.72rem;
  font-weight: 700;
  padding: 4px 10px;
  border-radius: 6px;
  cursor: pointer;
  transition: all 0.15s ease;
  white-space: nowrap;
}
.mode-btn:hover {
  color: var(--color-text);
}
.mode-btn.active {
  background: var(--color-surface);
  color: var(--color-text);
  box-shadow: 0 1px 3px rgba(0, 0, 0, 0.08);
}
.non-conv-search {
  display: flex;
  align-items: center;
  gap: 6px;
  background: var(--color-bg);
  border: 1px solid var(--color-border);
  border-radius: 8px;
  padding: 4px 10px;
}
.non-conv-search svg {
  width: 14px;
  height: 14px;
  color: var(--color-text-muted);
  flex-shrink: 0;
}
.non-conv-search input {
  border: none;
  background: transparent;
  outline: none;
  font-size: 0.78rem;
  color: var(--color-text);
  font-family: inherit;
  width: 140px;
  transition: width 0.2s ease;
}
.non-conv-search input:focus {
  width: 180px;
}
.non-conv-search input::placeholder {
  color: var(--color-text-muted);
}
.non-conv-clear-btn {
  background: transparent;
  border: none;
  color: var(--color-text-muted);
  font-size: 1rem;
  line-height: 1;
  cursor: pointer;
  padding: 0 2px;
}
.non-conv-clear-btn:hover {
  color: var(--color-text);
}
.non-conv-groups {
  display: flex;
  align-items: center;
  gap: 6px;
  padding: 8px 18px;
  border-bottom: 1px solid var(--color-border-light);
  background: var(--color-surface);
  overflow-x: auto;
  white-space: nowrap;
  -webkit-overflow-scrolling: touch;
}
.non-conv-groups::-webkit-scrollbar {
  height: 3px;
}
.non-conv-groups::-webkit-scrollbar-thumb {
  background: var(--color-border);
  border-radius: 3px;
}
.non-conv-body {
  padding: 14px 18px;
}
.non-conv-empty {
  text-align: center;
  padding: 2.5rem 1rem;
  color: var(--color-text-muted);
  font-size: 0.85rem;
  font-weight: 500;
}
.non-conv-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(320px, 1fr));
  gap: 10px;
}
.non-conv-item {
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 10px 14px;
  border-radius: 10px;
  background: var(--color-bg);
  border: 1px solid var(--color-border-light);
  transition: transform 0.15s ease, border-color 0.15s ease, box-shadow 0.15s ease;
}
.non-conv-item:hover {
  border-color: var(--color-border);
  box-shadow: 0 2px 6px rgba(0, 0, 0, 0.04);
}
.non-conv-avatar {
  width: 36px;
  height: 36px;
  border-radius: 8px;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  color: var(--color-text-secondary);
  font-size: 0.72rem;
  font-weight: 700;
  display: flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
  letter-spacing: 0.02em;
}
.non-conv-info {
  flex: 1;
  min-width: 0;
  display: flex;
  flex-direction: column;
  gap: 4px;
}
.non-conv-name-row {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 4px 6px;
}
.non-conv-name {
  font-size: 0.86rem;
  font-weight: 700;
  color: var(--color-text);
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.non-conv-badges-row {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 4px 6px;
}
.slot-badge.status-disponibile {
  background: rgba(16, 185, 129, 0.1);
  border: 1px solid rgba(16, 185, 129, 0.25);
  color: #047857;
}
.slot-badge.status-danger {
  background: rgba(239, 68, 68, 0.12);
  border: 1px solid rgba(239, 68, 68, 0.28);
  color: #b91c1c;
}
.slot-badge.status-cert {
  background: rgba(220, 38, 38, 0.12);
  border: 1px solid rgba(220, 38, 38, 0.3);
  color: #dc2626;
}
.slot-badge.status-esclusione {
  background: rgba(139, 92, 246, 0.12);
  border: 1px solid rgba(139, 92, 246, 0.28);
  color: #6d28d9;
}
.slot-badge.status-warning {
  background: rgba(245, 158, 11, 0.12);
  border: 1px solid rgba(245, 158, 11, 0.28);
  color: #b45309;
}
.slot-badge.status-convocato {
  background: rgba(59, 130, 246, 0.1);
  border: 1px solid rgba(59, 130, 246, 0.25);
  color: #1d4ed8;
}
.btn-convoca-quick {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  padding: 6px 12px;
  border-radius: 8px;
  border: 1px solid rgba(220, 38, 38, 0.3);
  background: rgba(220, 38, 38, 0.08);
  color: #dc2626;
  font-size: 0.74rem;
  font-weight: 700;
  cursor: pointer;
  white-space: nowrap;
  flex-shrink: 0;
  transition: all 0.15s ease;
}
.btn-convoca-quick svg {
  width: 13px;
  height: 13px;
}
.btn-convoca-quick:hover {
  background: #dc2626;
  border-color: #dc2626;
  color: #ffffff;
}

/* ---- RESPONSIVE ---- */
@media (max-width: 1024px) {
  .conv-grid { grid-template-columns: 1fr; }
}
@media (max-width: 768px) {
  .conv-body { flex-direction: column; }
  .editor { padding: 0.85rem; }
  .editor-topbar { flex-direction: column; align-items: stretch; gap: 0.75rem; }
  .date-pickers { flex-wrap: wrap; }
  .editor-actions { margin-left: 0; justify-content: flex-end; }
  .esclusioni-grid { grid-template-columns: 1fr; }
  .header-center { flex-direction: column; gap: 0; }
  .header-label { font-size: 0.5rem; }
  .header-category { font-size: 0.85rem; }
  .roster li { padding: 8px 10px; gap: 8px; }
  .pname { font-size: 0.8rem; }
  .slot-x { opacity: 1; }
  .picker-modal { width: 95vw; max-width: 440px; }
  .info-dl li { padding: 8px 12px; }
  .non-conv-header { flex-direction: column; align-items: stretch; gap: 10px; }
  .non-conv-controls { flex-direction: column; align-items: stretch; }
  .non-conv-mode-toggle { width: 100%; }
  .mode-btn { flex: 1; text-align: center; }
  .non-conv-search { width: 100%; }
  .non-conv-search input { width: 100% !important; }
  .non-conv-grid { grid-template-columns: 1fr; }
  .non-conv-groups { padding: 8px 12px; }
  .non-conv-body { padding: 12px; }
  .scout-row { grid-template-columns: 1fr; }
  .scout-player-row { grid-template-columns: 1fr 1fr; }
  .scout-actions { flex-direction: column; }
  .scout-actions .btn { width: 100%; }
}
</style>

