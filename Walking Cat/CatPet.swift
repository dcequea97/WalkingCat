import AppKit

// MARK: - Animation clips
//
// The sheet is 8 rows x 6 columns; frame index = row * 6 + column.
// Row 0 idle · 1 walk · 2 run · 3 sit · 4 sleep · 5 leap · 6 paw · 7 stretch

struct Clip {
    let frames: [Int]
    let fps: Double
    let loops: Bool
}

enum Action {
    case idle, walk, run, chase, sit, sleep, play, jump, stretch

    var clip: Clip {
        switch self {
        case .idle:    return Clip(frames: [0, 1, 2, 3, 4, 5], fps: 2.4, loops: true)
        case .walk:    return Clip(frames: [6, 7, 8, 9, 10, 11], fps: 9, loops: true)
        case .run:     return Clip(frames: [12, 13, 14, 15, 16, 17], fps: 14, loops: true)
        case .chase:   return Clip(frames: [12, 13, 14, 15, 16, 17], fps: 14, loops: true)
        case .sit:     return Clip(frames: [19, 20, 21, 22, 23], fps: 2.4, loops: true)
        case .sleep:   return Clip(frames: [24, 25, 26, 27, 28, 29], fps: 1.6, loops: true)
        case .play:    return Clip(frames: [36, 37, 38], fps: 5, loops: true)
        case .jump:    return Clip(frames: [31, 32, 33, 34, 35], fps: 9, loops: false)
        case .stretch: return Clip(frames: [42, 43, 44, 45], fps: 3.5, loops: false)
        }
    }
}

// MARK: - Cat-to-cat behaviour

/// What a cat is doing with the other cat, if anything.
enum Social {
    case none
    case greet     // walk up to each other, sit nose to nose, paw at each other
    case follow    // trot after the other cat for a while
    case play      // chase and pounce, taking turns at who chases
}

// MARK: - Drawing

/// Draws the current frame (cross-faded from the previous one) and mirrors it
/// horizontally when the cat faces left.
final class PetView: NSView {
    var current: CGImage?
    var previous: CGImage?
    var fade: CGFloat = 1
    var facingLeft = false
    /// Size multiplier chosen from the menu.
    var scale: CGFloat = 1

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        func paint(_ image: CGImage?, _ alpha: CGFloat) {
            guard let image else { return }
            ctx.saveGState()
            ctx.setAlpha(alpha)
            if facingLeft {
                ctx.translateBy(x: bounds.width, y: 0)
                ctx.scaleBy(x: -1, y: 1)
            }
            let w = CGFloat(image.width) * scale, h = CGFloat(image.height) * scale
            // feet stay on the floor line; body centred horizontally
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: (bounds.width - w) / 2, y: 0, width: w, height: h))
            ctx.restoreGState()
        }
        if fade < 1 { paint(previous, 1 - fade) }
        paint(current, fade)
    }
}

// MARK: - Which cat

/// The two cats, each with its own sheet of 48 frames.
enum CatSheet: String, CaseIterable {
    case cocoa = "a"      // brown and white coat, blue eyes
    case mango = "b"      // cream coat with orange markings, green eyes

    var title: String { self == .cocoa ? "Cocoa" : "Mango" }
    /// Frame file names are prefixed so both sets can share one folder.
    var prefix: String { rawValue + "_" }
}

/// How many cats live on the screen.
enum CatChoice: Int, CaseIterable {
    case cocoa = 0
    case mango = 1
    case both = 2

    var title: String {
        switch self {
        case .cocoa: return CatSheet.cocoa.title
        case .mango: return CatSheet.mango.title
        case .both: return "Both cats"
        }
    }

    /// What to call them in the menu bar tooltip.
    var displayName: String {
        switch self {
        case .cocoa: return "Cocoa"
        case .mango: return "Mango"
        case .both: return "Cocoa & Mango"
        }
    }

    var sheets: [CatSheet] {
        switch self {
        case .cocoa: return [.cocoa]
        case .mango: return [.mango]
        case .both: return [.cocoa, .mango]
        }
    }
}

// MARK: - The pet

final class CatPet: NSObject {

