<template>
  <div class="reportistica-page">
    <div class="bg-glow bg-glow-1"></div>
    <div class="bg-glow bg-glow-2"></div>

    <header class="page-header">
      <div class="header-top">
        <div class="header-nav-btns">
          <button class="btn-back-pill" @click="goBack">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
              <line x1="19" y1="12" x2="5" y2="12"/>
              <polyline points="12 19 5 12 12 5"/>
            </svg>
            {{ activeReport ? 'Torna ai report' : 'Indietro' }}
          </button>
          <button class="btn-back-pill" @click="router.push('/')">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
              <path d="M3 9l9-7 9 7v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>
              <polyline points="9 22 9 12 15 12 15 22"/>
            </svg>
            Home
          </button>
        </div>
      </div>
      <div class="header-main">
        <h1 class="category-name">
          <span class="name-gradient">{{ categoriaAttiva?.nome }}</span>
        </h1>
        <p class="header-subtitle">{{ activeReport ? reportMeta[activeReport].title : 'Reportistica' }}</p>
      </div>
    </header>

    <!-- Landing: report cards -->
    <div v-if="!activeReport" class="report-landing">
      <div class="report-grid">
        <div
          v-for="report in availableReports"
          :key="report.key"
          class="report-card"
          :class="report.cardClass"
          @click="activeReport = report.key"
        >
          <div class="report-icon-wrap">
            <svg v-if="report.key === 'mensile'" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" width="28" height="28">
              <rect x="3" y="4" width="18" height="18" rx="2" ry="2"/>
              <line x1="16" y1="2" x2="16" y2="6"/>
              <line x1="8" y1="2" x2="8" y2="6"/>
              <line x1="3" y1="10" x2="21" y2="10"/>
            </svg>
            <svg v-if="report.key === 'annuale'" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" width="28" height="28">
              <line x1="18" y1="20" x2="18" y2="10"/>
              <line x1="12" y1="20" x2="12" y2="4"/>
              <line x1="6" y1="20" x2="6" y2="14"/>
            </svg>
            <svg v-if="report.key === 'doppie'" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" width="28" height="28">
              <path d="M8 7V3m8 4V3"/>
              <path d="M4 21l16-16"/>
              <path d="M4 11l3-3"/>
              <path d="M20 7l-3-3"/>
            </svg>
            <svg v-if="report.key === 'individuale'" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" width="28" height="28">
              <path d="M20 21v-2a4 4 0 00-4-4H8a4 4 0 00-4 4v2"/>
              <circle cx="12" cy="7" r="4"/>
            </svg>
          </div>
          <div class="report-label">{{ report.title }}</div>
          <div class="report-desc">{{ report.desc }}</div>
          <div class="report-arrow">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="20" height="20">
              <path d="M5 12h14M12 5l7 7-7 7"/>
            </svg>
          </div>
        </div>
      </div>
    </div>

    <!-- Print-only header -->
    <div v-if="activeReport" class="print-header-only">
      <div class="print-societa-row">
        <img v-if="societaAttiva?.logo" :src="getUploadUrl(societaAttiva.logo)" alt="Logo" class="print-logo" />
        <div class="print-societa-info">
          <div class="print-societa-name">{{ societaAttiva?.nome || '' }}</div>
          <div class="print-report-type">{{ reportMeta[activeReport].title }}</div>
        </div>
      </div>
      <div class="print-category-badge">{{ categoriaAttiva?.nome }}</div>
    </div>

    <!-- Print-only stats summary -->
    <div v-if="activeReport === 'mensile'" class="print-stats-only">
      <div class="print-stat-item">
        <span class="print-stat-label">Giocatori</span>
        <span class="print-stat-value">{{ assenzeMensili.length }}</span>
      </div>
      <div class="print-stat-item">
        <span class="print-stat-label">Periodo</span>
        <span class="print-stat-value">{{ mesi[meseSelezionato - 1] }} {{ annoSelezionato }}</span>
      </div>
      <div class="print-stat-item">
        <span class="print-stat-label">Max assenze</span>
        <span class="print-stat-value" :class="{ 'print-stat-high': assenzeMensili[0]?.assenze > 3 }">{{ assenzeMensili[0]?.assenze || 0 }}</span>
      </div>
    </div>

    <div v-if="activeReport === 'annuale'" class="print-stats-only">
      <div class="print-stat-item">
        <span class="print-stat-label">Giocatori</span>
        <span class="print-stat-value">{{ assenzePerGiocatore.length }}</span>
      </div>
      <div class="print-stat-item">
        <span class="print-stat-label">Periodo</span>
        <span class="print-stat-value">{{ formatData(dataInizio) }} — {{ formatData(dataFine) }}</span>
      </div>
      <div class="print-stat-item">
        <span class="print-stat-label">Max assenze</span>
        <span class="print-stat-value" :class="{ 'print-stat-high': assenzePerGiocatore[0]?.assenze > 5 }">{{ assenzePerGiocatore[0]?.assenze || 0 }}</span>
      </div>
    </div>

    <div v-if="activeReport === 'doppie'" class="print-stats-only">
      <div class="print-stat-item">
        <span class="print-stat-label">Giocatori Coinvolti</span>
        <span class="print-stat-value">{{ doppieRiepilogoGiocatori.length }}</span>
      </div>
      <div class="print-stat-item">
        <span class="print-stat-label">Casi Rilevati</span>
        <span class="print-stat-value">{{ convocatiPerGiornata.length }}</span>
      </div>
      <div class="print-stat-item">
        <span class="print-stat-label">Tipo</span>
        <span class="print-stat-value">Stagionale Convocazioni Multiple</span>
      </div>
    </div>

    <!-- Report: Mensile -->
    <div v-if="activeReport === 'mensile'" class="report-view">
      <div class="report-toolbar">
        <div class="month-nav-pill">
          <button class="btn-nav-mese" @click="mesePrecedente">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="18" height="18">
              <polyline points="15 18 9 12 15 6"/>
            </svg>
          </button>
          <span class="current-month">{{ mesi[meseSelezionato - 1] }} {{ annoSelezionato }}</span>
          <button class="btn-nav-mese" @click="meseSuccessivo">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="18" height="18">
              <polyline points="9 18 15 12 9 6"/>
            </svg>
          </button>
        </div>
        <div class="report-actions">
          <button class="btn-action" @click="esportaPdfReport" title="Esporta PDF">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
              <path d="M14 2H6a2 2 0 00-2 2v16a2 2 0 002 2h12a2 2 0 002-2V8z"/>
              <polyline points="14 2 14 8 20 8"/>
              <line x1="12" y1="18" x2="12" y2="12"/>
              <polyline points="9 15 12 18 15 15"/>
            </svg>
            Esporta PDF
          </button>
          <button class="btn-action" @click="downloadCSV" title="Scarica CSV">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
              <path d="M21 15v4a2 2 0 01-2 2H5a2 2 0 01-2-2v-4"/>
              <polyline points="7 10 12 15 17 10"/>
              <line x1="12" y1="15" x2="12" y2="3"/>
            </svg>
            CSV
          </button>
        </div>
      </div>
      <div class="table-glass">
        <table class="report-table">
          <thead>
            <tr>
              <th>#</th>
              <th>Cognome</th>
              <th>Nome</th>
              <th>Assenze</th>
              <th>%</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="(g, idx) in assenzeMensili" :key="g.id">
              <td class="cell-num">{{ idx + 1 }}</td>
              <td>{{ g.cognome }}</td>
              <td>{{ g.nome }}</td>
              <td class="cell-danger">{{ g.assenze }}</td>
              <td class="cell-pct">{{ g.percentuale }}%</td>
            </tr>
            <tr v-if="assenzeMensili.length === 0">
              <td colspan="5" class="no-data">Nessun dato per questo mese</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>

    <!-- Report: Annuale -->
    <div v-if="activeReport === 'annuale'" class="report-view">
      <div class="report-toolbar">
        <div class="report-period-label">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
            <rect x="3" y="4" width="18" height="18" rx="2" ry="2"/>
            <line x1="16" y1="2" x2="16" y2="6"/>
            <line x1="8" y1="2" x2="8" y2="6"/>
            <line x1="3" y1="10" x2="21" y2="10"/>
          </svg>
          {{ formatData(dataInizio) }} — {{ formatData(dataFine) }}
        </div>
        <div class="report-actions">
          <button class="btn-action" @click="esportaPdfReport" title="Esporta PDF">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
              <path d="M14 2H6a2 2 0 00-2 2v16a2 2 0 002 2h12a2 2 0 002-2V8z"/>
              <polyline points="14 2 14 8 20 8"/>
              <line x1="12" y1="18" x2="12" y2="12"/>
              <polyline points="9 15 12 18 15 15"/>
            </svg>
            Esporta PDF
          </button>
          <button class="btn-action" @click="downloadCSV" title="Scarica CSV">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
              <path d="M21 15v4a2 2 0 01-2 2H5a2 2 0 01-2-2v-4"/>
              <polyline points="7 10 12 15 17 10"/>
              <line x1="12" y1="15" x2="12" y2="3"/>
            </svg>
            CSV
          </button>
        </div>
      </div>
      <div class="table-glass">
        <table class="report-table">
          <thead>
            <tr>
              <th>#</th>
              <th>Cognome</th>
              <th>Nome</th>
              <th>Assenze</th>
              <th>%</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="(g, idx) in assenzePerGiocatore" :key="g.id">
              <td class="cell-num">{{ idx + 1 }}</td>
              <td>{{ g.cognome }}</td>
              <td>{{ g.nome }}</td>
              <td class="cell-danger">{{ g.assenze }}</td>
              <td class="cell-pct">{{ g.percentuale }}%</td>
            </tr>
            <tr v-if="assenzePerGiocatore.length === 0">
              <td colspan="5" class="no-data">Nessun dato disponibile</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>

    <!-- Report: Individuale -->
    <div v-if="activeReport === 'individuale'" class="report-view report-indiv-view">
      <!-- Player selector -->
      <div class="player-selector">
        <label class="selector-label">Seleziona Giocatore</label>
        <select v-model="indivSelectedPlayerId" class="selector-dropdown" @change="indivOnPlayerChange">
          <option value="">-- Scegli giocatore --</option>
          <option v-for="p in indivGiocatori" :key="p.id" :value="p.id">{{ p.cognome }} {{ p.nome }}</option>
        </select>
      </div>

      <div v-if="!indivSelectedPlayerId" class="empty-hint">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" width="48" height="48">
          <circle cx="12" cy="7" r="4"/><path d="M5.5 21c0-4.5 3-6.5 6.5-6.5s6.5 2 6.5 6.5"/>
        </svg>
        <p>Seleziona un giocatore per visualizzare il report</p>
      </div>

      <div v-else class="report-indiv-content">
        <!-- Player header -->
        <div class="indiv-player-header">
          <div class="indiv-player-avatar">{{ indivSelectedPlayer?.cognome?.charAt(0) || '?' }}</div>
          <div class="indiv-player-info">
            <h2 class="indiv-player-name">{{ indivSelectedPlayer?.cognome }} {{ indivSelectedPlayer?.nome }}</h2>
            <p class="indiv-player-meta">{{ indivSelectedPlayer?.matricola ? 'Matricola: ' + indivSelectedPlayer.matricola : '' }}</p>
          </div>
          <div class="report-actions">
            <button class="btn-action" @click="esportaPdfReport" title="Esporta PDF">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
                <path d="M14 2H6a2 2 0 00-2 2v16a2 2 0 002 2h12a2 2 0 002-2V8z"/>
                <polyline points="14 2 14 8 20 8"/>
                <line x1="12" y1="18" x2="12" y2="12"/>
                <polyline points="9 15 12 18 15 15"/>
              </svg>
              Esporta PDF
            </button>
          </div>
        </div>

        <!-- Seasonal summary cards -->
        <div class="indiv-summary-cards">
          <div class="indiv-summary-card card-presenze">
            <div class="indiv-card-icon">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="24" height="24">
                <polyline points="20 6 9 17 4 12"/>
              </svg>
            </div>
            <div class="indiv-card-value">{{ indivStats.presenze }}</div>
            <div class="indiv-card-label">Presenze</div>
          </div>
          <div class="indiv-summary-card card-assenze">
            <div class="indiv-card-icon">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="24" height="24">
                <line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/>
              </svg>
            </div>
            <div class="indiv-card-value">{{ indivStats.assenze }}</div>
            <div class="indiv-card-label">Assenze</div>
          </div>
          <div class="indiv-summary-card card-doppie">
            <div class="indiv-card-icon">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="24" height="24">
                <path d="M8 7V3m8 4V3"/><path d="M4 21l16-16"/>
              </svg>
            </div>
            <div class="indiv-card-value">{{ indivStats.doppie }}</div>
            <div class="indiv-card-label">Doppie</div>
          </div>
          <div class="indiv-summary-card card-weekend">
            <div class="indiv-card-icon">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="24" height="24">
                <circle cx="12" cy="12" r="10"/><path d="M12 2a15.3 15.3 0 014 10 15.3 15.3 0 01-4 10 15.3 15.3 0 01-4-10 15.3 15.3 0 014-10z"/>
              </svg>
            </div>
            <div class="indiv-card-value">{{ indivStats.weekendMancati }}</div>
            <div class="indiv-card-label">Weekend Mancati</div>
          </div>
        </div>

        <!-- Monthly breakdown -->
        <div class="indiv-section-block">
          <h3 class="indiv-section-title">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="20" height="20">
              <rect x="3" y="4" width="18" height="18" rx="2" ry="2"/><line x1="16" y1="2" x2="16" y2="6"/><line x1="8" y1="2" x2="8" y2="6"/><line x1="3" y1="10" x2="21" y2="10"/>
            </svg>
            Dettaglio Mensile
          </h3>
          <div class="table-glass">
            <table class="report-table">
              <thead>
                <tr>
                  <th>Mese</th>
                  <th>Allenamenti</th>
                  <th>Presenze</th>
                  <th>Assenze</th>
                  <th>% Presenza</th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="m in indivMonthlyData" :key="m.mese">
                  <td>{{ m.mese }}</td>
                  <td>{{ m.totali }}</td>
                  <td class="cell-ok">{{ m.presenze }}</td>
                  <td class="cell-danger">{{ m.assenze }}</td>
                  <td class="cell-pct">{{ m.percentuale }}%</td>
                </tr>
                <tr v-if="indivMonthlyData.length === 0">
                  <td colspan="5" class="no-data">Nessun dato disponibile</td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>

        <!-- Doppie -->
        <div class="indiv-section-block">
          <h3 class="indiv-section-title">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="20" height="20">
              <path d="M8 7V3m8 4V3"/><path d="M4 21l16-16"/>
            </svg>
            Doppie Convocazioni
          </h3>
          <div class="table-glass">
            <table class="report-table">
              <thead>
                <tr>
                  <th>Data</th>
                  <th>Gare</th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="d in indivPlayerDoppie" :key="d.key">
                  <td>{{ d.data }}</td>
                  <td class="cell-warning">{{ d.numGare }}</td>
                </tr>
                <tr v-if="indivPlayerDoppie.length === 0">
                  <td colspan="2" class="no-data">Nessuna doppia convocazione</td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>

        <!-- Weekend absences -->
        <div class="indiv-section-block">
          <h3 class="indiv-section-title">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="20" height="20">
              <circle cx="12" cy="12" r="10"/><path d="M12 2a15.3 15.3 0 014 10 15.3 15.3 0 01-4 10 15.3 15.3 0 01-4-10 15.3 15.3 0 014-10z"/>
            </svg>
            Partite Weekend
          </h3>
          <div class="table-glass">
            <table class="report-table">
              <thead>
                <tr>
                  <th>Data</th>
                  <th>Partita</th>
                  <th>Stato</th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="w in indivPlayerWeekend" :key="w.key">
                  <td>{{ w.data }}</td>
                  <td>{{ w.gara }}</td>
                  <td :class="w.statoClass || (w.convocato ? 'cell-ok' : 'cell-danger')">
                    {{ w.statoLabel || (w.convocato ? (w.non_presente ? 'Convocato (non presente)' : 'Convocato') : 'Non convocato') }}
                  </td>
                </tr>
                <tr v-if="indivPlayerWeekend.length === 0">
                  <td colspan="3" class="no-data">Nessuna partita weekend registrata</td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      </div>
    </div>

    <!-- Report: Doppie -->
    <div v-if="activeReport === 'doppie'" class="report-view">
      <div class="report-toolbar">
        <div class="report-period-label">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
            <path d="M8 7V3m8 4V3"/>
            <path d="M4 21l16-16"/>
            <path d="M4 11l3-3"/>
            <path d="M20 7l-3-3"/>
          </svg>
          Convocazioni multiple (gare multiple nello stesso weekend o turno)
        </div>
        <div class="report-actions">
          <button class="btn-action" @click="esportaPdfReport" title="Esporta PDF Completo">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
              <path d="M14 2H6a2 2 0 00-2 2v16a2 2 0 002 2h12a2 2 0 002-2V8z"/>
              <polyline points="14 2 14 8 20 8"/>
              <line x1="12" y1="18" x2="12" y2="12"/>
              <polyline points="9 15 12 18 15 15"/>
            </svg>
            Esporta PDF Completo
          </button>
          <button class="btn-action" @click="downloadCSV" title="Scarica CSV Completo">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
              <path d="M21 15v4a2 2 0 01-2 2H5a2 2 0 01-2-2v-4"/>
              <polyline points="7 10 12 15 17 10"/>
              <line x1="12" y1="15" x2="12" y2="3"/>
            </svg>
            CSV Completo
          </button>
        </div>
      </div>

      <!-- Riepilogo Giocatori -->
      <div class="doppie-section">
        <div class="doppie-section-header">
          <h3 class="doppie-section-title">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="18" height="18">
              <path d="M17 21v-2a4 4 0 00-4-4H5a4 4 0 00-4 4v2"/>
              <circle cx="9" cy="7" r="4"/>
              <path d="M23 21v-2a4 4 0 00-3-3.87"/>
              <path d="M16 3.13a4 4 0 010 7.75"/>
            </svg>
            Riepilogo Stagionale Giocatori
          </h3>
          <div class="report-actions">
            <button class="btn-action" @click="esportaPdfRiepilogoDoppie" title="Esporta PDF Riepilogo">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
                <path d="M14 2H6a2 2 0 00-2 2v16a2 2 0 002 2h12a2 2 0 002-2V8z"/>
                <polyline points="14 2 14 8 20 8"/>
                <line x1="12" y1="18" x2="12" y2="12"/>
                <polyline points="9 15 12 18 15 15"/>
              </svg>
              Esporta PDF
            </button>
            <button class="btn-action" @click="downloadCsvRiepilogoDoppie" title="Scarica CSV Riepilogo">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
                <path d="M21 15v4a2 2 0 01-2 2H5a2 2 0 01-2-2v-4"/>
                <polyline points="7 10 12 15 17 10"/>
                <line x1="12" y1="15" x2="12" y2="3"/>
              </svg>
              CSV
            </button>
          </div>
        </div>
        <div class="table-glass">
          <table class="report-table">
            <thead>
              <tr>
                <th>#</th>
                <th>Cognome</th>
                <th>Nome</th>
                <th>Totale Doppie</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="(p, idx) in doppieRiepilogoGiocatori" :key="p.id">
                <td class="cell-num">{{ idx + 1 }}</td>
                <td>{{ p.cognome }}</td>
                <td>{{ p.nome }}</td>
                <td class="cell-warning font-bold">{{ p.totaleDoppie }}</td>
              </tr>
              <tr v-if="doppieRiepilogoGiocatori.length === 0">
                <td colspan="4" class="no-data">Nessuna doppia registrata per questa stagione</td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>

      <!-- Dettaglio Singole Doppie -->
      <div class="doppie-section">
        <div class="doppie-section-header">
          <h3 class="doppie-section-title">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="18" height="18">
              <rect x="3" y="4" width="18" height="18" rx="2" ry="2"/>
              <line x1="16" y1="2" x2="16" y2="6"/>
              <line x1="8" y1="2" x2="8" y2="6"/>
              <line x1="3" y1="10" x2="21" y2="10"/>
            </svg>
            Dettaglio Convocazioni Multiple nel Weekend / Turno
          </h3>
          <div class="report-actions">
            <button class="btn-action" @click="esportaPdfDettaglioDoppie" title="Esporta PDF Dettaglio">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
                <path d="M14 2H6a2 2 0 00-2 2v16a2 2 0 002 2h12a2 2 0 002-2V8z"/>
                <polyline points="14 2 14 8 20 8"/>
                <line x1="12" y1="18" x2="12" y2="12"/>
                <polyline points="9 15 12 18 15 15"/>
              </svg>
              Esporta PDF
            </button>
            <button class="btn-action" @click="downloadCsvDettaglioDoppie" title="Scarica CSV Dettaglio">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" width="16" height="16">
                <path d="M21 15v4a2 2 0 01-2 2H5a2 2 0 01-2-2v-4"/>
                <polyline points="7 10 12 15 17 10"/>
                <line x1="12" y1="15" x2="12" y2="3"/>
              </svg>
              CSV
            </button>
          </div>
        </div>
        <div class="table-glass">
          <table class="report-table">
            <thead>
              <tr>
                <th>Cognome</th>
                <th>Nome</th>
                <th>Periodo / Data</th>
                <th>Gare</th>
                <th>Partite Disputate</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="item in convocatiPerGiornata" :key="item.key">
                <td>{{ item.cognome }}</td>
                <td>{{ item.nome }}</td>
                <td>{{ item.data }}</td>
                <td class="cell-warning">{{ item.numGare }}</td>
                <td class="cell-gare-list">{{ item.gareText }}</td>
              </tr>
              <tr v-if="convocatiPerGiornata.length === 0">
                <td colspan="5" class="no-data">Nessuna convocazione multipla registrata</td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, computed, onMounted, nextTick, watch } from 'vue'
