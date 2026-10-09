# Suggerimenti

Un suggerimento ("nudge") è l'unica cosa che l'utente vede in chiamata. Queste regole valgono per il modello (`prompts/live.md`) e per il filtro nell'app.

## Tipi

| Tipo | Icona / colore | Quando | Esempio |
|---|---|---|---|
| `manca` | ○ bianco | un punto del brief non ancora detto, e il momento è naturale per dirlo | "non hai ancora detto: esperienza con team remoti" |
| `cambia` | ↷ giallo | evento `monologo`: sto insistendo su un tema, o sono fuori brief | "sei da 3 min sul vecchio lavoro: porta su cosa faresti qui" |
| `frase` | " viola | c'è una frase pronta nel brief che calza esattamente ora | "«In sei mesi ho portato il churn dal 9 al 4%»" |
| `attenzione` | ! rosso | l'interlocutore ha chiesto qualcosa rimasto senza risposta, ha sollevato un'obiezione, ha toccato una linea rossa, o ha ripetuto una domanda | "ha chiesto il prezzo due volte: rispondi" |
| `chiedi` | ? azzurro | pausa naturale, o l'interlocutore ha chiesto "hai domande?" | "come misurate il successo nei primi 90 giorni?" |
| `none` | — | tutto il resto | — |

## Regole per il modello

1. Massimo 12 parole. Italiano parlato. Niente punti elenco, niente maiuscole urlate.
2. Le `frase` sono in prima persona, come le direbbe l'utente, prese o adattate dal brief. Mai inventare fatti, numeri o nomi che non siano nel brief o nella trascrizione.
3. `none` è la risposta più frequente. In dubbio, `none`.
4. Non ripetere un suggerimento già dato negli ultimi 5 minuti, nemmeno riformulato.
5. Nei primi 60 secondi di chiamata, solo `attenzione`.
6. `manca` solo quando il tema in corso lo rende naturale, o quando la chiamata è oltre metà della durata prevista e il punto è ad alta priorità.
7. `cambia` solo su evento `monologo`.
8. `attenzione` batte tutto. Se ci sono due cose da dire, dì quella.
9. Il testo dice cosa fare, non perché. Il perché va in `reason` (log, mai a schermo).

## Formato di risposta

Un solo oggetto JSON, niente altro:

```json
{"type": "attenzione", "text": "ha chiesto il prezzo due volte: rispondi", "reason": "prezzo chiesto a 12:40 e 13:05, risposta deviata", "done": ["p2"]}
```

- `type`: uno dei sei tipi.
- `text`: assente se `type` è `none`.
- `reason`: una riga, per il log.
- `done`: id dei punti del brief che risultano coperti in questo delta (lista, anche vuota). Serve al debrief e a non ripetere `manca`.

## Filtro nell'app

Il modello propone, l'app decide quando mostrare:

- Un suggerimento resta 12 s. Uno nuovo lo sostituisce non prima di 8 s dalla comparsa del precedente; `attenzione` sostituisce subito.
- Se arrivano due proposte prima che la prima sia mostrabile, vince la priorità: `attenzione` > `manca` > `chiedi` > `cambia` > `frase`. L'altra si scarta (non si accoda: dopo 10 s è vecchia).
- Testo identico a uno mostrato negli ultimi 5 minuti: scartato.
- Più di 12 parole: troncato alla dodicesima con "…" e segnalato nel log (è un bug del prompt).
- Tutto quello che il modello produce, mostrato o no, finisce nel log della chiamata con timestamp: serve a migliorare i prompt.
