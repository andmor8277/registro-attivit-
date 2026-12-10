#!/bin/bash
# Release Script - Crea una nuova release con cartella versionata
# Usage: ./release.sh [major|minor] [messaggio]
# Esempi:
#   ./release.sh minor "Aggiunta funzione X"  -> v1.1.0
#   ./release.sh major "Nuova major release"   -> v2.0.0

set -e

# Leggi l'ultima versione: considera SOLO tag semver (vX.Y.Z) raggiungibili da HEAD,
# così i tag non-semver (es. checkpoint) non rompono il calcolo.
get_last_version() {
    local last_tag
    last_tag=$(git tag --merged HEAD 2>/dev/null \
        | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' \
        | sort -t. -k1.2,1n -k2,2n -k3,3n \
        | tail -1)
    if [ -z "$last_tag" ]; then
        echo "0.0.0"
    else
        echo "${last_tag#v}"
    fi
}

# Calcola la nuova versione
calculate_version() {
    local release_type=$1
    local current=$2
    
    local major=$(echo $current | cut -d. -f1)
    local minor=$(echo $current | cut -d. -f2)
    local patch=$(echo $current | cut -d. -f3)
    
    if [ "$release_type" = "major" ]; then
        echo "$((major + 1)).0.0"
    elif [ "$release_type" = "patch" ]; then
        # Le patch esistono: fix senza funzioni nuove (es. v7.26.1, solo security
        # header). Senza questo ramo release.sh saltava sempre al minor successivo.
        echo "$major.$minor.$((patch + 1))"
    else
        echo "$major.$((minor + 1)).0"
    fi
}

if [ -z "$1" ]; then
    echo "Usage: ./release.sh [major|minor] [messaggio]"
    echo ""
    echo "Esempi:"
    echo "  ./release.sh minor 'Aggiunta lavagna tattica'  -> Crea v1.1.0"
    echo "  ./release.sh major 'Release major'              -> Crea v2.0.0"
    echo ""
    echo "Senza parametri mostra l'ultima versione:"
    get_last_version
    exit 1
fi

RELEASE_TYPE=$1
MESSAGE=${2:-"Nuova release"}
CURRENT_VERSION=$(get_last_version)
NEW_VERSION=$(calculate_version "$RELEASE_TYPE" "$CURRENT_VERSION")
DATE=$(date +%Y-%m-%d)

echo "🚀 Creando release v$NEW_VERSION (type: $RELEASE_TYPE)..."

# Crea la cartella della release
mkdir -p releases/v$NEW_VERSION

# Copia i file sorgente (no node_modules, no dist, no __pycache__, no secrets)
echo "📦 Copiando file..."
rm -rf releases/v$NEW_VERSION/*

# Backend
mkdir -p releases/v$NEW_VERSION/backend
cp -r backend/app releases/v$NEW_VERSION/backend/
cp backend/requirements.txt releases/v$NEW_VERSION/backend/
cp backend/Dockerfile releases/v$NEW_VERSION/backend/ 2>/dev/null || true
cp -r backend/migrations releases/v$NEW_VERSION/backend/ 2>/dev/null || true

# Frontend
mkdir -p releases/v$NEW_VERSION/frontend
cp -r frontend/src releases/v$NEW_VERSION/frontend/
cp -r frontend/public releases/v$NEW_VERSION/frontend/ 2>/dev/null || true
cp frontend/index.html releases/v$NEW_VERSION/frontend/
cp frontend/vite.config.js releases/v$NEW_VERSION/frontend/
cp frontend/package.json releases/v$NEW_VERSION/frontend/
cp frontend/Dockerfile releases/v$NEW_VERSION/frontend/ 2>/dev/null || true
cp frontend/nginx.conf releases/v$NEW_VERSION/frontend/ 2>/dev/null || true

# Root files
cp docker-compose*.yml releases/v$NEW_VERSION/ 2>/dev/null || true
cp start_dev.sh releases/v$NEW_VERSION/ 2>/dev/null || true
cp deploy*.sh releases/v$NEW_VERSION/ 2>/dev/null || true
cp -r scripts releases/v$NEW_VERSION/ 2>/dev/null || true
cp README.md releases/v$NEW_VERSION/ 2>/dev/null || true

# Pulizia file non desiderati dalla release
find releases/v$NEW_VERSION -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true
find releases/v$NEW_VERSION -name "*.pyc" -delete 2>/dev/null || true
rm -rf releases/v$NEW_VERSION/scripts/git-hooks 2>/dev/null || true

# Aggiorna il CHANGELOG con la nuova versione (se non già presente)
if ! grep -q "## \[$NEW_VERSION\]" CHANGELOG.md; then
    echo "" >> CHANGELOG.md
    echo "## [$NEW_VERSION] - $DATE" >> CHANGELOG.md
    echo "" >> CHANGELOG.md
    echo "### Added" >> CHANGELOG.md
    echo "- $MESSAGE" >> CHANGELOG.md
fi

# Il README dichiara la versione attuale e ha un proprio blocco "Novita'". Se non lo aggiorniamo qui,
# invecchia da solo: e' rimasto fermo alla v7.4.0 per 12 release (dal 25/09 al 24/11/2026) perche'
# questo script scriveva soltanto il CHANGELOG. Il guard-rail che si accorge se questo pezzo si rompe
# e' scripts/test/test_readme_release.sh, che diventa rosso se il README non dichiara l'ultimo tag.
if [ -f README.md ]; then
    python3 - "$NEW_VERSION" "$MESSAGE" "$DATE" <<'PY'
import re, sys

versione, messaggio, data = sys.argv[1], sys.argv[2], sys.argv[3]
P = 'README.md'
t = open(P, encoding='utf-8').read()

# 1) la riga della versione
t, n = re.subn(r'(?m)^La versione attuale è \*\*v[0-9][0-9.]*\*\*\.$',
               f'La versione attuale è **v{versione}**.', t)
if n != 1:
    sys.exit(f'ERRORE README: la riga "La versione attuale è **vX.Y.Z**." trovata {n} volte '
             f'(ne serve 1). Non rilascio con la versione vecchia nel README: sistemare il testo, '
             'non saltare questo passaggio.')

# 2) la sezione delle novita', in cima alle altre (piu' recente per prima). L'ancora e' il marcatore
#    <!-- RELEASE_INFO -->: definisce l'area che questo script possiede, cosi' chi riordina o commenta
#    le sezioni delle release vecchie non sposta l'inserimento da un'altra parte. Il marcatore qui e'
#    davvero usato, non solo dichiarato: il test che lo verifica (test_readme_release.sh) ha senso
#    perche' senza di esso QUESTO blocco si ferma, non perche' e' decorazione.
sezione = f'\n### 🎉 Novità v{versione} ({data})\n\n- {messaggio}\n'
if re.search(r'(?m)^### [^\n]*Novità v' + re.escape(versione) + r'\b', t):
    print(f'  README: sezione Novità v{versione} gia' + ' presente, non la duplico')
else:
    MARCATORE = '<!-- RELEASE_INFO -->'
    if MARCATORE not in t:
        sys.exit(f'ERRORE README: marcatore {MARCATORE} assente. E\' l\'ancora dell\'inserimento: '
                 'rimetterlo nella sezione Release, oppure aggiornare questo script sapendo che il '
                 'test corrispondente diventera\' rosso.')
    dopo = t.index(MARCATORE) + len(MARCATORE)
    m = re.search(r'(?m)^### [^\n]*Novità v[0-9]', t[dopo:])
    if not m:
        sys.exit('ERRORE README: sotto il marcatore non c\'e\' nessuna sezione "### ... Novità vX.Y.Z" '
                 'dove inserire la nuova. Il blocco Release e\' stato riscritto: rimettere il formato '
                 'o aggiornare questo script, non rilasciare senza novita\' nel README.')
    i = dopo + m.start()
    t = t[:i] + sezione + t[i:]

open(P, 'w', encoding='utf-8').write(t)
print(f'  README aggiornato: versione v{versione} + sezione Novita\'')
PY
    git add README.md
fi

# Copia il CHANGELOG nella release
cp CHANGELOG.md releases/v$NEW_VERSION/ 2>/dev/null || true

# GitHub Actions (per automazione)
mkdir -p releases/v$NEW_VERSION/.github
cp -r .github/workflows releases/v$NEW_VERSION/.github/ 2>/dev/null || true

# Commit della release
# NOTA: lo snapshot in releases/ NON viene committato (e' in .gitignore): resta solo
# su disco e sulla chiavetta USB. Il rollback di una release si fa con il tag git.
git add CHANGELOG.md
git commit -m "Release v$NEW_VERSION - $MESSAGE"

# Crea il tag
git tag -a v$NEW_VERSION -m "v$NEW_VERSION - $MESSAGE"

# Push
echo "⬆️ Pushando su GitHub..."
git push origin master
git push origin v$NEW_VERSION

echo ""
echo "✅ Release v$NEW_VERSION completata!"
echo ""
echo "Prossimi passi:"
echo "1. Vai su https://github.com/andmor8277/registro-attivit-/releases"
echo "2. Crea una nuova release con tag v$NEW_VERSION"
echo "3. Per rollback: scarica la cartella releases/v$NEW_VERSION/"