import { useRouter, useRoute } from 'vue-router'
import { useStore } from '../../store.js'
import { getPersone, getRegistroMese, getConvocazioni, getConvocazione, getAllCategorie, getLocalDateStr, getUploadUrl, exportTextFile, saveOrSharePdf } from '../../api/index.js'
import { toast } from '../../composables/useToast.js'
import { jsPDF } from 'jspdf'
import 'jspdf-autotable'

const router = useRouter()
const route = useRoute()
const { societaAttiva, setCategoria, categoriaAttiva } = useStore()
const categoriaId = parseInt(route.params.id)

const activeReport = ref(null)
const categoria = ref(null)
const dataInizio = ref('')
const dataFine = ref('')
const assenzePerGiocatore = ref([])
const assenzeMensili = ref([])
const meseSelezionato = ref(new Date().getMonth() + 1)
const annoSelezionato = ref(new Date().getFullYear())
const mesi = ['Gennaio', 'Febbraio', 'Marzo', 'Aprile', 'Maggio', 'Giugno', 'Luglio', 'Agosto', 'Settembre', 'Ottobre', 'Novembre', 'Dicembre']
const convocatiPerGiornata = ref([])
const personeMap = ref(new Map())

const doppieRiepilogoGiocatori = computed(() => {
  const map = new Map()
  for (const item of convocatiPerGiornata.value) {
    if (!map.has(item.personaId)) {
      map.set(item.personaId, {
        id: item.personaId,
        cognome: item.cognome,
        nome: item.nome,
        totaleDoppie: 0
      })
    }
    map.get(item.personaId).totaleDoppie++
  }
  return Array.from(map.values()).sort((a, b) => b.totaleDoppie - a.totaleDoppie || a.cognome.localeCompare(b.cognome))
})

