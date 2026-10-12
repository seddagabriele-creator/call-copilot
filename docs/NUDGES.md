# Schede

Una scheda è l'unica cosa che l'utente vede in chiamata: un'etichetta, fino a tre punti, al massimo una frase. Non è un sottotitolo: è un accompagnamento. Queste regole valgono per il modello (`prompts/live.md`) e per il filtro nell'app (`CallCoach`).

## Tipi

| Tipo | Colore | Quando | Esempio |
|---|---|---|---|
| `ricorda` | bianco | dall'altra parte fanno una domanda che tocca il brief, o il tema rende naturale un punto non ancora detto | ○ "+300% di fatturato in LatAm nel 2024" · "team di 12 in 3 paesi" · «Sono partito senza clienti e in 18 mesi…» |
| `cambia` | giallo | evento `monologo`: l'utente insiste su un tema, o è fuori brief | "sei da 3 min sul vecchio lavoro: porta su cosa faresti qui" |
| `frase` | viola | c'è una frase pronta nel brief che calza esattamente ora | «In sei mesi ho portato il churn dal 9 al 4%» |
| `attenzione` | rosso | domanda rimasta senza risposta, obiezione, linea rossa, domanda ripetuta, cosa da non dire | "ha chiesto il prezzo due volte: rispondi" |
| `chiedi` | azzurro | pausa naturale, o "hai domande?" | "come misurate il successo nei primi 90 giorni?" |
| `none` | — | tutto il resto | — |
| `clear` | — | l'argomento è cambiato, la scheda precedente va tolta | — |

## Regole per il modello

1. `none` è la risposta più frequente. In dubbio, `none`.
2. Fino a 3 punti, massimo 8 parole l'uno; una frase, massimo 20 parole, in prima persona, presa o adattata dal brief. Punti e frase nella lingua in cui si sta parlando.
3. Mai inventare fatti, numeri o nomi che non siano nel brief o nella trascrizione.
4. La domanda è il momento: una domanda che tocca il brief produce subito un `ricorda`, senza aspettare la risposta.
5. Non ripetere una scheda già data negli ultimi 5 minuti, nemmeno riformulata. Un punto già coperto (`done`) non torna.
6. Nei primi 60 secondi solo `attenzione`, o `ricorda` su domanda diretta.
7. `cambia` solo su evento `monologo`.
8. `attenzione` batte tutto.
9. Il testo dice cosa fare, non perché. Il perché va in `reason` (log, mai a schermo).

## Formato di risposta

Un solo oggetto JSON, niente altro:

```json
{"type": "ricorda", "points": ["+300% di fatturato in LatAm nel 2024", "team di 12 in 3 paesi"], "phrase": "Sono partito senza clienti e in 18 mesi avevamo i tre leader del mercato.", "reason": "ha chiesto dei risultati in LatAm", "done": ["p1"]}
```

- `type`: uno dei sette tipi.
- `points`: lista, anche vuota.
- `phrase`: assente se non serve.
- `reason`: una riga, per il log.
- `done`: id dei punti del brief coperti in questo delta (lista, anche vuota). Serve al debrief e a non ripetere.

## Filtro nell'app

Il modello propone, l'app decide quando mostrare:

- Una scheda resta 30 s (`attenzione` 15 s), poi svanisce. `clear` la toglie subito.
- Una scheda nuova sostituisce la precedente non prima di 8 s dalla sua comparsa, a meno che sia `attenzione` o di priorità più alta: `attenzione` > `ricorda` > `chiedi` > `cambia` > `frase`. Quella scartata non si accoda: dopo 10 s è vecchia.
- Scheda identica a una mostrata negli ultimi 5 minuti: scartata.
- Più di 3 punti: tagliati; punti oltre 12 parole e frasi oltre 25: troncati con "…" (è un bug del prompt, finisce nel log).
- Mentre Claude sta rispondendo, gli eventi nuovi non si accodano: resta solo il più importante (`fine_turno` > `monologo` > `silenzio`) e parte appena la risposta arriva, con tutte le battute nel frattempo.
- Tutto quello che il modello produce, mostrato o no, finisce nel log con tempi di risposta: serve a migliorare i prompt.
