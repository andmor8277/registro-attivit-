// Riverifica il PDF COMPILATO rileggendolo da disco con pdftotext -bbox e confrontandolo
// parola per parola con roster.json. Se una riga e' vuota, un nome e' perso o un campo esce
// dalla sua colonna, questo programma muore: e' l'unico controllo che distingue "ho chiamato
// drawText" da "quel testo e' davvero nel foglio, al posto giusto".
const { execFileSync } = require('child_process');
const fs = require('fs');
const path = require('path');
const CASA = process.env.HOME || process.env.USERPROFILE || '';

const PDF = process.argv[2] || process.env.THOF_LISTA_USCITA ||
  path.join(CASA, 'Scaricati', 'Lista_Bloccata_The_Major_League_compilata.pdf');
const ROSTER = process.argv[3] || process.env.THOF_LISTA_ROSTER || '';
if (!ROSTER) { console.error("PREREQUISITO: manca il roster (argomento 3 o THOF_LISTA_ROSTER)"); process.exit(1); }
const SOCIETA = process.argv[4] || 'RedTigers 1957';
const ALTEZZA = 841.89;

const roster = JSON.parse(fs.readFileSync(ROSTER, 'utf8'));
const html = execFileSync('pdftotext', ['-bbox', PDF, '-'], { encoding: 'utf8' });
const parole = [...html.matchAll(/<word xMin="([\d.]+)" yMin="([\d.]+)" xMax="([\d.]+)" yMax="([\d.]+)">([^<]*)/g)]
  .map(m => ({ x0: +m[1], y0: +m[2], x1: +m[3], y1: +m[4], t: m[5] }));

let pass = 0, rossi = 0;
function ck(cond, etichetta, dettaglio) {
  if (cond) { pass++; console.log('  ok   ' + etichetta); }
  else { rossi++; console.log('  FAIL ' + etichetta + (dettaglio !== undefined ? '  -> ' + dettaglio : '')); }
}
const piatto = parole.map(p => p.t).join(' ');
// pdftotext spezza ogni parola: un cognome doppio e "RedTigers 1957" diventano due <word>. Confrontare
// parola per parola direbbe "dato perso" su un testo perfettamente presente, cosi' i valori si
// ricompongono per colonna (le parole escono in ordine di lettura) e si confrontano normalizzati.
//
// ATTENZIONE, l'ho sbagliato una volta: attribuire la parola alla colonna dal SUO CENTRO rende
// verde un campo che tracima nella colonna accanto (metta meta' dentro e meta' fuori, il centro
// resta dove deve). Qui la parola appartiene a una colonna solo se ci sta INTERA: un campo che
// esce dal bordo non viene attribuito, e l'attesa "quel testo e' in quella colonna" diventa rossa.
const normalizza = s => String(s).replace(/\s+/g, ' ').trim();
const TOLLERANZA = 1;   // pt: il rounding di pdftotext sul bbox
const testoInColonna = (paroleRiga, x0, x1) => paroleRiga
  .filter(p => p.x0 >= x0 - TOLLERANZA && p.x1 <= x1 + TOLLERANZA)
  .sort((a, b) => a.x0 - b.x0)
  .map(p => p.t).join(' ');
// Le parole di una riga che non stanno INTERE in nessuna colonna nota (N compresa): sono campi
// che tracimano, o testo finito per sbaglio dentro la tabella.
const COLONNE_NOTE = [[50, 84], [84, 180], [180, 266], [266, 366], [366, 416], [416, 545.28]];
const fuoriDaTutto = (paroleRiga) => paroleRiga.filter(p =>
  !COLONNE_NOTE.some(c => p.x0 >= c[0] - TOLLERANZA && p.x1 <= c[1] + TOLLERANZA));

// --- 1) cio' che il modulo dell'organizzatore aveva, deve esserci ancora ---
ck(parole.length > 0, 'il PDF compilato restituisce testo', parole.length);
for (const ancora of ['LISTA', 'BLOCCATA', 'THE', 'MAJOR', 'LEAGUE', 'PULCINI', '2016', 'MAX', 'ATLETI',
  'Società:', 'Powered', 'by'])
  ck(parole.some(p => p.t === ancora), `il testo originale "${ancora}" e' ancora leggibile`);
const rigaSocieta = parole.filter(p => Math.abs(p.y0 - 186.956) < 1.5 && p.x0 > 93)
  .sort((a, b) => a.x0 - b.x0).map(p => p.t).join(' ');