// Individuale report state
const indivGiocatori = ref([])
const indivSelectedPlayerId = ref('')
const indivStats = ref({ presenze: 0, assenze: 0, doppie: 0, weekendMancati: 0 })
const indivMonthlyData = ref([])
const indivPlayerDoppie = ref([])
const indivPlayerWeekend = ref([])
const indivSelectedPlayer = computed(() => indivGiocatori.value.find(p => p.id === indivSelectedPlayerId.value))

watch(activeReport, (newVal) => {
  if (newVal !== 'individuale') {
    indivSelectedPlayerId.value = ''
    indivStats.value = { presenze: 0, assenze: 0, doppie: 0, weekendMancati: 0 }
    indivMonthlyData.value = []
    indivPlayerDoppie.value = []
    indivPlayerWeekend.value = []
  }
})

const reportMeta = {
  mensile: { title: 'Report Mensile', desc: '' },
  annuale: { title: 'Report Annuale', desc: '' },
  doppie: { title: 'Doppie Convocazioni', desc: '' },
  individuale: { title: 'Report Individuale', desc: '' }
}

const availableReports = [
  { key: 'mensile', title: 'Mensile', desc: 'Assenze dettagliate per mese', cardClass: 'card-blue' },
  { key: 'annuale', title: 'Annuale', desc: 'Assenze totali stagione', cardClass: 'card-red' },
  { key: 'doppie', title: 'Doppie', desc: 'Giocatori in gare multiple stesso turno', cardClass: 'card-yellow' },
  { key: 'individuale', title: 'Individuale', desc: 'Report dettagliato per giocatore', cardClass: 'card-orange' }
]

function goBack() {
  if (activeReport.value) {
    activeReport.value = null
  } else {
    router.push('/scelta/' + route.params.id)
  }
}

function formatData(d) {
  if (!d) return '-'
  return d.split('-').reverse().join('/')
}

// Inizio stagione: usa data_inizio_stagione impostata dall'admin della
// categoria; se non impostata, ripiega all'inizio anno di stagione.
function stagioneInizio(cat) {
  if (cat?.data_inizio_stagione) return cat.data_inizio_stagione
  const oggi = new Date()
  const anno = cat?.stagione || (oggi.getMonth() + 1 >= 8 ? oggi.getFullYear() : oggi.getFullYear() - 1)
  return anno + '-01-01'
}

async function ricalcolaDati() {
  if (!dataInizio.value || !dataFine.value) return

  const giocatoriMap = new Map()
  const giorniTotali = new Set()

  for (const [id, p] of personeMap.value) {
    giocatoriMap.set(id, { id, cognome: p.cognome, nome: p.nome, assenze: 0 })
  }

  const start = new Date(dataInizio.value)
  const end = new Date(dataFine.value)
  const current = new Date(start.getFullYear(), start.getMonth(), 1)
  while (current <= end) {
    const anno = current.getFullYear()
    const mese = current.getMonth() + 1

    try {
      const regRes = await getRegistroMese(categoriaId, anno, mese)
      const entries = regRes.data || []

      for (const e of entries) {
        if (!e.data || e.data < dataInizio.value || e.data > dataFine.value) continue
        giorniTotali.add(e.data)
        if (e.codice === 'AG' || e.codice === 'AI' || e.codice === 'I') {
          if (giocatoriMap.has(e.persona_id)) {
            giocatoriMap.get(e.persona_id).assenze++
          }
        }
      }
    } catch (e) {}

    current.setMonth(current.getMonth() + 1)
  }

  const tot = giorniTotali.size
  assenzePerGiocatore.value = Array.from(giocatoriMap.values()).map(g => {
    g.percentuale = tot > 0 ? Math.min(100, Math.round((g.assenze / tot) * 100)) : 0
    return g
  }).sort((a, b) => b.assenze - a.assenze)
}

async function ricalcolaAssenzeMensili() {
  const mese = parseInt(meseSelezionato.value)
  const anno = annoSelezionato.value

  const giocatoriMap = new Map()
  const giorniTotali = new Set()

  for (const [id, p] of personeMap.value) {
    giocatoriMap.set(id, { id, cognome: p.cognome, nome: p.nome, assenze: 0 })
  }

  try {
    const regRes = await getRegistroMese(categoriaId, anno, mese)
    const entries = regRes.data || []

    for (const e of entries) {
      if (!e.data) continue
      giorniTotali.add(e.data)
      if (e.codice === 'AG' || e.codice === 'AI' || e.codice === 'I') {
        if (giocatoriMap.has(e.persona_id)) {
          giocatoriMap.get(e.persona_id).assenze++
        }
      }
    }
  } catch (e) {}

  const tot = giorniTotali.size
  assenzeMensili.value = Array.from(giocatoriMap.values()).map(g => {
    g.percentuale = tot > 0 ? Math.min(100, Math.round((g.assenze / tot) * 100)) : 0
    return g
  }).sort((a, b) => b.assenze - a.assenze)
}

function mesePrecedente() {
  if (meseSelezionato.value === 1) {
    meseSelezionato.value = 12
    annoSelezionato.value--
  } else {
    meseSelezionato.value--
  }
  ricalcolaAssenzeMensili()
}

function meseSuccessivo() {
  if (meseSelezionato.value === 12) {
    meseSelezionato.value = 1
    annoSelezionato.value++
  } else {
    meseSelezionato.value++
  }
  ricalcolaAssenzeMensili()
}

async function caricaConvocati() {
  try {
    const convRes = await getConvocazioni()
    const allConvs = convRes.data || []

    const details = []
    for (const conv of allConvs) {
      try {
        const convDetailRes = await getConvocazione(conv.id)
        if (convDetailRes.data) details.push(convDetailRes.data)
      } catch (e) {}
    }

    // Helper per determinare la chiave del turno/weekend
    const getTurnoKey = (conv, garaData) => {
      if (garaData) {
        const [y, m, d] = garaData.split('-').map(Number)
        const dt = new Date(y, m - 1, d)
        const dow = dt.getDay()
        if (dow === 6 || dow === 0) {
          const sabDate = new Date(dt)
          sabDate.setDate(dt.getDate() - (dow === 0 ? 1 : 0))
          const sY = sabDate.getFullYear()
          const sM = String(sabDate.getMonth() + 1).padStart(2, '0')
          const sD = String(sabDate.getDate()).padStart(2, '0')
          return `wk_${sY}-${sM}-${sD}`
        }
        return `day_${garaData}`
      }
      return `conv_${conv.id}`
    }

    const turniMap = new Map()

    for (const conv of details) {
      for (const gara of conv.gare || []) {
        const garaData = gara.data || conv.data_inizio
        if (!garaData) continue
        const tKey = getTurnoKey(conv, garaData)
        if (!turniMap.has(tKey)) {
          turniMap.set(tKey, {
            turnoKey: tKey,
            dataRef: garaData,
            convDataInizio: conv.data_inizio,
            convDataFine: conv.data_fine,
            players: new Map()
          })
        }
        const turnoObj = turniMap.get(tKey)
        for (const g of gara.giocatori || []) {
          // Filtriamo solo i giocatori di questa categoria
          if (!personeMap.value.has(g.persona_id)) continue
          if (g.non_presente) continue

          if (!turnoObj.players.has(g.persona_id)) {
            turnoObj.players.set(g.persona_id, {
              id: g.persona_id,
              cognome: g.cognome,
              nome: g.nome,
              gare: []
            })
          }
          turnoObj.players.get(g.persona_id).gare.push({
            id: gara.id,
            gara: gara.gara || 'Partita',
            data: garaData
          })
        }
      }
    }

    const risultato = []
    for (const [tKey, turnoObj] of turniMap) {
      for (const [pid, pData] of turnoObj.players) {
        if (pData.gare.length >= 2) {
          const dates = Array.from(new Set(pData.gare.map(g => g.data))).sort()
          let dateLabel = ''
          if (dates.length === 1) {
            dateLabel = formatData(dates[0])
          } else {
            dateLabel = `${formatData(dates[0])} — ${formatData(dates[dates.length - 1])}`
          }

          const nomiGare = pData.gare.map(g => g.gara)

          risultato.push({
            key: `${tKey}_${pid}`,
            sortDate: dates[0],
            personaId: pid,
            cognome: pData.cognome,
            nome: pData.nome,
            data: dateLabel,
            numGare: pData.gare.length,
            gareText: nomiGare.join('; ')
          })
        }
      }
    }

    convocatiPerGiornata.value = risultato.sort((a, b) => a.sortDate.localeCompare(b.sortDate) || a.cognome.localeCompare(b.cognome))
  } catch (e) {
    console.error('Errore caricaConvocati:', e)
  }
}

// ── CSV & Print ──
function getReportData() {
  if (activeReport.value === 'mensile') {
    return {
      header: ['#', 'Cognome', 'Nome', 'Assenze', '%'],
      rows: assenzeMensili.value.map((g, i) => [i + 1, g.cognome, g.nome, g.assenze, g.percentuale + '%'])
    }
  }
  if (activeReport.value === 'annuale') {
    return {
      header: ['#', 'Cognome', 'Nome', 'Assenze', '%'],
      rows: assenzePerGiocatore.value.map((g, i) => [i + 1, g.cognome, g.nome, g.assenze, g.percentuale + '%'])
    }
  }
  if (activeReport.value === 'doppie') {
    return {
      header: ['Cognome', 'Nome', 'Periodo / Data', 'N. Gare', 'Partite'],
      rows: convocatiPerGiornata.value.map(g => [g.cognome, g.nome, g.data, g.numGare, g.gareText || ''])
    }
  }
  return { header: [], rows: [] }
}

