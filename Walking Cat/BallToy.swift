import AppKit

// MARK: - The toy ball

/// The ball the user throws and the cats chase, catch, and bat back and forth.
///
/// It lives in its own little window so it can fly over the whole desktop,
/// across displays, at any height.
final class BallToy: NSObject {

    // MARK: tuning
    /// Downward acceleration, in points per second squared.
    private let gravity: CGFloat = 1500
    /// How much of the vertical speed survives a bounce.
    private let restitution: CGFloat = 0.46
    /// How much of the sideways speed survives a bounce.
    private let friction: CGFloat = 0.72
    /// Air resistance, per second.
    private let drag: CGFloat = 0.10
    /// The fastest the ball may travel.
    private let maxSpeed: CGFloat = 2400
    /// Below this the ball has stopped rolling.
    private let restSpeed: CGFloat = 16

    private let window: NSPanel
    private let view = BallView()
    private var timer: Timer?

    /// Where the ball is, in screen coordinates. A cat holding the ball moves it.
    var pos = CGPoint.zero
    private var vel = CGPoint.zero
    /// How far the ball has turned, so the spin reads while it flies.
    private var spin: CGFloat = 0
    private var scale: CGFloat = 1

    /// How big the ball is.
    enum Size: Int {
        case small, medium, big
        /// What the menu calls it.
        var title: String {
            switch self {
            case .small: return "Small"
            case .medium: return "Medium"
            case .big: return "Big"
            }
        }
        /// What the radius is multiplied by.
        var factor: CGFloat {
            switch self {
            case .small: return 0.65
            case .medium: return 1.0
            case .big: return 1.45
            }
        }
    }
    /// The size the user picked.
    private(set) var size: Size = .medium
    /// What the ball is doing right now.
    private(set) var phase: Phase = .resting
    enum Phase {
        case resting    // lying on the floor
        case flying     // in the air, obeying gravity
        case dragging   // held by the user's cursor
        case held       // in a cat's mouth
    }
    /// The cat that has the ball in its mouth, if any.
    private(set) weak var holder: CatPet?
    /// Whether the ball is on the desk at all.
    private(set) var isVisible = true

    /// Called when the ball goes flying, so the cats can go after it.
    /// The flag is true when a cat threw it, false when the user did.
    var onThrow: ((Bool) -> Void)?

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var spaceObserver: NSObjectProtocol?
    /// Recent cursor positions, to work out how hard the ball was thrown.
    private var dragTrail: [(point: CGPoint, time: TimeInterval)] = []
    /// Keeps the ball where it was grabbed from, so it does not jump to the cursor.
    private var dragOffset = CGPoint.zero
    /// Set while a fullscreen app is in front, so the ball gets out of the way.
    private var fullscreenHidden = false

    /// How big the ball is on screen, in points.
    var radius: CGFloat { 14 * size.factor * scale }

