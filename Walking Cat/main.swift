import AppKit

// Desktop pet: an agent app (no Dock icon, no windows) that puts a cat on top
// of everything and lets it get on with its business.

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var pets: [CatPet] = []
    private var statusItem: NSStatusItem?
    private var callBackItem: NSMenuItem?
    private var choiceItems: [CatChoice: NSMenuItem] = [:]
    private var choice: CatChoice = .cocoa
    // Large is the size the cats were drawn at; the others shrink from there.
    private let sizes: [(title: String, scale: CGFloat)] = [("Small", 0.45), ("Medium", 0.7), ("Large", 1)]
    private var sizeItems: [NSMenuItem] = []
    private var scale: CGFloat = 1

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item

        let menu = NSMenu()

        // Which cats live on the screen.
        let catsMenu = NSMenu()
        for c in CatChoice.allCases {
            let menuItem = NSMenuItem(title: c.title, action: #selector(selectCats(_:)), keyEquivalent: "")
            menuItem.target = self
            menuItem.tag = c.rawValue
            catsMenu.addItem(menuItem)
            choiceItems[c] = menuItem
        }
        let catsItem = NSMenuItem(title: "Cats", action: nil, keyEquivalent: "")
        catsItem.submenu = catsMenu
        menu.addItem(catsItem)

        // How big the cats are.
        let sizeMenu = NSMenu()
        for (i, s) in sizes.enumerated() {
            let menuItem = NSMenuItem(title: s.title, action: #selector(selectSize(_:)), keyEquivalent: "")
            menuItem.target = self
            menuItem.tag = i
            sizeMenu.addItem(menuItem)
            sizeItems.append(menuItem)
        }
        let sizeItem = NSMenuItem(title: "Size", action: nil, keyEquivalent: "")
        sizeItem.submenu = sizeMenu
        menu.addItem(sizeItem)

        let callBack = NSMenuItem(title: "Call the cat back", action: #selector(callBack), keyEquivalent: "")
        callBack.target = self
        callBack.isEnabled = false
        menu.addItem(callBack)
        callBackItem = callBack

        let quit = NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        item.menu = menu

        // Remember the last choice.
        if let saved = CatChoice(rawValue: UserDefaults.standard.integer(forKey: "catChoice")) {
            choice = saved
        }
        let savedScale = CGFloat(UserDefaults.standard.double(forKey: "catScale"))
        // Tolerance: a scale saved as a float (e.g. `defaults write -float`) is not exactly 0.45.
        if sizes.contains(where: { abs($0.scale - savedScale) < 0.001 }) { scale = savedScale }
        setCats(choice)
    }

    // MARK: size

    @objc private func selectSize(_ sender: NSMenuItem) {
        guard sizes.indices.contains(sender.tag) else { return }
        scale = sizes[sender.tag].scale
        UserDefaults.standard.set(Double(scale), forKey: "catScale")
        pets.forEach { $0.setScale(scale) }
        refreshMenu()
    }

    // MARK: cats

    @objc private func selectCats(_ sender: NSMenuItem) {
        guard let c = CatChoice(rawValue: sender.tag) else { return }
        UserDefaults.standard.set(c.rawValue, forKey: "catChoice")
        setCats(c)
    }

    private func setCats(_ c: CatChoice) {
        choice = c
        pets.forEach { $0.dismiss() }
        pets = []

        for (i, sheet) in c.sheets.enumerated() {
            // The second cat aims a little to the side, so they don't stack.
            let pet = CatPet(sheet: sheet, targetOffset: i == 0 ? 0 : 130 * scale)
            pet.setScale(scale)
            pet.onAwayChange = { [weak self] in self?.refreshMenu() }
            pets.append(pet)
            pet.start()
        }

        // Two cats on screen: they know about each other.
        if pets.count == 2 {
            pets[0].partner = pets[1]
            pets[1].partner = pets[0]
        }

        statusItem?.button?.image = pets.first?.statusImage
        refreshMenu()
    }

    // MARK: menu state

    private func refreshMenu() {
        let away = pets.filter { $0.isAway }
        callBackItem?.isEnabled = !away.isEmpty

        if let until = away.compactMap(\.awayUntil).min() {
            let when = Self.time.string(from: until)
            callBackItem?.title = "Call the cat back (back at \(when))"
            statusItem?.button?.toolTip = "\(choice.displayName) — away until \(when)"
        } else {
            callBackItem?.title = "Call the cat back"
            statusItem?.button?.toolTip = choice.displayName
        }

        for (c, menuItem) in choiceItems {
            menuItem.state = c == choice ? .on : .off
        }
        for (i, menuItem) in sizeItems.enumerated() {
            menuItem.state = sizes[i].scale == scale ? .on : .off
        }
    }

    @objc private func callBack() {
        pets.forEach { $0.callBack() }
        refreshMenu()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private static let time: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f
    }()
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
