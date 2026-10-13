import AppKit

// Lo stesso eseguibile, lanciato dall'app con `--recognizer`, fa da riconoscitore
// vocale in un processo separato (vedi RecognizerHelper).
if let index = CommandLine.arguments.firstIndex(of: "--recognizer") {
    RecognizerHelper.run(arguments: Array(CommandLine.arguments[(index + 1)...]))
}

// Scrivere a un helper già morto non deve chiudere l'app.
signal(SIGPIPE, SIG_IGN)

// App solo barra dei menu: nessuna icona nel Dock, nessuna finestra principale.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