async function downloadCSV() {
  if (activeReport.value === 'doppie') {
    const catNome = categoriaAttiva.value?.nome || categoria.value?.nome || ''
    const lines = [
      'RIEPILOGO STAGIONALE GIOCATORI',
      '#,Cognome,Nome,Totale Doppie',
      ...doppieRiepilogoGiocatori.value.map((p, i) => `${i + 1},"${(p.cognome || '').replace(/"/g, '""')}","${(p.nome || '').replace(/"/g, '""')}",${p.totaleDoppie}`),
      '',
      'DETTAGLIO CONVOCAZIONI MULTIPLE',
      '#,Cognome,Nome,Periodo / Data,N. Gare,Partite Disputate',
      ...convocatiPerGiornata.value.map((g, i) => `${i + 1},"${(g.cognome || '').replace(/"/g, '""')}","${(g.nome || '').replace(/"/g, '""')}","${(g.data || '').replace(/"/g, '""')}",${g.numGare},"${(g.gareText || '').replace(/"/g, '""')}"`)
    ]
    const csv = '\uFEFF' + lines.join('\n')
    const filename = `report_doppie_completo_${catNome}_${new Date().toISOString().slice(0, 10)}.csv`
    await exportTextFile(csv, filename, 'text/csv;charset=utf-8;', 'Report Doppie Convocazioni Completo')
    return
  }
  const { header, rows } = getReportData()
  const csv = '\uFEFF' + [header.join(','), ...rows.map(r => r.join(','))].join('\n')
  const filename = `report_${activeReport.value}_${categoriaAttiva.value?.nome || ''}_${new Date().toISOString().slice(0,10)}.csv`
  await exportTextFile(csv, filename, 'text/csv;charset=utf-8;', `Report ${activeReport.value}`)
}

async function downloadCsvRiepilogoDoppie() {
  const catNome = categoriaAttiva.value?.nome || categoria.value?.nome || ''
  const lines = [
    '#,Cognome,Nome,Totale Doppie',
    ...doppieRiepilogoGiocatori.value.map((p, i) => `${i + 1},"${(p.cognome || '').replace(/"/g, '""')}","${(p.nome || '').replace(/"/g, '""')}",${p.totaleDoppie}`)
  ]
  const csv = '\uFEFF' + lines.join('\n')
  const filename = `report_doppie_riepilogo_${catNome}_${new Date().toISOString().slice(0, 10)}.csv`
  await exportTextFile(csv, filename, 'text/csv;charset=utf-8;', 'Riepilogo Doppie Convocazioni')
}

async function downloadCsvDettaglioDoppie() {
  const catNome = categoriaAttiva.value?.nome || categoria.value?.nome || ''
  const lines = [
    '#,Cognome,Nome,Periodo / Data,N. Gare,Partite Disputate',
    ...convocatiPerGiornata.value.map((g, i) => `${i + 1},"${(g.cognome || '').replace(/"/g, '""')}","${(g.nome || '').replace(/"/g, '""')}","${(g.data || '').replace(/"/g, '""')}",${g.numGare},"${(g.gareText || '').replace(/"/g, '""')}"`)
  ]
  const csv = '\uFEFF' + lines.join('\n')
  const filename = `report_doppie_dettaglio_${catNome}_${new Date().toISOString().slice(0, 10)}.csv`
  await exportTextFile(csv, filename, 'text/csv;charset=utf-8;', 'Dettaglio Doppie Convocazioni')
}

async function esportaPdfReport() {
  const societa = societaAttiva.value?.nome || 'The Home of Football'
  const catNome = categoriaAttiva.value?.nome || categoria.value?.nome || 'Squadra'
  const oggi = new Date()
  const dataGenerazione = oggi.toLocaleDateString('it-IT', { day: '2-digit', month: '2-digit', year: 'numeric' })
  const reportType = activeReport.value

  const isLandscape = reportType === 'doppie'
  const doc = new jsPDF({
    orientation: isLandscape ? 'landscape' : 'portrait',
    unit: 'mm',
    format: 'a4'
  })
  const pageWidth = doc.internal.pageSize.getWidth()
  const pageHeight = doc.internal.pageSize.getHeight()

  const addHeader = (titolo, sottotitolo) => {
    doc.setFillColor(30, 41, 59)
    doc.rect(14, 12, pageWidth - 28, 16, 'F')
    doc.setTextColor(255, 255, 255)
    doc.setFont('helvetica', 'bold')
    doc.setFontSize(12)
    doc.text(titolo.toUpperCase(), 20, 22)

    doc.setFont('helvetica', 'normal')
    doc.setFontSize(9)
    doc.setTextColor(203, 213, 225)
    doc.text(`${catNome} — ${societa}`, pageWidth - 20, 22, { align: 'right' })

    if (sottotitolo) {
      doc.setTextColor(71, 85, 105)
      doc.setFontSize(9)
      doc.text(sottotitolo, 14, 34)
    }
  }

  const addFooter = () => {
    const totalPages = doc.getNumberOfPages()
    for (let i = 1; i <= totalPages; i++) {
      doc.setPage(i)
      doc.setDrawColor(226, 232, 240)
      doc.setLineWidth(0.3)
      doc.line(14, pageHeight - 12, pageWidth - 14, pageHeight - 12)

      doc.setFontSize(8)
      doc.setFont('helvetica', 'normal')
      doc.setTextColor(148, 163, 184)
      doc.text(`The Home of Football — ${societa} • Generato il ${dataGenerazione}`, 14, pageHeight - 7)
      doc.text(`Pagina ${i} di ${totalPages}`, pageWidth - 14, pageHeight - 7, { align: 'right' })
    }
  }

  let filename = ''
  let shareTitle = ''

  if (reportType === 'mensile') {
    const meseNome = mesi[meseSelezionato.value - 1]
    const anno = annoSelezionato.value
    filename = `report_mensile_${meseNome}_${anno}_${catNome}.pdf`
    shareTitle = `Report Mensile ${meseNome} ${anno} - ${catNome}`

    addHeader(`Report Presenze e Assenze — ${meseNome} ${anno}`, `Riepilogo mensile allenamenti per atleta`)

    const headers = [['#', 'Cognome', 'Nome', 'Assenze', '% Presenza']]
    const rows = assenzeMensili.value.map((g, i) => [
      i + 1,
      g.cognome || '—',
      g.nome || '—',
      g.assenze,
      `${g.percentuale}%`
    ])

    doc.autoTable({
      head: headers,
      body: rows.length > 0 ? rows : [['-', 'Nessun atleta trovato', '', '', '']],
      startY: 38,
      theme: 'grid',
      margin: { left: 14, right: 14, bottom: 16 },
      tableWidth: pageWidth - 28,
      styles: { fontSize: 9, cellPadding: 3, valign: 'middle' },
      headStyles: { fillColor: [30, 41, 59], textColor: 255, fontStyle: 'bold', halign: 'center' },
      alternateRowStyles: { fillColor: [248, 250, 252] },
      columnStyles: {
        0: { cellWidth: 12, halign: 'center' },
        1: { cellWidth: 'auto', fontStyle: 'bold' },
        2: { cellWidth: 'auto' },
        3: { cellWidth: 26, halign: 'center' },
        4: { cellWidth: 30, halign: 'center', fontStyle: 'bold' }
      },
      didParseCell: function(data) {
        if (data.section === 'body') {
          if (data.column.index === 3 && Number(data.cell.raw) > 0) {
            data.cell.styles.textColor = [220, 38, 38]
          }
          if (data.column.index === 4) {
            const pct = parseInt(data.cell.raw)
            if (pct >= 80) data.cell.styles.textColor = [16, 185, 129]
            else if (pct < 60) data.cell.styles.textColor = [220, 38, 38]
          }
        }
      }
    })

    addFooter()
  } else if (reportType === 'annuale') {
    filename = `report_annuale_${catNome}.pdf`
    shareTitle = `Report Annuale Assenze - ${catNome}`

    addHeader(`Report Annuale Assenze`, `Periodo: ${formatData(dataInizio.value)} — ${formatData(dataFine.value)}`)

    const headers = [['#', 'Cognome', 'Nome', 'Assenze', '% Presenza']]
    const rows = assenzePerGiocatore.value.map((g, i) => [
      i + 1,
      g.cognome || '—',
      g.nome || '—',
      g.assenze,
      `${g.percentuale}%`
    ])

    doc.autoTable({
      head: headers,
      body: rows.length > 0 ? rows : [['-', 'Nessun atleta trovato', '', '', '']],
      startY: 38,
      theme: 'grid',
      margin: { left: 14, right: 14, bottom: 16 },
      tableWidth: pageWidth - 28,
      styles: { fontSize: 9, cellPadding: 3, valign: 'middle' },
      headStyles: { fillColor: [30, 41, 59], textColor: 255, fontStyle: 'bold', halign: 'center' },
      alternateRowStyles: { fillColor: [248, 250, 252] },
      columnStyles: {
        0: { cellWidth: 12, halign: 'center' },
        1: { cellWidth: 'auto', fontStyle: 'bold' },
        2: { cellWidth: 'auto' },
        3: { cellWidth: 26, halign: 'center' },
        4: { cellWidth: 30, halign: 'center', fontStyle: 'bold' }
      },
      didParseCell: function(data) {
        if (data.section === 'body') {
          if (data.column.index === 3 && Number(data.cell.raw) > 0) {
            data.cell.styles.textColor = [220, 38, 38]
          }
          if (data.column.index === 4) {
            const pct = parseInt(data.cell.raw)
            if (pct >= 80) data.cell.styles.textColor = [16, 185, 129]
            else if (pct < 60) data.cell.styles.textColor = [220, 38, 38]
          }
        }
      }
    })

    addFooter()
  } else if (reportType === 'doppie') {
    filename = `report_doppie_completo_${catNome}.pdf`
    shareTitle = `Report Doppie Convocazioni - ${catNome}`

    addHeader(`Report Doppie Convocazioni`, `Riepilogo stagionale e dettaglio convocazioni multiple nello stesso turno / weekend`)

    // Sezione 1: Riepilogo Stagionale Giocatori
    doc.setFont('helvetica', 'bold')
    doc.setFontSize(10)
    doc.setTextColor(30, 41, 59)
    doc.text('1. Riepilogo Stagionale Giocatori', 14, 38)

    const sumHeaders = [['#', 'Cognome', 'Nome', 'Totale Doppie']]
    const sumRows = doppieRiepilogoGiocatori.value.map((p, i) => [
      i + 1,
      p.cognome || '—',
      p.nome || '—',
      p.totaleDoppie
    ])

    doc.autoTable({
      head: sumHeaders,
      body: sumRows.length > 0 ? sumRows : [['-', 'Nessuna doppia registrata per questa stagione', '', '']],
      startY: 42,
      theme: 'grid',
      margin: { left: 14, right: 14, top: 20, bottom: 16 },
      tableWidth: pageWidth - 28,
      styles: { fontSize: 8.5, cellPadding: 2.5, valign: 'middle' },
      headStyles: { fillColor: [30, 41, 59], textColor: 255, fontStyle: 'bold', halign: 'center' },
      alternateRowStyles: { fillColor: [248, 250, 252] },
      columnStyles: {
        0: { cellWidth: 14, halign: 'center' },
        1: { fontStyle: 'bold' },
        3: { cellWidth: 45, halign: 'center', fontStyle: 'bold', textColor: [217, 119, 6] }
      }
    })

    let currentY = doc.lastAutoTable.finalY + 12
    if (currentY + 30 > pageHeight - 16) {
      doc.addPage()
      currentY = 20
    }

    // Sezione 2: Dettaglio Convocazioni Multiple
    doc.setFont('helvetica', 'bold')
    doc.setFontSize(10)
    doc.setTextColor(30, 41, 59)
    doc.text('2. Dettaglio Convocazioni Multiple nel Weekend / Turno', 14, currentY)
    currentY += 4

    const detHeaders = [['#', 'Cognome', 'Nome', 'Periodo / Data', 'N. Gare', 'Partite Disputate']]
    const detRows = convocatiPerGiornata.value.map((g, i) => [
      i + 1,
      g.cognome || '—',
      g.nome || '—',
      g.data || '—',
      g.numGare,
      g.gareText || '—'
    ])

    doc.autoTable({
      head: detHeaders,
      body: detRows.length > 0 ? detRows : [['-', 'Nessuna convocazione multipla registrata', '', '', '', '']],
      startY: currentY,
      theme: 'grid',
      margin: { left: 14, right: 14, top: 20, bottom: 16 },
      tableWidth: pageWidth - 28,
      styles: { fontSize: 8.5, cellPadding: 2.5, valign: 'middle' },
      headStyles: { fillColor: [30, 41, 59], textColor: 255, fontStyle: 'bold', halign: 'center' },
      alternateRowStyles: { fillColor: [248, 250, 252] },
      columnStyles: {
        0: { cellWidth: 10, halign: 'center' },
        1: { cellWidth: 36, fontStyle: 'bold' },
        2: { cellWidth: 34 },
        3: { cellWidth: 44, halign: 'center' },
        4: { cellWidth: 20, halign: 'center', fontStyle: 'bold', textColor: [217, 119, 6] },
        5: { cellWidth: 'auto' }
      }
    })

    addFooter()
  } else if (reportType === 'individuale') {
    const player = indivSelectedPlayer.value
    if (!player) {
      toast.warning('Seleziona prima un giocatore.')
      return
    }
    const nomeCompleto = `${player.cognome} ${player.nome}`
    filename = `scheda_individuale_${player.cognome}_${player.nome}.pdf`
    shareTitle = `Scheda Statistiche - ${nomeCompleto}`

    addHeader(`Scheda Individuale — ${nomeCompleto}`, player.matricola ? `Matricola: ${player.matricola}` : '')

    // KPI cards in PDF
    const kpiY = 38
    const kpiWidth = (pageWidth - 28 - 9) / 4
    const kpis = [
      { label: 'PRESENZE', value: String(indivStats.value.presenze), color: [16, 185, 129] },
      { label: 'ASSENZE', value: String(indivStats.value.assenze), color: [220, 38, 38] },
      { label: 'DOPPIE', value: String(indivStats.value.doppie), color: [217, 119, 6] },
      { label: 'WEEKEND MANCATI', value: String(indivStats.value.weekendMancati), color: [59, 130, 246] }
    ]

    kpis.forEach((kpi, idx) => {
      const kX = 14 + idx * (kpiWidth + 3)
      doc.setFillColor(248, 250, 252)
      doc.setDrawColor(226, 232, 240)
      doc.roundedRect(kX, kpiY, kpiWidth, 18, 2, 2, 'FD')

      doc.setFont('helvetica', 'bold')
      doc.setFontSize(14)
      doc.setTextColor(kpi.color[0], kpi.color[1], kpi.color[2])
      doc.text(kpi.value, kX + kpiWidth / 2, kpiY + 9, { align: 'center' })

      doc.setFont('helvetica', 'bold')
      doc.setFontSize(6.5)
      doc.setTextColor(100, 116, 139)
      doc.text(kpi.label, kX + kpiWidth / 2, kpiY + 14, { align: 'center' })
    })

    let currentY = kpiY + 24

    // Sezione 1: Dettaglio Mensile
    doc.setFont('helvetica', 'bold')
    doc.setFontSize(10)
    doc.setTextColor(30, 41, 59)
    doc.text('Dettaglio Mensile Allenamenti', 14, currentY)
    currentY += 4

    const monthlyHeaders = [['Mese', 'Allenamenti Totali', 'Presenze', 'Assenze', '% Presenza']]
    const monthlyRows = indivMonthlyData.value.map(m => [
      m.mese,
      m.totali,
      m.presenze,
      m.assenze,
      `${m.percentuale}%`
    ])

    doc.autoTable({
      head: monthlyHeaders,
      body: monthlyRows.length > 0 ? monthlyRows : [['Nessun dato disponibile', '', '', '', '']],
      startY: currentY,
      theme: 'grid',
      margin: { left: 14, right: 14, bottom: 16 },
      tableWidth: pageWidth - 28,
      styles: { fontSize: 8.5, cellPadding: 2.2, valign: 'middle' },
      headStyles: { fillColor: [30, 41, 59], textColor: 255, fontStyle: 'bold', halign: 'center' },
      alternateRowStyles: { fillColor: [248, 250, 252] },
      columnStyles: {
        0: { cellWidth: 50 },
        1: { cellWidth: 35, halign: 'center' },
        2: { cellWidth: 28, halign: 'center', textColor: [16, 185, 129], fontStyle: 'bold' },
        3: { cellWidth: 28, halign: 'center', textColor: [220, 38, 38], fontStyle: 'bold' },
        4: { cellWidth: 35, halign: 'center', fontStyle: 'bold' }
      }
    })

    currentY = doc.lastAutoTable.finalY + 8

    // Sezione 2: Partite Weekend
    doc.setFont('helvetica', 'bold')
    doc.setFontSize(10)
    doc.setTextColor(30, 41, 59)
    doc.text('Partite Weekend Disputate', 14, currentY)
    currentY += 4

    const wkHeaders = [['Data', 'Partita', 'Stato']]
    const wkRows = indivPlayerWeekend.value.map(w => [
      w.data || '—',
      w.gara || 'Partita',
      w.statoLabel || (w.convocato ? 'Convocato' : 'Non convocato')
    ])

    doc.autoTable({
      head: wkHeaders,
      body: wkRows.length > 0 ? wkRows : [['Nessuna partita weekend registrata', '', '']],
      startY: currentY,
      theme: 'grid',
      margin: { left: 14, right: 14, bottom: 16 },
      tableWidth: pageWidth - 28,
      styles: { fontSize: 8.5, cellPadding: 2.2, valign: 'middle' },
      headStyles: { fillColor: [30, 41, 59], textColor: 255, fontStyle: 'bold', halign: 'center' },
      alternateRowStyles: { fillColor: [248, 250, 252] },
      columnStyles: {
        0: { cellWidth: 30, halign: 'center' },
        1: { cellWidth: 'auto' },
        2: { cellWidth: 55, halign: 'center', fontStyle: 'bold' }
      },
      didParseCell: function(data) {
        if (data.section === 'body' && data.column.index === 2) {
          const val = String(data.cell.raw || '')
          if (val.startsWith('Convocato') && !val.includes('non presente')) {
            data.cell.styles.textColor = [16, 185, 129]
          } else if (val.includes('In rosa in altra gara')) {
            data.cell.styles.textColor = [100, 116, 139]
          } else {
            data.cell.styles.textColor = [220, 38, 38]
          }
        }
      }
    })

    addFooter()
  }

  await saveOrSharePdf(doc, filename, shareTitle)
}

