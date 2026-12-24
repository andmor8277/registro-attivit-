# The Home of Football (THOF)

Sistema di gestione multi-società per società sportive dilettantistiche (calcio)

## Stack Tecnologico

- **Frontend**: Vue 3 + Vite
- **Backend**: FastAPI (Python)
- **Database**: PostgreSQL
- **Container**: Docker Compose

## Struttura del Progetto

```
registro_presenze/
├── frontend/                     # Frontend Vue 3 + Vite + Capacitor
│   ├── src/
│   │   ├── features/            # Feature modules (partite, presenze, auth, ecc.)
│   │   ├── core/                # Router, API client, auth guards
│   │   ├── components/          # Componenti condivisi (es. TacticalBoard)
│   │   └── store.js             # State management reattivo Vue
│   ├── android/                 # Progetto nativo Android (Capacitor)
│   └── public/                  # Asset statici
├── backend/                     # Backend FastAPI + SQLAlchemy
│   └── app/
│       ├── routers/             # Endpoint modulari (21 router)
│       ├── models/              # Modelli SQLAlchemy per dominio
│       ├── schemas/             # Schemi Pydantic v2
│       ├── core/                # Sicurezza, crittografia pgcrypto, naming
│       ├── services/            # OAuth Google, email SMTP, inviti
│       └── main.py              # Entry point FastAPI e migrazioni
├── scripts/
│   ├── build_android_apk.sh     # Compilazione APK Android (Docker + Gradle)
│   └── backup_db.sh             # Backup automatico PostgreSQL
├── docker-compose.yml
├── start_dev.sh                 # Avvio ambiente dev locale
├── deploy_dev.sh                # Deploy su server DEV (192.168.178.133)
└── deploy.sh                    # Deploy su server PROD (192.168.178.132)
```

## Setup & Comandi

### Sviluppo Locale
```bash
./start_dev.sh                # Avvia PG (5433) + uvicorn (8000) + vite (5173) via tmux
```
- **Frontend**: http://localhost:5173
- **Backend API**: http://localhost:8000

### Deploy & Flusso Dev-First
1. **Deploy su DEV** (`192.168.178.133`):
   ```bash
   ./deploy_dev.sh
   ```
   Verifica e test su: `http://192.168.178.133:3000`
2. **Promozione su PROD** (`192.168.178.132`):
   ```bash
   ./deploy.sh
   ```
   Disponibile su: `https://thof.crickethouse.mywire.org`

### Compilazione App Android (APK)
```bash
./scripts/build_android_apk.sh
```
Compila l'APK nativo in `releases/apk/thof.apk` pronto per l'installazione su dispositivi mobili.

### Backup & Disaster Recovery Offsite (GitHub Privato)
Il sistema include una procedura automatizzata di backup remoto cifrato su repository privato GitHub:
- **Esecuzione backup immediato**:
  ```bash
  ./scripts/backup_offsite_github.sh
  ```
  Esegue il dump PostgreSQL, archivia la cartella `/app/uploads` (loghi, sponsor, allegati), cifra entrambi i file con **OpenSSL AES-256-CBC** (usando la chiave del server) e carica gli archivi cifrati su GitHub (`andmor8277/thof-backups`), applicando la rotazione automatica (ultimi 14 giorni).
- **Disaster Recovery / Ripristino**:
  ```bash
  ./scripts/restore_offsite_github.sh               # Ripristina l'ultimo backup disponibile
  ./scripts/restore_offsite_github.sh backup-TAG    # Ripristina un backup specifico
  ```
- **Attivazione Backup Automatico Notturno (ore 03:00)**:
  ```bash
  ./scripts/setup_backup_cron.sh
  ```

## Accesso

- **Produzione**: https://thof.crickethouse.mywire.org
- **Sviluppo (DEV)**: http://192.168.178.133:3000
- **Locale**: http://localhost:5173

## 📦 Release

<!-- RELEASE_INFO -->
La versione attuale è **v7.27.7**.

Leggi il [CHANGELOG](CHANGELOG.md) per tutte le novità delle release.

> Le sezioni "Novità" qui sotto le scrive `release.sh` a ogni rilascio, insieme alla riga della
> versione. Se ne vedi una mancante, quel meccanismo si è rotto: c'è
> `scripts/test/test_readme_release.sh` che diventa rosso proprio per questo.

























### 🎉 Novità v7.27.7 (2026-12-24)

