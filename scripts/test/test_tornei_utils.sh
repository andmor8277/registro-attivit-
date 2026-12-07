#!/bin/bash
# Guard-rail sulle funzioni pure dei tornei (core/utils/tornei.js).
#
# Perche' esiste. `categorieDel` e' la funzione che decide QUALI categorie appartengono a un torneo:
# se si mette a leggere `tornei.categoria_id` (la "prima categoria", rimasta per il badge della card)
# invece di `t.categorie` (le iscrizioni vere), un torneo iscritto a due categorie ne mostra una sola
# e il mister della seconda non vede piu' il suo calendario -- il difetto esatto per cui esiste
# `test_tornei_sezioni.sh`. E `etichettaCategoria` senza l'anno fa sembrare la stessa voce le due
# "Esordienti" della societa', con l'iscrizione al torneo sbagliata dietro l'angolo.
#
# Regole asserite:
#   - `categorieDel` legge `t.categorie` quando c'e' (la verita'), e ripiega su `categoria_id`
#     (colonna legacy) solo se il backend e' piu' vecchio della migrazione;
#   - torneo nullo -> lista vuota, non eccezione;
#   - il ripiego legacy restituisce l'id come NUMERO (i confronti a schermo sono su Number);
#   - `etichettaCategoria` e' "anno - nome", e senza anno e' il nome da solo;
#   - `categoriaDellaGara`: la gara che dichiara la sua categoria vince sempre; con una sola
#     iscritta si deduce; con piu' iscritte e gara senza categoria si restituisce null (il backend
#     risponderebbe 400: non si indovina, si spegne il pulsante con il motivo).
#
# Si lancia da solo: non tocca ne' DEV ne' il DB. Vuole solo node. Il modulo e' ESM senza import
# relativi, quindi l'harness lo copia in .mjs ed esegue -- stesso trucco di test_convocazioni_utils.sh.
set -u
DIR="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$DIR" || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL non riesco a entrare nella root"; exit 1; }
UTIL=frontend/src/core/utils/tornei.js

[ -f "$UTIL" ] || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL manca $UTIL"; exit 1; }
command -v node >/dev/null 2>&1 || { echo "  0 passati, 1 falliti (prerequisiti)"; echo "  FAIL node non disponibile"; exit 1; }

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
cp "$UTIL" "$TMP/tornei.mjs"

cat > "$TMP/harness.mjs" <<'NODE'
import { pathToFileURL } from 'node:url'

const T = await import(pathToFileURL(process.env.TMP + '/tornei.mjs'))
let pass = 0, fail = 0
function ck(nome, reale, atteso) {
  const ok = reale === atteso
  ok ? pass++ : fail++
  console.log(`  ${ok ? 'ok' : 'FAIL'} ${nome}${ok ? '' : ` -> '${reale}' (atteso '${atteso}')`}`)
}
function ckVero(nome, cond) {
  cond ? pass++ : fail++
  console.log(`  ${cond ? 'ok' : 'FAIL'} ${nome}`)
}

// ---- categorieDel: la fonte e' t.categorie, il ripiego e' categoria_id
const doppia = { id: 7, categorie: [{ id: 19, nome: 'Pulcini', anno: 2016 }, { id: 26, nome: 'Esordienti', anno: 2015 }] }
ck('due iscritte lette da t.categorie', T.categorieDel(doppia).length, 2)
ck('la prima e\' quella dichiarata', T.categorieDel(doppia)[0].id, 19)
ck('torneo nullo -> lista vuota, non eccezione', T.categorieDel(null).length, 0)
ck('senza categorie e senza legacy -> vuoto', T.categorieDel({ id: 1 }).length, 0)
const legacy = { id: 2, categoria_id: 19 }
ck('ripiego legacy: una voce', T.categorieDel(legacy).length, 1)
ck('ripiego legacy: id come NUMERO', T.categorieDel(legacy)[0].id, 19)
ckVero('ripiego legacy: id numerico e non stringa', typeof T.categorieDel(legacy)[0].id === 'number')
ck('categorie non-array non fanno cadere nel ramo array', T.categorieDel({ id: 3, categorie: 'x' }).length, 0)

// ---- etichettaCategoria: anno - nome, e senza anno il nome da solo
ck('etichetta con anno', T.etichettaCategoria({ nome: 'Pulcini', anno: 2016 }), '2016 - Pulcini')
ck('etichetta senza anno', T.etichettaCategoria({ nome: 'Portieri' }), 'Portieri')
ck('etichetta di null non esplode', T.etichettaCategoria(null), 'categoria')
ck('le due Esordienti NON sembrano la stessa voce',
   T.etichettaCategoria({ nome: 'Esordienti', anno: 2015 }) !== T.etichettaCategoria({ nome: 'Esordienti', anno: 2014 }), true)

// ---- categoriaDellaGara: la gara che dichiara vince, una sola iscritta si deduce, piu' di una no
ck('gara con categoria: vince lei', T.categoriaDellaGara(doppia, { categoria_id: 26 }), 26)
ck('gara con categoria: numero, non stringa', T.categoriaDellaGara(doppia, { categoria_id: '26' }), 26)
const unaSola = { id: 8, categorie: [{ id: 19, nome: 'Pulcini', anno: 2016 }] }
ck('una sola iscritta: si deduce', T.categoriaDellaGara(unaSola, {}), 19)
ck('piu\' iscritte e gara senza categoria: null, non si indovina', T.categoriaDellaGara(doppia, {}), null)
ck('torneo nullo e gara senza categoria: null', T.categoriaDellaGara(null, {}), null)
ck('gara assente e una sola iscritta: si deduce lo stesso', T.categoriaDellaGara(unaSola, null), 19)

console.log(`\n${pass} passati, ${fail} falliti`)
process.exit(fail ? 1 : 0)
NODE

TMP="$TMP" node "$TMP/harness.mjs"
RC=$?
[ $RC -ne 0 ] && echo "  il guard-rail e' ROSSO: le funzioni pure dei tornei non rispondono piu' come promesso"
exit $RC