async function esportaPdfRiepilogoDoppie() {
  const societa = societaAttiva.value?.nome || 'The Home of Football'
  const catNome = categoriaAttiva.value?.nome || categoria.value?.nome || 'Squadra'
  const oggi = new Date()
  const dataGenerazione = oggi.toLocaleDateString('it-IT', { day: '2-digit', month: '2-digit', year: 'numeric' })

  const doc = new jsPDF({
    orientation: 'portrait',
    unit: 'mm',
    format: 'a4'
  })
  const pageWidth = doc.internal.pageSize.getWidth()
  const pageHeight = doc.internal.pageSize.getHeight()

  // Header
  doc.setFillColor(30, 41, 59)
  doc.rect(14, 12, pageWidth - 28, 16, 'F')
  doc.setTextColor(255, 255, 255)
  doc.setFont('helvetica', 'bold')
  doc.setFontSize(12)
  doc.text('REPORT DOPPIE CONVOCAZIONI', 20, 22)

  doc.setFont('helvetica', 'normal')
  doc.setFontSize(9)
  doc.setTextColor(203, 213, 225)
  doc.text(`${catNome} — ${societa}`, pageWidth - 20, 22, { align: 'right' })

  doc.setTextColor(71, 85, 105)
  doc.setFontSize(9)
  doc.text('Riepilogo Stagionale Giocatori — Convocazioni multiple nello stesso turno / weekend', 14, 34)

  const headers = [['#', 'Cognome', 'Nome', 'Totale Doppie']]
  const rows = doppieRiepilogoGiocatori.value.map((p, i) => [
    i + 1,
    p.cognome || '—',
    p.nome || '—',
    p.totaleDoppie
  ])

  doc.autoTable({
    head: headers,
    body: rows.length > 0 ? rows : [['-', 'Nessuna doppia registrata per questa stagione', '', '']],
    startY: 38,
    theme: 'grid',
    margin: { left: 14, right: 14, top: 20, bottom: 16 },
    tableWidth: pageWidth - 28,
    styles: { fontSize: 9, cellPadding: 3, valign: 'middle' },
    headStyles: { fillColor: [30, 41, 59], textColor: 255, fontStyle: 'bold', halign: 'center' },
    alternateRowStyles: { fillColor: [248, 250, 252] },
    columnStyles: {
      0: { cellWidth: 14, halign: 'center' },
      1: { cellWidth: 65, fontStyle: 'bold' },
      2: { cellWidth: 65 },
      3: { cellWidth: 38, halign: 'center', fontStyle: 'bold', textColor: [217, 119, 6] }
    }
  })

  // Footer
  const totalPages = doc.getNumberOfPages()
  for (let i = 1; i <= totalPages; i++) {
    doc.setPage(i)
    doc.setDrawColor(226, 232, 240)
    doc.setLineWidth(0.3)
    doc.line(14, pageHeight - 12, pageWidth - 14, pageHeight - 12)

    doc.setFontSize(8)
    doc.setFont('helvetica', 'normal')
    doc.setTextColor(148, 163, 184)
    doc.text(`The Home of Football — ${societa} • Generato il ${dataGenerazione}`, 14, pageHeight - 7)
    doc.text(`Pagina ${i} di ${totalPages}`, pageWidth - 14, pageHeight - 7, { align: 'right' })
  }

  const filename = `report_doppie_riepilogo_${catNome}.pdf`
  const shareTitle = `Riepilogo Doppie Convocazioni - ${catNome}`
  await saveOrSharePdf(doc, filename, shareTitle)
}