- Fix login app: il filtro App Links intercettava anche l'URL di authorize (l'app si riapriva invece del browser); ora intercetta solo il ritorno di Google
### 🎉 Novità v7.27.6 (2026-12-24)

- Login mobile: App Links verificati per il ritorno da Google OAuth (l'app si apre dal redirect, senza pagina browser bloccata da Chrome) + cache Gradle persistente
### 🎉 Novità v7.27.5 (2026-12-24)

- Convocazioni: export PDF e JPEG della singola gara dal pannello della gara (stesso documento del foglio intero, nome file con la data della gara)
### 🎉 Novità v7.27.4 (2026-12-20)

- Panoramica: tutte le gare in programma (la finestra sulla prima gara nascondeva il resto) e casa/trasferta delle gare di torneo decisa dal campo (prima: sempre In casa)
### 🎉 Novità v7.27.3 (2026-12-20)

- Convocazioni tornei: la lista bloccata comanda su chi si convoca (modal e foglio weekend, backend compreso); il modal si apre in sola lettura sulle gare gia' nel foglio del weekend e il pulsante Convoca si spegne con il motivo
### 🎉 Novità v7.27.2 (2026-12-15)

- Convocazioni: le gare di torneo stanno DENTRO il foglio del weekend (riga con tornei_gara_id su convocazione_gare, guardia anti-doppio-foglio, cascade sul figlio)
### 🎉 Novità v7.27.1 (2026-12-15)

- Convocazioni: il mister convoca le gare di torneo del weekend dalla pagina Convocazioni (chip viola, stesso modal della pagina Tornei, fogli separati per gara)
### 🎉 Novità v7.27.0 (2026-12-15)

- Weekend: le gare di torneo nelle date del weekend entrano in programmazione (endpoint /weekend/{id}/gare-torneo, sezione UI in sola lettura, PDF calendario completo)
### 🎉 Novità v7.26.2 (2026-12-10)

- Sicurezza: hardening completo da audit (isolamento multi-tenant, RBAC, revoca JWT server-side, cifratura AES-256-GCM, PyJWT+bcrypt, CORS PROD, porta 8000 loopback, postMessage origin)
### 🎉 Novità v7.26.1 (2026-12-10)

- Sicurezza: security headers (X-Frame-Options, X-Content-Type-Options, X-XSS-Protection) su tutte le pagine — nginx non li eredita nei location con add_header propri, le pagine SPA ne erano prive; aggiunta la batteria di penetration test (45 asserzioni)
### 🎉 Novità v7.26.0 (2026-12-09)

- Sicurezza: la sessione del browser vive in un cookie httpOnly (thof_session) — il JWT non è più in localStorage dove qualunque script iniettato lo leggerebbe; nuovo POST /auth/logout che chiude davvero la sessione (prima il JWT restava valido 30 giorni); APK invariato con Bearer
### 🎉 Novità v7.25.0 (2026-12-09)

- Mobile: PWA installabile dal browser (manifest, icone PNG per Android e iOS) e input sempre a 16px sul touch — niente zoom di iOS al focus, ora anche su tablet
### 🎉 Novità v7.24.0 (2026-12-09)

- Giro A - UX browser classico: login con Google primario e credenziali richiudibili (chiuse di default, le apre chi ne ha bisogno), toast e conferme condivise al posto degli alert/confirm nativi, titolo della pagina per rotta
### 🎉 Novità v7.23.0 (2026-12-09)

- Torneo interno: pagina dedicata con le squadre estratte, risultati e classifica; si rientra dai chip del Registro e si elimina dalla pagina
### 🎉 Novità v7.22.0 (2026-12-07)

- Torneo del giorno: dal registro presenze a squadre equilibrate e calendario andata, con portieri uno per squadra e bilanciamento sulle schede valutative
### 🎉 Novità v7.21.0 (2026-12-07)

- Schede Valutative: colonna Giocatore fissa durante lo scroll, filtro per gruppi, export PDF e JPEG
### 🎉 Novità v7.20.0 (2026-12-03)

- Lavagna: gli elementi che la lavagna non sa dipingere si conservano e vengono dichiarati con un avviso sulla card; tolte dall'APK le due lavagne morte
### 🎉 Novità v7.19.0 (2026-12-03)

- Lavagna: penna a mano libera e testo scritto direttamente sul campo; SchedaGiocatore leggibile sul telefono e modifiche non salvate che non si perdono
### 🎉 Novità v7.18.0 (2026-12-02)

- Data uscita giocatore: togliere un ragazzo dalle liste senza perdere il suo storico
### 🎉 Novità v7.17.0 (2026-11-30)

- PDF allenamenti: gli elementi escono alla scala della lavagna che il mister ha sullo schermo, non di una lavagna da 800 px
### 🎉 Novità v7.16.0 (2026-11-30)

- Allenamenti: copia l'allenamento completo di un altro giorno. Tornei: l'amministratore col tendino su una categoria vede quella categoria
### 🎉 Novità v7.15.0 (2026-11-25)

- Tornei: il menu a tendina delle categorie non e' di chi non le vede tutte
### 🎉 Novità v7.14.0 (2026-11-25)

- Il calendario gare di un torneo ora lo scrive chi quel torneo lo vede: il mister delle categorie iscritte, non qualunque mister. Orari senza secondi anche in home page, e tornei.categoria_id diventa davvero nullable come il modello dichiarava
### 🎉 Novità v7.13.0 (2026-11-24)

- Etichette dei pulsanti di export allineate: "Ambito (PDF)" / "Ambito (immagine)"; bundle 762 KB piu' leggero (font che pdf.js non chiede mai)
### 🎉 Novità v7.12.0 (2026-11-24)

- **Esporta JPEG** accanto a "Esporta PDF" sui documenti che finiscono in chat: foglio di convocazione, calendario tornei, programmazione weekend (5 pulsanti su 3 pagine). È **l'immagine dello stesso PDF**, generata dai byte che jsPDF sta per scrivere: il documento si costruisce una volta sola, quindi l'immagine non può divergere dal PDF
- **Pagine multiple in un'immagine sola**, impilate, con sfondo bianco obbligatorio (la JPEG non ha l'alpha: senza, lo sfondo esce nero e il foglio in chat è illeggibile)
- **Mai su Liste Tornei** (roster con codice fiscale) **né su Certificati Medici** (dati sanitari): è un'asserzione sul codice, quindi cade se qualcuno li aggiunge senza che la decisione l'abbia presa il titolare
- Il test confronta il **quadro** della JPEG con il riquadro d'inchiostro dello stesso PDF reso da poppler (renderer indipendente), non le dimensioni del canvas

