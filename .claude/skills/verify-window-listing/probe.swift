
import AppKit
let policy: NSApplication.ActivationPolicy = CommandLine.arguments[1] == "accessory" ? .accessory : .regular
let app = NSApplication.shared
app.setActivationPolicy(policy)
let w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 420, height: 200), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
w.title = "Probe update dialog (" + CommandLine.arguments[1] + ")"
w.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
app.run()
