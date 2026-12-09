#!/bin/bash
# Guard-rail sulle regole del calendario di un torneo interno (app/utils/calendario.py).
#
# Perche' esiste. `gare_round_robin` e' la funzione che decide CHI INCONTRA CHI e `ora_sommata`
# a che ORA: se il metodo del cerchio sbaglia, due squadre si incontrano due volte o mai, e il
# calendario consegnato all'organizzatore e' plausibile e falso. Le asserzioni qui sotto sono le
# regole promesse dalla docstring:
#   - N squadre -> N*(N-1)/2 gare, ogni coppia UNA volta, nessuno contro se stesso;
#   - ogni squadra gioca esattamente N-1 gare;
#   - N pari: N-1 giornate, una gara per squadra a ogni giornata;
#   - N dispari: N giornate (il riposo e' il posto libero) e ogni squadra riposa UNA volta;
#   - il campo si alterna a ogni giornata (r % 2 scambia casa/ospite): e' il caso N=4 esatto,
#     l'unico che distingue "coppie giuste" da "coppie giuste con il campo sbagliato";
#   - ora_sommata scagliona e attraversa la mezzanotte ripartendo da 00:00, senza ValueError.
#
# In piu' il WIRING: il router non deve portare piu' le sue copie (una sola fonte della regola),
# e deve usare LE STESSE funzioni del modulo, non una copia importata per nome diverso.
#
# Si lancia da solo o nella suite: esegue le funzioni VERE nel container backend di DEV
# (docker exec python -), senza toccare ne' DB ne' API. Prima del deploy del modulo e' ROSSO
# per costruzione (l'import fallisce): e' la prova che esercita il modulo nuovo.
set -u
SSH="ssh -i $HOME/.ssh/id_ed25519_dev -o ConnectTimeout=15 root@192.168.178.133"
BE="registro_presenze-backend-1"

OUT=$($SSH "docker exec -i $BE python -" <<'PY' 2>&1
from collections import Counter

ok = ko = 0
def ck(nome, reale, atteso):
    global ok, ko
    if reale == atteso:
        ok += 1
        print("  ok    %s" % nome)
    else:
        ko += 1
        print("  FAIL  %s -> %r (atteso %r)" % (nome, reale, atteso))

HA = True
try:
    from app.utils.calendario import gare_round_robin, ora_sommata
except Exception as e:
    HA = False
    ck("il modulo app.utils.calendario esiste ed e' importabile", False, "import fallito: %s" % e)

if HA:
    # ---- gare_round_robin: le proprieta' promesse, per ogni N fra 2 e 8
    for N in range(2, 9):
        nomi = [chr(65 + i) for i in range(N)]
        g = gare_round_robin(nomi)
        tutte = [p for gior in g for p in gior]
        ck("N=%d: gare totali N*(N-1)/2" % N, len(tutte), N * (N - 1) // 2)
        ck("N=%d: nessuna squadra contro se stessa" % N,
           sum(1 for a, b in tutte if a == b), 0)
        ck("N=%d: ogni coppia UNA volta sola" % N,
           len({frozenset(p) for p in tutte}), len(tutte))
        cnt = Counter()
        for a, b in tutte:
            cnt[a] += 1
            cnt[b] += 1
        ck("N=%d: ogni squadra gioca esattamente N-1 gare" % N,
           sorted(cnt.values()), [N - 1] * N)
        if N % 2:
            ck("N=%d dispari: N giornate (il riposo e' il posto libero)" % N, len(g), N)
            pres = Counter()
            for gior in g:
                for a, b in gior:
                    pres[a] += 1
                    pres[b] += 1
            ck("N=%d dispari: ogni squadra riposa UNA volta" % N,
               sorted(pres.values()), [N - 1] * N)
        else:
            ck("N=%d pari: N-1 giornate, una gara per squadra a giornata" % N, len(g), N - 1)

    # Il caso esatto N=4 e' il discriminante dell'alternanza del campo: con le coppie giuste ma
    # senza lo scambio r%2, la seconda giornata sarebbe [('A','C'),('D','B')] e le coppie
    # conterrebbero lo stesso insieme -- solo il golden lo vede.
    ck("N=4: le giornate esatte (metodo del cerchio + campo alternato)",
       gare_round_robin(['A', 'B', 'C', 'D']),
       [[('A', 'D'), ('B', 'C')], [('C', 'A'), ('B', 'D')], [('A', 'B'), ('C', 'D')]])
    ck("N=3: le giornate esatte (una gara a giornata, il riposo ruota)",
       gare_round_robin(['A', 'B', 'C']),
       [[('B', 'C')], [('C', 'A')], [('A', 'B')]])

    # ---- ora_sommata: scaglione e mezzanotte
    for ora, minuti, atteso in [("15:00", 40, "15:40"), ("23:50", 20, "00:10"),
                                ("00:00", 0, "00:00"), ("09:45", 15, "10:00"),
                                ("15:00", 0, "15:00"), ("12:00", 1440, "12:00")]:
        ck("ora_sommata(%r, %d)" % (ora, minuti), ora_sommata(ora, minuti), atteso)

    # ---- wiring: il router usa il modulo, non le sue copie
    import inspect
    import app.routers.tornei as tornei_mod
    src = inspect.getsource(tornei_mod)
    ck("tornei.py importa da app.utils.calendario",
       "from app.utils.calendario import gare_round_robin, ora_sommata" in src, True)
    ck("tornei.py non porta piu' le sue copie (vecchi nomi con l'underscore)",
       ("_gare_round_robin" in src) or ("_ora_sommata" in src), False)
    try:
        stesso = (tornei_mod.gare_round_robin is gare_round_robin
                  and tornei_mod.ora_sommata is ora_sommata)
    except AttributeError:
        stesso = False
    ck("il router usa LE STESSE funzioni del modulo (non una copia)", stesso, True)

print("  %d passati, %d falliti" % (ok, ko))
raise SystemExit(1 if ko else 0)
PY
)
RC=$?
OUT=$(printf '%s' "$OUT" | tr -d '\r')
printf '%s\n' "$OUT"
RIGA=$(printf '%s' "$OUT" | grep -oE '[0-9]+ passati, [0-9]+ falliti' | tail -1)
if [ -z "$RIGA" ]; then
  echo "  NESSUN RIASSUNTO (test rotto)"
  exit 1
fi
case "$RIGA" in
  *" 0 falliti") exit 0 ;;
  *) exit 1 ;;
esac
