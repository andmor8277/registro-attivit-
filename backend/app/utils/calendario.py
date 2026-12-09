"""Le regole del calendario di un torneo interno, come funzioni pure: senza FastAPI ne' DB,
eseguibili e manomettabili da un test diretto (scripts/test/test_calendario_utils.sh), come
gia' fatto lato frontend con bilanciamento.js e convocazioni.js.

Due regole, una sola fonte: se il metodo del cerchio o lo scaglione degli orari cambiano qui,
cambiano per tutti i tornei interni che il backend genera d'ora in poi."""
from typing import List


def gare_round_robin(nomi: List[str]) -> List[List[tuple]]:
    """Le accoppiate dell'andata: ogni squadra incontra ogni altra UNA volta (N squadre ->
    N*(N-1)/2 gare). Metodo del cerchio: la prima resta ferma, le altre ruotano di un posto a
    ogni giornata; con N dispari il posto libero e' il riposo e quel round produce una gara in meno.

    Il campo si alterna a ogni giornata (chi era casa diventa ospite) per non regalare due gare
    di fila sullo stesso campo alla stessa coppia.
    """
    squadre = list(nomi)
    if len(squadre) % 2:
        squadre.append(None)  # il riposo: la squadra che ci capita non gioca quella giornata
    n = len(squadre)
    giornate = []
    for r in range(n - 1):
        gare = []
        for i in range(n // 2):
            casa, ospite = squadre[i], squadre[n - 1 - i]
            if casa is None or ospite is None:
                continue
            if r % 2:
                casa, ospite = ospite, casa
            gare.append((casa, ospite))
        if gare:
            giornate.append(gare)
        squadre = [squadre[0]] + [squadre[-1]] + squadre[1:-1]
    return giornate


def ora_sommata(ora: str, minuti: int) -> str:
    """'15:00' + 40 -> '15:40'; attraversa la mezzanotte ripartendo da 00:00 (un torneo serale
    che sfora e' piu' credibile di un ValueError)."""
    h, m = ora.split(":")
    tot = int(h) * 60 + int(m) + minuti
    return f"{(tot // 60) % 24:02d}:{tot % 60:02d}"