### 🎉 Novità v7.11.0 (2026-11-24)

- **Registro presenze in verticale sul telefono**: si apre sui giorni di allenamento della categoria (3 caselle invece del mese intero), senza obbligare a ruotare il dispositivo
- **La settimana a cavallo la calcola Postgres** con la regola ISO del giovedì: il 30 novembre legge e scrive il 30 novembre, non il 30 dicembre
- **Il foglio di stampa mantiene le colonne del mese** anche quando lo schermo è in vista settimana

### 🎉 Novità v7.10.0 (2026-11-23)

- **Foglio PDF di convocazione anche dal modal del torneo**, stesso modulo di quello del weekend: chi lo riceve in chat non ha modo di sapere quale dei due ha in mano
- **Calendario gare e convocazioni dei tornei ai mister**, con un gate separato dalla sola lettura dell'amministratore

### 🎉 Novità v7.9.0 (2026-11-23)

- **Liste Tornei e Convocazioni Tornei anche nella barra laterale e nel menu del telefono**: esistevano solo nelle card della pagina di scelta, e chi non le vedeva pensava non esistessero

### 🎉 Novità v7.8.1 (2026-11-20)

- **Il PDF dei tornei esce solo con il calendario**: la lista giocatori resta in Liste Tornei, dove chi stampa ha verificato il codice fiscale. Quei quattro pulsanti non hanno il lucchetto GDPR, e un calendario con dentro i nomi dei ragazzi sarebbe la scorciatoia per portarli fuori in un file che finisce in chat agli organizzatori

### 🎉 Novità v7.8.0 (2026-11-20)

- **Migrazioni: via la `CREATE` di un indice che un blocco più avanti droppava**, e che su PROD falliva `UniqueViolation` a ogni avvio. Un warning che sembra un guasto grosso ed è rumore, e il rumore nei log di migrazione è il posto dove un guasto vero si nasconde

### 🎉 Novità v7.7.0 (2026-11-20)

- **Un torneo iscrive N categorie e produce un foglio giocatori per categoria**: la verità sta in `tornei_categorie`, non in `tornei.categoria_id`
- **La gara di torneo deve dichiarare la categoria** quando le iscritte sono più d'una: riceve un 400 invece di vedersene assegnata una a caso, perché finirebbe nel foglio sbagliato