ck(normalizza(rigaSocieta) === SOCIETA, `il campo Societa' riporta "${SOCIETA}"`, JSON.stringify(rigaSocieta));
const ySoc = parole.find(p => p.t === 'RedTigers');
ck(!!ySoc && Math.abs(ySoc.y0 - 186.956) < 1.5, 'il valore della societa\' e\' sulla riga dell\'etichetta',
  ySoc && ySoc.y0);
ck(!!ySoc && ySoc.x0 > 92.79 && ySoc.x0 < 120, 'il valore della societa\' sta dopo l\'etichetta, non sopra',
  ySoc && ySoc.x0);

// --- 2) le sei etichette di colonna, una sola volta ciascuna, sulla barra ---
for (const [etichetta, colonna] of [['N°', [50, 84]], ['COGNOME', [84, 180]], ['NOME', [180, 266]],
  ['DATA', [266, 366]], ['DI', [266, 366]], ['NASCITA', [266, 366]], ['SESSO', [366, 416]],
  ['COMUNE', [416, 545.28]], ['DI', [416, 545.28]], ['NASCITA', [416, 545.28]]]) {
  const trovate = parole.filter(p => p.t === etichetta && p.y0 < 235 && p.y0 > 205);
  const nellaColonna = trovate.filter(p => p.x0 >= colonna[0] - 1 && p.x1 <= colonna[1] + 1);
  ck(nellaColonna.length >= 1, `l'etichetta "${etichetta}" e' nella sua colonna`);
  void colonna;
}
ck(parole.filter(p => p.t === 'SESSO').length === 1, 'SESSO compare una sola volta (nessuna sovrascrittura)',
  parole.filter(p => p.t === 'SESSO').length);
ck(parole.filter(p => p.t === 'COMUNE').length === 1, 'COMUNE compare una sola volta',
  parole.filter(p => p.t === 'COMUNE').length);

// --- 3) le venti righe: numero + i cinque campi, ognuno dentro la sua colonna ---
const COL = [
  { k: 'cognome', x0: 84, x1: 180 }, { k: 'nome', x0: 180, x1: 266 },
  { k: 'data', x0: 266, x1: 366 }, { k: 'sesso', x0: 366, x1: 416 },
  { k: 'comune', x0: 416, x1: 545.28 },
];
for (let k = 1; k <= 20; k++) {
  const a = roster.atleti[k - 1];
  // banda verticale della riga k, convertita dalle coordinate dal basso usate da pdf-lib
  const yTop = ALTEZZA - (602.0357 - 23 * (k - 1));
  const yBot = ALTEZZA - (602.0357 - 23 * k);
  const inRiga = parole.filter(p => p.y0 >= yTop - 1 && p.y1 <= yBot + 1);
  const numeri = inRiga.filter(p => p.t === String(k) && p.x0 >= 50 && p.x1 <= 84);
  ck(numeri.length === 1, `riga ${k}: il numero ${k} del modulo e' ancora li'`, numeri.length);
  for (const c of COL) {
    const atteso = normalizza(a[c.k]);
    const ottenuto = normalizza(testoInColonna(inRiga, c.x0, c.x1));
    ck(ottenuto === atteso, `riga ${k}: ${c.k} "${atteso}" nella sua colonna`, JSON.stringify(ottenuto));
  }
  // nessuna parola della riga finisce fuori dalla tabella
  const fuoriTabella = inRiga.filter(p => p.x0 < 50 - 1 || p.x1 > 545.28 + 1);
  ck(fuoriTabella.length === 0, `riga ${k}: nessun campo esce dalla tabella`,
    fuoriTabella.map(p => p.t + '@' + p.x0).join(' '));
  // e ogni parola deve stare INTERA dentro una colonna: e' questa l'asserzione che il confronto
  // "dal centro della parola" non vedeva
  const orfane = fuoriDaTutto(inRiga);
  ck(orfane.length === 0, `riga ${k}: ogni campo sta intero dentro la sua colonna`,
    orfane.map(p => p.t + ' [' + p.x0 + '..' + p.x1 + ']').join(' '));
}

// --- 4) nessun atleta perso: ogni cognome del roster compare nel foglio ---
for (const a of roster.atleti) {
  const n = normalizza(piatto).split(normalizza(a.cognome)).length - 1;
  ck(n >= 1, `il cognome ${a.cognome} e' nel foglio`, n);
}
ck(!/Esportato il/.test(piatto), 'il piede "Esportato il" del roster NON e\' stato copiato nel modulo');

console.log(`\n  ${pass} passati, ${rossi} falliti`);
process.exit(rossi ? 1 : 0);
