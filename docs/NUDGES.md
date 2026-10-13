# Schede

Una scheda è l'unica cosa che l'utente vede in chiamata: sopra, con l'etichetta LORO, il succo dell'ultimo intervento dell'altra parte (la domanda, o i punti toccati, fino a 3 righe); sotto, con l'etichetta IO, da una a cinque frasi da dire così come sono, più al massimo una frase di apertura o chiusura. Quante frasi lo decide la domanda: una secca ne vuole una o due, una ampia fino a cinque; una frase fuori domanda è rumore. Non è un sottotitolo e non è una scaletta di titoli: è la risposta, pronta. Queste regole valgono per il modello (`prompts/live.md`) e per il filtro nell'app (`CallCoach`).

## Tipi

| Tipo | Colore | Quando | Esempio |
|---|---|---|---|
| `ricorda` | bianco | dall'altra parte fanno una domanda che tocca il brief, o il tema rende naturale un punto non ancora detto | "Ho guidato un team di dodici persone in tre paesi." · "Nel 2024 abbiamo triplicato il fatturato in America Latina." |
| `cambia` | giallo | evento `monologo`: l'utente insiste su un tema, o è fuori brief | "Ma la cosa che mi interessa di più è cosa farei qui da voi nei primi mesi." |
| `frase` | viola | c'è una frase pronta nel brief che calza esattamente ora | «In sei mesi ho portato il churn dal 9 al 4%.» |
| `attenzione` | rosso | domanda rimasta senza risposta, obiezione, linea rossa, domanda ripetuta, cosa da non dire | "Il prezzo è 40 euro al mese per utente, senza costi di attivazione." |
| `chiedi` | azzurro | pausa naturale, o "hai domande?" | "Come misurate il successo nei primi novanta giorni?" |
| `none` | — | tutto il resto; con una scheda a schermo vuol dire "resta com'è" | — |
| `clear` | — | le frasi sono state dette, o il tema è cambiato: la scheda va tolta | — |

## Regole per il modello

1. `none` è la risposta più frequente. In dubbio, `none`.
2. Ogni riga è una frase intera, in prima persona, fino a 18 parole, presa o adattata dal brief. Da 2 a 5 righe, in ordine: lette una dopo l'altra sono la risposta. Niente titoli, niente appunti.
3. Nella lingua in cui si sta parlando. Se non è la lingua madre dell'utente: frasi corte, parole comuni, niente modi di dire. Semplice e corretto batte brillante.
4. Mai inventare fatti, numeri o nomi che non siano nel brief o nella trascrizione. Un dato che manca si lascia vuoto con "…".
5. La domanda è il momento: una domanda che tocca il brief produce subito un `ricorda`, senza aspettare la risposta. Una domanda che il brief non copre (a sorpresa, di ragionamento, sul CV) produce lo stesso una scheda, con le frasi improvvisate segnate da `~`: l'utente le vede in un altro stile (tonde, corsive, color pesca) e le usa come traccia.
6. La scheda resta finché il modello non la toglie o la sostituisce: su `progresso` restano solo le frasi non ancora dette (`ricorda` aggiornato) o va via (`clear`); su `fine_turno` una domanda nuova produce una scheda nuova o `clear`; un "ok, capisco" produce `none` e la scheda resta.
7. Non ripetere una scheda già data negli ultimi 5 minuti, nemmeno riformulata. Un punto già coperto (`done`) non torna.
8. Nei primi 60 secondi solo `attenzione`, o `ricorda` su domanda diretta.
9. `cambia` solo su evento `monologo`.
10. `attenzione` batte tutto, ed è anch'essa una frase da dire, non un avvertimento astratto.
11. Il perché va in `reason` (log, mai a schermo).

## Eventi

- `fine_turno`: l'altra parte ha chiuso un turno di almeno 4 parole.
- `progresso`: c'è una scheda a schermo e l'utente ha parlato; al massimo ogni 20 secondi.
- `monologo: <s>`: l'utente parla da più di 60 secondi; si ripete ogni 40.
- `silenzio`: nessuno parla da 8 secondi (non nel primo minuto).
- `inizio`.

A ogni evento il modello riceve le battute nuove, la scheda a schermo (se c'è) e l'evento.

## Formato di risposta

Un solo oggetto JSON, niente altro:

```json
{"type": "ricorda", "points": ["Ho guidato un team di dodici persone in tre paesi.", "Nel 2024 abbiamo triplicato il fatturato in America Latina."], "reason": "ha chiesto dei risultati in LatAm", "done": ["p1"]}
```

- `type`: uno dei sette tipi.
- `ask`: il succo dell'ultimo intervento dell'altra parte, da 0 a 3 righe corte, nella lingua della chiamata.
- `points`: lista di frasi, anche vuota. Una frase che inizia con `~` è improvvisata, non dal brief.
- `phrase`: assente se non serve.
- `reason`: una riga, per il log.
- `done`: id dei punti del brief coperti in questo delta (lista, anche vuota). Serve al debrief e a non ripetere.

## Filtro nell'app

Il modello propone, l'app decide quando mostrare:

- Una scheda resta finché il modello non risponde `clear` o con una scheda nuova. Limite di sicurezza: 4 minuti, se Claude non risponde più.
- Una scheda nuova sostituisce la precedente subito: `attenzione` > `ricorda` > `chiedi` > `cambia` > `frase` vale solo per il log.
- Scheda identica a una mostrata negli ultimi 5 minuti: scartata.
- Più di 5 frasi: tagliate; frasi oltre 20 parole e la frase extra oltre 25: troncate con "…" (è un bug del prompt, finisce nel log).
- Mentre Claude sta rispondendo, gli eventi nuovi non si accodano: resta solo il più importante (`fine_turno` > `monologo` > `progresso` > `silenzio`) e parte appena la risposta arriva, con tutte le battute nel frattempo.
- Tutto quello che il modello produce, mostrato o no, finisce nel log con tempi di risposta: serve a migliorare i prompt.
