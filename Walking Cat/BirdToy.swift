import AppKit

// MARK: - The wild bird

/// A bird that flies across the desktop. The cats spot it, watch it, and
/// leap for it — usually missing.
///
/// It lives in its own little window, one level above the cats, so it can
/// fly over the whole desktop at any height.
final class BirdToy: NSObject {

    // MARK: tuning
    /// How fast the bird cruises, in points per second.
    private let cruise: CGFloat = 165
    /// How quickly it turns towards the next place it wants to go.
    private let turn: CGFloat = 3.2
    /// How long it stays on screen, in seconds. A bird is a quick visit: the
    /// cats go for it straight away.
    private let stay: ClosedRange<Double> = 8...14
    /// How long before the next bird turns up, in seconds.
    private let gap: ClosedRange<Double> = 45...100

    private let window: NSPanel
    private let view = BirdView()
    private var timer: Timer?

    /// Where the bird is, in screen coordinates.
    private(set) var pos = CGPoint.zero
    private var vel = CGPoint.zero
    /// Where it is heading.
    private var target = CGPoint.zero
    /// When it picks the next place to go.
    private var nextTurn: TimeInterval = 0
    /// The display it is flying on.
    private var screen: NSScreen?
    /// What the bird is doing.
    enum Phase {
        case away      // not on screen
        case flying    // wandering about
        case held      // in a cat's paws
        case leaving   // flying off the top of the display
    }
    private(set) var phase: Phase = .away
    /// Whether the bird is on screen at all.
    var isOnScreen: Bool { phase != .away }
    /// Whether the user wants birds.
    var isEnabled = true {
        didSet {
            guard isEnabled != oldValue else { return }
            if isEnabled {
                nextSpawn = min(nextSpawn, clock + 6)
            } else {
                hide()
            }
        }
    }
    /// Whether there is a cat around to watch the bird.
    var hasAudience = true
    /// The display the bird turns up on: the cats' one, so that they can see it.
    var spawnScreen: NSScreen?

    /// Where the bird is held, when a cat has it.
    private var heldAt = CGPoint.zero
    /// The cat that has the bird in its paws, if any.
    private(set) weak var holder: CatPet?
    /// The wing beat, in cycles.
    private var flap: Double = 0
    private var fastFlap = false
    /// Whether the bird is hanging on the spot rather than travelling.
    private var hovering = false
    private var clock: TimeInterval = 0
    private var nextSpawn: TimeInterval = 18
    private var leaveAt: TimeInterval = 0
    private var lastTick: TimeInterval = ProcessInfo.processInfo.systemUptime
    private var fullscreenHidden = false
    private var spaceObserver: NSObjectProtocol?

