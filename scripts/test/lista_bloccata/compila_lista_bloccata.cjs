// Compila il modulo "LISTA BLOCCATA" dell'organizzatore scrivendo SOPRA il PDF originale:
// logo, titolo, sottotitolo, etichetta "Societa:", griglia esterna, righe orizzontali, zebra,
// numeri 1..20 e "Powered by" restano esattamente quelli di chi ha fatto il modulo.
//
// Le uniche cose del modulo che vengono cancellate sono le DUE linee verticali interne
// (x=274 e x=434) e le QUATTRO etichette di colonna: servono sei colonne al posto di quattro.
//
// Geometria NON a occhio: letta dal flusso di contenuto del PDF (oggetto 11, ASCII85 + Flate),
// cioe' i valori che ReportLab ha davvero scritto. Le larghezze di ogni stringa vengono MISURATE
// con font.widthOfTextAtSize e assertate dentro la propria colonna: se un cognome lungo non ci
// sta il programma muore, non stampa testo che esce dalla tabella.
const fs = require('fs');
const path = require('path');
const { PDFDocument, StandardFonts, rgb } = require('pdf-lib');
const CASA = process.env.HOME || process.env.USERPROFILE || '';

const MODULO = process.argv[2] || process.env.THOF_LISTA_MODULO ||
  path.join(CASA, 'Scaricati', 'Lista_Bloccata_The_Major_League.pdf');
// Il roster NON ha un default: arriva dall'export dell'app, letto da leggi_roster_lista_bloccata.cjs.
// Un percorso scritto a caso qui dentro significherebbe compilare il roster di un altro giro
// (nomi di ragazzi vecchi in un foglio che parte in chat: plausibile e falso)
const ROSTER = process.argv[3] || process.env.THOF_LISTA_ROSTER || '';
if (!ROSTER) { console.error('PREREQUISITO: manca il roster. Darlo come argomento 3 o con THOF_LISTA_ROSTER; lo produce leggi_roster_lista_bloccata.cjs, non va scritto a mano'); process.exit(1); }
const USCITA = process.argv[4] || process.env.THOF_LISTA_USCITA ||
  path.join(CASA, 'Scaricati', 'Lista_Bloccata_The_Major_League_compilata.pdf');
const SOCIETA = process.argv[5] || 'RedTigers 1957';

// --- costanti lette dal contenuto del modulo ---
const X_BORDO_SX = 50;
const X_BORDO_DX = 545.2756;
const X_DOPO_NUMERO = 84;              // linea dopo la colonna N: resta dov'e'
const VERT_DA_CANCELLARE = [274, 434]; // le due linee interne del modulo a 4 colonne
const Y_FONDO_CORPO = 142.0357;
const Y_TOP_CORPO = 602.0357;          // orizzontale sotto l'intestazione
const PASSO = 23;
const RIGHE = 20;
const Y_BASELINE = k => 610.0357 - PASSO * k;   // baseline dei numeri 1..20 gia' nel modulo
const BAR = { y0: 608.0357, y1: 631.0357 };     // barra viola dell'intestazione
const Y_HEAD = 615.0357;                         // baseline etichette di colonna
const Y_SOC = 647.0357;                          // baseline di "Societa:"
const LARGHETTE = 0.6;                           // spessore linee tabella

const VIOLA = rgb(0.419608, 0.184314, 0.639216);
const ZEBRA = rgb(0.945098, 0.925490, 0.972549);
const BIANCO = rgb(1, 1, 1);
const GRIGIO_LINEE = rgb(0.741176, 0.701961, 0.8);
const NAVY = rgb(0.062745, 0.125490, 0.247059);

const DIM_HEAD = 9.5;   // corpo etichette di colonna nel modulo
const DIM_DATI = 10;    // corpo dei numeri di riga nel modulo: i dati stanno allo stesso corpo
const DIM_SOC = 11;     // corpo di "Societa:"

const PAD = 8;          // rientro del testo dal bordo colonna, come fa il modulo con COGNOME/NOME

// Le sei colonne. N e il suo bordo a 84 non si toccano: i numeri 1..20 restano quelli del modulo.
const COL = [
  { k: 'cognome', etichetta: 'COGNOME', x0: 84, x1: 180, all: 'sinistra' },
  { k: 'nome', etichetta: 'NOME', x0: 180, x1: 266, all: 'sinistra' },
  { k: 'data', etichetta: 'DATA DI NASCITA', x0: 266, x1: 366, all: 'centro' },
  { k: 'sesso', etichetta: 'SESSO', x0: 366, x1: 416, all: 'centro' },
  { k: 'comune', etichetta: 'COMUNE DI NASCITA', x0: 416, x1: X_BORDO_DX, all: 'sinistra' },
];

function pretende(cond, msg) {
  if (!cond) { console.error('PREREQUISITO: ' + msg); process.exit(1); }
}