### 🎉 Novità v7.6.0 (2026-11-20)

- **Tornei di stagione**: calendario gare, Lista Tornei che **nasce insieme al torneo** (se dipendesse da un passaggio manuale il file da consegnare non verrebbe prodotto), ruoli sulle liste
- **Codici fiscali rimasti in chiaro cifrati** e `create_all` spostato dentro `run_migrations()` sotto la advisory lock: con 4 worker, alla prima creazione di una tabella correvano tutti sulla stessa sequenza

### 🎉 Novità v7.5.0 – v7.5.2 (2026-11-16)

- **Avviso di aggiornamento dell'APK dentro l'app**, letto dalle GitHub Releases. Il numero di build passa nel body della release come commento HTML, perché la Release API di GitHub un campo `versionCode` non lo espone: senza di esso una rebuild ripubblicata sotto lo stesso tag non veniva mai proposta
- Corretti i testi invisibili sui menu a tendina e la comparsa del marcatore interno nelle note dell'avviso

### 🎉 Novità v7.4.0

- **App Mobile Android Nativa (`thof.apk`)**: Compilazione nativa con Capacitor 8 in ambiente containerizzato Docker, gestione transizione fluida con Google OAuth e intent URI, generazione file APK pronto per il download e l'installazione.
- **Convocazioni - Box Giocatori Non Convocati**: Nuovo pannello interattivo per visualizzare in tempo reale tutti i ragazzi non convocati, con modalità a scelta tra "Tutto il weekend" e "Gara attiva", filtri per gruppo, ricerca rapida, indicatori di disponibilità/assenze/esclusioni e pulsante rapido `+ Convoca` per l'inserimento istantaneo in distinta.
- **Convocazioni - Filtri per Gruppo e Dettagli Slot**: Selettore convocati con filtri a pillola per gruppo con conteggio dinamico; slot di gara arricchiti con badge ruolo, gruppo, presenze/assenze settimanali, convocazione in altre gare e stato del certificato medico.
- **Convocazioni - PDF Compatto a 1 Singola Pagina**: Impaginazione ottimizzata per mantenere fino a 3 o 4 gare su una sola pagina A4 orizzontale, visualizzazione a colonna singola fino a 20 convocati per gara, colonna `#` ridotta a 4.5mm e nomi a larghezza piena senza a capo.
- **Flusso di Lavoro Obbligatorio Dev-First**: Codifica del ciclo di sviluppo con passaggio e validazione preventiva obbligatoria su server DEV (`192.168.178.133`) prima di qualsiasi rilascio in produzione.

### 🎉 Novità v7.3.0

- **Robustezza e Isolamento Multi-tenant**: Rafforzamento della sicurezza con verifica rigorosa di `societa_id` su tutte le tabelle ed endpoint backend.
- **Indici DB e Ottimizzazioni Performance**: Creazione di indici mirati su PostgreSQL per accelerare il caricamento del registro presenze, anagrafiche e gare.
- **Controlli Automatici Convocazioni**: Rilevamento automatico di certificati medici scaduti o assenti con alert visivi; rilevamento e avviso se un atleta è già convocato in un'altra gara dello stesso weekend; selezione multipla dei mister per gara con checkbox.

### Novità v7.0.0 (Major Release)

- **Design System Light**: tema chiaro globale, titoli a doppio colore leggibili, pulizia residui dark in tutte le view
- **Panoramica Prossima Gara Unificata**: sezione Home unica per la prossima gara
- **Convocazioni Attivo/Storico/Mister**: separazione viste e gestione per ruolo
- **Scheda Allenamento per Gruppo Agonistica**: metriche GPS a livello di gruppo
- **GDPR CF**: gestione dati sensibili del codice fiscale

### 🎉 Novità v6.0.0 (Major Release)

