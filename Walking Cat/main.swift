import AppKit

// Desktop pet: an agent app (no Dock icon, no windows) that puts a cat on top
// of everything and lets it get on with its business.

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var pets: [CatPet] = []
    private let ball = BallToy()
    private let bird = BirdToy()
    private let bowls = BowlStation()
    private let litterBox = LitterBoxStation()
    private let scratchingPost = ScratchingPostStation()
    private let catHouse = CatHouseStation()
    private let needsMonitor = NeedsMonitor()
    private var introHouse: CatHouse?
    private var statusItem: NSStatusItem?
    private var petStatusItem: NSMenuItem?
    private var bowlStatusItem: NSMenuItem?
    private var showBowlsItem: NSMenuItem?
    private var showLitterItem: NSMenuItem?
    private var showScratchItem: NSMenuItem?
    private var showHouseItem: NSMenuItem?
    private var showMonitorItem: NSMenuItem?
    private var ballSizeItems: [BallToy.Size: NSMenuItem] = [:]
    private var hideBallItem: NSMenuItem?
    private var showBirdsItem: NSMenuItem?
    private var callBirdItem: NSMenuItem?
    private var callBackItem: NSMenuItem?
    private var choiceItems: [CatChoice: NSMenuItem] = [:]
    private var choice: CatChoice = .cocoa
    // Large is the size the cats were drawn at; the others shrink from there.
    private let sizes: [(title: String, scale: CGFloat)] = [("Small", 0.45), ("Medium", 0.7), ("Large", 1)]
    private var sizeItems: [NSMenuItem] = []
    private var scale: CGFloat = 1

    private var autoHideFullscreenItem: NSMenuItem?
    private var walkOnWindowsItem: NSMenuItem?
    private let breakOptions: [(title: String, minutes: Int)] = [("Off", 0), ("25 min", 25), ("45 min", 45)]
    private var breakItems: [NSMenuItem] = []
    private var autoHideFullscreen = false
    private var walkOnWindows = true
    private var breakMinutes = 25

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item

        let menu = NSMenu()
        menu.delegate = self

        let petStatus = NSMenuItem(title: "Cocoa: Chilling", action: nil, keyEquivalent: "")
        petStatus.isEnabled = false
        menu.addItem(petStatus)
        petStatusItem = petStatus

        let bowlStatus = NSMenuItem(title: "Food 100% · Water 100%", action: nil, keyEquivalent: "")
        bowlStatus.isEnabled = false
        menu.addItem(bowlStatus)
        bowlStatusItem = bowlStatus

        let bowlsMenu = NSMenu()
        let refillBoth = NSMenuItem(title: "Refill Food & Water", action: #selector(refillBoth), keyEquivalent: "")
        refillBoth.target = self
        bowlsMenu.addItem(refillBoth)
        let refillFood = NSMenuItem(title: "Refill Food", action: #selector(refillFood), keyEquivalent: "")
        refillFood.target = self
        bowlsMenu.addItem(refillFood)
        let refillWater = NSMenuItem(title: "Refill Water", action: #selector(refillWater), keyEquivalent: "")
        refillWater.target = self
        bowlsMenu.addItem(refillWater)
        bowlsMenu.addItem(NSMenuItem.separator())
        let showBowls = NSMenuItem(title: "Show Bowls", action: #selector(toggleBowls), keyEquivalent: "")
        showBowls.target = self
        bowlsMenu.addItem(showBowls)
        showBowlsItem = showBowls

        let bowlsItem = NSMenuItem(title: "Food & Water", action: nil, keyEquivalent: "")
        bowlsItem.submenu = bowlsMenu
        menu.addItem(bowlsItem)

        let litterMenu = NSMenu()
        let cleanLitter = NSMenuItem(title: "Clean Litter Box", action: #selector(cleanLitterBox), keyEquivalent: "")
        cleanLitter.target = self
        litterMenu.addItem(cleanLitter)
        litterMenu.addItem(NSMenuItem.separator())
        let showLitter = NSMenuItem(title: "Show Litter Box", action: #selector(toggleLitterBox), keyEquivalent: "")
        showLitter.target = self
        litterMenu.addItem(showLitter)
        showLitterItem = showLitter

        let litterItem = NSMenuItem(title: "Litter Box", action: nil, keyEquivalent: "")
        litterItem.submenu = litterMenu
        menu.addItem(litterItem)

        let showScratch = NSMenuItem(title: "Show Scratching Post", action: #selector(toggleScratchingPost), keyEquivalent: "")
        showScratch.target = self
        menu.addItem(showScratch)
        showScratchItem = showScratch

        let showHouse = NSMenuItem(title: "Show Cat House", action: #selector(toggleCatHouse), keyEquivalent: "")
        showHouse.target = self
        menu.addItem(showHouse)
        showHouseItem = showHouse

        let showMonitor = NSMenuItem(title: "Show Needs Monitor", action: #selector(toggleNeedsMonitor), keyEquivalent: "")
        showMonitor.target = self
        menu.addItem(showMonitor)
        showMonitorItem = showMonitor

        menu.addItem(NSMenuItem.separator())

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

        // How big the ball is, and whether it is on the desk at all.
        let ballMenu = NSMenu()
        for (i, ballSize) in [BallToy.Size.big, .small, .medium].enumerated() {
            let menuItem = NSMenuItem(title: ballSize.title, action: #selector(selectBallSize(_:)), keyEquivalent: "")
            menuItem.target = self
            menuItem.tag = i
            ballMenu.addItem(menuItem)
            ballSizeItems[ballSize] = menuItem
        }
        ballMenu.addItem(NSMenuItem.separator())
        let hideBall = NSMenuItem(title: "Hide Ball", action: #selector(toggleBall), keyEquivalent: "")
        hideBall.target = self
        ballMenu.addItem(hideBall)
        hideBallItem = hideBall
        let ballItem = NSMenuItem(title: "Ball", action: nil, keyEquivalent: "")
        ballItem.submenu = ballMenu
        menu.addItem(ballItem)

        // The wild bird that flies past.
        let birdMenu = NSMenu()
        let showBirds = NSMenuItem(title: "Show Birds", action: #selector(toggleBirds), keyEquivalent: "")
        showBirds.target = self
        birdMenu.addItem(showBirds)
        showBirdsItem = showBirds
        birdMenu.addItem(NSMenuItem.separator())
        let callBird = NSMenuItem(title: "Call a bird", action: #selector(callBird), keyEquivalent: "")
        callBird.target = self
        birdMenu.addItem(callBird)
        callBirdItem = callBird
        let birdItem = NSMenuItem(title: "Bird", action: nil, keyEquivalent: "")
        birdItem.submenu = birdMenu
        menu.addItem(birdItem)

        menu.addItem(NSMenuItem.separator())

        let walkWin = NSMenuItem(title: "Walk on active window", action: #selector(toggleWalkOnWindows), keyEquivalent: "")
        walkWin.target = self
        menu.addItem(walkWin)
        walkOnWindowsItem = walkWin

        let autoHide = NSMenuItem(title: "Auto-hide in fullscreen", action: #selector(toggleAutoHideFullscreen), keyEquivalent: "")
        autoHide.target = self
        menu.addItem(autoHide)
        autoHideFullscreenItem = autoHide

        let breakMenu = NSMenu()
        for (i, opt) in breakOptions.enumerated() {
            let menuItem = NSMenuItem(title: opt.title, action: #selector(selectBreak(_:)), keyEquivalent: "")
            menuItem.target = self
            menuItem.tag = i
            breakMenu.addItem(menuItem)
            breakItems.append(menuItem)
        }
        let breakItem = NSMenuItem(title: "Break reminder", action: nil, keyEquivalent: "")
        breakItem.submenu = breakMenu
        menu.addItem(breakItem)

        menu.addItem(NSMenuItem.separator())

        let callBack = NSMenuItem(title: "Call the cat back", action: #selector(callBack), keyEquivalent: "")
        callBack.target = self
        callBack.isEnabled = false
        menu.addItem(callBack)
        callBackItem = callBack

        let quit = NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        item.menu = menu

        // Remember the last choices.
        let defaults = UserDefaults.standard
        if let saved = CatChoice(rawValue: defaults.integer(forKey: "catChoice")) {
            choice = saved
        }
        let savedScale = CGFloat(defaults.double(forKey: "catScale"))
        // Tolerance: a scale saved as a float (e.g. `defaults write -float`) is not exactly 0.45.
        if let matched = sizes.first(where: { abs($0.scale - savedScale) < 0.001 }) { scale = matched.scale }
        if defaults.object(forKey: "autoHideFullscreen") != nil {
            autoHideFullscreen = defaults.bool(forKey: "autoHideFullscreen")
        }
        if defaults.object(forKey: "walkOnWindows") != nil {
            walkOnWindows = defaults.bool(forKey: "walkOnWindows")
        }
        if defaults.object(forKey: "breakMinutes") != nil {
            let savedBreak = defaults.integer(forKey: "breakMinutes")
            if breakOptions.contains(where: { $0.minutes == savedBreak }) {
                breakMinutes = savedBreak
            }
        }
        bowls.setScale(scale)
        bowls.onRefill = { [weak self] food, water in
            self?.pets.forEach { $0.notifyBowlRefilled(food: food, water: water) }
        }
        bowls.onChange = { [weak self] in self?.refreshMenu() }
        bowls.start()

        litterBox.setScale(scale)
        litterBox.onClean = { [weak self] in
            self?.pets.forEach { $0.notifyLitterCleaned() }
        }
        litterBox.onChange = { [weak self] in self?.refreshMenu() }
        litterBox.start()

        scratchingPost.setScale(scale)
        scratchingPost.onInteract = { [weak self] in
            self?.pets.forEach { $0.notifyScratchPostClicked() }
        }
        scratchingPost.onChange = { [weak self] in self?.refreshMenu() }
        scratchingPost.start()

        catHouse.setScale(scale)
        catHouse.onWakeOccupant = { [weak self] in
            self?.pets.forEach { $0.wakeFromHouse() }
        }
        catHouse.onChange = { [weak self] in self?.refreshMenu() }
        catHouse.start()

        needsMonitor.dataProvider = { [weak self] in
            guard let self else { return ([], "") }
            let fPct = Int((self.bowls.foodLevel * 100).rounded())
            let wPct = Int((self.bowls.waterLevel * 100).rounded())
            let footer = "Food \(fPct)% · Water \(wPct)% · Litter \(self.litterBox.uses)/3"
            return (self.pets.map(\.needSnapshot), footer)
        }
        needsMonitor.start()

        ball.setScale(scale)
        ball.onThrow = { [weak self] byCat in
            self?.pets.forEach { $0.notifyBallThrown(byCat: byCat) }
        }
        ball.start()

        if UserDefaults.standard.object(forKey: "showBirds") != nil {
            bird.isEnabled = UserDefaults.standard.bool(forKey: "showBirds")
        }
        bird.start()

        setCats(choice, withHouseIntro: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        introHouse?.dismiss()
        pets.forEach { $0.saveNeeds() }
        ball.dismiss()
        bird.dismiss()
        bowls.dismiss()
        litterBox.dismiss()
        scratchingPost.dismiss()
        catHouse.dismiss()
        needsMonitor.dismiss()
    }

    func menuWillOpen(_ menu: NSMenu) {
        refreshMenu()
    }

    // MARK: bowls

    @objc private func refillBoth() {
        bowls.refill(food: true, water: true)
    }

    @objc private func refillFood() {
        bowls.refill(food: true, water: false)
    }

    @objc private func refillWater() {
        bowls.refill(food: false, water: true)
    }

    @objc private func toggleBowls() {
        bowls.setVisible(!bowls.isVisible)
        refreshMenu()
    }

    @objc private func cleanLitterBox() {
        litterBox.clean()
    }

    @objc private func toggleLitterBox() {
        litterBox.setVisible(!litterBox.isVisible)
        refreshMenu()
    }

    @objc private func toggleScratchingPost() {
        scratchingPost.setVisible(!scratchingPost.isVisible)
        refreshMenu()
    }

    @objc private func toggleCatHouse() {
        if catHouse.isVisible {
            pets.forEach { $0.wakeFromHouse() }
        }
        catHouse.setVisible(!catHouse.isVisible)
        refreshMenu()
    }

    @objc private func toggleNeedsMonitor() {
        needsMonitor.setVisible(!needsMonitor.isVisible)
        refreshMenu()
    }

    @objc private func toggleBall() {
        ball.setVisible(!ball.isVisible)
        refreshMenu()
    }

    @objc private func selectBallSize(_ sender: NSMenuItem) {
        let sizes: [BallToy.Size] = [.big, .small, .medium]
        guard sizes.indices.contains(sender.tag) else { return }
        ball.setSize(sizes[sender.tag])
        refreshMenu()
    }

    @objc private func toggleBirds() {
        bird.isEnabled.toggle()
        UserDefaults.standard.set(bird.isEnabled, forKey: "showBirds")
        refreshMenu()
    }

    @objc private func callBird() {
        bird.summon()
    }

    // MARK: preferences

    @objc private func toggleAutoHideFullscreen() {
        autoHideFullscreen.toggle()
        UserDefaults.standard.set(autoHideFullscreen, forKey: "autoHideFullscreen")
        pets.forEach { $0.autoHideFullscreen = autoHideFullscreen }
        refreshMenu()
    }

    @objc private func toggleWalkOnWindows() {
        walkOnWindows.toggle()
        UserDefaults.standard.set(walkOnWindows, forKey: "walkOnWindows")
        pets.forEach { $0.walkOnWindows = walkOnWindows }
        refreshMenu()
    }

    @objc private func selectBreak(_ sender: NSMenuItem) {
        guard breakOptions.indices.contains(sender.tag) else { return }
        breakMinutes = breakOptions[sender.tag].minutes
        UserDefaults.standard.set(breakMinutes, forKey: "breakMinutes")
        pets.forEach { $0.breakMinutes = breakMinutes }
        refreshMenu()
    }

    // MARK: size

    @objc private func selectSize(_ sender: NSMenuItem) {
        guard sizes.indices.contains(sender.tag) else { return }
        scale = sizes[sender.tag].scale
        UserDefaults.standard.set(Double(scale), forKey: "catScale")
        ball.setScale(scale)
        bowls.setScale(scale)
        litterBox.setScale(scale)
        scratchingPost.setScale(scale)
        catHouse.setScale(scale)
        pets.forEach { $0.setScale(scale) }
        refreshMenu()
    }

    // MARK: cats

    @objc private func selectCats(_ sender: NSMenuItem) {
        guard let c = CatChoice(rawValue: sender.tag) else { return }
        UserDefaults.standard.set(c.rawValue, forKey: "catChoice")
        setCats(c, withHouseIntro: true)
    }

    private func setCats(_ c: CatChoice, withHouseIntro: Bool = false) {
        choice = c
        introHouse?.dismiss()
        introHouse = nil
        pets.forEach { $0.dismiss() }
        pets = []

        var houseX: CGFloat? = nil
        if withHouseIntro {
            if catHouse.isVisible {
                houseX = catHouse.doorwayX
            } else {
                let mouse = NSEvent.mouseLocation
                let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main
                let frame = screen?.frame ?? CatPet.world
                let cx = frame.minX + frame.width * 0.30
                let hold: TimeInterval = c.sheets.count > 1 ? 2.1 : 1.65
                let house = CatHouse(at: cx, floorY: frame.minY, scale: scale, holdDuration: hold)
                house.play()
                introHouse = house
                houseX = cx
            }
        }

        for (i, sheet) in c.sheets.enumerated() {
            // The second cat aims a little to the side, so they don't stack.
            let pet = CatPet(sheet: sheet, targetOffset: i == 0 ? 0 : 130)
            pet.bowls = bowls
            pet.litterBox = litterBox
            pet.scratchingPost = scratchingPost
            pet.catHouse = catHouse
            pet.needsMonitor = needsMonitor
            pet.ball = ball
            pet.bird = bird
            pet.setScale(scale)
            pet.autoHideFullscreen = autoHideFullscreen
            pet.walkOnWindows = walkOnWindows
            pet.breakMinutes = breakMinutes
            pet.isBreakGuide = (i == 0)
            pet.onFullscreenChange = { [weak self] hidden in
                self?.ball.setFullscreenHidden(hidden)
                self?.bird.setFullscreenHidden(hidden)
            }
            pet.onAwayChange = { [weak self] in self?.refreshMenu() }
            pets.append(pet)
            if let hx = houseX {
                pet.start(fromHouseAt: hx, delay: 0.45 + Double(i) * 0.50, walkDirection: i == 0 ? 1 : -1)
            } else {
                pet.start()
            }
        }

        // Two cats on screen: they know about each other.
        if pets.count == 2 {
            pets[0].partner = pets[1]
            pets[1].partner = pets[0]
        }

        // The bird turns up on the display the cats are on.
        if let cat = pets.first {
            let point = CGPoint(x: cat.catRect.midX, y: cat.catRect.midY)
            var found: NSScreen?
            for screen in NSScreen.screens {
                if screen.frame.contains(point) { found = screen; break }
            }
            bird.spawnScreen = found
        }

        statusItem?.button?.image = pets.first?.statusImage
        needsMonitor.refreshNow()
        refreshMenu()
    }

    // MARK: menu state

    private func refreshMenu() {
        petStatusItem?.title = pets.map(\.statusSummary).joined(separator: "  |  ")
        let fPct = Int((bowls.foodLevel * 100).rounded())
        let wPct = Int((bowls.waterLevel * 100).rounded())
        bowlStatusItem?.title = "Food \(fPct)% · Water \(wPct)% · Litter: \(litterBox.statusText)"
        showBowlsItem?.state = bowls.isVisible ? .on : .off
        showLitterItem?.state = litterBox.isVisible ? .on : .off
        showScratchItem?.state = scratchingPost.isVisible ? .on : .off
        showHouseItem?.state = catHouse.isVisible ? .on : .off
        showMonitorItem?.state = needsMonitor.isVisible ? .on : .off
        for (ballSize, menuItem) in ballSizeItems {
            menuItem.state = ball.size == ballSize ? .on : .off
        }
        hideBallItem?.state = ball.isVisible ? .off : .on
        showBirdsItem?.state = bird.isEnabled ? .on : .off
        // There is no point calling a bird that is switched off.
        callBirdItem?.isEnabled = bird.isEnabled
        // No cat about, no bird.
        bird.hasAudience = pets.contains { !$0.isAway }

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
            menuItem.state = abs(sizes[i].scale - scale) < 0.001 ? .on : .off
        }
        autoHideFullscreenItem?.state = autoHideFullscreen ? .on : .off
        walkOnWindowsItem?.state = walkOnWindows ? .on : .off
        for (i, menuItem) in breakItems.enumerated() {
            menuItem.state = breakOptions[i].minutes == breakMinutes ? .on : .off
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
