# Lancio: testi pronti

Testi da pubblicare quando il repo è pubblico e il sito ha il suo dominio. Ogni canale ha
il suo tono; i numeri non si inventano, i confronti restano qualitativi.

## Show HN (Hacker News)

**Titolo** (max 80 caratteri):
`Show HN: Call Copilot – a local, open-source AI coach for calls, on your Claude plan`

**Testo:**

> I needed something for job interviews and sales calls on Google Meet: not notes after the call, but a nudge during it. The tools in this space (Cluely, Parakeet AI, Final Round AI) stream your audio to their servers and charge a monthly plan, so I wrote my own.
>
> Call Copilot is a macOS menu-bar app. Your voice comes from the mic, the other side from the system audio (ScreenCaptureKit), so it always knows who said what. Both streams are transcribed on-device with Apple's speech models; audio never touches the disk. Before the call you write a brief (your numbers, your stories, likely questions, things not to say); during the call, each time the other side finishes a turn, Claude (Sonnet, through Claude Code with your own subscription, no API key) gets the new lines and answers with either nothing or a card above the webcam: the question that was just asked, and full sentences you can say as they are. Lines it improvises are marked.
>
> Two things I learned building it: macOS allows one on-device speech recognition task per process, so the second voice runs in a child process; and TCC permissions for ad-hoc-signed apps reset on every build unless you clear and re-grant them, which the app now does by itself.
>
> It is a side project, Apple Silicon only, no support line. Code and a long setup guide: https://call-copilot-ten.vercel.app

## Product Hunt

**Tagline** (max 60): `A silent AI coach for your calls, local and on your Claude plan`

**Descrizione:**

> Call Copilot listens to both sides of your Google Meet or phone call, compares it with a brief you wrote, and shows a card above your webcam: what was asked, and the sentences to say now, in your words. Transcription runs on your Mac; the coaching runs through Claude Code with the Claude subscription you already pay for. No API keys, no audio in the cloud, no monthly plan. Free and open source. macOS 14+, Apple Silicon.

**Primo commento del maker:** la storia in tre righe (colloqui in inglese, non madrelingua, volevo frasi da dire e non titoli da interpretare), più "it is a side project: tell me what breaks".

## Reddit

r/macapps, r/ClaudeAI (dove si parla di Claude Code), r/jobs con cautela (molti vietano i tool da colloquio).

**Titolo:** `I built a free, local AI coach for calls on macOS: it runs on your Claude subscription, no API keys, audio never leaves the Mac`

**Testo:** versione corta dello Show HN, con il link e una riga sulla scheda (LORO sopra, IO sotto).

## LinkedIn (Gabriele)

**Italiano:**

> Ho costruito un'app per i colloqui e le chiamate di vendita, scritta insieme a Claude. Ascolta le due voci della chiamata, le confronta con un brief che prepari prima e ti mostra sopra la webcam cosa ti hanno chiesto e le frasi da dire, nelle tue parole. Tutto sul Mac: l'audio non esce dal computer, e il "cervello" è l'abbonamento Claude che hai già. Gratis e open source. Se fate colloqui in una lingua che non è la vostra, è nata per quello. Link nei commenti.

**English:**

> I built an app for job interviews and sales calls, written with Claude. It listens to both sides of the call, compares them with a brief you prepared, and shows above your webcam what was asked and the sentences to say, in your words. Everything stays on the Mac: audio never leaves it, and the brain is the Claude subscription you already have. Free and open source. If you interview in a language that is not your own, this is for you. Link in the comments.

## Directory e liste

- AlternativeTo: "Call Copilot" come alternativa a Cluely, Parakeet AI, Final Round AI. Blurb: la descrizione Product Hunt.
- GitHub: descrizione del repo `Silent AI coach for calls on macOS: local transcription, your Claude plan, a brief you wrote`; topics `macos`, `swift`, `claude-code`, `speech-recognition`, `interview`, `sales`, `ai-assistant`, `screencapturekit`.
- futuretools.io, theresanaiforthat.com, toolradar.com: i siti che elencano Parakeet; moduli di invio gratuiti.

## Ordine

1. Repo pubblico, dominio proprio, Search Console con sitemap inviata.
2. LinkedIn (rete calda) e AlternativeTo lo stesso giorno.
3. Show HN un martedì o mercoledì mattina (ora USA); rispondere ai commenti per le prime due ore.
4. Product Hunt la settimana dopo, con 2-3 amici pronti a commentare.
