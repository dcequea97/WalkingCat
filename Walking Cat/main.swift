import AppKit

// Desktop pet: an agent app (no Dock icon, no windows) that puts a cat on top
// of everything and lets it get on with its business.

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var pet: CatPet?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let pet = CatPet()
        pet.start()
        self.pet = pet

        // Menu bar item: the pet has no window, so this is how you get rid of it.
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = pet.statusImage
        item.button?.toolTip = "Desktop Cat"
        let menu = NSMenu()
        let quit = NSMenuItem(title: "Quit Desktop Cat", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        item.menu = menu
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