- **Sicurezza Repository Ripulita**: Rimossi tutti i segreti (password, chiavi AES, token) dalla storia di GitHub, incluso `.env`, `.env.dev`, `.env.prod`, `__pycache__` e documenti di sessione
- **Tag Storici Riscritti**: I vecchi tag (v1.0.0 → v5.3.0) contenenti credenziali sono stati eliminati; v5.4.0 e v5.5.0 riscritti su commit puliti
- **Pre-commit Hook di Sicurezza**: Blocca automaticamente commit con file `.env` o stringhe di credenziali reali (`scripts/git-hooks/pre-commit`), attivo su locale, dev e prod
- **Secret Scan**: `scripts/git-hooks/secrets.lst` (gitignored) contiene i segreti da bloccare nei commit
- **Multi-tenant Hardening**: Isolamento dati tra società completato, check `societa_id` in tutti i router
- **Crittografia PII**: Codice fiscale e telefoni genitori cifrati con pgcrypto AES
- **JWT 60 min**: Token di accesso con scadenza, password policy forte (8+ char, maiuscole, minuscole, numeri, simboli)

### Novità v5.4.0

- **Report Individuale in Reportistica**: Nuovo report dettagliato per giocatore con selezione giocatore, stats stagionali (presenze/assenze/doppie/weekend mancati), dettaglio mensile, doppie convocazioni, partite weekend con stato convocato/non convocato/non presente
- **Non Presente in Convocazioni**: Toggle per segnare un giocatore come "non presente" nella convocazione, con persistenza DB, visualizzazione UI (rosso barrato), e PDF export
- **Stagione Dinamica da DB**: La stagione è letta dal database (`categoria.stagione`) invece che calcolata dalla data corrente, in tutte le pagine (Allenatori, Home, Infermeria, Scelta, SchedaGiocatore, FormOnlineIscrizione)
- **Parent Categories Escluse**: Le categorie genitore (Agonistica, Scuola Calcio) sono escluse dai conteggi attivi e dalle liste categorie dove solo i figli contano
- **Renaming**: "Gestione Squadra" → "Gestione Squadre", sezioni Home aggiornate (Allenatori→Gestione Squadra, Segreteria→Gestione Segreteria, Responsabili→Gestione Responsabili, Infermeria→Gestione Infermeria)
- **Report Annuale**: Usa `data_inizio_stagione` / `data_fine_stagione` invece degli ultimi 12 mesi
- **Endpoint Pubblico**: `GET /persone/public/categoria/{id}` per accesso pubblico alla stagione della categoria

### Novità v5.3.0

- **Open Day Completo**: Form preiscrizione con date prova (chip selector), documenti (nulla osta, certificato medico con scadenza), contatti genitori (tel/email papà e mamma), toggle iscrizione/disiscrizione bidirezionale, terminologia "In Prova"
- **Campi a Metà**: Split field assignment — un campo (tipo ≥ 7) può essere diviso in "Metà A" e "Metà B" assegnabili a categorie diverse; chip singolo con dropdown menu
- **Planning Eventi**: Calendario settimanale nella pagina categoria (Scelta.vue) con eventi (sospensione, vacanza, evento, festa, gara), visualizzazione assegnazioni spogliatoi e campi per giorno
- **Redirect Login per Ruolo**: Segreteria → /segreteria, Infermeria → /infermeria, Dirigente/Mister → categoria assegnata (o pagina default se multiple)
- **Settimana Tipo**: Template assegnazioni spogliatoi/campi applicabile a una settimana intera con un click
- **Stagione Persistente**: Salvata in localStorage, ricaricata all'avvio, aggiornata al cambio società
- **Ruoli**: Aggiunti `segreteria` e `infermeria` con accesso diretto alle rispettive pagine

### Novità v5.2.0

- **Infortuni DB-backed**: Registro infortuni persistente nel database, condiviso tra tutti gli utenti
- **Auto-scadenza**: `data_fine` calcolata automaticamente come `data_inizio + giorni_assenza`; l'infortunio passa da "Attivi" a "Storico" quando scade
- **Storico permanente**: Tab dedicata per consultare tutti gli infortuni chiusi o scaduti
- **Eliminazione**: Pulsante cestino per rimuovere inserimenti errati
- **Chiusura manuale**: Pulsante ✓ per chiudere anticipatamente un infortunio
- **Infermeria Hub**: Nuova pagina hub con conteggio infortunati attivi e link a certificati e infortuni

### Novità v5.1.0

- **Security Hardening**: Cross-tenant isolation, Pydantic models, XSS sanitization, CSP, CORS cleanup, GDPR sessionStorage, password policy, token 60min, axios 401 interceptor, viewport accessibility, noopener, model_dump, ruoli da /auth/me, codice_fiscale rimosso, SW cache fix, super_admin multi-società

### Novità v5.0.0