async function esportaPdfDettaglioDoppie() {
  const societa = societaAttiva.value?.nome || 'The Home of Football'
  const catNome = categoriaAttiva.value?.nome || categoria.value?.nome || 'Squadra'
  const oggi = new Date()
  const dataGenerazione = oggi.toLocaleDateString('it-IT', { day: '2-digit', month: '2-digit', year: 'numeric' })

  const doc = new jsPDF({
    orientation: 'landscape',
    unit: 'mm',
    format: 'a4'
  })
  const pageWidth = doc.internal.pageSize.getWidth()
  const pageHeight = doc.internal.pageSize.getHeight()

  // Header
  doc.setFillColor(30, 41, 59)
  doc.rect(14, 12, pageWidth - 28, 16, 'F')
  doc.setTextColor(255, 255, 255)
  doc.setFont('helvetica', 'bold')
  doc.setFontSize(12)
  doc.text('REPORT DOPPIE CONVOCAZIONI', 20, 22)

  doc.setFont('helvetica', 'normal')
  doc.setFontSize(9)
  doc.setTextColor(203, 213, 225)
  doc.text(`${catNome} — ${societa}`, pageWidth - 20, 22, { align: 'right' })

  doc.setTextColor(71, 85, 105)
  doc.setFontSize(9)
  doc.text('Dettaglio Convocazioni Multiple nel Weekend / Turno', 14, 34)

  const headers = [['#', 'Cognome', 'Nome', 'Periodo / Data', 'N. Gare', 'Partite Disputate']]
  const rows = convocatiPerGiornata.value.map((g, i) => [
    i + 1,
    g.cognome || '—',
    g.nome || '—',
    g.data || '—',
    g.numGare,
    g.gareText || '—'
  ])

  doc.autoTable({
    head: headers,
    body: rows.length > 0 ? rows : [['-', 'Nessuna convocazione multipla registrata', '', '', '', '']],
    startY: 38,
    theme: 'grid',
    margin: { left: 14, right: 14, top: 20, bottom: 16 },
    tableWidth: pageWidth - 28,
    styles: { fontSize: 8.5, cellPadding: 2.5, valign: 'middle' },
    headStyles: { fillColor: [30, 41, 59], textColor: 255, fontStyle: 'bold', halign: 'center' },
    alternateRowStyles: { fillColor: [248, 250, 252] },
    columnStyles: {
      0: { cellWidth: 10, halign: 'center' },
      1: { cellWidth: 36, fontStyle: 'bold' },
      2: { cellWidth: 34 },
      3: { cellWidth: 44, halign: 'center' },
      4: { cellWidth: 20, halign: 'center', fontStyle: 'bold', textColor: [217, 119, 6] },
      5: { cellWidth: 'auto' }
    }
  })

  // Footer
  const totalPages = doc.getNumberOfPages()
  for (let i = 1; i <= totalPages; i++) {
    doc.setPage(i)
    doc.setDrawColor(226, 232, 240)
    doc.setLineWidth(0.3)
    doc.line(14, pageHeight - 12, pageWidth - 14, pageHeight - 12)

    doc.setFontSize(8)
    doc.setFont('helvetica', 'normal')
    doc.setTextColor(148, 163, 184)
    doc.text(`The Home of Football — ${societa} • Generato il ${dataGenerazione}`, 14, pageHeight - 7)
    doc.text(`Pagina ${i} di ${totalPages}`, pageWidth - 14, pageHeight - 7, { align: 'right' })
  }

  const filename = `report_doppie_dettaglio_${catNome}.pdf`
  const shareTitle = `Dettaglio Doppie Convocazioni - ${catNome}`
  await saveOrSharePdf(doc, filename, shareTitle)
}

// ── Individuale report functions ──
async function indivOnPlayerChange() {
  if (!indivSelectedPlayerId.value) {
    indivStats.value = { presenze: 0, assenze: 0, doppie: 0, weekendMancati: 0 }
    indivMonthlyData.value = []
    indivPlayerDoppie.value = []
    indivPlayerWeekend.value = []
    return
  }
  await Promise.all([
    indivCalcolaStatsStagionali(),
    indivCalcolaDoppie(),
    indivCalcolaWeekend()
  ])
}

async function indivCalcolaStatsStagionali() {
  const cat = categoria.value
  const dataInizio = stagioneInizio(cat)
  const dataFine = cat?.data_fine_stagione || getLocalDateStr()
  const pid = indivSelectedPlayerId.value
  const mesiArr = ['Gennaio', 'Febbraio', 'Marzo', 'Aprile', 'Maggio', 'Giugno', 'Luglio', 'Agosto', 'Settembre', 'Ottobre', 'Novembre', 'Dicembre']

  const monthly = []
  const start = new Date(dataInizio)
  const end = new Date(dataFine)
  const current = new Date(start.getFullYear(), start.getMonth(), 1)
  let totalPresenze = 0
  let totalAssenze = 0

  while (current <= end) {
    const anno = current.getFullYear()
    const mese = current.getMonth() + 1
    try {
      const regRes = await getRegistroMese(categoriaId, anno, mese)
      const entries = regRes.data || []
      const giorni = new Set()
      let presenze = 0
      let assenze = 0
      for (const e of entries) {
        if (!e.data || e.data < dataInizio || e.data > dataFine) continue
        if (e.persona_id !== pid) continue
        giorni.add(e.data)
        if (e.codice === 'AG' || e.codice === 'AI' || e.codice === 'I') {
          assenze++
        } else {
          presenze++
        }
      }
      const totali = giorni.size
      monthly.push({
        mese: mesiArr[mese - 1] + ' ' + anno,
        totali,
        presenze,
        assenze,
        percentuale: totali > 0 ? Math.round((presenze / totali) * 100) : 0
      })
      totalPresenze += presenze
      totalAssenze += assenze
    } catch (e) {}
    current.setMonth(current.getMonth() + 1)
  }

  indivMonthlyData.value = monthly
  indivStats.value.presenze = totalPresenze
  indivStats.value.assenze = totalAssenze
}

async function indivCalcolaDoppie() {
  const pid = indivSelectedPlayerId.value
  if (!pid) return
  const playerDoppie = convocatiPerGiornata.value.filter(d => d.personaId === pid)
  indivPlayerDoppie.value = playerDoppie
  indivStats.value.doppie = playerDoppie.length
}

async function indivCalcolaWeekend() {
  const pid = indivSelectedPlayerId.value
  if (!pid) return
  try {
    const cat = categoria.value
    const dataInizio = stagioneInizio(cat)
    const oggiStr = getLocalDateStr()
    const now = new Date()
    const oraCorrenteStr = String(now.getHours()).padStart(2, '0') + ':' + String(now.getMinutes()).padStart(2, '0')

    const isGaraGiocata = (gara) => {
      if (!gara?.data) return false
      if (gara.data < oggiStr) return true
      if (gara.data > oggiStr) return false
      if (gara.inizio_gara) {
        return oraCorrenteStr >= gara.inizio_gara
      }
      return false
    }

    const convRes = await getConvocazioni(categoriaId)
    const allConvs = convRes.data || []
    const allGare = []
    let weekendMancatiCount = 0

    // Raggruppiamo le gare per weekend
    const weekendMap = new Map()

    for (const c of allConvs) {
      if (c.categoria_id && c.categoria_id !== categoriaId) continue

      let convDetail = null
      try {
        const dRes = await getConvocazione(c.id)
        convDetail = dRes.data
      } catch (e) { continue }
      if (!convDetail) continue

      for (const gara of convDetail.gare || []) {
        if (!gara.data) continue
        if (dataInizio && gara.data < dataInizio) continue

        const [y, m, d] = gara.data.split('-').map(Number)
        const dt = new Date(y, m - 1, d)
        const dow = dt.getDay()
        if (dow !== 0 && dow !== 6) continue

        const sabDate = new Date(dt)
        sabDate.setDate(dt.getDate() - (dow === 0 ? 1 : 0))
        const sY = sabDate.getFullYear()
        const sM = String(sabDate.getMonth() + 1).padStart(2, '0')
        const sD = String(sabDate.getDate()).padStart(2, '0')
        const wkKey = `${sY}-${sM}-${sD}`

        if (!weekendMap.has(wkKey)) {
          weekendMap.set(wkKey, [])
        }
        weekendMap.get(wkKey).push(gara)
      }
    }

    for (const [wkKey, gareDelWeekend] of weekendMap) {
      if (gareDelWeekend.length === 0) continue

      // Non conteggiare i weekend con gare ancora da disputare per non sfalsare le statistiche
      const isWeekendGiocato = gareDelWeekend.every(g => isGaraGiocata(g))
      if (!isWeekendGiocato) {
        continue
      }

      const convocatoPresente = gareDelWeekend.some(g =>
        (g.giocatori || []).some(gk => gk.persona_id === pid && !gk.non_presente)
      )

      if (!convocatoPresente) {
        weekendMancatiCount++
      }

      for (const gara of gareDelWeekend) {
        const gk = (gara.giocatori || []).find(p => p.persona_id === pid)
        const convocato = !!gk
        const nonPresente = !!gk?.non_presente

        let statoLabel = 'Non convocato'
        let statoClass = 'cell-danger'

        if (convocato && !nonPresente) {
          statoLabel = 'Convocato'
          statoClass = 'cell-ok'
        } else if (convocato && nonPresente) {
          statoLabel = 'Convocato (non presente)'
          statoClass = 'cell-danger'
        } else if (!convocato && convocatoPresente) {
          statoLabel = 'In rosa in altra gara'
          statoClass = 'cell-neutral'
        } else {
          statoLabel = 'Non convocato'
          statoClass = 'cell-danger'
        }

        allGare.push({
          key: `${gara.id}_${gara.data}_${gara.gara}`,
          sortDate: gara.data,
          data: formatData(gara.data),
          gara: gara.gara || 'Partita',
          convocato,
          non_presente: nonPresente,
          statoLabel,
          statoClass
        })
      }
    }

    indivPlayerWeekend.value = allGare.sort((a, b) => a.sortDate.localeCompare(b.sortDate))
    indivStats.value.weekendMancati = weekendMancatiCount
  } catch (e) {
    console.error('Errore indivCalcolaWeekend:', e)
  }
}

onMounted(async () => {
  try {
    const societaId = societaAttiva.value?.id || null
    const [catRes, personeRes] = await Promise.all([
      getAllCategorie(societaId),
      getPersone(categoriaId)
    ])

    const cats = catRes.data || []
    categoria.value = cats.find(c => c.id === categoriaId)
    if (categoria.value) {
      setCategoria(categoria.value)
      dataInizio.value = stagioneInizio(categoria.value)
      dataFine.value = categoria.value.data_fine_stagione || getLocalDateStr()
      const datastart = new Date(dataInizio.value)
      meseSelezionato.value = datastart.getMonth() + 1
      annoSelezionato.value = datastart.getFullYear()
    }

    const ppl = personeRes.data || []
    for (const p of ppl) personeMap.value.set(p.id, p)
    indivGiocatori.value = ppl.sort((a, b) => a.cognome.localeCompare(b.cognome))

    await Promise.all([
      ricalcolaDati(),
      ricalcolaAssenzeMensili(),
      caricaConvocati()
    ])
  } catch (e) {
    console.error('Errore caricamento reportistica:', e)
  }
})
</script>

<style scoped>
.reportistica-page {
  position: relative;
  padding: 2rem 2rem 4rem;
  max-width: 1200px;
  margin: 0 auto;
  overflow: hidden;
  min-height: 100vh;
}

/* ── Background Glows ── */
.bg-glow {
  position: fixed;
  border-radius: 50%;
  filter: blur(120px);
  pointer-events: none;
  z-index: 0;
}

