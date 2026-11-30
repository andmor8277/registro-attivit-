#!/usr/bin/env python3
# Verifica la GRAFICA del PDF compilato, non il testo: pdftotext non vede una linea verticale
# lasciata li' per errore, e non vede nemmeno se il logo dell'organizzatore e' stato coperto.
#
# Il discrimine non lo invento: lo CALIBRO sul modulo originale, che ha le linee verticali dove
# devono esserci (50, 84, 274, 434, 545.28) e il fondo riga dove non devono. Poi chiedo al
# file compilato le stesse sonde: le nuove linee devono valere come una linea del modulo,
# le due cancellate devono valere come il fondo riga.
#
# Ultima cosa, la piu' importante: FUORI dalla tabella i due rendering devono essere PIXEL
# IDENTICI. E' li' che stanno il logo, il titolo, il sottotitolo e il "Powered by".
import atexit, os, shutil, subprocess, sys, tempfile
from PIL import Image

CASA = os.environ.get('HOME', '')
COMPILATO = (sys.argv[1] if len(sys.argv) > 1 else
             os.environ.get('THOF_LISTA_USCITA') or os.path.join(CASA, 'Scaricati',
                                                                  'Lista_Bloccata_The_Major_League_compilata.pdf'))
MODULO = (sys.argv[2] if len(sys.argv) > 2 else
          os.environ.get('THOF_LISTA_MODULO') or os.path.join(CASA, 'Scaricati',
                                                              'Lista_Bloccata_The_Major_League.pdf'))
DPI = 300
S = DPI / 72.0
ALTEZZA = 841.89
Y_TOP, PASSO, RIGHE = 602.0357, 23, 20

def rendi(pdf, nome):
    subprocess.run(['pdftoppm', '-png', '-r', str(DPI), '-singlefile', pdf, nome], check=True)
    return Image.open(nome + '.png').convert('L')

def px(x): return round(x * S)
def py(y): return round((ALTEZZA - y) * S)

GRIGIO_LINEA_ATTESO = 185   # calibrato sul modulo (misura_sonda.py: 185 esatto, fondo 239/255)

def sonda(img, x, k, L=GRIGIO_LINEA_ATTESO, finestra=25):
    """Frazione di righe della striscia (3 px per 6 pt, nella parte ALTA della riga k) il cui
    grigio cade nella finestra del grigio-linea. La parte alta della riga e' scelta perche' li'
    il testo non arriva (baseline a 8pt dal fondo, glifi fino a ~15.5) e la orizzontale di bordo
    (0.6pt) e' esclusa.
    Non uso "il minimo dei grigi": una linea vale 185, ma l'inchiostro viola vale 78 e la sua
    anti-aliasing attraversa TUTTI i valori intermedi, quindi "c'e' qualcosa di scuro" non
    distingue una linea da un testo. Misurato (misura_sonda.py): linea vera 21/21, fondo 0/21,
    testo sovrapposto 2/21."""
    yt = Y_TOP - PASSO * (k - 1)
    r0, r1 = sorted((py(yt - 6.0), py(yt - 1.0)))
    c = px(x)
    h = r1 - r0 + 1
    colpite = sum(1 for r in range(r0, r1 + 1)
                  if any(abs(img.getpixel((c + d, r)) - L) <= finestra for d in (-1, 0, 1)))
    return colpite / h

def sonda_orizz(img, y, x0=100, x1=500, L=GRIGIO_LINEA_ATTESO, finestra=25):
    """Frazione di colonne, fra x0 e x1, che hanno un pixel nella finestra del grigio-linea."""
    r = py(y)
    c0, c1 = px(x0), px(x1)
    n = c1 - c0 + 1
    colpite = sum(1 for c in range(c0, c1 + 1)
                  if any(abs(img.getpixel((c, r + d)) - L) <= finestra for d in (-1, 0, 1)))
    return colpite / n

passi = rossi = 0
def ck(cond, etichetta, dettaglio=None):
    global passi, rossi
    if cond: passi += 1; print('  ok   ' + etichetta)
    else: rossi += 1; print('  FAIL ' + etichetta + ('  -> ' + str(dettaglio) if dettaglio is not None else ''))

# I PNG su cui si misura la grafica sono un prodotto di questo run, non un risultato da conservare:
# finiscono in una cartella temporanea (e cancellati a fine run), perche' nominare una cartella fissa in
# /tmp significherebbe confrontare oggi con il rendering di ieri se il run di ieri e' rimasto li'
_LAVORO = tempfile.mkdtemp(prefix='lista_bloccata_verifica_')
atexit.register(shutil.rmtree, _LAVORO, True)
orig = rendi(MODULO, os.path.join(_LAVORO, 'resa_modulo'))
comp = rendi(COMPILATO, os.path.join(_LAVORO, 'resa_compilato'))

