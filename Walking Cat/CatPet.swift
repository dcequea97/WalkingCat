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

// MARK: - Drawing

/// Draws the current frame (cross-faded from the previous one) and mirrors it
/// horizontally when the cat faces left.
final class PetView: NSView {
    var current: CGImage?
    var previous: CGImage?
    var fade: CGFloat = 1
    var facingLeft = false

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
            let w = CGFloat(image.width), h = CGFloat(image.height)
            // feet stay on the floor line; body centred horizontally
            ctx.draw(image, in: CGRect(x: (bounds.width - w) / 2, y: 0, width: w, height: h))
            ctx.restoreGState()
        }
        if fade < 1 { paint(previous, 1 - fade) }
        paint(current, fade)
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

    // MARK: state
    private let window: NSWindow
    private let view = PetView()
    private var frames = [CGImage?](repeating: nil, count: 48)
    private var action: Action = .idle
    private var clip = Action.idle.clip
    private var clipTime: TimeInterval = 0
    private var framePos = 0
    private var fade: CGFloat = 1
    private var facingLeft = false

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

    /// The cat's painted rectangle in screen coordinates (for click tests).
    private(set) var catRect = CGRect.zero

    override init() {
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
                if let img = images["r\(row)c\(col).png"] { frames[row * 6 + col] = img }
            }
        }
        let loaded = frames.compactMap { $0 }
        guard !loaded.isEmpty else {
            NSLog("CatPet: no frames found in the bundle")
            return
        }
        let w = CGFloat(loaded.map(\.width).max() ?? 1)
        let h = CGFloat(loaded.map(\.height).max() ?? 1)
        window.setContentSize(NSSize(width: w, height: h))
    }

    var statusImage: NSImage? {
        guard let first = frames.compactMap({ $0 }).first else { return nil }
        return NSImage(cgImage: first, size: NSSize(width: 18, height: 18))
    }

    func start() {
        // Start on the screen the cursor is on.
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main {
            x = screen.frame.midX
        } else {
            x = Self.world.midX
        }
        lastMouse = mouse
        placeWindow()
        window.orderFrontRegardless()

        // The window ignores mouse events, so clicks are picked up globally.
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self else { return }
            let p = NSEvent.mouseLocation
            if self.catRect.insetBy(dx: -12, dy: -12).contains(p) {
                self.react(to: p)
            }
        }

        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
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
        if cooldown == 0, clock < dartUntil, abs(mouse.x - x) > 130,
           action == .idle || action == .walk || action == .sit {
            setAction(.chase)
            cooldown = chaseCooldown
        }
        decide(dt, mouse: mouse)
        placeWindow()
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
            step(walkSpeed * CGFloat(dt))
        case .run:
            step(runSpeed * CGFloat(dt))
        case .chase:
            let dx = mouse.x - x
            if abs(dx) > 26 {
                facingLeft = dx < 0
                step((dx < 0 ? -1 : 1) * runSpeed * CGFloat(dt))
            } else if mouse.y > Self.floor(at: x) + 70 {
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
        let world = Self.world
        let half = window.frame.width / 2
        x += delta
        let lo = min(world.minX + half, world.maxX - half)
        let hi = max(world.minX + half, world.maxX - half)
        if x < lo {
            x = lo
            if action == .walk || action == .run { facingLeft = true }
            if pendingSleep { startSleeping() }
        } else if x > hi {
            x = hi
            if action == .walk || action == .run { facingLeft = false }
            if pendingSleep { startSleeping() }
        }
    }

    // MARK: decisions

    private func decide(_ dt: TimeInterval, mouse: CGPoint) {
        decisionIn -= dt
        guard decisionIn <= 0 else { return }
        decisionIn = Double.random(in: 2.5...6.5)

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
            facingLeft = false
            let far = Self.world.maxX - x > 300
            setAction(far ? .run : .walk)
            return
        }

        // Otherwise, pot about.
        switch Double.random(in: 0...1) {
        case ..<0.40: setAction(.idle)
        case ..<0.70: setAction(.walk); facingLeft = Bool.random()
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

    // MARK: transitions

    private func setAction(_ next: Action) {
        guard next != action else { return }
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
            let w = CGFloat(image.width), h = CGFloat(image.height)
            catRect = CGRect(x: window.frame.origin.x + (size.width - w) / 2,
                             y: window.frame.origin.y,
                             width: w, height: h)
        }
    }
}