.bg-glow-1 {
  width: 500px;
  height: 500px;
  top: -150px;
  right: -80px;
  background: radial-gradient(circle, rgba(168, 85, 247, 0.08) 0%, transparent 70%);
  animation: glowFloat 8s ease-in-out infinite;
}

.bg-glow-2 {
  width: 400px;
  height: 400px;
  bottom: -100px;
  left: -80px;
  background: radial-gradient(circle, rgba(59, 130, 246, 0.06) 0%, transparent 70%);
  animation: glowFloat 10s ease-in-out infinite reverse;
}

@keyframes glowFloat {
  0%, 100% { transform: translate(0, 0) scale(1); }
  33% { transform: translate(25px, -18px) scale(1.05); }
  66% { transform: translate(-18px, 12px) scale(0.95); }
}

/* ── Header ── */
.page-header {
  position: relative;
  z-index: 1;
  margin-bottom: 2rem;
  animation: fadeSlideIn 0.6s ease-out both;
}

.header-top {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 1rem;
}

.header-nav-btns {
  display: flex;
  align-items: center;
  gap: 0.5rem;
}

.btn-back-pill {
  display: inline-flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.4rem 0.4rem 0.4rem 1rem;
  background: var(--color-surface);
  backdrop-filter: blur(10px);
  border: 1px solid var(--color-border);
  border-radius: 100px;
  color: var(--color-text-secondary);
  font-family: var(--font-sans);
  font-size: 0.8125rem;
  font-weight: 500;
  cursor: pointer;
  transition: all var(--transition-fast);
}

.btn-back-pill svg {
  background: var(--color-surface);
  border-radius: 50%;
  width: 24px;
  height: 24px;
  padding: 3px;
}

.btn-back-pill:hover {
  background: var(--color-slate-soft);
  border-color: var(--color-border-strong);
  color: var(--color-text);
}

.header-main {
  position: relative;
}

.category-name {
  font-size: clamp(2rem, 6vw, 3.5rem);
  font-weight: 800;
  letter-spacing: -0.04em;
  line-height: 1.05;
  margin-bottom: 0.25rem;
}

.name-gradient {
  background: linear-gradient(135deg, var(--color-text) 0%, var(--color-text) 40%, var(--color-primary) 100%);
  -webkit-background-clip: text;
  -webkit-text-fill-color: transparent;
  background-clip: text;
}

.header-subtitle {
  font-size: 1rem;
  color: var(--color-text-muted);
  font-weight: 400;
}

/* ── Report Landing Cards ── */
.report-landing {
  position: relative;
  z-index: 1;
  animation: fadeSlideIn 0.6s ease-out 0.1s both;
}

.report-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(280px, 1fr));
  gap: 1rem;
}

.report-card {
  position: relative;
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  padding: 2rem 1.75rem;
  background: var(--color-surface);
  backdrop-filter: blur(10px);
  border: 1px solid var(--color-border);
  border-radius: 20px;
  cursor: pointer;
  transition: all var(--transition-base);
  overflow: hidden;
}

.report-card::before {
  content: '';
  position: absolute;
  inset: 0;
  border-radius: 20px;
  opacity: 0;
  transition: opacity var(--transition-base);
}

.report-card:hover {
  transform: translateY(-4px);
  border-color: var(--color-border-strong);
}

.report-card:hover::before {
  opacity: 1;
}

.report-card:hover .report-arrow {
  opacity: 1;
  transform: translate(0, 0);
}

.card-blue::before {
  background: linear-gradient(135deg, rgba(59, 130, 246, 0.08) 0%, transparent 60%);
}
.card-blue:hover {
  border-color: rgba(59, 130, 246, 0.3);
  box-shadow: 0 8px 32px rgba(59, 130, 246, 0.1);
}

.card-red::before {
  background: linear-gradient(135deg, rgba(220, 38, 38, 0.08) 0%, transparent 60%);
}
.card-red:hover {
  border-color: rgba(220, 38, 38, 0.3);
  box-shadow: 0 8px 32px rgba(220, 38, 38, 0.1);
}

.card-yellow::before {
  background: linear-gradient(135deg, rgba(234, 179, 8, 0.08) 0%, transparent 60%);
}
.card-yellow:hover {
  border-color: rgba(234, 179, 8, 0.3);
  box-shadow: 0 8px 32px rgba(234, 179, 8, 0.1);
}

.report-icon-wrap {
  width: 56px;
  height: 56px;
  display: flex;
  align-items: center;
  justify-content: center;
  border-radius: 16px;
  border: 1px solid;
  flex-shrink: 0;
  margin-bottom: 0.25rem;
}

.card-blue .report-icon-wrap {
  background: linear-gradient(135deg, rgba(59, 130, 246, 0.2) 0%, rgba(59, 130, 246, 0.08) 100%);
  border-color: rgba(59, 130, 246, 0.3);
  color: #60a5fa;
}

.card-red .report-icon-wrap {
  background: linear-gradient(135deg, rgba(220, 38, 38, 0.2) 0%, rgba(220, 38, 38, 0.08) 100%);
  border-color: rgba(220, 38, 38, 0.3);
  color: #f87171;
}

.card-yellow .report-icon-wrap {
  background: linear-gradient(135deg, rgba(234, 179, 8, 0.2) 0%, rgba(234, 179, 8, 0.08) 100%);
  border-color: rgba(234, 179, 8, 0.3);
  color: #fbbf24;
}

.report-label {
  font-size: 1.25rem;
  font-weight: 700;
  color: var(--color-text);
  letter-spacing: -0.01em;
}

.report-desc {
  font-size: 0.8125rem;
  color: var(--color-text-muted);
}

.report-arrow {
  position: absolute;
  right: 1.5rem;
  bottom: 1.5rem;
  opacity: 0;
  transform: translate(-8px, 0);
  transition: all var(--transition-base);
  color: var(--color-text-secondary);
}

/* ── Report View ── */
.report-view {
  position: relative;
  z-index: 1;
  animation: fadeSlideIn 0.5s ease-out both;
}

.report-toolbar {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 1.25rem;
  flex-wrap: wrap;
  gap: 0.75rem;
}

.month-nav-pill {
  display: inline-flex;
  align-items: center;
  gap: 1rem;
  padding: 0.5rem 0.5rem 0.5rem 1.25rem;
  background: var(--color-surface);
  backdrop-filter: blur(10px);
  border: 1px solid var(--color-border);
  border-radius: 100px;
}

.current-month {
  font-size: 0.9375rem;
  font-weight: 600;
  color: var(--color-text);
  min-width: 160px;
  text-align: center;
}

.btn-nav-mese {
  width: 32px;
  height: 32px;
  display: flex;
  align-items: center;
  justify-content: center;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 50%;
  color: var(--color-text-secondary);
  cursor: pointer;
  transition: all var(--transition-fast);
  flex-shrink: 0;
}

.btn-nav-mese:hover {
  background: rgba(59, 130, 246, 0.15);
  border-color: rgba(59, 130, 246, 0.3);
  color: #60a5fa;
}

.report-period-label {
  display: inline-flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.5rem 1rem;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 100px;
  font-size: 0.8125rem;
  color: var(--color-text-secondary);
}

.report-period-label svg {
  color: var(--color-primary);
}

.report-actions {
  display: flex;
  gap: 0.5rem;
}

.btn-action {
  display: inline-flex;
  align-items: center;
  gap: 0.4rem;
  padding: 0.4rem 0.9rem;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 100px;
  color: var(--color-text-secondary);
  font-family: var(--font-sans);
  font-size: 0.8125rem;
  font-weight: 500;
  cursor: pointer;
  transition: all var(--transition-fast);
}

.btn-action:hover {
  background: var(--color-slate-soft);
  border-color: var(--color-border-strong);
  color: var(--color-text);
}

/* ── Table ── */
.table-glass {
  overflow-x: auto;
  -webkit-overflow-scrolling: touch;
  border: 1px solid var(--color-border);
  border-radius: 20px;
  background: var(--color-surface);
  backdrop-filter: blur(10px);
}

.report-table {
  width: 100%;
  border-collapse: separate;
  border-spacing: 0;
  font-size: 0.875rem;
  color: var(--color-text);
}

.report-table th {
  background: var(--color-surface);
  color: var(--color-text-secondary);
  padding: 0.875rem 1rem;
  text-align: left;
  font-weight: 600;
  font-size: 0.75rem;
  text-transform: uppercase;
  letter-spacing: 0.04em;
  border-bottom: 1px solid var(--color-border);
}

.report-table td {
  padding: 0.75rem 1rem;
  border-bottom: 1px solid var(--color-border);
}

tr:last-child td { border-bottom: none; }

.report-table tr:hover {
  background: var(--color-slate-soft);
}

.cell-num {
  width: 40px;
  color: var(--color-text-muted);
  text-align: center;
  font-size: 0.75rem;
}

.cell-danger {
  color: #f87171;
  font-weight: 700;
  font-family: var(--font-mono);
}

.cell-ok {
  color: #22c55e;
  font-weight: 700;
}

.cell-neutral {
  color: var(--color-text-muted, #98a1ad);
  font-size: 0.82rem;
  font-weight: 500;
}

.cell-pct {
  color: var(--color-text-muted);
  font-family: var(--font-mono);
  font-weight: 600;
}

.cell-warning {
  color: #fbbf24;
  font-weight: 700;
  font-family: var(--font-mono);
}

.font-bold {
  font-weight: 800;
}

.cell-gare-list {
  font-size: 0.82rem;
  color: var(--color-text-secondary);
  max-width: 380px;
}

.doppie-section {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  margin-bottom: 2rem;
}

.doppie-section-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  flex-wrap: wrap;
  gap: 0.75rem;
}

