// Legge il roster dal PDF 2 (export dell'app) con pdftotext -layout e lo convalida.
// Nessuna trascrizione a mano: se il parsing non torna, il programma muore dicendo perche'.
const { execFileSync } = require('child_process');

// L'export dell'app da cui leggere i ragazzi: NESSUN default. Prendere "l'ultimo file che capita"
// e' il modo in cui si compila una lista bloccata con il roster della settimana scorsa, che a schermo
// sembra giusto e in mano all'organizzatore e' falso.
const SORGENTE = process.argv[2] || process.env.THOF_LISTA_ESPORT || '';
if (!SORGENTE) {
  console.error('PREREQUISITO: manca il PDF esportato dall\'app (Lista Tornei). Darlo come argomento o con THOF_LISTA_ESPORT');
  process.exit(1);
}

const testo = execFileSync('pdftotext', ['-layout', SORGENTE, '-'], { encoding: 'utf8' });

const atleti = [];
const scarti = [];
// il piede del foglio porta una data che NON e' di un ragazzo: "Esportato il 30/11/2026"
const piedi = testo.split('\n').filter(r => /^\s*Esportato il\s/.test(r));
for (const riga of testo.split('\n')) {
  if (/^\s*Esportato il\s/.test(riga)) continue;
  // #  Cognome  Nome  GG/MM/AAAA  M|F  Comune
  // Il cognome puo' contenere spazi (un cognome doppio), il nome pure. Il discrimine vero e' la data.
  const m = riga.match(/^\s*(\d{1,2})\s+(.+?)\s+([A-Za-zÀ-ÿ'’]+)\s+(\d{2}\/\d{2}\/\d{4})\s+([MF])\s+(.+?)\s*$/);
  if (!m) {
    if (/\d{2}\/\d{2}\/\d{4}/.test(riga)) scarti.push(riga.trim());
    continue;
  }
  const [, n, cognome, nome, data, sesso, comune] = m;
  atleti.push({ n: Number(n), cognome, nome, data, sesso, comune });
}

// --- convalide: un errore qui significa che il PDF viene letto male, non che l'app sbaglia ---
function pretende(cond, msg) {
  if (!cond) { console.error('PREREQUISITO: ' + msg); process.exit(1); }
}
pretende(atleti.length > 0, 'nessuna riga atleta riconosciuta dal parsing');
// il piede del foglio deve esserci e dire quando l'export e' stato fatto: e' l'unica prova
// che il roster che sto copiando non e' stantio, visto che da qui il DB non e' raggiungibile
pretende(piedi.length === 1, 'il piede "Esportato il ..." deve esserci una sola volta, trovato ' + piedi.length);
const dataExport = (piedi[0].match(/Esportato il\s+(\d{2}\/\d{2}\/\d{4})/) || [])[1];
pretende(!!dataExport, 'il piede non dichiara una data leggibile: ' + JSON.stringify(piedi[0]));
pretende(scarti.length === 0, 'ci sono righe con una data che il parsing NON ha letto:\n  ' + scarti.join('\n  '));
pretende(atleti.every((a, i) => a.n === i + 1),
  'i numeri di riga non sono 1..' + atleti.length + ' in ordine: ' + atleti.map(a => a.n).join(','));
pretende(new Set(atleti.map(a => a.cognome + '|' + a.nome)).size === atleti.length,
  'cognome+nome duplicati: il parsing ha spezzato male un nome');
pretende(atleti.every(a => /^[A-ZÀ-Ÿ][A-Za-zÀ-ÿ'’ ]+$/.test(a.cognome.trim())),
  'un cognome ha una forma sospetta: ' + atleti.filter(a => !/^[A-ZÀ-Ÿ][A-Za-zÀ-ÿ'’ ]+$/.test(a.cognome.trim())).map(a => JSON.stringify(a.cognome)).join(', '));
pretende(atleti.every(a => /^[A-ZÀ-Ÿ][a-zà-ÿ'’]+$/.test(a.nome.trim())),
  'un nome ha una forma sospetta: ' + atleti.filter(a => !/^[A-ZÀ-Ÿ][a-zà-ÿ'’]+$/.test(a.nome.trim())).map(a => JSON.stringify(a.nome)).join(', '));
// anno della data di nascita coerente con il torneo (2016) letto dall'intestazione
const annoTorneo = Number((testo.match(/-\s*(\d{4})\s*-\s*Pulcini/i) || [])[1]);
pretende(Number.isInteger(annoTorneo), 'anno del torneo non trovato nell\'intestazione del PDF');
pretende(atleti.every(a => a.data.slice(6) === String(annoTorneo)),
  'una data di nascita non e\' dell\'anno ' + annoTorneo + ': ' + atleti.filter(a => a.data.slice(6) !== String(annoTorneo)).map(a => a.cognome + ' ' + a.data).join(', '));
// coerenza mese/giorno (un 31/02 non e' un ragazzo, e' un parsing rotto)
pretende(atleti.every(a => {
  const [gg, mm, aa] = a.data.split('/').map(Number);
  const d = new Date(Date.UTC(aa, mm - 1, gg));
  return d.getUTCDate() === gg && d.getUTCMonth() === mm - 1 && d.getUTCFullYear() === aa;
}), 'una data di nascita non esiste nel calendario');

console.log(JSON.stringify({ annoTorneo, dataExport, conteggio: atleti.length, atleti }, null, 2));