- **Convocazioni Redesign Completo**: Nuova griglia giocatori 7 colonne con slot cliccabili, player picker modale con ricerca in tempo reale, contatore assegnati per gara
- **PDF Convocazioni Editorial Style**: Layout match-day program con header dark, card gare con ombre, griglia info a 2 colonne, righe giocatori con badge numerati, sezione note amber, footer stagione
- **Weekend Gare**: Sidebar con weekend disponibili, creazione convocazione da weekend con partite pre-caricate

### Novità v4.0.0

- **Lavagna Tattica Riscritta**: TacticalBoard.vue dedicato con coordinate percentuali (0-100), 3 modalità campo (intero, metà, vuoto), undo/redo completo, drag & drop, resize frecce con handle, pannello modifica colore, auto-switch tool dopo piazzamento
- **Catalogo Esercizi con Anteprima**: Miniatura campo da calcio con elementi visualizzati per ogni esercizio
- **Segreteria Panoramica**: Nuova pagina panoramica categoria con statistiche e pagina dettagli iscritti
- **Autorizzazione Backend**: Controllo permessi su save_allenamento (admin/super_admin/mister)
- **Layout Full-Width**: Pagine Allenamenti e Catalogo occupano tutta la larghezza
- **Bug Fix**: Primo oggetto modificabile, click day chip funzionante, gomma elimina tutti i tipi, frecce resize corretto

### Novità v3.1.0

- **Sistema Pagamenti Completo**: Tabella pagamenti in Segreteria (Totale, Iscrizione, Rate 1-4, Saldo, Rimane), campi editabili inline con calcolo automatico
- **Scheda Giocatore**: Vista completa con dati personali, contatti, genitori, anamnesi, equipaggiamento, pagamenti e stampa PDF
- **Form Preiscrizione Online**: Il segretario genera un link precompilato che i genitori possono compilare online
- **Eliminazione Giocatori**: Bottone cestino in Segreteria con conferma
- **Aggiornamento Parziale Backend**: Solo i campi inviati vengono modificati, campi vuoti gestiti come NULL

### Novità v2.1.0

- **Catalogo Esercizi**: Nuovo sistema per salvare e riutilizzare esercizi
- **Dialog Selezione Multipla**: Possibilità di scegliere quali esercizi salvare nel catalogo
- **Permessi**: SuperAdmin può eliminare tutti gli esercizi, utenti normali solo i propri
- **Pulsante "Salva nel Catalogo"**: Nuovo pulsante nella toolbar per salvare esercizi

### Novità v2.0.0

- **Mobile Optimizations**: Menu hamburger responsive, scroll automatico, messaggio rotazione dispositivo
- **PDF Export**: Nuovo sistema con header due loghi, categoria in oro, ottimizzato per smartphone
- **Security**: Rimozione file sensibili (.env) dal repository Git
- **Bug Fixes**: Grafica coni aggiornata, elementi mancanti nell'export PDF

---

**Come creare una release:**

```bash
# Minor release (es. 1.0.0 → 1.1.0)
./release.sh minor "Descrizione novità"

# Major release (es. 1.0.0 → 2.0.0)
./release.sh major "Grandi novità"
```

Le release vengono salvate nella cartella `releases/vX.X.X/` per i rollback.

---

## Credenziali

Le credenziali sono configurate nel database. Contattare l'amministratore per l'accesso.

## Sicurezza

- **Nessun segreto nel repository**: file `.env` sono gitignored, mai committati
- **Pre-commit hook**: `scripts/git-hooks/pre-commit` blocca commit con `.env` o segreti
- **Crittografia PII**: codice fiscale e telefoni genitori cifrati con pgcrypto AES
- **JWT**: token HS256 con scadenza 60 minuti
- **Password policy**: 8+ caratteri, maiuscola, minuscola, numero, simbolo
- **bcrypt**: hash password con salting automatico
- **Rate limiting**: slowapi per-worker, endpoint pubblici PII a 5/min
- **Multi-tenant**: ogni risorsa filtrata per `societa_id`

## Funzionalità

### Gestione Categorie
- ✅ Creazione/modifica/eliminazione categorie
- ✅ Campo anno di nascita (es. 2014)
- ✅ Campo stagione calcistica (es. 2025 per 2025/2026)
- ✅ Giorni di allenamento
- ✅ Categoria speciale **Portieri** (cross-year)
- ✅ Colori distintivi per Mister (rosso) e Dirigenti (blu)