    // MARK: tuning
    private let walkSpeed: CGFloat = 62
    private let runSpeed: CGFloat = 210
    private let jumpHeight: CGFloat = 120
    private let jumpDuration: TimeInterval = 0.55
    private let fadeDuration: TimeInterval = 0.14
    private let chaseCooldown: TimeInterval = 5
    /// Cat attitude: how often a click actually gets a reaction.
    private let attentionChance: Double = 0.3
    /// Less chasing: how often a darting cursor is worth the trouble at all.
    private let chaseChance: Double = 0.35
    private let pounceSpeed: CGFloat = 300
    private let socialChance: Double = 0.6
    /// Further apart than this the cats can't see each other, so they only follow.
    private let greetRange: CGFloat = 520

    // MARK: state
    private let sheet: CatSheet
    /// Where this cat aims relative to the cursor, so two cats don't stack.
    private let targetOffset: CGFloat
    private let window: NSWindow
    private let view = PetView()
    /// The unscaled size of the biggest frame.
    private var baseSize = CGSize(width: 10, height: 10)
    private var frames = [CGImage?](repeating: nil, count: 48)
    private var action: Action = .idle
    private var clip = Action.idle.clip
    private var clipTime: TimeInterval = 0
    private var framePos = 0
    private var fade: CGFloat = 1
    private var facingLeft = false
    /// Which way the cat is travelling: 1 to the right, -1 to the left.
    private var direction: CGFloat = 1

    private var x: CGFloat = 0            // world x of the cat's feet
    private var jumpOffset: CGFloat = 0
    private var jumpT: TimeInterval = 0
    private var pendingSleep = false
    private var decisionIn: TimeInterval = 2
    private var cooldown: TimeInterval = 0
    private var mouseStillFor: TimeInterval = 0
    private var dartUntil: TimeInterval = 0
    private var clock: TimeInterval = 0
    private var lastMouse = NSEvent.mouseLocation

    /// The other cat, when two are on screen.
    weak var partner: CatPet?
    private var social: Social = .none
    private var socialUntil: TimeInterval = 0
    private var socialCooldown: TimeInterval = 0
    /// In a game of chase, whether this cat is the one doing the chasing.
    private var isChaser = false
    /// In a game of chase, when the next pounce is allowed.
    private var pounceReadyAt: TimeInterval = 0

    /// Timers: the animation loop, the pending single-click reaction, and the
    /// wake-up after the cat has been sent away.
    private var tickTimer: Timer?
    private var reactTimer: Timer?
    private var wakeTimer: Timer?
    private var monitor: Any?
    private var lastClickAt: TimeInterval = 0
    private var lastClickPoint = CGPoint.zero

    /// True while the cat is off doing its own thing.
    private(set) var isAway = false
    private(set) var awayUntil: Date?

    /// Called when the cat goes away or comes back, so the menu can reflect it.
    var onAwayChange: (() -> Void)?

    /// The cat's painted rectangle in screen coordinates (for click tests).
    private(set) var catRect = CGRect.zero

