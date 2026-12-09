# Schede

Una scheda è l'unica cosa che l'utente vede in chiamata: sopra, con l'etichetta LORO, il succo dell'ultimo intervento dell'altra parte (la domanda, o i punti toccati, fino a 3 righe); sotto, con l'etichetta IO, da una a cinque frasi da dire così come sono, più al massimo una frase di apertura o chiusura. Quante frasi lo decide la domanda: una secca ne vuole una o due, una ampia fino a cinque; una frase fuori domanda è rumore. Non è un sottotitolo e non è una scaletta di titoli: è la risposta, pronta. Queste regole valgono per il modello (`prompts/live.md`) e per il filtro nell'app (`CallCoach`).

## Tipi

| Tipo | Colore | Quando | Esempio |
|---|---|---|---|
| `ricorda` | bianco | dall'altra parte fanno una domanda che tocca il brief, o il tema rende naturale un punto non ancora detto | "Ho guidato un team di dodici persone in tre paesi." · "Nel 2024 abbiamo triplicato il fatturato in America Latina." |
| `cambia` | giallo | evento `fine_turno_io`: l'utente insiste su un tema che non porta da nessuna parte, o è fuori brief | "Ma la cosa che mi interessa di più è cosa farei qui da voi nei primi mesi." |
| `frase` | viola | c'è una frase pronta nel brief che calza esattamente ora | «In sei mesi ho portato il churn dal 9 al 4%.» |
| `attenzione` | rosso | domanda rimasta senza risposta, obiezione, linea rossa, domanda ripetuta, cosa da non dire | "Il prezzo è 40 euro al mese per utente, senza costi di attivazione." |
| `chiedi` | azzurro | pausa naturale, o "hai domande?" | "Come misurate il successo nei primi novanta giorni?" |
| `none` | — | tutto il resto; con una scheda a schermo vuol dire "resta com'è" | — |
| `clear` | — | le frasi sono state dette, o il tema è cambiato: la scheda va tolta | — |

## Regole per il modello

1. `none` è la risposta più frequente. In dubbio, `none`.
2. La forma delle righe la decide il tipo di chiamata (`prompts/live-<tipo>.md`): nel colloquio frasi intere da dire così come sono (25-45 parole, con la prova dal brief); nella chiamata commerciale e nella riunione interna spunti da 5 a 12 parole, concetto e numero, che l'utente mette nel suo discorso; nel tipo generico la forma la detta il brief, e in mancanza si adatta al momento. Sempre in prima persona, sempre dal brief, sempre con un punto in fondo.
3. Nella lingua in cui si sta parlando. Se non è la lingua madre dell'utente: frasi corte, parole comuni, niente modi di dire. Semplice e corretto batte brillante.
4. Mai inventare fatti, numeri o nomi che non siano nel brief o nella trascrizione. Se manca un dato concreto (quanti siete, quanto costa), quella riga non si scrive: niente buchi con "…". Se la domanda è aperta (perché voi, cosa faresti) e il brief non la copre, il modello costruisce comunque la risposta con quello che ha, segnandola con `~`.
5. La domanda è il momento: una domanda che tocca il brief produce subito un `ricorda`, senza aspettare la risposta. Una domanda che il brief non copre (a sorpresa, di ragionamento, sul CV) produce lo stesso una scheda, con le frasi improvvisate segnate da `~`: l'utente le vede in un altro stile (tonde, corsive, color pesca) e le usa come traccia.
6. La scheda resta finché il modello non la toglie o la sostituisce: su `fine_turno_io` restano solo le frasi non ancora dette (`ricorda` aggiornato) o va via (`clear`); su `fine_turno` una domanda nuova produce una scheda nuova o `clear`; un "ok, capisco" produce `none` e la scheda resta. Una scheda nuova arriva solo se è cambiato qualcosa (domanda, tema, obiezione, errore), ma allora subito: il ritmo lo decide la conversazione, non l'orologio.
7. Non ripetersi: a ogni evento il modello rivede le ultime 8 schede mostrate. La chiusura o il prossimo passo si propone una volta, verso la fine, al massimo due.
8. Prima che l'altra parte abbia parlato, nessuna scheda oltre a quella di `inizio` (se il tipo la prevede); mentre l'altra parte spiega la sua situazione, nessuna scheda salvo domanda diretta.
9. `cambia` solo su `fine_turno_io`. Nessun richiamo sulla durata di quello che dice l'utente: se parla cinque minuti è perché ha da dire; il modello giudica dal contenuto.
10. `attenzione` batte tutto, ed è anch'essa una frase da dire, non un avvertimento astratto.
11. Il perché va in `reason` (log, mai a schermo).

## Eventi

- `fine_turno`: l'altra parte ha chiuso un turno di almeno 4 parole.
- `fine_turno_io`: l'utente ha chiuso un turno di almeno 4 parole; al massimo ogni 15 secondi. Serve a correggere o frenare, mai a proporre.
- `silenzio`: nessuno parla da 8 secondi (non nel primo minuto).
- `inizio`.

Finché l'altra parte non ha detto niente la chiamata non è cominciata: né `fine_turno_io` né `silenzio`, e la scheda di apertura resta senza limite di tempo.

A ogni evento il modello riceve le battute nuove, le ultime schede già mostrate, la scheda a schermo (se c'è) e l'evento. Dopo le regole generali il prompt ha una sezione per il tipo di chiamata (`prompts/live-colloquio.md`, `live-vendita.md`, `live-team.md`, `live-generico.md`); il brief, se dà istruzioni esplicite al coach, vince su entrambe.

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

- Una scheda resta finché il modello non risponde `clear` o con una scheda nuova. Limite di sicurezza: 4 minuti, se Claude non risponde più; non vale per la scheda di apertura, finché l'altra parte non ha parlato.
- Una scheda nuova sostituisce la precedente subito: `attenzione` > `ricorda` > `chiedi` > `cambia` > `frase` vale solo per il log.
- Scheda identica a una mostrata negli ultimi 5 minuti: scartata.
- Più di 5 frasi: tagliate; frasi oltre 20 parole e la frase extra oltre 25: troncate con "…" (è un bug del prompt, finisce nel log).
- Mentre Claude sta rispondendo, gli eventi nuovi non si accodano: resta solo il più importante (`fine_turno` > `fine_turno_io` > `silenzio`) e parte appena la risposta arriva, con tutte le battute nel frattempo.
- Tutto quello che il modello produce, mostrato o no, finisce nel log con tempi di risposta: serve a migliorare i prompt.
