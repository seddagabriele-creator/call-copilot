# Specifica

## 1. Obiettivo

Aiutare chi è in una chiamata importante a non dimenticare niente, a non perdersi, e ad avere la frase giusta a portata di mano, senza mai distogliere l'attenzione dalla chiamata.

Non è: un registratore, un trascrittore da rileggere, un chatbot con cui parlare durante la chiamata.

## 2. Principi

| # | Principio | Conseguenza |
|---|---|---|
| P1 | Zero interazione durante la chiamata | Parte con il microfono, si ferma con il microfono. Nessun tasto ha senso in diretta. |
| P2 | Un suggerimento alla volta | Il nuovo sostituisce il vecchio. Mai una lista. |
| P3 | Frasi da dire così come sono | Niente titoli da interpretare: ogni riga è una frase intera, semplice, in prima persona, nella lingua della chiamata. Da due a cinque, lette in ordine sono la risposta. |
| P4 | Il silenzio è la risposta normale | La maggior parte dei turni non produce niente. |
| P5 | Immediato | Suggerimento a schermo entro 2 s dalla fine del turno dell'interlocutore. |
| P6 | Locale tranne Claude | Audio mai salvato. Trascrizione sul Mac. Solo testo a Claude. |
| P7 | Abbonamento, non API | Claude Code headless con il login dell'utente. |
| P8 | La qualità nasce prima | Il brief contiene già risposte e frasi: in diretta il modello sceglie e adatta, non inventa. |

## 3. Casi d'uso

| Caso | Obiettivo tipico | Cosa pesa di più nel brief |
|---|---|---|
| Chiamata commerciale | qualificare, fare demo, chiudere, ottenere il prossimo passo | obiezioni + repliche, domande di qualifica, cose da non concedere |
| Colloquio di lavoro | passare al turno successivo, farsi ricordare | punti di forza con prova, storie pronte, domande probabili, domande da fare |
| Riunione interna | prendere decisioni, comunicare qualcosa di delicato | decisioni da ottenere, temi sensibili, tempo per punto |
| Assistente generico | qualunque altra conversazione: un parente, un avvocato, un fornitore, una pratica | tutto: nessuna regola di tipo, il coach segue solo il brief |

Template in `docs/briefs/`.

## 4. Flusso

### Prima
1. L'utente apre l'app e racconta la chiamata (testo o dettato). Può allegare file: CV, annuncio, note, email.
2. Se esiste una memoria per quella persona/azienda (`~/CallCopilot/memory/<slug>.md`), viene inclusa.
3. Opus produce il brief nel formato del template (`prompts/brief.md`). Se manca un'informazione critica fa al massimo 3 domande.
4. L'utente legge e corregge. Il brief viene salvato in `~/CallCopilot/briefs/<data>-<slug>.md`.
5. Fase 4: tutto questo parte da solo 15 minuti prima dell'evento in calendario, con quello che l'utente ha scritto nella descrizione dell'evento o detto all'app.