    init(sheet: CatSheet, targetOffset: CGFloat = 0) {
        self.sheet = sheet
        self.targetOffset = targetOffset
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                          styleMask: [.borderless, .nonactivatingPanel],
                          backing: .buffered, defer: false)
        super.init()
        configureWindow()
        loadFrames()
    }

    // MARK: setup

    private func configureWindow() {
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .statusBar          // above ordinary windows and the Dock
        window.ignoresMouseEvents = true   // clicks pass through to your work
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.contentView = view
    }

    private func loadFrames() {
        // Frames live in Resources/Frames; a bundled folder keeps that layout,
        // but a flattened copy still has to work, so look in both places.
        var images: [String: CGImage] = [:]
        let urls = (Bundle.main.urls(forResourcesWithExtension: "png", subdirectory: "Frames") ?? [])
            + (Bundle.main.urls(forResourcesWithExtension: "png", subdirectory: nil) ?? [])
        for url in urls {
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { continue }
            images[url.lastPathComponent] = img
        }
        // Sheet order: row * 6 + column.
        for row in 0..<8 {
            for col in 0..<6 {
                if let img = images["\(sheet.prefix)r\(row)c\(col).png"] { frames[row * 6 + col] = img }
            }
        }
        let loaded = frames.compactMap { $0 }
        guard !loaded.isEmpty else {
            NSLog("CatPet: no frames found in the bundle for \(sheet)")
            return
        }
        let w = CGFloat(loaded.map(\.width).max() ?? 1)
        let h = CGFloat(loaded.map(\.height).max() ?? 1)
        baseSize = CGSize(width: w, height: h)
        setScale(view.scale)
    }

    /// Resize the cat (1 = as drawn on the sheet).
    func setScale(_ scale: CGFloat) {
        view.scale = scale
        window.setContentSize(NSSize(width: baseSize.width * scale, height: baseSize.height * scale))
        placeWindow()
    }

    var statusImage: NSImage? {
        guard let first = frames.compactMap({ $0 }).first else { return nil }
        return NSImage(cgImage: first, size: NSSize(width: 18, height: 18))
    }

    func start() {
        // Start on the screen the cursor is on.
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main {
            x = screen.frame.midX + targetOffset * 2
        } else {
            x = Self.world.midX + targetOffset * 2
        }
        lastMouse = mouse
        placeWindow()
        window.orderFrontRegardless()

        // The window ignores mouse events, so clicks are picked up globally.
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self else { return }
            let p = NSEvent.mouseLocation
            guard self.catRect.insetBy(dx: -12, dy: -12).contains(p) else { return }

            if event.type == .rightMouseDown {
                self.react(to: p)
                return
            }
            // A single click gets the cat's attention; a double click sends it
            // away for a while.
            let now = event.timestamp
            let isDouble = event.clickCount >= 2
                || (now - self.lastClickAt < 0.45
                    && hypot(p.x - self.lastClickPoint.x, p.y - self.lastClickPoint.y) < 14)
            self.lastClickAt = now
            self.lastClickPoint = p
            if isDouble {
                self.reactTimer?.invalidate()
                self.reactTimer = nil
                self.vanish()
            } else {
                // Wait a moment: the second click of a double click cancels this.
                self.reactTimer?.invalidate()
                let t = Timer(timeInterval: 0.3, repeats: false) { [weak self] _ in
                    self?.reactTimer = nil
                    self?.react(to: p)
                }
                RunLoop.main.add(t, forMode: .common)
                self.reactTimer = t
            }
        }

        startTicking()
    }

    private func startTicking() {
        guard tickTimer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        tickTimer = t
    }

    private func stopTicking() {
        tickTimer?.invalidate()
        tickTimer = nil
    }

    /// Take the cat off the screen for good (used when switching cats).
    func dismiss() {
        stopTicking()
        reactTimer?.invalidate()
        reactTimer = nil
        wakeTimer?.invalidate()
        wakeTimer = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        window.orderOut(nil)
    }

    // MARK: going away

    /// Double click: the cat slips off for 15 to 45 minutes.
    func vanish() {
        guard !isAway else { return }
        isAway = true
        social = .none
        let away = TimeInterval.random(in: 15 * 60 ... 45 * 60)
        awayUntil = Date().addingTimeInterval(away)
        reactTimer?.invalidate()
        reactTimer = nil
        stopTicking()
        window.orderOut(nil)
        onAwayChange?()

        let t = Timer(timeInterval: away, repeats: false) { [weak self] _ in self?.comeBack() }
        RunLoop.main.add(t, forMode: .common)
        wakeTimer = t
    }

    /// Bring the cat back early.
    func callBack() {
        guard isAway else { return }
        wakeTimer?.invalidate()
        wakeTimer = nil
        comeBack()
    }

    private func comeBack() {
        guard isAway else { return }
        isAway = false
        awayUntil = nil
        window.orderFrontRegardless()
        startTicking()
        setAction(.stretch)
        onAwayChange?()
    }

    /// Union of all screens, in global coordinates.
    static var world: CGRect {
        NSScreen.screens.map(\.frame).reduce(.null) { $0.union($1) }
    }

    /// The bottom edge of the screen the cat is standing on. Displays can sit at
    /// different heights, so the floor is looked up per position rather than
    /// taken from the union.
    static func floor(at x: CGFloat) -> CGFloat {
        let screens = NSScreen.screens
        if let screen = screens.first(where: { x >= $0.frame.minX && x <= $0.frame.maxX }) {
            return screen.frame.minY
        }
        return screens.min(by: { abs($0.frame.midX - x) < abs($1.frame.midX - x) })?.frame.minY ?? 0
    }

    // MARK: frame

    private func tick() {
        let dt = 1.0 / 60.0
        clock += dt
        let mouse = NSEvent.mouseLocation
        let moved = hypot(mouse.x - lastMouse.x, mouse.y - lastMouse.y)
        lastMouse = mouse
        mouseStillFor = moved > 1.5 ? 0 : mouseStillFor + dt
        cooldown = max(0, cooldown - dt)

        // A darting cursor is worth chasing.
        if moved / dt > 450 { dartUntil = clock + 1.5 }

        advanceClip(dt)
        move(dt, mouse: mouse)
        if cooldown == 0, clock < dartUntil, abs(aim(at: mouse).x - x) > 130 {
            switch action {
            case .idle, .walk, .sit, .play:
                // Less chasing: most of the time the cursor isn't worth it.
                // The cooldown is spent either way, or this rolls every frame.
                cooldown = chaseCooldown
                if Double.random(in: 0...1) < chaseChance { setAction(.chase) }
            case .sleep:
                // A napping cat mostly sleeps through it too.
                cooldown = chaseCooldown
                if Double.random(in: 0...1) < chaseChance { setAction(.stretch) }
            default:
                break
            }
        }
        decide(dt, mouse: mouse)
        socialStep(dt)
        placeWindow()
    }

    /// Where this cat wants to be: the cursor, nudged so two cats don't pile up
    /// on the same spot.
    private func aim(at mouse: CGPoint) -> CGPoint {
        CGPoint(x: mouse.x + targetOffset, y: mouse.y)
    }

    private func advanceClip(_ dt: TimeInterval) {
        clipTime += dt
        let frameDuration = 1.0 / clip.fps
        while clipTime >= frameDuration {
            clipTime -= frameDuration
            framePos += 1
            if framePos >= clip.frames.count {
                if clip.loops {
                    framePos = 0
                } else {
                    framePos = clip.frames.count - 1
                    endOfClip()
                    break
                }
            }
        }
        if fade < 1 {
            fade = min(1, fade + CGFloat(dt) / CGFloat(fadeDuration))
        }
        view.current = currentImage
        view.needsDisplay = true
    }

    private var currentImage: CGImage? {
        let index = clip.frames[min(framePos, clip.frames.count - 1)]
        return frames.indices.contains(index) ? frames[index] : nil
    }

    private func endOfClip() {
        switch action {
        case .jump, .stretch: setAction(.idle)
        default: break
        }
    }

    // MARK: movement

    private func move(_ dt: TimeInterval, mouse: CGPoint) {
        switch action {
        case .walk:
            facingLeft = direction < 0
            step(direction * walkSpeed * CGFloat(dt))
        case .run:
            facingLeft = direction < 0
            step(direction * runSpeed * CGFloat(dt))
        case .chase:
            let target = aim(at: mouse)
            // The cursor can sit past the end of the cat's stretch of screen:
            // chase the closest point on it, so the cat never runs in circles.
            let b = bounds
            let dx = min(max(target.x, b.lo), b.hi) - x
            if abs(dx) > 26 {
                direction = dx < 0 ? -1 : 1
                facingLeft = direction < 0
                step(direction * runSpeed * CGFloat(dt))
            } else if target.y > Self.floor(at: x) + 70 {
                // The cursor is up in the air: pounce at it.
                setAction(.jump)
                jumpT = 0
            } else {
                setAction(.play)
            }
        case .jump:
            jumpT += dt
            let t = min(1, jumpT / jumpDuration)
            jumpOffset = jumpHeight * CGFloat(4 * t * (1 - t))
            if t >= 1 {
                jumpOffset = 0
                jumpT = 0
                setAction(.idle)
            }
        default:
            jumpOffset = 0
        }

        // Turn to face the cursor when standing still.
        if action == .idle || action == .sit || action == .sleep {
            if mouse.x < x - 12 { facingLeft = true } else if mouse.x > x + 12 { facingLeft = false }
        }
    }

    private func step(_ delta: CGFloat) {
        let b = bounds
        let span = b.hi - b.lo
        guard span > 1 else { return }
        x += delta

        if pendingSleep {
            // Trotting off to bed: stop at the edge instead of wrapping round.
            if x < b.lo {
                x = b.lo
                startSleeping()
            } else if x > b.hi {
                x = b.hi
                startSleeping()
            }
            return
        }

        // Run off one edge and come back in on the other, like an endless
        // runner: 49, 50, -50, -49...
        if x > b.hi {
            x -= span
        } else if x < b.lo {
            x += span
        }
    }

    /// The stretch of screen the cat can walk on: the whole desktop, minus
    /// half a cat at each end so it never hangs off the edge.
    private var bounds: (lo: CGFloat, hi: CGFloat) {
        let world = Self.world
        let half = window.frame.width / 2
        return (min(world.minX + half, world.maxX - half),
                max(world.minX + half, world.maxX - half))
    }

    // MARK: decisions

    private func decide(_ dt: TimeInterval, mouse: CGPoint) {
        decisionIn -= dt
        guard decisionIn <= 0 else { return }
        decisionIn = Double.random(in: 2.5...6.5)

        if social != .none { return }      // busy with the other cat

        if action == .sleep {
            if mouseStillFor < 1.0 {
                pendingSleep = false
                setAction(.stretch)
            }
            return
        }
        // Don't interrupt a chase or a one-shot animation.
        if action == .chase || action == .jump || action == .stretch { return }

        // Drowsy: trot off to the edge and curl up on the taskbar.
        if mouseStillFor > 16, Double.random(in: 0...1) < 0.5 {
            pendingSleep = true
            direction = 1                    // trot off towards the right edge
            let far = Self.world.maxX - x > 300
            setAction(far ? .run : .walk)
            return
        }

        // Two cats on screen: say hello, play, or tag along.
        if let other = partner, cooldown == 0, clock >= socialCooldown,
           isFree, other.isFree, Double.random(in: 0...1) < socialChance {
            startSocial(with: other)
            return
        }

        // Otherwise, pot about.
        switch Double.random(in: 0...1) {
        case ..<0.40: setAction(.idle)
        case ..<0.70: setAction(.walk); direction = Bool.random() ? 1 : -1
        case ..<0.82: setAction(.sit)
        case ..<0.94: setAction(.play)
        default:     setAction(.stretch)
        }
    }

    private func startSleeping() {
        pendingSleep = false
        setAction(.sleep)
    }

    private func react(to point: CGPoint) {
        // Cat attitude: most of the time a click is beneath its notice. It
        // glances over and carries on with whatever it was doing.
        guard Double.random(in: 0...1) < attentionChance else {
            facingLeft = point.x < x
            return
        }
        endSocial()                       // the user always comes first
        cooldown = 1.5
        facingLeft = point.x < x
        if action == .sleep {
            setAction(.stretch)
        } else if Double.random(in: 0...1) < 0.5 {
            setAction(.jump)
            jumpT = 0
        } else {
            setAction(.play)
        }
    }

    // MARK: cat-to-cat

    /// True while this cat can be socialised with: on screen, awake, not
    /// already busy with the other cat, and not mid one-shot animation.
    var isFree: Bool {
        !isAway && !pendingSleep && social == .none
            && action != .sleep && action != .chase
            && action != .jump && action != .stretch
    }

    /// The other cat has started something: take part in it. The length is
    /// given rather than an end time, so each cat's own clock decides when it
    /// ends.
    func join(_ kind: Social, chaser: Bool, for duration: TimeInterval) {
        guard !isAway else { return }
        social = kind
        socialUntil = clock + duration
        isChaser = chaser
        pendingSleep = false
        switch kind {
        case .greet: setAction(.walk)
        case .play:  direction = Bool.random() ? 1 : -1; setAction(.run)
        case .follow, .none: break
        }
    }

    private func startSocial(with other: CatPet) {
        var kind = Social.follow        // too far apart to say hello: catch up first
        if abs(wrappedDx(to: other.x)) < greetRange {
            switch Double.random(in: 0...1) {
            case ..<0.45: kind = .greet
            case ..<0.80: kind = .play
            default:     kind = .follow
            }
        }
        let duration = Double.random(in: 7...12)
        join(kind, chaser: true, for: duration)
        // Greeting and chase take two cats; following does not.
        if kind != .follow { other.join(kind, chaser: false, for: duration) }
    }

    private func endSocial() {
        guard social != .none else { return }
        social = .none
        socialCooldown = clock + Double.random(in: 10...25)
        if action == .sit || action == .play || action == .walk || action == .run {
            setAction(.idle)
        }
        decisionIn = 1
    }

    /// Runs every frame while the cat is doing something with the other cat.
    private func socialStep(_ dt: TimeInterval) {
        guard social != .none else { return }
        guard let other = partner, !other.isAway, other.action != .sleep,
              action != .chase,
              social == .follow || other.social == social else {
            endSocial()                 // the other cat left, or the cursor took over
            return
        }
        if action == .jump { return }   // mid-pounce: finish the leap first

        let dx = wrappedDx(to: other.x) // > 0 when the other cat is to the right
        let near = abs(dx)
        let width = window.frame.width

        switch social {
        case .greet:
            if action == .sit {
                face(dx)
                if clock >= socialUntil { setAction(.play); socialUntil = clock + 2.4 }
            } else if action == .play {
                face(dx)
                if clock >= socialUntil { endSocial() }
            } else if near > width * 0.9 {
                approach(dx, near, dt)
            } else if near < width * 0.6 {
                backOff(dx, dt)          // on top of each other: take a step back first
            } else {
                setAction(.sit)         // nose to nose
                socialUntil = clock + 1.6
            }

        case .follow:
            // Two thresholds (stop at 1.2 widths, set off again at 2), or the
            // follower flips between walking and idling every frame.
            let moving = action == .walk || action == .run
            if near > width * (moving ? 1.2 : 2.0) {
                approach(dx, near, dt)
            } else {
                if moving { setAction(.idle) }
                face(dx)
            }
            if clock >= socialUntil { endSocial() }

        case .play:
            if isChaser {
                if clock < pounceReadyAt {
                    // One of them has just pounced: catch its breath and watch
                    // the other cat run off.
                    setAction(.idle)
                    face(dx)
                } else if near <= width * 0.7 {
                    // Caught it: pounce, and now the other cat does the
                    // chasing. Neither pounces again for a moment, so the cat
                    // that just pounced gets time to run off.
                    setAction(.jump)
                    jumpT = 0
                    isChaser = false
                    other.isChaser = true
                    // Each deadline is on its own cat's clock (see `join`).
                    pounceReadyAt = clock + 1.5
                    other.pounceReadyAt = other.clock + 1.5
                } else {
                    approach(dx, near, dt, speed: pounceSpeed)
                }
            } else {
                // Being chased: keep running, and never through the chaser.
                if (dx < 0 && direction < 0) || (dx > 0 && direction > 0) { direction = -direction }
                facingLeft = direction < 0
                setAction(.run)
                step(direction * runSpeed * CGFloat(dt))
            }
            if clock >= socialUntil { endSocial() }

        case .none:
            break
        }
    }

    /// Trot (or run, if it is a long way off) towards the other cat.
    private func approach(_ dx: CGFloat, _ distance: CGFloat, _ dt: TimeInterval, speed: CGFloat = 0) {
        direction = dx < 0 ? -1 : 1
        facingLeft = direction < 0
        let fast = speed > 0 || distance > 320
        setAction(fast ? .run : .walk)
        step(direction * (speed > 0 ? speed : fast ? runSpeed : walkSpeed) * CGFloat(dt))
    }

    /// Too close together: step back, still looking at the other cat.
    private func backOff(_ dx: CGFloat, _ dt: TimeInterval) {
        direction = dx < 0 ? 1 : -1
        facingLeft = dx < 0
        setAction(.walk)
        step(direction * walkSpeed * CGFloat(dt))
    }

    private func face(_ dx: CGFloat) {
        if abs(dx) > 4 { facingLeft = dx < 0 }
    }

    /// Horizontal distance to the other cat measured the short way round the
    /// wrap-around, so the cats take the nearest way to each other.
    private func wrappedDx(to otherX: CGFloat) -> CGFloat {
        let b = bounds
        let span = b.hi - b.lo
        var dx = otherX - x
        if span > 1 {
            if dx > span / 2 { dx -= span } else if dx < -span / 2 { dx += span }
        }
        return dx
    }

    // MARK: transitions

    private func setAction(_ next: Action) {
        guard next != action else { return }
        // "Trotting off to bed" only means anything while trotting. Anything
        // else (a chase, a click, the other cat) cancels the trip, or the flag
        // would keep the cat from wrapping round the edge and from socialising.
        if next != .walk && next != .run { pendingSleep = false }
        view.previous = currentImage
        action = next
        clip = next.clip
        clipTime = 0
        framePos = 0
        fade = 0
        view.current = currentImage
        view.needsDisplay = true
    }

    // MARK: placement

    private func placeWindow() {
        view.facingLeft = facingLeft
        let size = window.frame.size
        let feetY = Self.floor(at: x) + 2 + jumpOffset
        // The frame is drawn bottom-aligned, so the window's bottom edge is the
        // cat's feet.
        window.setFrameOrigin(NSPoint(x: x - size.width / 2, y: feetY))
        view.needsDisplay = true

        // Where the cat actually is, for click tests.
        if let image = currentImage {
            let w = CGFloat(image.width) * view.scale, h = CGFloat(image.height) * view.scale
            catRect = CGRect(x: window.frame.origin.x + (size.width - w) / 2,
                             y: window.frame.origin.y,
                             width: w, height: h)
        }
    }
}
