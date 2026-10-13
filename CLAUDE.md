# Note per lo sviluppo (Claude Code)

## Cosa è Call Copilot

App macOS che ascolta una chiamata (te + interlocutore), la confronta con un brief preparato prima e mostra sopra la webcam un suggerimento alla volta. Vedi `README.md` e `docs/SPEC.md`.

## Principi non negoziabili

- **Zero interazione durante la chiamata.** Nessun tasto, nessun click. Parte e si ferma con il microfono.
- **Una scheda alla volta: frasi intere da dire così come sono, non titoli.** Resta finché non è detta o il tema cambia; non svanisce a tempo. Quando va bene, non appare niente.
- **Locale tranne Claude.** Audio mai salvato, trascrizione sul Mac, dati in `~/CallCopilot/`.
- **Claude tramite Claude Code**, con l'abbonamento dell'utente. Sonnet in diretta, Opus prima e dopo. Il modello è un'impostazione, non una costante nel codice.

## I prompt sono il prodotto

`prompts/*.md` e `docs/NUDGES.md` definiscono il comportamento. Una modifica a un prompt è una modifica di comportamento: va provata su una trascrizione reale (quando ci saranno, in `samples/`) prima di essere committata.

## Struttura

- `Sources/CallCopilot/` — app Swift (Swift Package, niente progetto Xcode):
  `App/` (delegate, barra dei menu), `Audio/` (microfono, audio di sistema),
  `Speech/` (riconoscimento on-device), `Turns/` (turni), `Session/`
  (permessi, pipeline per flusso, sessione), `Transcript/`, `Overlay/`, `Core/`
  (config, log, tipi).
- `Packaging/` — Info.plist dell'app.
- `scripts/` — `bundle.sh` compila e crea `build/CallCopilot.app`; `run.sh` compila e avvia.
- `prompts/` — prompt per brief, live, debrief.
- `docs/` — specifica, regole dei suggerimenti, template brief.

## Comandi

```bash
scripts/run.sh      # compila, impacchetta, avvia (solo su macOS)
scripts/bundle.sh   # solo compila e impacchetta
```

Si compila solo su macOS 14+ con gli strumenti Xcode. In una sessione cloud (Linux) il codice si scrive ma non si compila: gli errori di build li riporta l'utente.

Ogni flusso audio gira su una coda seriale propria (`StreamPipeline`): `Transcriber` e `TurnDetector` si chiamano solo da quella coda. L'interfaccia si aggiorna solo sul main thread.

## Convenzioni

- Documentazione e prompt in italiano. Codice e identificatori in inglese.
- I parametri dei trigger (secondi, parole minime) stanno in un unico file di configurazione, con nomi parlanti (`endOfTurnSilenceSeconds`), mai numeri magici nel codice.
- Le decisioni aperte stanno in `docs/SPEC.md` § Decisioni aperte. Quando una si chiude, si aggiorna la specifica nello stesso commit.
