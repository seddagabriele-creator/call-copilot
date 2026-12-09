# Call Copilot

**English:** Call Copilot is a free, open-source macOS app: a silent AI coach for job interviews, sales calls and the meetings that matter. It transcribes both sides of a call on-device (your mic, their audio), follows a brief you wrote before the call, and shows above your webcam what was asked and the sentences to say now, in your words. Coaching runs on your own Claude subscription through Claude Code: no API keys, no extra services, no audio leaving the Mac. Site, download and setup guide: **https://call-copilot-ten.vercel.app**. The rest of this README is in Italian.

Sito, download e istruzioni (in inglese): **https://call-copilot-ten.vercel.app** (sorgente in `site/`, servito da Vercel).

Assistente silenzioso per le chiamate su Mac. Ascolta te e il tuo interlocutore (Google Meet, telefono, qualsiasi cosa passi dall'audio del Mac), confronta quello che viene detto con un brief preparato prima della chiamata e mostra sopra la webcam **un suggerimento alla volta**: cosa manca, quando cambiare tema, una frase pronta, un'obiezione da non lasciar cadere, una domanda da fare.

Durante la chiamata non si tocca niente. Parte quando si accende il microfono e si ferma quando si spegne.

## Come funziona

**Prima.** Racconti a Claude di cosa si tratta (scrivendo o a voce): con chi parli, cosa vuoi ottenere, cosa sai già. Opus trasforma il racconto in un brief strutturato: punti da coprire, obiezioni probabili con le risposte, frasi pronte scritte con la tua voce, domande da fare. Lo leggi, lo correggi, è pronto.

**Durante.** L'app trascrive in locale le due voci, separate alla fonte (microfono = tu, audio di sistema = gli altri, uno o più). A ogni turno dell'interlocutore, e ogni 40 secondi se stai parlando da più di un minuto, Sonnet riceve solo le ultime battute e risponde in un secondo con una scheda, o con niente. La scheda sono frasi intere da dire così come sono, semplici, nella lingua della chiamata, e resta finché non le hai dette o il tema cambia. Quando va tutto bene, lo schermo resta vuoto.

**Dopo.** Opus scrive il riepilogo, cosa è andato e cosa no, i prossimi passi (e per le vendite la bozza del follow-up), e aggiorna una memoria per persona o azienda che alimenta il brief della prossima volta.

## Casi d'uso

- **Chiamate commerciali**: qualifica, demo, chiusura. Il brief include prodotto, offerta, obiezioni e repliche, prossimo passo da strappare.
- **Colloqui di lavoro**: azienda, ruolo, il tuo profilo, storie pronte, domande probabili, domande da fare tu.
- **Riunioni interne importanti**: decisioni da prendere, cose da comunicare, temi sensibili, tempo per punto.

## Stack

- App nativa macOS 14+ (Swift / SwiftUI). Cattura microfono + audio di sistema, trascrizione sul Mac, overlay sopra la webcam escluso dalla condivisione schermo.
- Claude tramite **Claude Code** in modalità headless, con l'abbonamento dell'utente: Sonnet in diretta, Opus prima e dopo.
- Nessun server. Brief, trascrizioni, debrief e memoria stanno in `~/CallCopilot/`. L'audio non viene mai salvato.

## Stato

Fase 1 (trascrizione delle due voci), fase 2 (brief con Opus, coach con Sonnet, scheda sopra la webcam) e fase 3 (debrief a fine chiamata, con la chat sulla chiamata) scritte, in prova sul Mac. Le fasi successive sono in `docs/SPEC.md`.

## Il brief e il coach

Serve **Claude Code** sul Mac, con il login dell'abbonamento: `curl -fsSL https://claude.ai/install.sh | bash`, poi nel Terminale `claude` e segui il login. L'app lo usa in sottofondo: niente chiavi API, niente costi oltre l'abbonamento.

1. Icona → **Prepara brief…**: scegli il tipo e la lingua, racconta la chiamata (con chi, cosa vuoi ottenere, cosa sai), allega CV, annuncio o note. **Prepara il brief con Claude**: Opus scrive il brief nel template; leggilo, correggilo, **Salva**.
2. **Avvia ascolto**: con un brief attivo parte anche il coach. La voce "Claude: …" nel menu dice cosa sta facendo e quanto ci mette a rispondere.
3. Quando dall'altra parte fanno una domanda che tocca il brief, o quando manca qualcosa, sopra la webcam compare una scheda: in alto, con l'etichetta LORO, il succo di quello che ti hanno chiesto; sotto, con l'etichetta IO, da una a cinque righe che restano finché non le hai dette o il tema cambia. La forma dipende dal tipo di brief: nel colloquio frasi intere da dire così come sono, nella chiamata commerciale e nella riunione spunti corti da mettere nel tuo discorso (e nella commerciale il coach può proporre anche fuori tema: la chiusura, la domanda che manca). Se nel brief dai istruzioni al coach, quelle vincono. Con il mouse sopra la scheda lo sfondo sparisce e resta il testo; la puoi trascinare, con un doppio click torna sotto la webcam. Se la domanda non è nel brief (a sorpresa, di ragionamento, sul CV), la scheda arriva lo stesso: le frasi improvvisate sono in corsivo color pesca, segnate con "~", da usare come traccia e non come fatti. Quando va tutto bene, niente.

4. **Pausa ascolto** ferma i microfoni senza chiudere la chiamata; **Riprendi ascolto** riparte da dove eri, stessa trascrizione e stesso brief. **Ferma ascolto**: se la chiamata è durata almeno due minuti l'app chiede se vuoi il debrief; con un sì, Opus legge brief, trascrizione e schede e lo scrive. Senza brief l'app trascrive e basta (niente schede, niente Claude in chiamata) e alla fine propone un resoconto: cosa è stato detto e deciso, impegni, domande aperte, prossimi passi, bozza di follow-up, e un feedback su di te solo se la trascrizione mostra qualcosa di concreto. Lo scrive (`~/CallCopilot/debriefs/`): com'è andata, domanda per domanda, cosa ha funzionato, cosa cambiare con la versione migliore, cosa del brief è rimasto fuori. Si apre da solo in una finestra; sotto c'è una casella per fare domande a Claude su quella chiamata, e un bottone che apre claude.ai con il messaggio già scritto e tutto il materiale negli appunti (⌘V nella chat). La trascrizione letterale è sempre in `~/CallCopilot/transcripts/`.

Senza brief attivo l'app trascrive e basta (e il debrief lo dice).

## Provarlo (fase 1)

**Senza installare niente.** Ogni push su `main` viene compilato da GitHub su un Mac virtuale e pubblicato qui: [ultima build](https://github.com/seddagabriele-creator/call-copilot/releases/tag/latest). Scarica `CallCopilot.zip`, estrai, sposta `CallCopilot.app` in Applicazioni. La prima volta aprila con tasto destro → Apri: è firmata senza certificato Apple e macOS chiede conferma. Spesso al primo tentativo dice "non può essere aperta" senza il tasto Apri: chiudi e rifai tasto destro → Apri, la seconda volta il tasto c'è. L'app vive nella barra dei menu (icona a forma d'onda), non nel Dock.

**Oppure compilando sul Mac**, con gli strumenti da riga di comando di Xcode (`xcode-select --install`):

```
git clone https://github.com/seddagabriele-creator/call-copilot
cd call-copilot
scripts/run.sh
```

Al primo avvio macOS chiede tre permessi: Microfono, Riconoscimento vocale e Registrazione schermo (serve per sentire l'audio di sistema; dopo averlo abilitato, rilancia `scripts/run.sh`). Poi, dall'icona nella barra dei menu, "Avvia ascolto": sopra la webcam compaiono le ultime parole tue (IO) e degli altri partecipanti (LORO: l'audio di sistema è un flusso solo, che siano una persona o dieci). La trascrizione finisce in `~/CallCopilot/transcripts/`, il log in `~/CallCopilot/logs/app.log`.

Le due voci sono due riconoscimenti locali in parallelo, e macOS ne concede uno solo per processo: quello degli altri gira in un secondo processo (lo stesso eseguibile, lanciato dall'app con `--recognizer`). La trascrizione usa i modelli della Dettatura di macOS, che vanno scaricati una volta: Impostazioni di Sistema → Tastiera → Dettatura → Lingue, aggiungi Italiano, English e Español. Aggiunta non vuol dire scaricata: la frase grigia sotto l'interruttore deve dire che la lingua viene elaborata "sul Mac"; se dice "verranno scaricati in seguito", il download si forza da Accessibilità → Controllo vocale (scegli la lingua, aspetta che sparisca "download in corso", poi spegnilo). L'app accetta qualunque variante della lingua (Inglese Regno Unito vale come English). Con il menu **Lingua** su *Automatica* (predefinito) l'app ascolta i primi secondi in tutte le lingue scaricate e tiene, per ciascuna voce separatamente, quella in cui il riconoscitore è più sicuro: tu in italiano e l'altro in inglese vanno bene insieme. Se una voce cambia lingua a metà chiamata, l'app se ne accorge dai turni incerti e rileva di nuovo. Le lingue in uso compaiono nel menu accanto a "In ascolto". Si può anche fissare una lingua a mano. Finché manca un modello, l'app lo dice nel menu.

Senza cuffie il microfono sentirebbe anche l'altra voce dalle casse: l'app attiva la cancellazione dell'eco di macOS (la stessa delle videochiamate) per tenere pulita la riga IO. Se nella riga IO compaiono comunque parole dell'altra voce, usa le cuffie.

Firma: le build sono firmate ad hoc. Per macOS ogni build è un'app nuova, quindi dopo un aggiornamento la Registrazione schermo va concessa di nuovo: l'app se ne accorge, cancella da sola il permesso vecchio (lo stesso `tccutil reset ScreenCapture it.callcopilot.app` del Terminale) e fa ricomparire la richiesta di macOS; consenti, Esci, riapri. Intanto va avanti con il solo microfono e lo scrive nel menu. Un requisito designato stabile nella firma ad hoc non basta (provato: macOS lo ignora) e un certificato auto-firmato nemmeno (sui Mac che non lo conoscono la firma non è attendibile). L'unica identità che tiene tra le build è un certificato Apple, anche quello gratuito di un Apple ID creato con Xcode: se c'è nel portachiavi (o nei secret del repo), `bundle.sh` lo usa.

## Struttura

```
Sources/CallCopilot/  app macOS (Swift): audio, trascrizione, turni, overlay
Packaging/            Info.plist dell'app
scripts/              bundle.sh (compila e impacchetta), run.sh (compila e avvia)
docs/SPEC.md          requisiti, architettura, fasi
docs/NUDGES.md        regole dei suggerimenti: tipi, trigger, limiti, formato
docs/briefs/          template del brief per i quattro tipi di chiamata
prompts/brief.md      Opus: dal racconto al brief
prompts/live.md       Sonnet: il coach in diretta
prompts/debrief.md    Opus: riepilogo, feedback, memoria
```

## Nota

Nelle chiamate di lavoro avvisa chi hai davanti che usi un assistente con trascrizione: correttezza, e GDPR. Non è uno strumento di registrazione.