ck(orig.size == comp.size, 'i due rendering hanno le stesse dimensioni', f'{orig.size} vs {comp.size}')

# --- calibrazione sul modulo originale ---
LINEE_MODULO = [50, 84, 274, 434, 545.2756]
val_linee = [sonda(orig, x, k) for x in LINEE_MODULO for k in (1, 7, 14, 20)]
val_fondo = [sonda(orig, x, k) for x in (150, 220, 320, 390, 480) for k in (1, 7, 14, 20)]
MIN_LINEA, MAX_FONDO = min(val_linee), max(val_fondo)
print(f'  calibrazione: frazione-linea minima {MIN_LINEA:.2f}, frazione-fondo massima {MAX_FONDO:.2f}')
ck(MIN_LINEA >= 0.8 and MAX_FONDO <= 0.25,
   'la sonda distingue una linea dal fondo riga', f'{MIN_LINEA:.2f} vs {MAX_FONDO:.2f}')

# --- le linee che DEVONO esserci anche nel compilato ---
for x, nome in [(50, 'bordo sinistro'), (545.2756, 'bordo destro'), (84, 'linea dopo N'),
                (180, 'nuova linea dopo COGNOME'), (266, 'nuova linea dopo NOME'),
                (366, 'nuova linea dopo DATA'), (416, 'nuova linea dopo SESSO')]:
    v = [sonda(comp, x, k) for k in (1, 7, 14, 20)]
    ck(min(v) >= 0.8, f'la linea a x={x} ({nome}) esiste', f'frazione minima {min(v):.2f}')

# --- le due linee del modulo a 4 colonne DEVONO essere sparite ---
for x in (274, 434):
    v = [sonda(comp, x, k) for k in (1, 7, 14, 20)]
    ck(max(v) <= 0.25, f'la vecchia linea a x={x} e\' stata cancellata',
       f'frazione massima {max(v):.2f}')

# --- le orizzontali della tabella non devono essere state cancellate dalle cancellazioni ---
for k in range(0, RIGHE + 1):
    y = Y_TOP - PASSO * k
    v = sonda_orizz(comp, y, 90, 540)
    ck(v >= 0.8, "l'orizzontale di riga a y=%s esiste" % round(y, 2), f'frazione {v:.2f}')

# --- fuori da dove ho scritto io, il foglio deve essere PIXEL IDENTICO al modulo.
# Dentro quelle finestre, invece, deve essere DIVERSO: "non ho toccato il logo" e "ho scritto il
# valore della societa'" sono due asserzioni diverse e le voglio entrambe.
def diversi(x0, x1, y0, y1):
    """Pixel diversi tra modulo e compilato nel riquadro, in coordinate PDF (y dal basso)."""
    box = (px(x0), py(y1), px(x1), py(y0))            # py(y1) e' il bordo ALTO
    a, b = orig.crop(box).tobytes(), comp.crop(box).tobytes()
    return sum(1 for p, q in zip(a, b) if abs(p - q) > 6)

def identico(x0, x1, y0, y1, nome):
    d = diversi(x0, x1, y0, y1)
    ck(d == 0, f'{nome} identico al modulo', f'{d} px diversi')

def scritto(x0, x1, y0, y1, nome, minimo=200):
    d = diversi(x0, x1, y0, y1)
    ck(d >= minimo, f'{nome} e\' stato davvero scritto', f'{d} px diversi')

# testata: loghi, titolo, sottotitolo. Il confine e' MISURATO (diag.py): 655.41 e' la cima delle
# cifre di "RedTigers 1957" che ho scritto io, tutto cio' che sta sopra non deve essere cambiato.
identico(0, 595.276, 656.0, 841.89, 'testata (loghi, titolo, sottotitolo)')
# riga "Societa:": l'etichetta non si tocca, il valore a destra del label (finisce a 92.79) c'e'
identico(0, 93, 638.0, 656.0, 'l\'etichetta "Societa:" del modulo')
scritto(93, 595.276, 638.0, 656.0, 'il valore della societa\'')
# barra intestazione: la forma (gli angoli arrotondati) non si tocca, le etichette dentro sono nuove
identico(0, 56, 602.0357, 638.0, 'il bordo sinistro della barra intestazione')
identico(539, 595.276, 602.0357, 638.0, 'il bordo destro della barra intestazione')
scritto(56, 539, 610.0, 628.0, 'le sei etichette di colonna')
# pie' di pagina
identico(0, 595.276, 0, 141.0, 'pie\' di pagina (Powered by e logo)')

# --- dentro la tabella il foglio DEVE essere cambiato: se non e' cambiato, non abbiamo scritto niente ---
scritto(50, 545.2756, 142.0357, 602.0357, 'il corpo della tabella', minimo=5000)

print(f'\n  {passi} passati, {rossi} falliti')
sys.exit(1 if rossi else 0)