### Durante
1. Il microfono si attiva (un'altra app lo sta usando) → la sessione parte: si apre una sessione Claude Code con `prompts/live.md` + il brief.
2. Due flussi audio: microfono (= IO), audio di sistema (= LORO: tutti gli altri partecipanti, in un flusso solo). Trascrizione locale su ciascuno, separatamente.
3. Il rilevatore di turni segnala gli eventi (§6). A ogni evento, il ponte manda a Claude solo il delta di trascrizione dall'ultimo invio, con l'etichetta dell'evento.
4. La risposta (JSON, vedi `docs/NUDGES.md`) va all'overlay. `none` non mostra niente.
5. Il microfono si disattiva per più di 20 s → la sessione si chiude.

### Dopo
1. Opus riceve brief, trascrizione completa e la lista dei suggerimenti mostrati (`prompts/debrief.md`).
2. Produce il debrief (`~/CallCopilot/debriefs/`) e le righe da aggiungere alla memoria della persona/azienda.
3. L'app mostra il debrief; la memoria si aggiorna da sola.

## 5. Architettura

```
┌─────────────────────────── App macOS (Swift) ───────────────────────────┐
│                                                                          │
│  Mic ──► STT locale ──┐                                                  │
│                       ├──► Turn detector ──► Trigger engine ──┐          │
│  Audio sistema ► STT ─┘        (VAD)           (§6)           │          │
│                                                               ▼          │
│  Overlay ◄──── Nudge filter ◄──────────────────── Claude bridge          │
│  (NSPanel)     (priorità, ritmo, dedup)          (Claude Code headless)  │
│                                                               │          │
│  ~/CallCopilot/ {briefs, transcripts, debriefs, memory}  ◄────┘          │
└──────────────────────────────────────────────────────────────────────────┘
```

Mac di riferimento: MacBook Pro 13" M1 (2020), 8 GB, macOS Sonoma 14.4. Niente motori pesanti in parallelo a Meet; niente API di macOS 26.

| Componente | Scelta | Note |
|---|---|---|
| Cattura microfono | `AVAudioEngine` | permesso Microfono |
| Cattura audio di sistema | ScreenCaptureKit, solo audio (video 2×2 a 1 fps) | permesso Registrazione schermo. Alternativa se il permesso dà fastidio: CoreAudio process tap (macOS 14.2+). |
| Trascrizione | `SFSpeechRecognizer` on-device (il motore della Dettatura di Sonoma) in italiano, inglese o spagnolo; con macOS 26 si passerebbe a `SpeechAnalyzer`; Whistle (leggero) o whisper.cpp (qualità) solo se non basta, vedi §11 | zero costo, zero rete. Una richiesta per turno: ogni fine turno ne apre una nuova. Serve il modello della lingua scaricato nelle impostazioni Dettatura. |
| Lingua | **Fissa per tutta la chiamata** (predefinito): la scrive il brief, altrimenti il menu. Niente buchi da rilevamenti a vuoto. "Automatica" resta nel menu come scelta consapevole per le riunioni in cui la lingua cambia: nei primi 15 s, o fino a 12 parole, ogni flusso ascolta con un riconoscitore per lingua (`LanguageProbe`); vince confidenza del risultato finale × coerenza del testo (NaturalLanguage); ogni flusso decide per sé; se una sonda non conclude prende la lingua di prima, poi quella dell'altro flusso, poi l'italiano; con 3 turni di fila sotto confidenza 0,4 la sonda riparte (max una volta al minuto), recuperando un cambio di lingua in 10-15 s. | le parole sentite dalla sonda nella lingua vincente diventano il primo turno. Ogni richiesta chiusa a fine turno viene lasciata finire per leggerne la confidenza. |
| Brief | Finestra "Prepara brief…": tipo (colloquio/vendita/riunione/generico), lingua, racconto libero, allegati (PDF con PDFKit, Word con `textutil`). Opus (`claude -p --model opus`, prompt su stdin, `prompts/brief.md` come system prompt) scrive il brief nel template; l'utente lo corregge e lo salva: `~/CallCopilot/briefs/<data>-<tipo>.md` + `current.md`, con intestazione `tipo/lingua/titolo`. | il brief corrente decide la lingua della chiamata |
| Coach | Con un brief attivo, all'avvio parte una sessione Claude Code (`claude -p --input-format stream-json --output-format stream-json --verbose --system-prompt <live.md + brief>`, modello Sonnet) che resta aperta per tutta la chiamata: un messaggio per evento, un turno alla volta. `CallCoach` raccoglie le battute, scatena gli eventi (§6), filtra le schede (`docs/NUDGES.md`) e le manda all'overlay. Senza brief: solo trascrizione. | Claude Code è l'unico servizio esterno; usa il login dell'utente |
| Rilevamento turni | testo parziale che smette di cambiare per 1,2 s, oppure risultato finale del riconoscitore | per flusso; un VAD energetico si aggiunge in F2 se serve per `silenzio` |
| Debrief | a Ferma ascolto, se la chiamata è durata ≥ 2 min con turni LORO: Opus con `prompts/debrief.md` legge brief, trascrizione e schede mostrate e scrive `~/CallCopilot/debriefs/<data>.md`; finestra con il debrief impaginato e una chat (`prompts/debrief-chat.md`, sessione Claude Code con tutto il materiale nel system prompt); "Continua su claude.ai" copia tutto negli appunti | la chat è su quella chiamata soltanto; la memoria per persona/azienda è il passo dopo |
| Build | Swift Package + `scripts/bundle.sh` che crea `CallCopilot.app` e la firma ad hoc con requisito designato stabile (`identifier "it.callcopilot.app"`), così i permessi restano tra le build | niente progetto Xcode da mantenere, niente certificati |
| Riconoscimento separato | il flusso LORO trascrive in un secondo processo (lo stesso eseguibile con `--recognizer`, audio su stdin, risultati JSON su stdout) | macOS concede un solo riconoscimento locale alla volta per processo: nello stesso processo il secondo uccideva il primo ("No speech detected") |
| Ponte Claude | Claude Code headless: `claude -p --output-format json --model sonnet --resume <id> --append-system-prompt "$(cat prompts/live.md)"` | Se l'avvio del processo pesa sulla latenza (P5), sidecar Node con Agent SDK che tiene vivo processo e sessione. Da misurare in F2. |
| Overlay | `NSPanel` non attivabile, `level = .floating`, `sharingType = .none` (invisibile nella condivisione schermo), ancorato sopra la webcam | §8 |
| Dati | file Markdown/JSON in `~/CallCopilot/` | niente database |
| Calendario | Google Calendar API, solo lettura | F4 |

## 6. Eventi e trigger

| Evento | Rilevamento (locale) | Cosa riceve Claude |
|---|---|---|
| `fine_turno` | l'interlocutore ha parlato ≥ 4 parole, poi 1,2 s di silenzio | delta trascrizione + `fine_turno` |
| `fine_turno_io` | io ho parlato ≥ 4 parole, poi 1,2 s di silenzio; al massimo ogni 15 s | delta + `fine_turno_io` (per correggere o frenare, mai per proporre) |
| `silenzio` | nessuno parla da 8 s (non nei primi 60 s di chiamata) | delta + `silenzio` |
| `inizio` | microfono attivo | brief + `inizio` (nessun suggerimento atteso) |
| `fine` | microfono inattivo da 20 s | chiude la sessione, avvia il debrief |

Turni sotto le 4 parole ("ok", "certo", "sì sì") non generano eventi. Finché l'interlocutore non ha parlato la chiamata non è cominciata: niente `fine_turno_io`, niente `silenzio`, e la scheda di `inizio` resta senza limite di tempo. A ogni evento Claude riceve anche le ultime schede già mostrate, per non ripetersi. Il prompt è in tre strati: regole generali (`prompts/live.md`), regole del tipo di chiamata (`prompts/live-<tipo>.md`: colloquio con frasi intere, commerciale con spunti e libertà di proporre fuori tema, riunione interna quasi muta), brief; ogni strato vince sul precedente. Nessuna pausa minima tra richieste: il ritmo lo decide il filtro sull'overlay, non il ponte.

Tutti i numeri qui sopra sono parametri in un solo file di configurazione.

## 7. Modelli

| Momento | Modello | Impostazioni | Perché |
|---|---|---|---|
| Brief | Opus | effort alto | è qui che nasce la qualità; una richiesta per chiamata |
| Diretta | Sonnet | effort basso, output ≤ 60 token | risponde in 1-2 s; sceglie dal brief, non inventa |
| Debrief | Opus | effort alto | giudizio e memoria; una richiesta per chiamata |

Il modello di ogni momento è un'impostazione. Se Sonnet in diretta non basta, si passa a Opus senza toccare il codice.

Consumo atteso: ~80 richieste piccole per ora di chiamata, con prefisso in cache. Meno di un'ora di Claude Code sul codice.

## 8. Overlay

- Scheda larga ~480 pt, ancorata al bordo superiore dello schermo in corrispondenza della webcam (centrata); l'altezza segue il contenuto: etichetta del tipo, da due a cinque frasi, una frase extra in corsivo.
- Alto contrasto, sfondo scuro semitrasparente, colore per tipo (vedi `docs/NUDGES.md`).
- Resta finché il coach non la toglie (`clear`) o la sostituisce: nelle chiamate vere arriva una domanda e poi si parla a lungo, le frasi devono restare finché non sono dette o il tema cambia. Mentre l'utente risponde, l'evento `fine_turno_io` fa togliere le frasi già dette. Rete di sicurezza: la scheda sparisce da sola solo se Claude non risponde da 4 minuti (ogni risposta, anche `none`, fa ripartire il conto; non vale per la scheda di apertura finché l'altra parte non parla). Se Claude non risponde, sotto la scheda compare una riga rossa di avviso e la sessione si riapre da sola. Quando non c'è niente da dire, non si vede niente.
- Con il mouse sopra, lo sfondo sparisce e resta il testo: si legge quello che c'è dietro, e i click la attraversano: si lavora sulla finestra sotto come se la scheda non ci fosse. Tenendo premuto ⌥ torna piena e afferrabile: si trascina dove si vuole; un doppio click (sempre con ⌥) la riporta sotto la webcam.
- Sotto la scheda, a scelta dal menu, le ultime battute di IO e LORO (piccole, per verificare la trascrizione).
- Mai suoni, mai animazioni oltre la dissolvenza. Non prende mai il focus (`NSPanel` non attivabile).
- `sharingType = .none`: chi è in chiamata non la vede se condividi lo schermo.

## 9. Dati e privacy

- L'audio non viene mai scritto su disco.
- Trascrizione, brief, debrief e memoria in `~/CallCopilot/`, testo semplice, cancellabile per chiamata dall'app.
- A Claude vanno solo testo del brief e trascrizione. Nessun altro servizio.
- Chi hai davanti va avvisato che usi un assistente con trascrizione.

## 10. Fasi

| Fase | Consegna | È fatta quando |
|---|---|---|
| F1 | Cattura due voci + trascrizione locale + overlay che mostra le ultime battute | in una Meet di prova, le due voci compaiono separate e corrette entro 1 s; overlay invisibile nella condivisione |
| F2 | Brief (Opus) + live (Sonnet) + filtro schede. **Scritta, da provare.** | in una chiamata simulata di 20 min con un brief reale, le schede sono pertinenti e arrivano entro pochi secondi dalla fine del turno; sessione unica per la chiamata |
| F3 | Debrief + memoria | a fine chiamata arriva il debrief; la chiamata successiva con la stessa persona usa la memoria |
| F4 | Calendario + avvio automatico | il brief si prepara da solo 15 min prima dell'evento; la sessione parte con il microfono |
| F5 | Rifiniture | impostazioni (modelli, posizione overlay, parametri trigger), cancellazione dati, dettatura del brief |

## 11. Decisioni aperte

1. Audio di sistema: F1 parte con ScreenCaptureKit. Si passa ai process tap solo se il permesso Registrazione schermo o la stabilità danno problemi. Il flusso è legato a uno schermo e macOS lo interrompe quando quello schermo sparisce (monitor scollegato, stop): l'app lo riapre da sola, riprovando finché l'ascolto è attivo, anche quando cambiano gli schermi o i campioni smettono di arrivare; trascrizione, brief e coach restano gli stessi.
2. STT: F1 parte con `SFSpeechRecognizer` on-device. Se la qualità in italiano non basta sulla prova reale, due alternative da confrontare sulla stessa registrazione: **Whistle** di Cactus (16,9 MB, solo CPU, italiano tra le 7 lingue, pesi Apache 2.0, motore C++ open source; lavora a spezzoni ≤ 30 s, non in streaming vero, e nei benchmark del produttore sta sotto Whisper base sul parlato da riunione: è la via leggera, non quella di qualità) e whisper.cpp `small` quantizzato (~500 MB, qualità in italiano più alta, più pesante sugli 8 GB).
3. Riconoscitori on-device in parallelo: due a regime (io + l'altro), fino a sei nei primi 15 s in modalità automatica. Da verificare su M1 8 GB che Sonoma li regga insieme e che la confidenza dei risultati on-device sia davvero popolata (se è sempre 0, il punteggio ricade sulla sola coerenza del testo, più debole).
4. Ponte: F2 usa la CLI in modalità stream-json con un processo che resta aperto per tutta la chiamata (niente avvio per evento). Da misurare il tempo di risposta per turno (nel log, "coach ← … Ns"); se non basta, effort basso o modello più piccolo.
5. Verificare in F2 che Claude Code headless usi il login con abbonamento (dovrebbe: è lo stesso binario). Fallback: chiave API.
9. Altri assistenti (ChatGPT, Gemini): fattibile con lo stesso schema, perché anche Codex CLI e Gemini CLI fanno login con l'account e hanno una modalità non interattiva. Un adattatore per servizio (flag, formato di uscita, dove mettere il system prompt), prompt da ritarare, test possibili solo con un account di quel servizio. Non in programma: solo se qualcun altro vuole provare l'app.
6. ~~Il `monologo` serve anche nelle vendite, o solo nei colloqui?~~ Chiusa il 23/10/2026: tolto. Un avviso a tempo non conosce il contesto (una presentazione o una risposta di colloquio durano anche cinque minuti); il modello giudica dal contenuto su `fine_turno_io`.
7. Eco: senza cuffie il microfono sente anche l'altra voce. Il microfono usa la cancellazione dell'eco di Apple (`setVoiceProcessingEnabled`), da verificare sul campo: se non basta, F2 può tacitare il flusso "io" mentre l'audio di sistema ha energia.
8. Più persone dall'altra parte: l'audio di sistema non distingue chi parla, quindi la trascrizione dice LORO e il modello ragiona sul contenuto, non sulla persona. Nelle riunioni interne sapere chi ha detto cosa servirebbe: possibile in futuro con una diarizzazione locale, o leggendo da Meet il nome di chi ha il microfono attivo.