    override init() {
        window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 56, height: 40),
                         styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        super.init()
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isFloatingPanel = true
        // One level above the cats and the ball, so the bird is never behind them.
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 3)
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.contentView = view
    }

    // MARK: setup

    func start() {
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = 1.0 / 240.0
        RunLoop.main.add(t, forMode: .common)
        timer = t
        // Keep the bird on top when switching into or out of fullscreen Spaces.
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, !self.fullscreenHidden else { return }
            self.window.orderFrontRegardless()
        }
    }

    func dismiss() {
        timer?.invalidate()
        timer = nil
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        spaceObserver = nil
        hide()
    }

    /// Get out of the way of a fullscreen app.
    func setFullscreenHidden(_ hidden: Bool) {
        guard fullscreenHidden != hidden else { return }
        fullscreenHidden = hidden
        if hidden {
            window.orderOut(nil)
        } else if isOnScreen {
            window.orderFrontRegardless()
        }
    }

    /// Put a bird on screen right now, wherever the cursor is.
    func summon() {
        guard !isOnScreen else { return }
        spawn()
    }

    // MARK: the flight

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(0.05, max(0.001, now - lastTick))
        lastTick = now
        clock += dt
        guard !fullscreenHidden else { return }

        switch phase {
        case .away:
            if isEnabled && hasAudience && clock >= nextSpawn { spawn() }
        case .flying:
            fly(dt)
            if clock >= leaveAt { startLeaving() }
        case .held:
            pos = heldAt
        case .leaving:
            fly(dt)
            if let s = screen, pos.y > s.frame.maxY + 70 { hide() }
        }

        // Nothing on screen: no drawing, no window moves.
        guard isOnScreen else { return }

        // The wings beat: hard when it is held or hanging in the air, and
        // harder still when it is climbing.
        let effort = max(hovering ? 1 : 0, min(1, abs(vel.y) / cruise))
        flap += dt * (fastFlap ? 26 : 12 + 10 * effort)
        if view.flapPhase != flap {
            view.flapPhase = flap
            view.needsDisplay = true
        }
        // The bird tilts into its climb.
        view.bank = max(-0.35, min(0.35, vel.y / cruise * 0.3))
        syncWindow()
    }

    /// Drop a bird in at any point of the display under the cursor.
    private func spawn() {
        guard !fullscreenHidden else { return }
        // The bird turns up where the cats are, so that they can see it.
        let s = spawnScreen
            ?? NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
            ?? NSScreen.main ?? NSScreen.screens.first
        screen = s
        let f = s?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let r = f.insetBy(dx: 50, dy: 40)
        pos = CGPoint(x: CGFloat.random(in: r.minX...r.maxX),
                      y: CGFloat.random(in: r.minY...r.maxY))
        vel = CGPoint(x: cruise, y: 0)
        leaveAt = clock + Double.random(in: stay)
        nextTurn = 0
        phase = .flying
        fastFlap = false
        window.orderFrontRegardless()
        syncWindow()
    }

    /// Choose the next place to fly to. The bird mostly keeps to the band the
    /// cats can jump for, but it does climb out of reach, and swoop low.
    private func pickTarget() {
        let f = screen?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let x = CGFloat.random(in: (f.minX + 40)...(f.maxX - 40))
        let floorY = CatPet.floor(at: x)
        let low = floorY + 40
        let mid = floorY + 380
        let high = max(mid + 1, f.maxY - 40)
        let roll = Double.random(in: 0...1)
        let y: CGFloat
        if roll < 0.5 {
            y = CGFloat.random(in: min(low + 80, mid)...mid)   // within a cat's reach
        } else if roll < 0.75 {
            y = CGFloat.random(in: mid...high)                  // too high to catch
        } else {
            y = CGFloat.random(in: low...min(low + 80, mid))    // a swoop along the floor
        }
        target = CGPoint(x: x, y: y)
        nextTurn = clock + Double.random(in: 1.2...2.6)
    }

    private func fly(_ dt: TimeInterval) {
        if phase == .flying, clock >= nextTurn { pickTarget() }
        let to = CGPoint(x: target.x - pos.x, y: target.y - pos.y)
        let d = hypot(to.x, to.y)
        // Near the spot it picked, the bird slows down and hovers on the spot.
        hovering = d < 34
        let speed = hovering ? cruise * 0.22 : cruise
        if d > 6 {
            let want = CGPoint(x: to.x / d * speed, y: to.y / d * speed)
            let k = CGFloat(min(1, dt * turn))
            vel.x += (want.x - vel.x) * k
            vel.y += (want.y - vel.y) * k
        }
        pos.x += vel.x * CGFloat(dt)
        pos.y += vel.y * CGFloat(dt)
        if hovering {
            // It bobs up and down while it hangs in the air.
            pos.y += CGFloat(sin(clock * 5.5)) * 26 * CGFloat(dt)
        }
        keepOnScreen()
    }

    /// Turn the bird back if it wanders off the display.
    private func keepOnScreen() {
        guard let f = screen?.frame else { return }
        let m: CGFloat = 10
        if pos.x < f.minX + m {
            pos.x = f.minX + m
            vel.x = abs(vel.x)
        } else if pos.x > f.maxX - m {
            pos.x = f.maxX - m
            vel.x = -abs(vel.x)
        }
        let lo = CatPet.floor(at: pos.x) + m
        if pos.y < lo {
            pos.y = lo
            vel.y = abs(vel.y)
        }
        if phase == .flying, pos.y > f.maxY - m {
            pos.y = f.maxY - m
            vel.y = -abs(vel.y)
        }
    }

    /// The bird's time is up: it flies off the top of the display.
    private func startLeaving() {
        phase = .leaving
        let f = screen?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        target = CGPoint(x: pos.x, y: f.maxY + 150)
    }

    private func hide() {
        phase = .away
        // The bird is gone, so nobody is holding it: a stale holder would stop
        // any cat from ever catching a bird again.
        holder = nil
        window.orderOut(nil)
        nextSpawn = clock + Double.random(in: gap)
    }

    // MARK: the cats

    /// A cat is coming: the bird shoots up and away, and is gone.
    func startle() {
        guard phase == .flying else { return }
        vel.y = max(vel.y, 260)
        startLeaving()
    }

    /// A cat has caught it: it flutters in the cat's paws.
    func hold(by cat: CatPet, at point: CGPoint) {
        holder = cat
        heldAt = point
        pos = point
        phase = .held
        fastFlap = true
    }

    /// The cat lets it go: it flies off and is gone.
    func escape() {
        guard phase == .held else { return }
        holder = nil
        fastFlap = false
        vel = CGPoint(x: CGFloat.random(in: -160...160), y: 260)
        startLeaving()
    }

    /// The cat has eaten it: it is gone for good.
    func devour() {
        holder = nil
        hide()
    }

    // MARK: the window

    /// Keep the little window on the bird, and turn it the way it is flying.
    private func syncWindow() {
        let size = window.frame.size
        window.setFrameOrigin(NSPoint(x: pos.x - size.width / 2, y: pos.y - size.height / 2))
        let left = vel.x < 0
        if view.facingLeft != left {
            view.facingLeft = left
            view.needsDisplay = true
        }
    }
}