    override init() {
        window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 32, height: 32),
                         styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        super.init()
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isFloatingPanel = true
        // One level above the cats, so the ball is drawn over them while it is in a mouth.
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 2)
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.contentView = view
    }

    // MARK: setup

    func setScale(_ scale: CGFloat) {
        self.scale = scale
        let r = radius
        view.radius = r
        view.needsDisplay = true
        window.setContentSize(NSSize(width: (r + 2) * 2, height: (r + 2) * 2))
        pos.y = CatPet.floor(at: pos.x) + r
    }

    /// Put the ball on the floor, next to the bowls, and start it rolling.
    func start() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "showBall") != nil {
            isVisible = defaults.bool(forKey: "showBall")
        }
        if defaults.object(forKey: "ballSize") != nil,
           let picked = Size(rawValue: defaults.integer(forKey: "ballSize")) {
            size = picked
        }
        setScale(scale)
        place()
        installMonitors()
        // Keep the ball on top when switching into or out of fullscreen Spaces.
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, !self.fullscreenHidden else { return }
            self.window.orderFrontRegardless()
        }
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = 1.0 / 240.0
        RunLoop.main.add(t, forMode: .common)
        timer = t
        if isVisible { window.orderFrontRegardless() }
    }

    /// Get out of the way of a fullscreen app.
    func setFullscreenHidden(_ hidden: Bool) {
        guard fullscreenHidden != hidden else { return }
        fullscreenHidden = hidden
        if hidden {
            window.orderOut(nil)
        } else if isVisible {
            window.orderFrontRegardless()
        }
    }

    /// Make the ball bigger or smaller.
    func setSize(_ newSize: Size) {
        guard size != newSize else { return }
        size = newSize
        UserDefaults.standard.set(size.rawValue, forKey: "ballSize")
        let r = radius
        view.radius = r
        view.needsDisplay = true
        window.setContentSize(NSSize(width: (r + 2) * 2, height: (r + 2) * 2))
        pos.y = CatPet.floor(at: pos.x) + r
        syncWindow()
    }

    /// Put the ball on the desk, or take it off again.
    func setVisible(_ visible: Bool) {
        guard isVisible != visible else { return }
        isVisible = visible
        UserDefaults.standard.set(visible, forKey: "showBall")
        if visible {
            phase = .resting
            place()
            if !fullscreenHidden { window.orderFrontRegardless() }
        } else {
            window.orderOut(nil)
        }
    }

    func dismiss() {
        timer?.invalidate()
        timer = nil
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        globalMonitor = nil
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        localMonitor = nil
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        spaceObserver = nil
        holder = nil
        window.orderOut(nil)
    }

    /// Park the ball on the floor by the bowls.
    func place() {
        let screen = NSScreen.screens.first ?? NSScreen.main
        let frame = screen?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let x = frame.maxX - 165
        pos = CGPoint(x: x, y: CatPet.floor(at: x) + radius)
        vel = .zero
        spin = 0
        if phase != .dragging { phase = .resting }
        syncWindow()
    }

    // MARK: the throw

    /// The area the user has to hit to grab the ball.
    private var grabRect: CGRect {
        CGRect(x: pos.x - radius - 10, y: pos.y - radius - 10,
               width: (radius + 10) * 2, height: (radius + 10) * 2)
    }

    private func installMonitors() {
        // Only the press and the release matter: the ball follows the cursor
        // from its own timer, so the drag events are not needed.
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseUp]
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handle(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handle(event)
            return event
        }
    }

    private func handle(_ event: NSEvent) {
        // A global event has no window, and its location is the only record of
        // where the pointer was: the cursor has usually moved on by the time
        // the monitor runs.
        let p = event.window == nil ? event.locationInWindow : NSEvent.mouseLocation
        switch event.type {
        case .leftMouseDown: grab(at: p, time: event.timestamp)
        case .leftMouseUp: release(at: event.timestamp)
        default: break
        }
    }

    private func grab(at p: CGPoint, time: TimeInterval) {
        guard grabRect.contains(p) else { return }
        // The cat lets go of the ball when the user takes it.
        holder?.letBallGo()
        holder = nil
        phase = .dragging
        dragOffset = CGPoint(x: pos.x - p.x, y: pos.y - p.y)
        dragTrail.removeAll()
        dragTrail.append((p, time))
        syncWindow()
    }

    /// The ball follows the pointer while it is being held. This is done from
    /// the timer rather than from the drag events, so it stays smooth however
    /// the system coalesces them.
    private func followPointer() {
        guard phase == .dragging else { return }
        let p = NSEvent.mouseLocation
        pos = CGPoint(x: p.x + dragOffset.x, y: p.y + dragOffset.y)
        dragTrail.append((p, ProcessInfo.processInfo.systemUptime))
        if dragTrail.count > 24 { dragTrail.removeFirst() }
        syncWindow()
    }

    private func release(at time: TimeInterval) {
        guard phase == .dragging else { return }
        phase = .flying
        vel = throwVelocity(releasedAt: time)
        dragTrail.removeAll()
        onThrow?(false)
    }

    /// How fast the ball was moving when it was let go.
    private func throwVelocity(releasedAt: TimeInterval) -> CGPoint {
        let upto = dragTrail.filter { $0.time <= releasedAt + 0.012 }
        let recent = Array(upto.suffix(4))
        guard let first = recent.first, let last = recent.last, recent.count > 1 else { return .zero }
        let dt = last.time - first.time
        guard dt > 0.008, dt < 0.4 else { return .zero }
        var v = CGPoint(x: (last.point.x - first.point.x) / dt, y: (last.point.y - first.point.y) / dt)
        let speed = hypot(v.x, v.y)
        if speed > maxSpeed {
            v = CGPoint(x: v.x / speed * maxSpeed, y: v.y / speed * maxSpeed)
        }
        return v
    }

    // MARK: catching

    /// A cat gets the ball. Returns false if somebody else already has it.
    func catchBall(by cat: CatPet) -> Bool {
        guard holder == nil, phase != .dragging, isVisible else { return false }
        holder = cat
        phase = .held
        vel = .zero
        return true
    }

    /// The ball leaves the cat's mouth with a shove.
    func releaseBall(velocity: CGPoint) {
        holder = nil
        phase = .flying
        vel = velocity
        onThrow?(true)
    }

    // MARK: physics

    private func tick() {
        guard isVisible else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(0.05, max(0.001, now - lastTick))
        lastTick = now
        if phase == .held && holder == nil {
            // The cat that had it is gone: drop it.
            phase = .flying
            vel = CGPoint(x: 0, y: -60)
        }
        if phase == .dragging {
            followPointer()
        } else if phase == .flying {
            fly(dt)
        }
        syncWindow()
    }

    private var lastTick: TimeInterval = ProcessInfo.processInfo.systemUptime

    private func fly(_ dt: TimeInterval) {
        vel.y -= gravity * CGFloat(dt)
        vel.x -= vel.x * CGFloat(drag * dt)
        pos.x += vel.x * CGFloat(dt)
        pos.y += vel.y * CGFloat(dt)

        // The walls of the desktop.
        let world = CatPet.world
        if pos.x < world.minX + radius {
            pos.x = world.minX + radius
            vel.x = -vel.x * restitution
        } else if pos.x > world.maxX - radius {
            pos.x = world.maxX - radius
            vel.x = -vel.x * restitution
        }

        // The floor of whichever display the ball is over.
        let floorY = CatPet.floor(at: pos.x) + radius
        if pos.y < floorY {
            pos.y = floorY
            if abs(vel.y) < 70 {
                vel.y = 0
                vel.x *= 0.82
                if abs(vel.x) < restSpeed {
                    vel.x = 0
                    phase = .resting
                }
            } else {
                vel.y = -vel.y * restitution
                vel.x *= friction
            }
        }
        spin += (vel.x / max(1, radius)) * CGFloat(dt)
    }

    /// Keep the little window sitting on the ball.
    private func syncWindow() {
        let size = window.frame.size
        window.setFrameOrigin(NSPoint(x: pos.x - size.width / 2, y: pos.y - size.height / 2))
        if view.spin != spin {
            view.spin = spin
            view.needsDisplay = true
        }
    }
}