### Registro Presenze
- ✅ Registro con codici: X (presente), P (permesso), R (recupero), A (assente), AG (assente giustificato), AI (infortunio)
- ✅ Statistiche mensili e totali
- ✅ Raggruppamento per gruppi di allenamento

### Dati & Matricole
- ✅ Tabella giocatori completa (nome, cognome, nr. maglia, data nascita, sesso, comune nascita, residenza, via, codice fiscale, telefono, matricola, scadenza certificato, gruppo)
- ✅ Ricerca per nome, cognome o matricola
- ✅ Filtro per gruppo di allenamento
- ✅ CRUD completo: creare, modificare, eliminare giocatori
- ✅ Generazione automatica **Codice Fiscale** da dati anagrafici (nome, cognome, data nascita, sesso, comune di nascita)
- ✅ Evidenziazione righe con certificato scaduto (arancione)
- ✅ Protezione **GDPR**: dati sensibili (CF, telefono, data nascita) nascosti dietro password

### Allenamenti (Lavagna Tattica)
- ✅ Campo da calcio realistico con percentuali
- ✅ **Libreria oggetti sportivi** (3 set):
  - Set 1: Palloni, Coni, Paletti, Bandierine, Dischi, Anelli, Scale, Porte
  - Set 2: Ostacoli, Telai, Attrezzi fitness, Palloni sport vari
  - Set 3: Barre, Griglie, Piattaforme
- ✅ **Frecce tattiche calcio** (5 tipi):
  - Passaggio (linea continua)
  - Conduzione palla (tratteggiata)
  - Combinazione a muro (bidirezionale)
  - Tiro in porta (spessa)
  - Movimento senza palla (termina con pallino)
- ✅ Frecce ruotabili, allungabili, ondolabili
- ✅ Personalizzazione colore frecce
- ✅ **Catalogo Esercizi**: Salva, riutilizza e condividi esercizi tra allenatori
- ✅ **Filtro Focus**: Filtra esercizi per tipo (tecnica, tattica, fisico, ecc.)

### Convocazioni
- ✅ Creazione e gestione convocazioni multiple per evento
- ✅ Assegnazione giocatori con posizione in lista
- ✅ Dettagli gara (data, ora, campo, indirizzo, appuntamento)
- ✅ Dati mister con cellulare
- ✅ Note per la convocazione
- ✅ **Esportazione PDF** professionale

### Liste Tornei
- ✅ Creazione di più liste per categoria (es. una per torneo)
- ✅ Selezione giocatori con ricerca
- ✅ Colonne selezionabili: data nascita, sesso, comune nascita, residenza, via, codice fiscale, matricola, nr. maglia, telefoni, email, scadenza certificato, gruppo
- ✅ **Esportazione PDF** con le colonne scelte

### Stagioni Calcistiche
- ✅ Impostazione stagione corrente per tutte le categorie
- ✅ **Inizio/Fine Stagione** globali (valgono per tutte le categorie)
- ✅ Stagione corrente visualizzata nella navbar
- ✅ Archiviazione stagione a fine anno
- ✅ Visualizzazione stagioni passate (solo admin)
- ✅ Ripristino stagione archiviata

### Amministrazione
- ✅ Gestione utenti e permessi
- ✅ Assegnazione categorie agli utenti (mister/dirigente/admin)
- ✅ Ruolo admin con funzionalità avanzate

### Infermeria
- ✅ **Registro Infortuni**: persistente in DB, condiviso tra tutti gli utenti
- ✅ **Auto-scadenza**: infortunio attivo finché `data_fine >= oggi`, poi passa in storico
- ✅ **Storico permanente**: tab dedicata per infortuni chiusi o scaduti
- ✅ **Eliminazione**: rimozione inserimenti errati con conferma
- ✅ **Chiusura manuale**: chiusura anticipata dell'infortunio
- ✅ **Conteggio attivi**: visibile dalla home Infermeria

## Database

### Schema Categorie

```sql
categorie (
  id SERIAL PRIMARY KEY,
  nome VARCHAR(100),
  anno INTEGER,
  stagione INTEGER,
  giorni VARCHAR(20),
  is_portieri INTEGER DEFAULT 0,
  is_archiviata INTEGER DEFAULT 0,
  data_inizio_stagione DATE,
  data_fine_stagione DATE,
  societa_id INTEGER REFERENCES societa(id)
)
```

### Schema Persone