// MARK: - The bird itself

/// A little blue bird, drawn from shapes: it beats its wings as it flies.
final class BirdView: NSView {
    /// The wing beat, in cycles.
    var flapPhase: Double = 0
    /// Which way it is flying.
    var facingLeft = false
    /// How far the bird is tilted into its climb, in radians.
    var bank: CGFloat = 0

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let body = NSColor(srgbRed: 0.31, green: 0.53, blue: 0.71, alpha: 1)
        let wing = NSColor(srgbRed: 0.18, green: 0.37, blue: 0.54, alpha: 1)
        let belly = NSColor(srgbRed: 0.81, green: 0.90, blue: 0.95, alpha: 1)
        let beak = NSColor(srgbRed: 0.91, green: 0.64, blue: 0.24, alpha: 1)

        // The bird is drawn 44 points wide and turned to face the way it flies.
        let beat = CGFloat(sin(flapPhase * .pi * 2))
        ctx.saveGState()
        ctx.translateBy(x: bounds.midX, y: bounds.midY)
        if facingLeft { ctx.scaleBy(x: -1, y: 1) }
        if bank != 0 { ctx.rotate(by: bank) }
        let s = min(bounds.width / 44, bounds.height / 26)
        ctx.scaleBy(x: s, y: s)

        // The far wing, behind the body.
        wingShape(ctx, color: wing, angle: beat * 0.7, at: CGPoint(x: -1, y: 3))

        // Body and belly.
        ctx.setFillColor(body.cgColor)
        ctx.fillEllipse(in: CGRect(x: -14, y: -6, width: 22, height: 14))
        ctx.setFillColor(belly.cgColor)
        ctx.fillEllipse(in: CGRect(x: -8, y: -6, width: 18, height: 7))

        // Tail.
        ctx.setFillColor(wing.cgColor)
        ctx.move(to: CGPoint(x: -12, y: 2))
        ctx.addLine(to: CGPoint(x: -22, y: 7))
        ctx.addLine(to: CGPoint(x: -12, y: -4))
        ctx.closePath()
        ctx.fillPath()

        // Head, beak and eye.
        ctx.setFillColor(body.cgColor)
        ctx.fillEllipse(in: CGRect(x: 1, y: 0, width: 13, height: 13))
        ctx.setFillColor(beak.cgColor)
        ctx.move(to: CGPoint(x: 13, y: 8))
        ctx.addLine(to: CGPoint(x: 21, y: 6))
        ctx.addLine(to: CGPoint(x: 13, y: 4))
        ctx.closePath()
        ctx.fillPath()
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fillEllipse(in: CGRect(x: 9, y: 8, width: 2.2, height: 2.2))

        // The near wing, over the body.
        wingShape(ctx, color: wing, angle: beat, at: CGPoint(x: -1, y: 3))
        ctx.restoreGState()
    }

    /// One wing, hinged at the shoulder.
    private func wingShape(_ ctx: CGContext, color: NSColor, angle: CGFloat, at point: CGPoint) {
        ctx.saveGState()
        ctx.translateBy(x: point.x, y: point.y)
        ctx.rotate(by: angle)
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: CGRect(x: -11, y: -2.5, width: 20, height: 5))
        ctx.restoreGState()
    }
}
