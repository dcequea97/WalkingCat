import AppKit

// MARK: - Animation clips
//
// The sheet is 8 rows of however many columns it was cut into.
// Row 0 idle · 1 walk · 2 run · 3 sit · 4 sleep · 5 leap · 6 paw · 7 stretch

struct Clip {
    /// Which row of the sheet this clip is cut from.
    let row: Int
    /// Columns of that row, in play order.
    let cols: [Int]
    let fps: Double
    let loops: Bool
    /// Columns played once before `cols`: the sit-down, the crouch before a leap.
    var intro: [Int] = []
    /// How long each frame is held, in play order. Empty means every frame
    /// lasts 1/fps; a bite holds its contact frame longer than its lift.
    var holds: [Double] = []
}

enum Action {
    case idle, walk, run, chase, sit, sleep, play, pounce, jump, stretch
    case trot, stalk, zoom, roll
    case crouch, mount, bite, pinned, kicked

    var clip: Clip {
        switch self {
        // Idle, sit, sleep and paw play back and forth, so the loop never
        // snaps from the last frame to the first. Walk and run are real cycles,
        // so reversing them would look like moonwalking.
        case .idle:    return Clip(row: 0, cols: [0, 1, 2, 3, 4, 5, 4, 3, 2, 1], fps: 2.4, loops: true)
        case .walk:    return Clip(row: 1, cols: [0, 1, 2, 3, 4, 5], fps: 9, loops: true)
        case .run:     return Clip(row: 2, cols: [0, 1, 2, 3, 4, 5], fps: 14, loops: true)
        case .chase:   return Clip(row: 2, cols: [0, 1, 2, 3, 4, 5], fps: 14, loops: true)
        case .sit:     return Clip(row: 3, cols: [1, 2, 3, 4, 5, 4, 3, 2], fps: 2.4, loops: true, intro: [0])
        case .sleep:   return Clip(row: 4, cols: [0, 1, 2, 3, 4, 5, 4, 3, 2, 1], fps: 1.6, loops: true)
        // The paw row also holds a lunge (columns 3-5): the pounce.
        case .play:    return Clip(row: 6, cols: [0, 1, 2, 1], fps: 5, loops: true)
        case .pounce:  return Clip(row: 6, cols: [3, 4, 5, 5], fps: 8, loops: false)
        case .jump:    return Clip(row: 5, cols: [1, 2, 3, 4, 5], fps: 9, loops: false, intro: [0])
        // Column 3 of the stretch row is the cat mirrored by mistake on the
        // sheet, so the stretch skips it and eases back out again.
        case .stretch: return Clip(row: 7, cols: [0, 1, 2, 4, 5, 4, 2, 1], fps: 3.5, loops: false)
        // The walk cycle played faster, for a brisk trot.
        case .trot:    return Clip(row: 1, cols: [0, 1, 2, 3, 4, 5], fps: 13, loops: true)
        // The two crouch frames of the leap row, crept along: the stalk.
        case .stalk:   return Clip(row: 5, cols: [5, 0], fps: 1.6, loops: true)
        // Zoomies: the run cycle at full tilt, with a bounce added in `move`.
        case .zoom:    return Clip(row: 2, cols: [0, 1, 2, 3, 4, 5], fps: 20, loops: true)
        // The leap, played in the air while the view turns the cat right over.
        case .roll:    return Clip(row: 5, cols: [1, 2, 3, 4, 5], fps: 7, loops: true)
        // The mount-and-bite. The biter coils low, leaps onto the other cat
        // and chomps at its neck; the other cat lies down and kicks.
        case .crouch:  return Clip(row: 5, cols: [5, 0], fps: 1.6, loops: true)
        case .mount:   return Clip(row: 5, cols: [1, 2, 3, 4, 5], fps: 9, loops: false)
        // The teeth going down onto the neck, then coming back up. The contact
        // frame is held longer than the lift, so the bite reads as a bite.
        case .bite:    return Clip(row: 6, cols: [4, 3], fps: 7, loops: true, holds: [0.19, 0.1])
        case .pinned:  return Clip(row: 4, cols: [0], fps: 1, loops: true)
        case .kicked:  return Clip(row: 5, cols: [0], fps: 1, loops: true)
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
    case leapfrog  // take turns vaulting over each other
    case cuddle    // curl up together for a nap
    case parade    // trot along side by side
    case mirror    // the same moves at the same moment, like a little routine
    case bite      // climb on top of the other cat and bite its neck
}

/// The stages of a mount-and-bite, in order.
enum BiteStage {
    case off       // not biting anybody
    case stalk     // walking up to the other cat
    case crouch    // the wind-up before the leap
    case mount     // leaping onto the other cat's back
    case chomp     // biting its neck
    case leave     // hopping off again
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
    /// Turn of the whole cat, in radians: the barrel roll.
    var rotation: CGFloat = 0

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        func paint(_ image: CGImage?, _ alpha: CGFloat) {
            guard let image else { return }
            ctx.saveGState()
            ctx.setAlpha(alpha)
            if rotation != 0 {
                ctx.translateBy(x: bounds.midX, y: bounds.midY)
                ctx.rotate(by: rotation)
                ctx.translateBy(x: -bounds.midX, y: -bounds.midY)
            }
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

/// The two cats, each with its own sheet of frames.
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
    private let trotSpeed: CGFloat = 125
    private let runSpeed: CGFloat = 210
    private let stalkSpeed: CGFloat = 26
    private let rollHeight: CGFloat = 90
    private let rollDuration: TimeInterval = 0.75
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
    // The mount-and-bite, as fractions of the pinned cat's frame width:
    // where its neck is, where the biter's head is, and how high the biter
    // rides with its paws beside the other cat's body.
    private let biteNeck: CGFloat = 0.55
    private let biteHead: CGFloat = 0.85
    private let biteRide: CGFloat = 0.3
    /// How long each part of the bite lasts.
    private let biteCrouch: TimeInterval = 0.3
    private let biteMount: TimeInterval = 0.56
    private let biteChomp: TimeInterval = 1.45
    private let biteLeave: TimeInterval = 0.6
    /// How high the biter arcs over the other cat, in ride heights.
    private let biteHop: CGFloat = 2

    // MARK: state
    private let sheet: CatSheet
    /// Where this cat aims relative to the cursor, so two cats don't stack.
    private let targetOffset: CGFloat
    private let window: NSWindow
    private let view = PetView()
    /// The unscaled size of the biggest frame.
    private var baseSize = CGSize(width: 10, height: 10)
    /// Keyed "r<row>c<col>", so a sheet cut into more columns just works.
    private var frames: [String: CGImage] = [:]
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
    /// The arc of the current jump: a leapfrog takes a longer, higher one.
    private var jumpHeight: CGFloat = 120
    private var jumpDuration: TimeInterval = 0.55
    /// Sideways speed while airborne or lunging; 0 for a jump on the spot.
    private var jumpVX: CGFloat = 0
    private var lunge: CGFloat = 0
    private var rotation: CGFloat = 0
    private var stalkUntil: TimeInterval = 0
    private var zoomFlipIn: TimeInterval = 0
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
    /// When the current session began: the mirror routine is timed off the
    /// cat that started it, so both cats change move at the same moment.
    private var socialStart: TimeInterval = 0
    /// In a game of chase, whether this cat is the one doing the chasing.
    private var isChaser = false
    /// In a game of chase, when the next pounce is allowed.
    private var pounceReadyAt: TimeInterval = 0
    /// The stage of the mount-and-bite. The biter keeps it; the cat being
    /// bitten reads it off the other cat.
    private(set) var biteStage: BiteStage = .off
    /// When the current stage of the bite started.
    private var biteStart: TimeInterval = 0
    /// Where the biter leaps from, and where it lands on the other cat.
    private var biteFromX: CGFloat = 0
    private var biteToX: CGFloat = 0
    /// The frame of the chomp cycle the biter is on, so it knows when the
    /// teeth land.
    private var biteFrame = -1
    /// When the pinned cat should kick, and when the kick is over.
    private var biteKickAt: TimeInterval = 0
    private var biteKickEnd: TimeInterval = 0

    /// The button is down on the cat (it might be a stroke rather than a click).
    private var pressing = false
    private var pressPoint = CGPoint.zero
    private var pressAt: TimeInterval = 0
    /// Being stroked: the cat settles down, and dozes off if it goes on.
    private var petting = false
    private var pettedFor: TimeInterval = 0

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
        let urls = (Bundle.main.urls(forResourcesWithExtension: "png", subdirectory: "Frames") ?? [])
            + (Bundle.main.urls(forResourcesWithExtension: "png", subdirectory: nil) ?? [])
        for url in urls {
            // "a_r3c2.png" -> "r3c2"
            let name = url.deletingPathExtension().lastPathComponent
            guard name.hasPrefix(sheet.prefix),
                  let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { continue }
            frames[String(name.dropFirst(sheet.prefix.count))] = img
        }
        guard !frames.isEmpty else {
            NSLog("CatPet: no frames found in the bundle for \(sheet)")
            return
        }
        let w = CGFloat(frames.values.map(\.width).max() ?? 1)
        let h = CGFloat(frames.values.map(\.height).max() ?? 1)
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
        guard let first = frames["r0c0"] else { return nil }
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
            // Held down rather than clicked: `stroke` turns that into petting.
            self.pressing = true
            self.pressPoint = p
            self.pressAt = self.clock
            if isDouble {
                self.reactTimer?.invalidate()
                self.reactTimer = nil
                self.vanish()
            } else {
                // Wait a moment: the second click of a double click cancels this.
                self.reactTimer?.invalidate()
                let t = Timer(timeInterval: 0.3, repeats: false) { [weak self] _ in
                    self?.reactTimer = nil
                    // Still held: a stroke, which `stroke` picks up from here.
                    guard self?.pressing == false else { return }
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

        stroke(mouse, dt)
        advanceClip(dt)
        move(dt, mouse: mouse)
        // A bite is a commitment: a chase in the middle of it would break the
        // mount in half. A click still ends it (see `react`).
        if cooldown == 0, !petting, clock < dartUntil, social != .bite,
           abs(aim(at: mouse).x - x) > 130 {
            switch action {
            case .idle, .walk, .trot, .sit, .play, .stalk, .zoom:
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

    /// Holding the button down on the cat is a stroke, not a click: the cat
    /// settles down, and if it goes on long enough it dozes off.
    private func stroke(_ mouse: CGPoint, _ dt: TimeInterval) {
        if pressing, NSEvent.pressedMouseButtons & 1 == 0 {
            pressing = false
            if petting {
                petting = false
                if action == .sit { setAction(.idle) }
                decisionIn = 1
            }
        }
        guard pressing else { return }
        if !petting, clock - pressAt > 0.6,
           catRect.insetBy(dx: -12, dy: -12).contains(mouse),
           hypot(mouse.x - pressPoint.x, mouse.y - pressPoint.y) < 60 {
            petting = true
            pettedFor = 0
            endSocial()                    // a stroke comes before the other cat
            setAction(.sit)
        }
        if petting {
            pettedFor += dt
            if pettedFor > 6, action == .sit { setAction(.sleep) }
        }
    }

    private func advanceClip(_ dt: TimeInterval) {
        clipTime += dt
        let count = clip.intro.count + clip.cols.count
        while clipTime >= frameDuration(framePos) {
            clipTime -= frameDuration(framePos)
            framePos += 1
            if framePos >= count {
                if clip.loops {
                    framePos = clip.intro.count      // the intro plays once
                } else {
                    framePos = count - 1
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

    /// How long the frame on screen stays there.
    private func frameDuration(_ pos: Int) -> TimeInterval {
        if pos < clip.holds.count { return clip.holds[pos] }
        return 1.0 / clip.fps
    }

    private var currentImage: CGImage? {
        let col = framePos < clip.intro.count ? clip.intro[framePos] : clip.cols[framePos - clip.intro.count]
        return frames["r\(clip.row)c\(col)"]
    }

    private func endOfClip() {
        switch action {
        case .pounce, .jump, .stretch: setAction(.idle)
        default: break
        }
    }

    // MARK: movement

    private func move(_ dt: TimeInterval, mouse: CGPoint) {
        jumpOffset = 0                   // set again by the actions that leave the ground
        switch action {
        case .walk:
            facingLeft = direction < 0
            step(direction * walkSpeed * CGFloat(dt))
        case .trot:
            facingLeft = direction < 0
            step(direction * trotSpeed * CGFloat(dt))
        case .stalk:
            // Creep along low, then spring.
            facingLeft = direction < 0
            step(direction * stalkSpeed * CGFloat(dt))
            if clock >= stalkUntil { startPounce(speed: pounceSpeed) }
        case .zoom:
            // Zoomies: sprint about, doubling back at random, bouncing along.
            zoomFlipIn -= dt
            if zoomFlipIn <= 0 {
                direction = -direction
                zoomFlipIn = Double.random(in: 0.35...1.1)
            }
            facingLeft = direction < 0
            jumpOffset = abs(sin(clock * 13)) * 16
            step(direction * runSpeed * 1.6 * CGFloat(dt))
        case .roll:
            // A barrel roll: the leap, with the whole cat turning right over.
            jumpT += dt
            let t = min(1, jumpT / rollDuration)
            jumpOffset = rollHeight * CGFloat(4 * t * (1 - t))
            rotation = -direction * .pi * 2 * CGFloat(t)
            if t >= 1 { setAction(.idle) }
        case .pounce:
            if lunge != 0 {
                facingLeft = direction < 0
                step(lunge * CGFloat(dt))
            }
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
            // Crouch first: the arc starts once the wind-up frame is done.
            guard framePos >= clip.intro.count else { break }
            jumpT += dt
            let t = min(1, jumpT / jumpDuration)
            jumpOffset = jumpHeight * CGFloat(4 * t * (1 - t))
            if jumpVX != 0 { step(jumpVX * CGFloat(dt)) }
            if t >= 1 { setAction(.idle) }
        default:
            break
        }

        // Turn to face the cursor when standing still.
        if action == .idle || action == .sit || action == .sleep {
            if mouse.x < x - 12 { facingLeft = true } else if mouse.x > x + 12 { facingLeft = false }
        }
    }

    /// Spring forward, in the direction the cat is travelling.
    private func startPounce(speed: CGFloat) {
        setAction(.pounce)
        guard speed != 0 else { return }  // on the spot: keep facing where it was
        facingLeft = direction < 0
        lunge = direction * speed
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

        if social != .none || petting { return }      // busy with the other cat, or being stroked

        if action == .sleep {
            if mouseStillFor < 1.0 {
                pendingSleep = false
                setAction(.stretch)
            }
            return
        }
        // Don't interrupt a chase or a one-shot animation.
        if action == .chase || action == .pounce || action == .jump
            || action == .stretch || action == .roll { return }

        // Drowsy: trot off to the edge and curl up on the taskbar.
        if mouseStillFor > 16, Double.random(in: 0...1) < 0.5 {
            pendingSleep = true
            direction = 1                    // trot off towards the right edge
            let far = Self.world.maxX - x > 300
            setAction(far ? .run : .walk)
            return
        }

        // Two cats on screen: say hello, play, or tag along.
        if let other = partner, cooldown == 0, clock >= socialCooldown, isFree {
            if other.action == .sleep, !other.isAway, Double.random(in: 0...1) < 0.4 {
                // The other cat is having a nap: go and curl up beside it.
                join(.cuddle, chaser: true, for: Double.random(in: 20...40))
                return
            }
            if other.isFree, Double.random(in: 0...1) < socialChance {
                startSocial(with: other)
                return
            }
        }

        // Otherwise, pot about.
        switch Double.random(in: 0...1) {
        case ..<0.30: setAction(.idle)
        case ..<0.52: setAction(.walk); direction = Bool.random() ? 1 : -1
        case ..<0.62: setAction(.trot); direction = Bool.random() ? 1 : -1
        case ..<0.74: setAction(.sit)
        case ..<0.82: setAction(.play)
        case ..<0.88: setAction(.stretch)
        case ..<0.94: zoomFlipIn = Double.random(in: 0.4...1.0); setAction(.zoom)
        default:
            // Stalk towards the cursor if it is anywhere near, otherwise at nothing.
            direction = abs(mouse.x - x) < 600 ? (mouse.x < x ? -1 : 1) : (Bool.random() ? 1 : -1)
            stalkUntil = clock + Double.random(in: 1.5...3)
            setAction(.stalk)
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
        } else {
            switch Int.random(in: 0..<5) {
            case 0: setAction(.jump)
            case 1: startPounce(speed: 0)
            case 2: setAction(.play)
            case 3: direction = point.x < x ? -1 : 1; setAction(.roll)
            default: setAction(.zoom)
            }
        }
    }

    // MARK: cat-to-cat

    /// True while this cat can be socialised with: on screen, awake, not
    /// already busy with the other cat, and not mid one-shot animation.
    var isFree: Bool {
        !isAway && !pendingSleep && !petting && social == .none
            && action != .sleep && action != .chase
            && action != .pounce && action != .jump && action != .stretch && action != .roll
    }

    /// The other cat has started something: take part in it. The length is
    /// given rather than an end time, so each cat's own clock decides when it
    /// ends.
    func join(_ kind: Social, chaser: Bool, for duration: TimeInterval) {
        guard !isAway else { return }
        social = kind
        socialUntil = clock + duration
        socialStart = clock
        isChaser = chaser
        pendingSleep = false
        switch kind {
        case .greet: setAction(.walk)
        case .play:  direction = Bool.random() ? 1 : -1; setAction(.run)
        case .parade: if chaser { direction = Bool.random() ? 1 : -1 }; setAction(.trot)
        case .bite:
            // The biter goes in for the kill. The cat being bitten sits and
            // watches it coming.
            biteStage = .stalk
            if !chaser { setAction(.sit) }
        case .follow, .none, .leapfrog, .cuddle, .mirror: break
        }
    }

    private func startSocial(with other: CatPet) {
        var kind = Social.follow        // too far apart to say hello: catch up first
        if abs(wrappedDx(to: other.x)) < greetRange {
            let roll = Double.random(in: 0...1)
            kind = roll < 0.22 ? .greet : roll < 0.40 ? .play : roll < 0.52 ? .leapfrog
                 : roll < 0.64 ? .bite : roll < 0.78 ? .parade : roll < 0.90 ? .mirror : .follow
        }
        // A bite has to walk up to the other cat first, so it gets longer.
        let duration = kind == .bite ? 20 : Double.random(in: 7...12)
        join(kind, chaser: true, for: duration)
        // Everything but following takes two cats.
        if kind != .follow { other.join(kind, chaser: false, for: duration) }
    }

    private func endSocial() {
        guard social != .none else { return }
        social = .none
        socialCooldown = clock + Double.random(in: 10...25)
        biteStage = .off
        biteKickAt = 0
        if action == .sit || action == .play || action == .walk || action == .run
            || action == .trot || action == .zoom || action == .stalk {
            setAction(.idle)
        }
        decisionIn = 1
    }

    /// Whether the other cat is still part of what this cat is doing.
    private func together(with other: CatPet) -> Bool {
        switch social {
        case .follow: return true
        // A cat can curl up beside one that is already asleep.
        case .cuddle: return other.action == .sleep || other.social == .cuddle
        default:     return other.social == social && other.action != .sleep
        }
    }

    /// Runs every frame while the cat is doing something with the other cat.
    private func socialStep(_ dt: TimeInterval) {
        guard social != .none else { return }
        guard let other = partner, !other.isAway, action != .chase, together(with: other) else {
            endSocial()                 // the other cat left, or the cursor took over
            return
        }
        if action == .pounce || action == .jump || action == .roll { return }   // mid-leap: finish it first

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
                    setAction(.pounce)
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

        case .leapfrog:
            // Take turns: one runs up and vaults over the other, who sits and
            // watches. `isChaser` means "it is my turn to jump".
            if !isChaser {
                face(dx)
                setAction(.sit)
            } else if clock < pounceReadyAt {
                setAction(.idle)         // just landed: wait for the other cat's turn
                face(dx)
            } else if near < width * 0.9 {
                // Carry a cat and a half, so it comes down clear of the other.
                setAction(.jump)
                jumpHeight = 150
                jumpDuration = 0.6
                jumpVX = (dx < 0 ? -1 : 1) * width * 1.5 / jumpDuration
                isChaser = false
                other.isChaser = true
                // Each deadline is on its own cat's clock (see `join`).
                pounceReadyAt = clock + 1.4
                other.pounceReadyAt = other.clock + 1.0
            } else {
                approach(dx, near, dt)
            }
            if clock >= socialUntil { endSocial() }

        case .cuddle:
            // Curl up together for a nap.
            if near > width * 0.85 {
                approach(dx, near, dt)
            } else if near < width * 0.5 {
                backOff(dx, dt)          // on top of each other: take a step back first
            } else {
                face(dx)
                setAction(.sleep)
            }
            if clock >= socialUntil { endSocial() }

        case .parade:
            // Trot along side by side, the way the leader goes. Whoever is
            // behind hurries to catch up; whoever is ahead waits.
            if !isChaser { direction = other.direction }
            var speed = trotSpeed
            if near > width * 1.6 {
                speed = dx * direction > 0 ? runSpeed : 0
            }
            if speed == 0 {
                setAction(.idle)
                face(dx)
            } else {
                setAction(speed == runSpeed ? .run : .trot)
                facingLeft = direction < 0
                step(direction * speed * CGFloat(dt))
            }
            if clock >= socialUntil { endSocial() }

        case .mirror:
            // The same moves at the same moment, like a little routine. The
            // cat that started it calls the changes.
            if near > width * 1.1 {
                approach(dx, near, dt)
            } else if near < width * 0.7 {
                backOff(dx, dt)
            } else {
                face(dx)
                let lead = isChaser ? self : other
                let moves: [Action] = [.sit, .play, .jump, .stretch, .play, .pounce]
                let next = moves[Int((lead.clock - lead.socialStart) / 1.4) % moves.count]
                // Let a move that plays once finish before the next one.
                if action != next, action != .jump, action != .pounce, action != .stretch {
                    setAction(next)
                }
            }
            if clock >= socialUntil { endSocial() }

        case .bite:
            if isChaser {
                biteStep(dt, other)
            } else {
                bittenStep(other)
            }

        case .none:
            break
        }
    }

    // MARK: the mount and the bite

    /// The width of the frame the pinned cat lies in, and the width of the
    /// frame the biter bites in.
    private var pinnedWidth: CGFloat {
        CGFloat(frames["r4c0"]?.width ?? Int(baseSize.width))
    }

    private var biteHeadWidth: CGFloat {
        CGFloat(frames["r6c4"]?.width ?? Int(baseSize.width))
    }

    /// How high the biter rides: its paws are beside the pinned cat's body.
    private var rideHeight: CGFloat {
        biteRide * pinnedWidth * view.scale
    }

    /// Where the biter lands: its head on the other cat's neck. Whichever
    /// side it came from, the head ends up on the neck.
    private func mountSpot(on other: CatPet) -> CGFloat {
        let neck = (biteNeck - 0.5) * pinnedWidth * view.scale
        let head = (biteHead - 0.5) * biteHeadWidth * view.scale
        return other.x + (wrappedDx(to: other.x) < 0 ? head - neck : neck - head)
    }

    /// Slow at the ends, quick in the middle.
    private func smooth(_ t: Double) -> Double {
        t * t * (3 - 2 * t)
    }

    /// The biter: up to the other cat, on top of it, and biting its neck.
    private func biteStep(_ dt: TimeInterval, _ other: CatPet) {
        let dx = wrappedDx(to: other.x)
        let near = abs(dx)
        let w = window.frame.width
        // The pair always face the same way, so the biter's head can reach
        // the other cat's neck whichever side it came from.
        let mirrored = dx < 0

        switch biteStage {
        case .stalk:
            if near > w * 0.45 {
                direction = dx < 0 ? -1 : 1
                setAction(.trot)         // `move` does the stepping
            } else {
                biteStage = .crouch
                biteStart = clock
                setAction(.crouch)
            }

        case .crouch:
            // The wind-up: a beat of stillness before the leap.
            setAction(.crouch)
            if clock >= biteStart + biteCrouch {
                biteStage = .mount
                biteStart = clock
                biteFromX = x
                biteToX = mountSpot(on: other)
                facingLeft = mirrored
                setAction(.mount)
                window.orderFrontRegardless()   // the biter is drawn over the other cat
            }

        case .mount:
            // The leap onto the other cat's back.
            let t = min(1, (clock - biteStart) / biteMount)
            let e = CGFloat(smooth(t))
            x = biteFromX + (biteToX - biteFromX) * e
            jumpOffset = rideHeight * e + rideHeight * biteHop * CGFloat(sin(.pi * t))
            if t >= 1 {
                biteStage = .chomp
                biteStart = clock
                biteFrame = -1
                setAction(.bite)
            }

        case .chomp:
            // Chomp at the neck: the head goes down onto it and comes back up.
            x = biteToX
            jumpOffset = rideHeight
            if framePos != biteFrame {
                biteFrame = framePos
                if framePos == 0 {
                    // The teeth land: press the head in, and make the other
                    // cat kick.
                    jumpOffset = rideHeight - 7
                    rotation = 0.05
                    other.biteKickAt = other.clock
                } else {
                    rotation = 0
                }
            }
            if clock >= biteStart + biteChomp {
                biteStage = .leave
                biteStart = clock
                biteFromX = x
                setAction(.mount)
            }

        case .leave:
            // Hop off and land on the floor.
            let t = min(1, (clock - biteStart) / biteLeave)
            let e = CGFloat(smooth(t))
            x = biteFromX + (mirrored ? 1 : -1) * 0.45 * pinnedWidth * view.scale * e
            jumpOffset = rideHeight * (1 - e)
            if t >= 1 {
                setAction(.idle)
                endSocial()
            }

        case .off:
            break
        }
    }

    /// The cat being bitten: it goes down, kicks when the teeth land, and
    /// sits up again when the other cat hops off.
    private func bittenStep(_ other: CatPet) {
        // The pair face the same way, so the biter's head can reach the neck.
        facingLeft = wrappedDx(to: other.x) > 0
        switch other.biteStage {
        case .stalk, .crouch:
            setAction(.sit)              // watch it coming
        case .mount:
            setAction(.pinned)            // brace for it
        case .chomp:
            if biteKickAt > 0, clock >= biteKickAt {
                biteKickAt = 0
                biteKickEnd = clock + 0.2
                setAction(.kicked)        // it kicks its legs out
            }
            if action == .kicked, clock >= biteKickEnd { setAction(.pinned) }
        case .leave:
            setAction(.sit)               // sit up and shake it off
        case .off:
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
        // Whatever the last leap or lunge left behind, the new action starts clean.
        rotation = 0
        lunge = 0
        jumpVX = 0
        if next == .jump || next == .roll { jumpT = 0 }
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
        view.rotation = rotation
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