(async () => {
  const roster = JSON.parse(fs.readFileSync(ROSTER, 'utf8'));
  pretende(roster.conteggio === RIGHE, `il roster ha ${roster.conteggio} atleti, il modulo ne ha ${RIGHE}`);
  pretende(roster.atleti.every((a, i) => a.n === i + 1),
    'i numeri del roster non sono 1..' + RIGHE + ' in ordine');
  pretende(roster.atleti.every(a => String(a.n).length <= 2), 'un numero di riga ha piu\' di 2 cifre');

  const doc = await PDFDocument.load(fs.readFileSync(MODULO), { updateMetadata: false });
  pretende(doc.getPageCount() === 1, 'il modulo non e\' piu\' di una pagina: ' + doc.getPageCount());
  const page = doc.getPage(0);
  const { width, height } = page.getSize();
  pretende(Math.abs(width - 595.276) < 0.02 && Math.abs(height - 841.89) < 0.02,
    `la pagina non e' l'A4 del modulo: ${width}x${height}`);

  const bold = await doc.embedFont(StandardFonts.HelveticaBold);
  const w = (t, size) => bold.widthOfTextAtSize(t, size);

  // --- 1) cancella le due linee verticali interne, un tratto per riga ---
  // Il tratto si ferma DENTRO le orizzontali (che sono 0.6 e stanno sul bordo riga): se le
  // coprisse, la tabella resterebbe con due buchi su ogni riga e nessuno se ne accorgerebbe
  // leggendo il testo.
  for (const x of VERT_DA_CANCELLARE) {
    for (let k = 1; k <= RIGHE; k++) {
      const y0 = Y_TOP_CORPO - PASSO * k;
      pretende(y0 >= Y_FONDO_CORPO - 0.001, `riga ${k} fuori dalla tabella`);
      page.drawRectangle({
        x: x - 0.8, y: y0 + LARGHETTE / 2 + 0.05,
        width: 1.6, height: PASSO - LARGHETTE - 0.1,
        color: k % 2 === 0 ? ZEBRA : BIANCO,
      });
    }
  }

  // --- 2) cancella le quattro etichette di colonna ---
  // Un rettangolo viola DENTRO la barra: i quattro angoli arrotondati della barra (raggio 4)
  // restano intatti perche' il riempimento non ci arriva.
  page.drawRectangle({
    x: 56, y: 611, width: 545.2756 - 56 - 6.28, height: 17, color: VIOLA,
  });

  // --- 3) le nuove linee verticali, stesso colore e spessore di quelle del modulo ---
  for (const c of COL) {
    page.drawLine({
      start: { x: c.x1, y: Y_TOP_CORPO }, end: { x: c.x1, y: Y_FONDO_CORPO },
      thickness: LARGHETTE, color: GRIGIO_LINEE,
    });
  }

  // --- 4) le sei etichette di colonna, in bianco sulla barra viola ---
  const etichette = [{ testo: 'N\u00B0', x0: X_BORDO_SX, x1: X_DOPO_NUMERO, all: 'centro' },
    ...COL.map(c => ({ ...c, testo: c.etichetta }))];
  for (const e of etichette) {
    const larg = w(e.testo, DIM_HEAD);
    pretende(larg + 2 * 4 <= e.x1 - e.x0,
      `l'etichetta "${e.testo}" (${larg.toFixed(1)}pt) non sta nella colonna ${e.x0}..${e.x1}`);
    const x = e.all === 'centro' ? (e.x0 + e.x1) / 2 - larg / 2 : e.x0 + PAD;
    page.drawText(e.testo, { x, y: Y_HEAD, size: DIM_HEAD, font: bold, color: BIANCO });
  }

  // --- 5) i venti atleti, alla baseline dei numeri gia' stampati nel modulo ---
  const righeScritte = [];
  roster.atleti.forEach((a, i) => {
    const k = i + 1;
    const y = Y_BASELINE(k);
    pretende(y > Y_FONDO_CORPO && y < Y_TOP_CORPO, `baseline riga ${k} fuori dalla tabella: ${y}`);
    for (const c of COL) {
      const testo = String(a[c.k]).trim();
      pretende(testo.length > 0, `riga ${k}: campo ${c.k} vuoto`);
      const larg = w(testo, DIM_DATI);
      pretende(larg + 2 * 4 <= c.x1 - c.x0,
        `riga ${k}: "${testo}" (${larg.toFixed(1)}pt) non sta nella colonna ${c.k} (${c.x1 - c.x0}pt)`);
      const x = c.all === 'centro' ? (c.x0 + c.x1) / 2 - larg / 2 : c.x0 + PAD;
      page.drawText(testo, { x, y, size: DIM_DATI, font: bold, color: VIOLA });
    }
    righeScritte.push(a);
  });

  // --- 6) il campo "Societa:" del modulo, vuoto nel file originale ---
  const xSoc = 50 + w('Societa:', DIM_SOC) + 4;   // "Societa:" finisce a 92.79 nel modulo
  pretende(Math.abs(xSoc - 96.8) < 2.5, `il calcolo della posizione dopo "Societa:" e' fuori: ${xSoc}`);
  pretende(xSoc + w(SOCIETA, DIM_SOC) < X_BORDO_DX, 'il nome della societa' + ' uscirebbe dalla tabella');
  page.drawText(SOCIETA, { x: xSoc, y: Y_SOC, size: DIM_SOC, font: bold, color: NAVY });

  fs.writeFileSync(USCITA, Buffer.from(await doc.save()));
  console.log(JSON.stringify({
    uscita: USCITA, righe: righeScritte.length, societa: SOCIETA,
    colonne: etichette.map(e => e.testo),
  }, null, 2));
})().catch(e => { console.error('ERRORE: ' + (e && e.stack || e)); process.exit(1); });
