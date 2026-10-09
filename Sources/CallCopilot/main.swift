import AppKit

// App solo barra dei menu: nessuna icona nel Dock, nessuna finestra principale.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