```sql
persone (
  id SERIAL PRIMARY KEY,
  nome VARCHAR(100),
  cognome VARCHAR(100),
  gruppo_id INTEGER,
  categoria_id INTEGER,
  data_nascita DATE,
  codice_fiscale VARCHAR(16),
  tel_papa TEXT,
  tel_mamma TEXT,
  matricola VARCHAR(50),
  numero_maglia INTEGER,
  scadenza_certificato DATE
)
```

## API Endpoints

### Auth
| Metodo | Endpoint | Descrizione |
|--------|----------|-------------|
| POST | `/auth/token` | Login |
| GET | `/auth/me` | Info utente corrente |
| GET | `/auth/utenti` | Lista utenti (admin) |
| POST | `/auth/utenti` | Crea utente (admin) |
| PUT | `/auth/utenti/:id` | Modifica utente (admin) |
| DELETE | `/auth/utenti/:id` | Elimina utente (admin) |

### Categorie
| Metodo | Endpoint | Descrizione |
|--------|----------|-------------|
| GET | `/categorie/` | Lista categorie attive |
| POST | `/categorie/` | Crea categoria |
| PUT | `/categorie/:id` | Modifica categoria |
| DELETE | `/categorie/:id` | Elimina categoria |

### Persone
| Metodo | Endpoint | Descrizione |
|--------|----------|-------------|
| GET | `/persone/` | Lista persone per categoria |
| POST | `/persone/` | Crea persona |
| PUT | `/persone/:id` | Modifica persona |
| DELETE | `/persone/:id` | Elimina persona |

### Registro
| Metodo | Endpoint | Descrizione |
|--------|----------|-------------|
| GET | `/registro/mese/:catId/:anno/:mese` | Presenze mese |
| POST | `/registro/` | Inserisci/modifica presenza |

### Allenamenti
| Metodo | Endpoint | Descrizione |
|--------|----------|-------------|
| GET | `/allenamenti/` | Lista allenamenti |
| GET | `/allenamenti/giorno/:catId/:data` | Dettagli giorno |
| POST | `/allenamenti/` | Salva allenamenti |
| GET | `/allenamenti/catalogo-new` | Lista esercizi dal catalogo |
| POST | `/allenamenti/catalogo-new` | Salva esercizio nel catalogo |
| DELETE | `/allenamenti/catalogo-new/:id` | Elimina esercizio (con permessi) |
| GET | `/allenamenti/focus-list` | Lista focus disponibili |

### Convocazioni
| Metodo | Endpoint | Descrizione |
|--------|----------|-------------|
| GET | `/convocazioni/` | Lista convocazioni |
| GET | `/convocazioni/:id` | Dettagli |
| POST | `/convocazioni/` | Crea |
| PUT | `/convocazioni/:id` | Modifica |
| DELETE | `/convocazioni/:id` | Elimina |

### Società
| Metodo | Endpoint | Descrizione |
|--------|----------|-------------|
| GET | `/societa/` | Lista società |
| GET | `/societa/:id` | Dettagli |
| POST | `/societa/` | Crea (super_admin) |
| PUT | `/societa/:id` | Modifica |

## Multi-Società

Il sistema supporta la **gestione di più società sportive** con dati isolati.

### Ruoli Utente

| Ruolo | Descrizione |
|-------|-------------|
| super_admin | Accesso completo a TUTTE le società |
| admin | Accesso alla propria società assegnata |
| mister | Accesso alle proprie categorie assegnate |
| dirigente | Accesso in sola lettura alle statistiche |
| segreteria | Accesso diretto a Segreteria (gestione iscritti, pagamenti, Open Day) |
| infermeria | Accesso diretto a Infermeria (certificati, infortuni) |

### Funzionalità

- ✅ **SuperAdmin**: crea/modifica tutte le società
- ✅ **Admin locale**: modifica solo la propria società
- ✅ **Isolamento dati**: utenti, categorie, giocatori associati a società
- ✅ **Tema dinamico**: colori società applicati a tutte le pagine

## Workflow Stagioni

1. **Inizio stagione** (settembre): Admin clicca "Imposta Stagione" (anno + date inizio/fine)
2. **Durante stagione**: utilizzo normale
3. **Fine stagione** (giugno): Admin clicca "Archivia Stagione"
4. Le categorie passano in "Stagioni Passate"
5. Ricomincia da 1 con la nuova stagione

## Licenza

MIT