.doppie-section-title {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  margin: 0;
  font-size: 0.95rem;
  font-weight: 700;
  color: var(--color-text, #141a24);
  text-transform: uppercase;
  letter-spacing: 0.05em;
}

.doppie-section-title svg {
  color: var(--color-warning, #f59e0b);
}

.no-data {
  text-align: center;
  padding: 3rem;
  color: var(--color-text-muted);
  font-size: 0.9375rem;
}

/* ── Animations ── */
@keyframes fadeSlideIn {
  from { opacity: 0; transform: translateY(16px); }
  to { opacity: 1; transform: translateY(0); }
}

/* ── Print ── */
@media print {
  @page {
    size: A4 landscape;
    margin: 12mm 10mm 18mm 10mm;
  }

  html, body {
    margin: 0 !important;
    padding: 0 !important;
    background: white !important;
    color: #111 !important;
    font-family: 'Inter', 'Segoe UI', system-ui, -apple-system, sans-serif !important;
    -webkit-print-color-adjust: exact !important;
    print-color-adjust: exact !important;
  }

  /* ── Nascosti ── */
  .bg-glow,
  .btn-back-pill,
  .report-actions,
  .btn-nav-mese,
  .report-landing,
  .report-arrow,
  nav,
  footer { display: none !important; }

  .reportistica-page {
    padding: 0 !important;
    max-width: none !important;
    background: white !important;
    color: #111 !important;
    overflow: visible !important;
    min-height: auto !important;
  }

  /* ── Print-only header (società + logo + report type) ── */
  .print-header-only {
    display: flex !important;
    justify-content: space-between;
    align-items: flex-start;
    padding-bottom: 5mm !important;
    margin-bottom: 5mm !important;
    border-bottom: 1.5pt solid var(--color-primary, #dc2626) !important;
    position: relative;
  }

  .print-societa-row {
    display: flex;
    align-items: center;
    gap: 4mm;
  }

  .print-logo {
    width: 14mm;
    height: 14mm;
    object-fit: contain;
    border-radius: 2mm;
  }

  .print-societa-info {
    display: flex;
    flex-direction: column;
    gap: 1mm;
  }

  .print-societa-name {
    font-size: 14pt;
    font-weight: 800;
    color: #111;
    letter-spacing: -0.02em;
    line-height: 1.1;
  }

  .print-report-type {
    font-size: 9pt;
    font-weight: 500;
    color: #666;
    text-transform: uppercase;
    letter-spacing: 0.08em;
  }

  .print-category-badge {
    background: var(--color-primary, #dc2626) !important;
    color: white !important;
    font-size: 10pt;
    font-weight: 700;
    padding: 2.5mm 5mm;
    border-radius: 100px;
    letter-spacing: -0.01em;
  }

  /* ── Print-only stats summary ── */
  .print-stats-only {
    display: flex !important;
    gap: 3mm;
    margin-bottom: 5mm !important;
  }

  .print-stat-item {
    flex: 1;
    display: flex;
    flex-direction: column;
    padding: 3.5mm 4mm;
    background: #f8f9fb !important;
    border-radius: 3mm;
    border: 0.5pt solid #e5e7eb !important;
    gap: 1mm;
  }

  .print-stat-label {
    font-size: 7pt;
    font-weight: 600;
    color: #888;
    text-transform: uppercase;
    letter-spacing: 0.06em;
  }

  .print-stat-value {
    font-size: 12pt;
    font-weight: 800;
    color: #111;
    letter-spacing: -0.02em;
  }

  .print-stat-high {
    color: #dc2626 !important;
  }

  /* ── Page header (category name) ── */
  .page-header {
    margin-bottom: 8mm !important;
    animation: none !important;
  }

  .header-main { margin-top: 0 !important; }

  .category-name {
    font-size: 18pt !important;
    font-weight: 800 !important;
    margin-bottom: 0 !important;
    letter-spacing: -0.03em !important;
    line-height: 1.1 !important;
  }

  .name-gradient {
    background: none !important;
    -webkit-background-clip: unset !important;
    background-clip: unset !important;
    -webkit-text-fill-color: #111 !important;
    color: #111 !important;
  }

  .header-subtitle {
    font-size: 10pt !important;
    color: #666 !important;
    font-weight: 400 !important;
    margin: 0 !important;
  }

  /* ── Toolbar: solo info periodo ── */
  .report-toolbar {
    margin-bottom: 5mm !important;
    flex-direction: column !important;
    align-items: flex-start !important;
    gap: 2mm !important;
  }

  .month-nav-pill {
    background: none !important;
    border: none !important;
    backdrop-filter: none !important;
    padding: 0 !important;
    gap: 0 !important;
  }

  .current-month {
    font-size: 10pt !important;
    font-weight: 600 !important;
    color: #444 !important;
    min-width: auto !important;
    text-align: left !important;
  }

  .report-period-label {
    background: none !important;
    border: none !important;
    padding: 0 !important;
    font-size: 9pt !important;
    color: #555 !important;
    gap: 2mm !important;
  }

  .report-period-label svg { display: none !important; }

  /* ── Tabella ── */
  .table-glass {
    border: 0.75pt solid #e0e0e0 !important;
    background: white !important;
    backdrop-filter: none !important;
    overflow: visible !important;
    border-radius: 0 !important;
  }

  .report-table {
    width: 100% !important;
    border-collapse: collapse !important;
    font-size: 8.5pt !important;
    color: #111 !important;
  }

  .report-table thead { display: table-header-group !important; }

  .report-table th {
    background: #111 !important;
    color: white !important;
    padding: 3mm 3mm !important;
    text-align: left !important;
    font-weight: 700 !important;
    font-size: 7pt !important;
    text-transform: uppercase !important;
    letter-spacing: 0.08em !important;
    border: none !important;
    border-bottom: none !important;
  }

  .report-table th:first-child {
    border-radius: 0 !important;
  }

  .report-table th:last-child {
    border-radius: 0 !important;
  }

  .report-table td {
    padding: 2.2mm 3mm !important;
    border-bottom: 0.5pt solid #eee !important;
    color: #111 !important;
    background: transparent !important;
    vertical-align: middle !important;
  }

  .report-table tbody tr:nth-child(even) td {
    background: #fafbfc !important;
  }

  .report-table tr:hover { background: transparent !important; }

  .report-table tbody tr:last-child td {
    border-bottom: none !important;
  }

  .cell-num {
    width: 7mm !important;
    text-align: center !important;
    color: #999 !important;
    font-size: 7.5pt !important;
    font-weight: 600 !important;
  }

  .cell-danger {
    color: #dc2626 !important;
    font-weight: 700 !important;
    font-family: 'SF Mono', 'Cascadia Code', 'Consolas', monospace !important;
    font-size: 9pt !important;
  }

  .cell-warning {
    color: #d97706 !important;
    font-weight: 700 !important;
    font-family: 'SF Mono', 'Cascadia Code', 'Consolas', monospace !important;
    font-size: 9pt !important;
  }

  .cell-pct {
    color: #555 !important;
    font-family: 'SF Mono', 'Cascadia Code', 'Consolas', monospace !important;
    font-weight: 600 !important;
    font-size: 8.5pt !important;
  }

  .no-data {
    text-align: center !important;
    padding: 10mm !important;
    color: #999 !important;
    font-size: 10pt !important;
    font-style: italic !important;
  }

  /* ── Footer ── */
  .report-view::after {
    content: 'Stampato il ' attr(data-print-date) ' — ' 'Registro Presenze';
    display: block;
    position: fixed;
    bottom: 6mm;
    left: 10mm;
    right: 10mm;
    text-align: right;
    font-size: 7pt;
    color: #aaa;
    border-top: 0.5pt solid #e8e8e8;
    padding-top: 2.5mm;
    letter-spacing: 0.02em;
  }

  /* ── Hide print-only elements on screen ── */
}

/* ── Print-only elements: hidden on screen ── */
.print-header-only,
.print-stats-only {
  display: none;
}

/* ── Responsive ── */
@media (max-width: 768px) {
  .reportistica-page {
    padding: 1.5rem 1rem 3rem;
  }
  .report-grid {
    grid-template-columns: 1fr;
  }
  .report-toolbar {
    flex-direction: column;
    align-items: flex-start;
  }
}

@media (max-width: 480px) {
  .category-name {
    font-size: 1.75rem;
  }
  .header-top {
    flex-direction: column;
    align-items: flex-start;
    gap: 0.75rem;
  }
}

/* ── Individuale Report ── */
.report-indiv-view {
  padding: 0;
}

.player-selector {
  margin-bottom: 1.5rem;
}

.selector-label {
  display: block;
  font-size: 0.8rem;
  font-weight: 600;
  color: #888;
  text-transform: uppercase;
  letter-spacing: 0.08em;
  margin-bottom: 0.5rem;
}

.selector-dropdown {
  width: 100%;
  max-width: 400px;
  padding: 0.75rem 2.5rem 0.75rem 1rem;
  border-radius: 10px;
  border: 1px solid var(--color-border);
  background: var(--color-surface);
  /* Era #e4e4e4: testo quasi bianco su --color-surface (#ffffff), il nome del
     giocatore selezionato non si vedeva. Avanzo del vecchio tema scuro. */
  color: var(--color-text);
  font-size: 0.95rem;
  font-weight: 500;
  outline: none;
  transition: all 0.2s;
  appearance: none;
  -webkit-appearance: none;
  cursor: pointer;
  /* appearance:none toglie la freccia nativa: senza nessuno capisce che e' un menu.
     Viene dopo lo shorthand "background", altrimenti lo shorthand la azzera. */
  background-image: url("data:image/svg+xml;charset=UTF-8,%3csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%235b6572' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'%3e%3cpolyline points='6 9 12 15 18 9'/%3e%3c/svg%3e");
  background-repeat: no-repeat;
  background-position: right 0.75rem center;
  background-size: 1rem;
}

.selector-dropdown:focus {
  border-color: #3b82f6;
  box-shadow: 0 0 0 3px rgba(59, 130, 246, 0.15);
}

.empty-hint {
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  padding: 4rem 2rem;
  color: #555;
  gap: 1rem;
}

.empty-hint svg {
  opacity: 0.3;
}

.empty-hint p {
  font-size: 0.95rem;
  font-weight: 500;
}

.report-indiv-content {
  display: flex;
  flex-direction: column;
  gap: 1.5rem;
}

.indiv-player-header {
  display: flex;
  align-items: center;
  gap: 1rem;
  padding: 1.25rem;
  border-radius: 14px;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
}

.indiv-player-avatar {
  width: 48px;
  height: 48px;
  border-radius: 50%;
  background: linear-gradient(135deg, #3b82f6, #8b5cf6);
  color: #fff;
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 1.2rem;
  font-weight: 800;
  flex-shrink: 0;
}

.indiv-player-info {
  flex: 1;
}

.indiv-player-name {
  margin: 0;
  font-size: 1.25rem;
  font-weight: 800;
  color: var(--color-text, #141a24);
}

.indiv-player-meta {
  margin: 0.25rem 0 0;
  font-size: 0.82rem;
  font-weight: 500;
  color: var(--color-text-secondary, #5b6572);
}

.indiv-summary-cards {
  display: grid;
  grid-template-columns: repeat(4, 1fr);
  gap: 0.75rem;
}

.indiv-summary-card {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 0.4rem;
  padding: 1rem 0.75rem;
  border-radius: 12px;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  transition: all 0.2s;
}

.indiv-summary-card:hover {
  transform: translateY(-2px);
  border-color: var(--color-border-strong);
}

.indiv-card-icon {
  width: 24px;
  height: 24px;
  display: flex;
  align-items: center;
  justify-content: center;
}

.card-presenze .indiv-card-icon { color: #22c55e; }
.card-assenze .indiv-card-icon { color: #ef4444; }
.card-doppie .indiv-card-icon { color: #f59e0b; }
.card-weekend .indiv-card-icon { color: #3b82f6; }

.indiv-card-value {
  font-size: 1.75rem;
  font-weight: 800;
  color: var(--color-text, #141a24);
  line-height: 1;
}

.indiv-card-label {
  font-size: 0.7rem;
  font-weight: 600;
  color: var(--color-text-secondary, #5b6572);
  text-transform: uppercase;
  letter-spacing: 0.08em;
}

.indiv-section-block {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}

.indiv-section-title {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  margin: 0;
  font-size: 0.95rem;
  font-weight: 700;
  color: var(--color-text, #141a24);
  text-transform: uppercase;
  letter-spacing: 0.06em;
}

.indiv-section-title svg {
  color: var(--color-primary);
}

@media (max-width: 768px) {
  .indiv-summary-cards {
    grid-template-columns: repeat(2, 1fr);
  }
}

@media (max-width: 480px) {
  .indiv-summary-cards {
    grid-template-columns: 1fr 1fr;
  }
  .indiv-player-header {
    padding: 1rem;
  }
}
</style>