// MARK: - The ball itself

/// A pink ball with a seam that turns, so the spin reads while it flies.
final class BallView: NSView {
    var radius: CGFloat = 6.5
    var spin: CGFloat = 0

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let r = radius
        let c = CGPoint(x: bounds.midX, y: bounds.midY)
        let main = NSColor(srgbRed: 0.94, green: 0.46, blue: 0.52, alpha: 1)
        let dark = NSColor(srgbRed: 0.72, green: 0.28, blue: 0.36, alpha: 1)
        let hi = NSColor(srgbRed: 1.00, green: 0.75, blue: 0.79, alpha: 1)

        ctx.setFillColor(main.cgColor)
        ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))

        // A seam that turns with the spin.
        ctx.saveGState()
        ctx.clip(to: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: spin)
        ctx.setStrokeColor(dark.cgColor)
        ctx.setLineWidth(max(1, r * 0.2))
        ctx.strokeEllipse(in: CGRect(x: -r * 0.5, y: -r * 1.7, width: r, height: r * 3.4))
        ctx.restoreGState()

        // Highlight and rim.
        ctx.setFillColor(hi.cgColor)
        ctx.fillEllipse(in: CGRect(x: c.x - r * 0.62, y: c.y + r * 0.12, width: r * 0.72, height: r * 0.56))
        ctx.setStrokeColor(dark.cgColor)
        ctx.setLineWidth(max(1, r * 0.16))
        ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }
}
