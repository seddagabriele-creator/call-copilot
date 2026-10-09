# Note per lo sviluppo (Claude Code)

## Cosa è Call Copilot

App macOS che ascolta una chiamata (te + interlocutore), la confronta con un brief preparato prima e mostra sopra la webcam un suggerimento alla volta. Vedi `README.md` e `docs/SPEC.md`.

## Principi non negoziabili

- **Zero interazione durante la chiamata.** Nessun tasto, nessun click. Parte e si ferma con il microfono.
- **Un messaggio alla volta, massimo 12 parole, svanisce da solo.** Quando va bene, non appare niente.
- **Locale tranne Claude.** Audio mai salvato, trascrizione sul Mac, dati in `~/CallCopilot/`.
- **Claude tramite Claude Code**, con l'abbonamento dell'utente. Sonnet in diretta, Opus prima e dopo. Il modello è un'impostazione, non una costante nel codice.

## I prompt sono il prodotto

`prompts/*.md` e `docs/NUDGES.md` definiscono il comportamento. Una modifica a un prompt è una modifica di comportamento: va provata su una trascrizione reale (quando ci saranno, in `samples/`) prima di essere committata.

## Struttura prevista

- `App/` — app Swift/SwiftUI (fase 1 in poi).
- `prompts/` — prompt per brief, live, debrief.
- `docs/` — specifica, regole dei suggerimenti, template brief.

## Comandi

Ancora nessuno: l'app si compila con Xcode sul Mac. Da aggiornare in fase 1.

## Convenzioni

- Documentazione e prompt in italiano. Codice e identificatori in inglese.
- I parametri dei trigger (secondi, parole minime) stanno in un unico file di configurazione, con nomi parlanti (`endOfTurnSilenceSeconds`), mai numeri magici nel codice.
- Le decisioni aperte stanno in `docs/SPEC.md` § Decisioni aperte. Quando una si chiude, si aggiorna la specifica nello stesso commit.
