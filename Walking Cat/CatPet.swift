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
    case idle, walk, run, chase, sit, lounge, sleep, play, pounce, jump, stretch
    case trot, stalk, zoom, roll
    case crouch, mount, bite, pinned, kicked
    case eat, drink, dig
    case dive

    func clip(for sheet: CatSheet) -> Clip {
        switch self {
        // Idle, sit, sleep and paw play back and forth, so the loop never
        // snaps from the last frame to the first. Walk and run are real cycles,
        // so reversing them would look like moonwalking.
        case .idle:
            return Clip(row: 0, cols: [0, 6, 1, 7, 2, 8, 3, 9, 4, 10, 5, 10, 4, 9, 3, 8, 2, 7, 1, 6], fps: 4.8, loops: true)
        case .walk:
            if sheet == .cocoa {
                return Clip(row: 1, cols: [0, 1, 2, 3, 4], fps: 6.5, loops: true)
            }
            return Clip(row: 1, cols: [0, 1, 2, 3, 4, 5], fps: 7.2, loops: true)
        case .run:
            return Clip(row: 2, cols: [0, 1, 2, 3, 4, 5], fps: 15.5, loops: true)
        case .chase:
            return Clip(row: 2, cols: [0, 1, 2, 3, 4, 5], fps: 15.5, loops: true)
        case .sit:
            // Both sheets use optical-flow in-betweens on the sitting poses (c2-c5) for silky looping.
            if sheet == .mango {
                return Clip(row: 3, cols: [2, 6, 3, 7, 4, 8, 5, 8, 4, 7, 3, 6], fps: 4.8, loops: true, intro: [1])
            }
            return Clip(row: 3, cols: [2, 7, 3, 8, 4, 9, 5, 9, 4, 8, 3, 7], fps: 4.8, loops: true, intro: [0, 1])
        case .lounge:
            // Awake cat-loaf resting pose on the floor (eyes open, no Zzz).
            return Clip(row: 5, cols: [0], fps: 1.0, loops: true)
        case .sleep:
            // Skip c5 (which has static pixel "zzz") since live floating Zzz particles are drawn.
            return Clip(row: 4, cols: [0, 6, 1, 7, 2, 8, 3, 9, 4, 9, 3, 8, 2, 7, 1, 6], fps: 3.0, loops: true)
        // The paw row also holds a lunge (columns 3-5): the pounce.
        case .play:
            return Clip(row: 6, cols: [0, 6, 1, 7, 2, 7, 1, 6], fps: 9.5, loops: true)
        case .pounce:
            return Clip(row: 6, cols: [3, 8, 4, 5, 5], fps: 11.0, loops: false)
        case .jump:
            return Clip(row: 5, cols: [1, 2, 3, 4, 5], fps: 9.5, loops: false, intro: [0])
        case .stretch:
            if sheet == .mango {
                return Clip(row: 7, cols: [0, 6, 1, 7, 2, 8, 3, 9, 4, 10, 5, 10, 4, 9, 3, 8, 2, 7, 1, 6], fps: 8.0, loops: false)
            }
            // Column 3 of Cocoa's stretch row is mirrored on the sheet, so skip it.
            return Clip(row: 7, cols: [0, 6, 1, 7, 2, 8, 4, 9, 5, 9, 4, 8, 2, 7, 1, 6], fps: 7.2, loops: false)
        // The walk cycle played faster, for a brisk trot.
        case .trot:
            if sheet == .cocoa {
                return Clip(row: 1, cols: [0, 1, 2, 3, 4], fps: 10.5, loops: true)
            }
            return Clip(row: 1, cols: [0, 1, 2, 3, 4, 5], fps: 11.5, loops: true)
        // The two crouch frames of the leap row, crept along: the stalk.
        case .stalk:
            return Clip(row: 5, cols: [5, 0], fps: 2.2, loops: true)
        // Zoomies: the run cycle at full tilt, with a bounce added in `move`.
        case .zoom:
            return Clip(row: 2, cols: [0, 1, 2, 3, 4, 5], fps: 19.0, loops: true)
        // The leap, played in the air while the view turns the cat right over.
        case .roll:
            return Clip(row: 5, cols: [1, 2, 3, 4, 5], fps: 7.5, loops: true)
        // The mount-and-bite. The biter coils low, leaps onto the other cat
        // and chomps at its neck; the other cat lies down and kicks.
        case .crouch:
            return Clip(row: 5, cols: [5, 0], fps: 1.6, loops: true)
        case .mount:
            return Clip(row: 5, cols: [1, 2, 3, 4, 5], fps: 9, loops: false)
        // The teeth going down onto the neck, then coming back up. The contact
        // frame is held longer than the lift, so the bite reads as a bite.
        case .bite:
            return Clip(row: 6, cols: [4, 3], fps: 7, loops: true, holds: [0.19, 0.1])
        case .pinned:
            return Clip(row: 4, cols: [0], fps: 1, loops: true)
        case .kicked:
            return Clip(row: 5, cols: [0], fps: 1, loops: true)
        // Expressive eating, drinking, and litter-box digging cycles.
        case .eat:
            return Clip(row: 6, cols: [4, 3, 5, 3], fps: 6, loops: true, holds: [0.20, 0.14, 0.22, 0.14])
        case .drink:
            return Clip(row: 6, cols: [4, 3], fps: 7, loops: true, holds: [0.15, 0.15])
        case .dig:
            return Clip(row: 6, cols: [0, 6, 1, 7, 2, 7, 1, 6], fps: 13.0, loops: true)
        // The dive for the ball: a lunge, then the face down on the ball and
        // held there. The contact frame starts at 0.18 s in both sheets, so
        // the ball reaches the cat's nose exactly when the head goes down.
        case .dive:
            if sheet == .mango {
                return Clip(row: 6, cols: [3, 3], fps: 11, loops: false, intro: [4], holds: [0.18, 0.34, 0.16])
            }
            return Clip(row: 6, cols: [4, 4], fps: 11, loops: false, intro: [3, 8], holds: [0.09, 0.09, 0.34, 0.16])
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

/// What the cat is doing with the ball, if anything.
enum BallPlay {
    case none
    case chase   // running after it
    case dive    // diving for it, nose first
    case carry   // holding it in its mouth
    case bat     // knocking it away again
}

/// What the cat is doing with the bird, if anything.
enum BirdPlay {
    case none
    case hunt    // spotted it, and is running at it
    case leap    // in the air after it
    case caught  // has it, and is eating it
}

// MARK: - Personality & visual reactions

/// Simple per-cat personality profile (each trait in 0...1).
struct CatPersonality {
    let energy: Double
    let curiosity: Double
    let affection: Double
    let laziness: Double
}

enum ParticleKind {
    case zzz
    case heart
    case breakHint
    case needFood
    case needWater
    case needLitter
    case crumb
    case splash
    case sand
    case feather
}

struct Particle {
    let kind: ParticleKind
    var x: CGFloat           // view-space x
    var y: CGFloat           // view-space y (bottom-up)
    var driftPhase: CGFloat
    var age: TimeInterval
    let lifetime: TimeInterval
    let size: CGFloat
    let label: String
}

/// Top edge of an active desktop window the cat can hop onto.
struct WindowLedge {
    let id: UInt32
    let minX: CGFloat
    let maxX: CGFloat
    let topY: CGFloat
}

// MARK: - Drawing

/// Draws the current frame (cross-faded from the previous one), mirrors it
/// horizontally when the cat faces left, and paints lightweight reaction particles.
final class PetView: NSView {
    var current: CGImage?
    var previous: CGImage?
    var fade: CGFloat = 1
    var facingLeft = false
    /// Size multiplier chosen from the menu.
    var scale: CGFloat = 1
    /// Scaled height of the cat body (excluding top headroom reserved for particles).
    var catHeight: CGFloat = 10
    /// Turn of the whole cat, in radians: the barrel roll.
    var rotation: CGFloat = 0
    var particles: [Particle] = []

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        func paint(_ image: CGImage?, _ alpha: CGFloat) {
            guard let image else { return }
            ctx.saveGState()
            ctx.setAlpha(alpha)
            if rotation != 0 {
                let pivotY = catHeight / 2
                ctx.translateBy(x: bounds.midX, y: pivotY)
                ctx.rotate(by: rotation)
                ctx.translateBy(x: -bounds.midX, y: -pivotY)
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
        if fade < 1 {
            // Keep combined sourceOver opacity solid during action transitions (avoids the 75% midpoint dip).
            let prevAlpha = min(1, (1 - fade) * 1.65)
            paint(previous, prevAlpha)
        }
        paint(current, fade)
        drawParticles(in: ctx)
    }

    private func drawParticles(in ctx: CGContext) {
        for p in particles {
            let t = CGFloat(min(1, max(0, p.age / p.lifetime)))
            let alpha: CGFloat
            if t < 0.15 {
                alpha = t / 0.15
            } else if t > 0.65 {
                alpha = (1 - t) / 0.35
            } else {
                alpha = 1
            }
            guard alpha > 0.01 else { continue }

            ctx.saveGState()
            ctx.setAlpha(alpha)
            switch p.kind {
            case .heart:
                let s = p.size * (0.8 + 0.35 * sin(t * .pi))
                drawHeart(in: ctx, center: CGPoint(x: p.x, y: p.y), size: s)
            case .crumb:
                let r = max(2, p.size * (1.0 - 0.35 * t))
                ctx.setFillColor(NSColor(srgbRed: 0.78, green: 0.48, blue: 0.22, alpha: 1).cgColor)
                ctx.fill(CGRect(x: p.x - r / 2, y: p.y - r / 2, width: r, height: r))
            case .splash:
                let r = max(2, p.size * (1.0 - 0.35 * t))
                ctx.setFillColor(NSColor(srgbRed: 0.40, green: 0.82, blue: 1.0, alpha: 1).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x - r / 2, y: p.y - r / 2, width: r, height: r))
            case .sand:
                let r = max(2, p.size * (1.0 - 0.35 * t))
                ctx.setFillColor(NSColor(srgbRed: 0.90, green: 0.81, blue: 0.63, alpha: 1).cgColor)
                ctx.fill(CGRect(x: p.x - r / 2, y: p.y - r / 2, width: r, height: r))
            case .feather:
                // A little blue feather, turning as it drifts down.
                let s = p.size * (1.0 - 0.3 * t)
                let spin = CGFloat(p.age * 3.0) + p.driftPhase
                ctx.saveGState()
                ctx.translateBy(x: p.x, y: p.y)
                ctx.rotate(by: spin)
                ctx.setFillColor(NSColor(srgbRed: 0.62, green: 0.79, blue: 0.90, alpha: 1).cgColor)
                ctx.fillEllipse(in: CGRect(x: -s * 0.5, y: -s * 0.16, width: s, height: s * 0.32))
                ctx.restoreGState()
            case .zzz:
                let fontSize = max(9, p.size * (0.85 + 0.3 * t))
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: fontSize, weight: .bold),
                    .foregroundColor: NSColor(srgbRed: 0.78, green: 0.86, blue: 1.0, alpha: 1),
                    .strokeColor: NSColor(srgbRed: 0.14, green: 0.18, blue: 0.32, alpha: 0.9),
                    .strokeWidth: -3.5
                ]
                let str = NSAttributedString(string: p.label, attributes: attrs)
                let sz = str.size()
                str.draw(at: NSPoint(x: p.x - sz.width / 2, y: p.y - sz.height / 2))
            case .breakHint, .needFood, .needWater, .needLitter:
                let fontSize = max(10, p.size)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: fontSize, weight: .semibold),
                    .foregroundColor: NSColor.white
                ]
                let str = NSAttributedString(string: p.label, attributes: attrs)
                let sz = str.size()
                let padX: CGFloat = 8, padY: CGFloat = 4
                let pillW = sz.width + padX * 2 + 10
                let pillH = sz.height + padY * 2
                let rect = CGRect(x: min(max(p.x - pillW / 2, 2), max(2, bounds.width - pillW - 2)),
                                  y: min(p.y - pillH / 2, max(2, bounds.height - pillH - 2)),
                                  width: pillW, height: pillH)
                let path = CGPath(roundedRect: rect, cornerWidth: pillH / 2, cornerHeight: pillH / 2, transform: nil)
                ctx.setFillColor(NSColor(srgbRed: 0.13, green: 0.14, blue: 0.18, alpha: 0.90).cgColor)
                ctx.addPath(path)
                ctx.fillPath()

                let borderColor: NSColor
                switch p.kind {
                case .needFood:   borderColor = NSColor(srgbRed: 1.0, green: 0.62, blue: 0.34, alpha: 0.95)
                case .needWater:  borderColor = NSColor(srgbRed: 0.36, green: 0.78, blue: 1.0, alpha: 0.95)
                case .needLitter: borderColor = NSColor(srgbRed: 0.45, green: 0.88, blue: 0.72, alpha: 0.95)
                default:          borderColor = NSColor(srgbRed: 1.0, green: 0.82, blue: 0.48, alpha: 0.90)
                }
                ctx.setStrokeColor(borderColor.cgColor)
                ctx.setLineWidth(1.25)
                ctx.addPath(path)
                ctx.strokePath()

                let ic = CGPoint(x: rect.minX + 10, y: rect.midY)
                switch p.kind {
                case .needFood:
                    // Tiny mini bowl icon
                    ctx.setFillColor(borderColor.cgColor)
                    ctx.fill(CGRect(x: ic.x - 4, y: ic.y - 3, width: 8, height: 3.5))
                    ctx.setFillColor(NSColor(srgbRed: 0.96, green: 0.76, blue: 0.44, alpha: 1).cgColor)
                    ctx.fillEllipse(in: CGRect(x: ic.x - 3, y: ic.y - 0.5, width: 6, height: 3.5))
                case .needWater:
                    // Tiny water droplet icon
                    let drop = CGMutablePath()
                    drop.move(to: CGPoint(x: ic.x, y: ic.y + 4.2))
                    drop.addQuadCurve(to: CGPoint(x: ic.x - 3.2, y: ic.y - 1.2), control: CGPoint(x: ic.x - 3.4, y: ic.y + 1.0))
                    drop.addArc(center: CGPoint(x: ic.x, y: ic.y - 1.2), radius: 3.2, startAngle: .pi, endAngle: 0, clockwise: false)
                    drop.addQuadCurve(to: CGPoint(x: ic.x, y: ic.y + 4.2), control: CGPoint(x: ic.x + 3.4, y: ic.y + 1.0))
                    drop.closeSubpath()
                    ctx.setFillColor(borderColor.cgColor)
                    ctx.addPath(drop)
                    ctx.fillPath()
                case .needLitter:
                    // Tiny litter tray + sand icon
                    ctx.setFillColor(borderColor.cgColor)
                    ctx.fill(CGRect(x: ic.x - 4.2, y: ic.y - 3.2, width: 8.4, height: 4.5))
                    ctx.setFillColor(NSColor(srgbRed: 0.93, green: 0.86, blue: 0.68, alpha: 1).cgColor)
                    ctx.fill(CGRect(x: ic.x - 3.2, y: ic.y - 0.2, width: 6.4, height: 2.4))
                default:
                    let dotR: CGFloat = 3
                    ctx.setFillColor(NSColor(srgbRed: 1.0, green: 0.76, blue: 0.32, alpha: 1).cgColor)
                    ctx.fillEllipse(in: CGRect(x: ic.x - dotR, y: ic.y - dotR, width: dotR * 2, height: dotR * 2))
                }
                str.draw(at: NSPoint(x: rect.minX + 18, y: rect.midY - sz.height / 2))
            }
            ctx.restoreGState()
        }
    }

    private func drawHeart(in ctx: CGContext, center c: CGPoint, size s: CGFloat) {
        let path = CGMutablePath()
        let bottom = CGPoint(x: c.x, y: c.y - s * 0.45)
        let topMid = CGPoint(x: c.x, y: c.y + s * 0.20)
        path.move(to: bottom)
        path.addCurve(to: CGPoint(x: c.x - s * 0.55, y: c.y + s * 0.18),
                      control1: CGPoint(x: c.x - s * 0.50, y: c.y - s * 0.15),
                      control2: CGPoint(x: c.x - s * 0.58, y: c.y - s * 0.02))
        path.addCurve(to: topMid,
                      control1: CGPoint(x: c.x - s * 0.52, y: c.y + s * 0.52),
                      control2: CGPoint(x: c.x - s * 0.08, y: c.y + s * 0.52))
        path.addCurve(to: CGPoint(x: c.x + s * 0.55, y: c.y + s * 0.18),
                      control1: CGPoint(x: c.x + s * 0.08, y: c.y + s * 0.52),
                      control2: CGPoint(x: c.x + s * 0.52, y: c.y + s * 0.52))
        path.addCurve(to: bottom,
                      control1: CGPoint(x: c.x + s * 0.58, y: c.y - s * 0.02),
                      control2: CGPoint(x: c.x + s * 0.50, y: c.y - s * 0.15))
        path.closeSubpath()

        ctx.setFillColor(NSColor(srgbRed: 1.0, green: 0.36, blue: 0.55, alpha: 1).cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.setStrokeColor(NSColor(srgbRed: 0.55, green: 0.12, blue: 0.25, alpha: 0.75).cgColor)
        ctx.setLineWidth(1)
        ctx.addPath(path)
        ctx.strokePath()
    }
}

// MARK: - Which cat

/// The two cats, each with its own sheet of frames and personality profile.
enum CatSheet: String, CaseIterable {
    case cocoa = "a"      // brown and white coat, blue eyes
    case mango = "b"      // cream coat with orange markings, green eyes

    var title: String { self == .cocoa ? "Cocoa" : "Mango" }
    /// Frame file names are prefixed so both sets can share one folder.
    var prefix: String { rawValue + "_" }

    /// Individual temperament: Cocoa is playful and curious; Mango is chill, affectionate and sleepy.
    var personality: CatPersonality {
        switch self {
        case .cocoa:
            return CatPersonality(energy: 0.78, curiosity: 0.72, affection: 0.65, laziness: 0.30)
        case .mango:
            return CatPersonality(energy: 0.38, curiosity: 0.45, affection: 0.85, laziness: 0.76)
        }
    }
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

// MARK: - Food & Water Bowls

/// Pixel-art food and water bowls sitting in the bottom-right corner of the primary display.
/// Click directly on either bowl (or use the menu) to refill it.
final class BowlView: NSView {
    var scale: CGFloat = 1
    var foodLevel: Double = 1.0
    var waterLevel: Double = 1.0
    var foodFlash: CGFloat = 0
    var waterFlash: CGFloat = 0

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let px = max(2, round(3.0 * scale))
        let bowlW = px * 16
        let gap = px * 4
        let baseY: CGFloat = 0

        drawBowl(ctx: ctx, x: px * 2, y: baseY, px: px, isFood: true, level: foodLevel, flash: foodFlash)
        drawBowl(ctx: ctx, x: px * 2 + bowlW + gap, y: baseY, px: px, isFood: false, level: waterLevel, flash: waterFlash)
    }

    private func drawBowl(ctx: CGContext, x: CGFloat, y: CGFloat, px: CGFloat, isFood: Bool, level: Double, flash: CGFloat) {
        func rect(_ gx: Int, _ gy: Int, _ gw: Int, _ gh: Int, _ color: NSColor) {
            ctx.setFillColor(color.cgColor)
            ctx.fill(CGRect(x: x + CGFloat(gx) * px, y: y + CGFloat(gy) * px, width: CGFloat(gw) * px, height: CGFloat(gh) * px))
        }

        let outline = NSColor(srgbRed: 0.14, green: 0.11, blue: 0.11, alpha: 1)
        let bodyMain = isFood
            ? NSColor(srgbRed: 0.84, green: 0.42, blue: 0.26, alpha: 1)
            : NSColor(srgbRed: 0.30, green: 0.58, blue: 0.83, alpha: 1)
        let bodyDark = isFood
            ? NSColor(srgbRed: 0.64, green: 0.27, blue: 0.15, alpha: 1)
            : NSColor(srgbRed: 0.19, green: 0.41, blue: 0.65, alpha: 1)
        let bodyLight = isFood
            ? NSColor(srgbRed: 0.95, green: 0.59, blue: 0.42, alpha: 1)
            : NSColor(srgbRed: 0.53, green: 0.78, blue: 0.96, alpha: 1)
        let interior = isFood
            ? NSColor(srgbRed: 0.27, green: 0.20, blue: 0.19, alpha: 1)
            : NSColor(srgbRed: 0.19, green: 0.26, blue: 0.34, alpha: 1)

        // Bowl base outline & trapezoidal pixel silhouette (16x7 px grid)
        rect(1, 0, 14, 1, outline)
        rect(0, 1, 16, 4, outline)
        rect(1, 5, 14, 2, outline)

        // Ceramic body
        rect(1, 1, 14, 4, bodyMain)
        rect(1, 1, 14, 1, bodyDark)
        rect(12, 1, 3, 4, bodyDark)
        rect(2, 3, 3, 1, bodyLight)

        // Inner cavity at top rim
        rect(2, 5, 12, 1, interior)

        // Contents based on level (0...1)
        if isFood {
            let kibble = NSColor(srgbRed: 0.52, green: 0.31, blue: 0.17, alpha: 1)
            let kibbleHi = NSColor(srgbRed: 0.68, green: 0.43, blue: 0.25, alpha: 1)
            if level > 0.04 {
                rect(3, 5, 10, 1, kibble)
                rect(4, 5, 2, 1, kibbleHi)
                rect(9, 5, 2, 1, kibbleHi)
            }
            if level > 0.35 {
                rect(3, 6, 10, 1, outline)
                rect(4, 6, 8, 1, kibble)
                rect(5, 6, 3, 1, kibbleHi)
            }
            if level > 0.70 {
                rect(5, 7, 6, 1, outline)
                rect(6, 7, 4, 1, kibbleHi)
            }
        } else {
            let water = NSColor(srgbRed: 0.36, green: 0.77, blue: 0.97, alpha: 1)
            let shimmer = NSColor(srgbRed: 0.80, green: 0.95, blue: 1.0, alpha: 1)
            if level > 0.04 {
                let wWidth = level > 0.55 ? 12 : (level > 0.25 ? 10 : 6)
                let start = 2 + (12 - wWidth) / 2
                rect(start, 5, wWidth, 1, water)
                if level > 0.30 {
                    rect(start + 1, 5, min(3, wWidth - 2), 1, shimmer)
                }
            }
            if level > 0.65 {
                rect(3, 6, 10, 1, water)
                rect(5, 6, 3, 1, shimmer)
            }
        }

        // Brief bright sparkle when just refilled
        if flash > 0.05 {
            ctx.saveGState()
            ctx.setAlpha(flash)
            let spColor = isFood
                ? NSColor(srgbRed: 1.0, green: 0.86, blue: 0.45, alpha: 1)
                : NSColor(srgbRed: 0.72, green: 0.95, blue: 1.0, alpha: 1)
            rect(7, 9, 2, 1, spColor)
            rect(8, 8, 1, 3, spColor)
            rect(3, 8, 1, 1, spColor)
            rect(12, 8, 1, 1, spColor)
            ctx.restoreGState()
        }
    }
}

final class BowlStation: NSObject {
    private let window: NSPanel
    private let view = BowlView()
    private var monitor: Any?
    private var spaceObserver: NSObjectProtocol?
    private var flashTimer: Timer?

    private(set) var foodLevel: Double = 1.0
    private(set) var waterLevel: Double = 1.0
    private(set) var isVisible = true
    private var fullscreenHidden = false
    private var scale: CGFloat = 1.0

    var foodRect = CGRect.zero
    var waterRect = CGRect.zero
    var onRefill: ((Bool, Bool) -> Void)?
    var onChange: (() -> Void)?

    override init() {
        window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 120, height: 40),
                         styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        super.init()
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isFloatingPanel = true
        // One level below the cat (statusWindow + 1) so cats stand naturally in front.
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)))
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.contentView = view

        let defaults = UserDefaults.standard
        if defaults.object(forKey: "bowlFoodLevel") != nil {
            foodLevel = min(1, max(0, defaults.double(forKey: "bowlFoodLevel")))
        }
        if defaults.object(forKey: "bowlWaterLevel") != nil {
            waterLevel = min(1, max(0, defaults.double(forKey: "bowlWaterLevel")))
        }
        if defaults.object(forKey: "showBowls") != nil {
            isVisible = defaults.bool(forKey: "showBowls")
        }
        syncView()
    }

    func start() {
        place()
        if isVisible && !fullscreenHidden { window.orderFrontRegardless() }

        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
            guard let self, self.isVisible, !self.fullscreenHidden else { return }
            let p = NSEvent.mouseLocation
            if self.foodRect.insetBy(dx: -8, dy: -8).contains(p) {
                self.refill(food: true, water: false)
            } else if self.waterRect.insetBy(dx: -8, dy: -8).contains(p) {
                self.refill(food: false, water: true)
            }
        }

        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.isVisible, !self.fullscreenHidden else { return }
            self.window.orderFrontRegardless()
        }
    }

    func dismiss() {
        flashTimer?.invalidate()
        flashTimer = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        spaceObserver = nil
        window.orderOut(nil)
    }

    func setScale(_ s: CGFloat) {
        scale = s
        view.scale = s
        place()
    }

    func setVisible(_ visible: Bool) {
        isVisible = visible
        UserDefaults.standard.set(visible, forKey: "showBowls")
        if visible && !fullscreenHidden {
            place()
            window.orderFrontRegardless()
        } else {
            window.orderOut(nil)
        }
        onChange?()
    }

    func setFullscreenHidden(_ hidden: Bool) {
        guard fullscreenHidden != hidden else { return }
        fullscreenHidden = hidden
        if hidden {
            window.orderOut(nil)
        } else if isVisible {
            place()
            window.orderFrontRegardless()
        }
    }

    func refill(food: Bool, water: Bool) {
        if food {
            foodLevel = 1.0
            view.foodFlash = 1.0
        }
        if water {
            waterLevel = 1.0
            view.waterFlash = 1.0
        }
        persist()
        syncView()
        startFlashDecay()
        onRefill?(food, water)
        onChange?()
    }

    @discardableResult
    func consumeFood(_ amount: Double = 0.25) -> Bool {
        guard foodLevel > 0.04 else { return false }
        foodLevel = max(0, foodLevel - amount)
        persist()
        syncView()
        onChange?()
        return true
    }

    @discardableResult
    func consumeWater(_ amount: Double = 0.20) -> Bool {
        guard waterLevel > 0.04 else { return false }
        waterLevel = max(0, waterLevel - amount)
        persist()
        syncView()
        onChange?()
        return true
    }

    var foodEatX: CGFloat { foodRect.minX - 24 * scale }
    var waterDrinkX: CGFloat { waterRect.minX - 24 * scale }

    private func persist() {
        UserDefaults.standard.set(foodLevel, forKey: "bowlFoodLevel")
        UserDefaults.standard.set(waterLevel, forKey: "bowlWaterLevel")
    }

    private func syncView() {
        view.foodLevel = foodLevel
        view.waterLevel = waterLevel
        view.needsDisplay = true
    }

    private func startFlashDecay() {
        flashTimer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            self.view.foodFlash = max(0, self.view.foodFlash - 0.06)
            self.view.waterFlash = max(0, self.view.waterFlash - 0.06)
            self.view.needsDisplay = true
            if self.view.foodFlash <= 0 && self.view.waterFlash <= 0 {
                timer.invalidate()
                self.flashTimer = nil
            }
        }
        RunLoop.main.add(t, forMode: .common)
        flashTimer = t
    }

    func place() {
        let px = max(2, round(3.0 * scale))
        let bowlW = px * 16
        let gap = px * 4
        let totalW = px * 4 + bowlW * 2 + gap
        let totalH = px * 13
        window.setContentSize(NSSize(width: totalW, height: totalH))

        let screen = NSScreen.screens.first?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(x: screen.maxX - totalW - 14, y: screen.minY + 2)
        window.setFrameOrigin(origin)

        let bowlH = px * 8
        foodRect = CGRect(x: origin.x + px * 2, y: origin.y, width: bowlW, height: bowlH)
        waterRect = CGRect(x: origin.x + px * 2 + bowlW + gap, y: origin.y, width: bowlW, height: bowlH)
        view.needsDisplay = true
    }
}

// MARK: - Pixel-Art Litter Box (Bottom-Left of Primary Display)

final class LitterBoxView: NSView {
    var uses: Int = 0          // 0 = clean, 1..2 = used, 3 = full/dirty
    var scale: CGFloat = 1
    var cleanFlash: CGFloat = 0

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let px = max(2, round(3.0 * scale))

        func rect(_ gx: Int, _ gy: Int, _ gw: Int, _ gh: Int, _ color: NSColor) {
            ctx.setFillColor(color.cgColor)
            ctx.fill(CGRect(x: CGFloat(gx) * px, y: CGFloat(gy) * px, width: CGFloat(gw) * px, height: CGFloat(gh) * px))
        }

        let outline   = NSColor(srgbRed: 0.14, green: 0.15, blue: 0.18, alpha: 1)
        let trayBody  = NSColor(srgbRed: 0.35, green: 0.65, blue: 0.68, alpha: 1)
        let trayDark  = NSColor(srgbRed: 0.24, green: 0.48, blue: 0.52, alpha: 1)
        let trayRim   = NSColor(srgbRed: 0.56, green: 0.82, blue: 0.84, alpha: 1)
        let sand      = NSColor(srgbRed: 0.90, green: 0.83, blue: 0.68, alpha: 1)
        let sandHi    = NSColor(srgbRed: 0.96, green: 0.91, blue: 0.78, alpha: 1)
        let sandGrain = NSColor(srgbRed: 0.76, green: 0.68, blue: 0.54, alpha: 1)
        let clump     = NSColor(srgbRed: 0.54, green: 0.41, blue: 0.29, alpha: 1)
        let clumpDark = NSColor(srgbRed: 0.39, green: 0.28, blue: 0.19, alpha: 1)
        let stink     = NSColor(srgbRed: 0.62, green: 0.82, blue: 0.46, alpha: 0.85)

        // 26 x 15 pixel grid: raised back wall + low front entry tray
        // Back hood/rim
        rect(2, 6, 22, 4, outline)
        rect(3, 6, 20, 3, trayDark)
        rect(3, 8, 20, 1, trayRim)

        // Sand bed inside
        rect(3, 5, 20, 3, sand)
        rect(4, 7, 18, 1, sandHi)
        // Subtle litter speckles
        rect(5, 6, 1, 1, sandGrain)
        rect(10, 6, 1, 1, sandGrain)
        rect(15, 6, 1, 1, sandGrain)
        rect(20, 6, 1, 1, sandGrain)

        // Clumps/mounds as the cat uses the litter box (1..3)
        if uses >= 1 {
            rect(6, 6, 3, 2, clump)
            rect(7, 8, 1, 1, clumpDark)
        }
        if uses >= 2 {
            rect(12, 6, 4, 2, clump)
            rect(13, 8, 2, 1, clumpDark)
        }
        if uses >= 3 {
            rect(18, 6, 3, 2, clump)
            rect(19, 8, 1, 1, clumpDark)
            // Subtle wavy stink wisps above the dirty box so the user knows it needs scooping
            rect(7, 11, 1, 1, stink); rect(8, 12, 1, 1, stink); rect(7, 13, 1, 1, stink)
            rect(13, 11, 1, 1, stink); rect(14, 12, 1, 1, stink); rect(13, 13, 1, 1, stink)
            rect(19, 11, 1, 1, stink); rect(20, 12, 1, 1, stink); rect(19, 13, 1, 1, stink)
        }

        // Front wall of tray
        rect(1, 0, 24, 6, outline)
        rect(2, 1, 22, 4, trayBody)
        rect(2, 1, 22, 1, trayDark)
        rect(2, 4, 22, 1, trayRim)
        // Cute paw badge on front center
        rect(12, 2, 2, 1, trayRim)
        rect(11, 3, 1, 1, trayRim)
        rect(14, 3, 1, 1, trayRim)

        if cleanFlash > 0.02 {
            ctx.setFillColor(NSColor(srgbRed: 0.85, green: 1.0, blue: 0.94, alpha: cleanFlash * 0.65).cgColor)
            ctx.fill(CGRect(x: 2 * px, y: 1 * px, width: 22 * px, height: 8 * px))
            // Little clean sparkles above
            let sp = NSColor(srgbRed: 0.72, green: 1.0, blue: 0.88, alpha: cleanFlash)
            rect(7, 11, 1, 2, sp); rect(6, 12, 3, 1, sp)
            rect(18, 10, 1, 2, sp); rect(17, 11, 3, 1, sp)
        }
    }
}

/// Manages the bottom-left pixel-art litter box on the primary display.
/// Click directly on the litter box (or use the menu bar) to scoop & clean it.
final class LitterBoxStation: NSObject {
    private let window: NSPanel
    private let view = LitterBoxView()
    private var clickMonitor: Any?
    private var spaceObserver: NSObjectProtocol?
    private var flashTimer: Timer?
    private var scale: CGFloat = 1
    private var fullscreenHidden = false

    private(set) var uses: Int = 0
    private(set) var isVisible = true
    private(set) var boxRect = CGRect.zero

    var onClean: (() -> Void)?
    var onChange: (() -> Void)?

    var useX: CGFloat { boxRect.midX }

    var statusText: String {
        switch uses {
        case 0: return "Clean"
        case 1: return "Used (1/3)"
        case 2: return "Used (2/3)"
        default: return "Needs cleaning!"
        }
    }

    override init() {
        window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                         styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        super.init()
        let d = UserDefaults.standard
        if d.object(forKey: "litterBoxUses") != nil {
            uses = min(3, max(0, d.integer(forKey: "litterBoxUses")))
        }
        if d.object(forKey: "showLitterBox") != nil {
            isVisible = d.bool(forKey: "showLitterBox")
        }
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isFloatingPanel = true
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)))
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.contentView = view
        syncView()
    }

    func start() {
        place()
        if isVisible && !fullscreenHidden { window.orderFrontRegardless() }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
            guard let self, self.isVisible, !self.fullscreenHidden else { return }
            let p = NSEvent.mouseLocation
            if self.boxRect.insetBy(dx: -6, dy: -6).contains(p) {
                self.clean()
            }
        }
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.isVisible, !self.fullscreenHidden else { return }
            self.window.orderFrontRegardless()
        }
    }

    func dismiss() {
        flashTimer?.invalidate()
        flashTimer = nil
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        spaceObserver = nil
        window.orderOut(nil)
    }

    func setScale(_ scale: CGFloat) {
        self.scale = scale
        view.scale = scale
        place()
    }

    func setVisible(_ visible: Bool) {
        isVisible = visible
        UserDefaults.standard.set(visible, forKey: "showLitterBox")
        if visible && !fullscreenHidden {
            place()
            window.orderFrontRegardless()
        } else {
            window.orderOut(nil)
        }
        onChange?()
    }

    func setFullscreenHidden(_ hidden: Bool) {
        guard fullscreenHidden != hidden else { return }
        fullscreenHidden = hidden
        if hidden || !isVisible {
            window.orderOut(nil)
        } else {
            place()
            window.orderFrontRegardless()
        }
    }

    func clean() {
        uses = 0
        view.cleanFlash = 1.0
        persist()
        syncView()
        startFlashDecay()
        onClean?()
        onChange?()
    }

    @discardableResult
    func recordUse() -> Bool {
        guard uses < 3 else { return false }
        uses = min(3, uses + 1)
        persist()
        syncView()
        onChange?()
        return true
    }

    private func persist() {
        UserDefaults.standard.set(uses, forKey: "litterBoxUses")
    }

    private func syncView() {
        view.uses = uses
        view.needsDisplay = true
    }

    private func startFlashDecay() {
        flashTimer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            self.view.cleanFlash = max(0, self.view.cleanFlash - 0.06)
            self.view.needsDisplay = true
            if self.view.cleanFlash <= 0 {
                timer.invalidate()
                self.flashTimer = nil
            }
        }
        RunLoop.main.add(t, forMode: .common)
        flashTimer = t
    }

    func place() {
        let px = max(2, round(3.0 * scale))
        let totalW = px * 26
        let totalH = px * 15
        window.setContentSize(NSSize(width: totalW, height: totalH))

        let screen = NSScreen.screens.first?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(x: screen.minX + 14, y: screen.minY + 2)
        window.setFrameOrigin(origin)

        boxRect = CGRect(x: origin.x + px, y: origin.y, width: px * 24, height: px * 10)
        view.needsDisplay = true
    }
}

// MARK: - Pixel-Art Scratching Post (Bottom-Right of Secondary Display)

final class ScratchingPostView: NSView {
    var scale: CGFloat = 1
    /// Pendulum swing amplitude (0..1) and phase for the dangling pom-pom toy.
    var swingAmp: CGFloat = 0
    var swingPhase: CGFloat = 0
    var scratchSpark: CGFloat = 0

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let px = max(2, round(3.0 * scale))

        func rect(_ gx: Int, _ gy: Int, _ gw: Int, _ gh: Int, _ color: NSColor) {
            ctx.setFillColor(color.cgColor)
            ctx.fill(CGRect(x: CGFloat(gx) * px, y: CGFloat(gy) * px, width: CGFloat(gw) * px, height: CGFloat(gh) * px))
        }

        let outline    = NSColor(srgbRed: 0.14, green: 0.12, blue: 0.13, alpha: 1)
        let baseDark   = NSColor(srgbRed: 0.45, green: 0.30, blue: 0.25, alpha: 1)
        let baseMid    = NSColor(srgbRed: 0.62, green: 0.43, blue: 0.36, alpha: 1)
        let baseHi     = NSColor(srgbRed: 0.78, green: 0.60, blue: 0.50, alpha: 1)
        let sisalDark  = NSColor(srgbRed: 0.72, green: 0.57, blue: 0.37, alpha: 1)
        let sisalMid   = NSColor(srgbRed: 0.85, green: 0.72, blue: 0.52, alpha: 1)
        let sisalHi    = NSColor(srgbRed: 0.93, green: 0.83, blue: 0.65, alpha: 1)
        let stringCol  = NSColor(srgbRed: 0.40, green: 0.34, blue: 0.30, alpha: 1)
        let ballMain   = NSColor(srgbRed: 0.94, green: 0.46, blue: 0.52, alpha: 1)
        let ballHi     = NSColor(srgbRed: 1.00, green: 0.72, blue: 0.76, alpha: 1)

        // 22 x 34 grid: plush base + tall sisal post + top perch + dangling pom-pom
        // Carpeted base (y = 0..4)
        rect(2, 0, 18, 5, outline)
        rect(3, 1, 16, 3, baseMid)
        rect(3, 1, 16, 1, baseDark)
        rect(3, 3, 16, 1, baseHi)

        // Vertical sisal rope post (x = 8..13, y = 4..26)
        rect(7, 4, 8, 22, outline)
        for gy in 5..<26 {
            let band = gy % 3
            let col = band == 0 ? sisalDark : (band == 1 ? sisalMid : sisalHi)
            rect(8, gy, 6, 1, col)
            // Subtle rope twist weave
            rect(8 + (gy % 4), gy, 1, 1, band == 0 ? sisalMid : sisalDark)
        }

        // Top plush platform (x = 4..17, y = 26..30)
        rect(3, 25, 16, 5, outline)
        rect(4, 26, 14, 3, baseMid)
        rect(4, 26, 14, 1, baseDark)
        rect(4, 28, 14, 1, baseHi)

        // Dangling pom-pom toy on the left side (swings when scratched or clicked!)
        let swingOffset = Int(round(sin(swingPhase) * swingAmp * 2.4))
        let anchorX = 5
        for step in 0..<6 {
            let sx = anchorX + Int(round(Double(swingOffset) * Double(step) / 5.0))
            rect(sx, 24 - step, 1, 1, stringCol)
        }
        let bx = max(1, min(18, anchorX + swingOffset - 1))
        let by = 16
        rect(bx - 1, by, 5, 4, outline)
        rect(bx, by + 1, 3, 2, ballMain)
        rect(bx, by + 2, 1, 1, ballHi)

        // Tiny scratch sparks along the sisal post while being scratched
        if scratchSpark > 0.05 {
            let sp = NSColor(srgbRed: 1.0, green: 0.90, blue: 0.62, alpha: scratchSpark)
            rect(6, 12, 1, 1, sp); rect(5, 13, 1, 1, sp)
            rect(6, 16, 1, 1, sp); rect(5, 15, 1, 1, sp)
            rect(15, 14, 1, 1, sp); rect(16, 15, 1, 1, sp)
        }
    }
}

/// Pixel-art scratching post placed in the bottom-right corner of the secondary display
/// (falls back to the primary display if only one monitor is connected).
final class ScratchingPostStation: NSObject {
    private let window: NSPanel
    private let view = ScratchingPostView()
    private var clickMonitor: Any?
    private var spaceObserver: NSObjectProtocol?
    private var animTimer: Timer?
    private var scale: CGFloat = 1
    private var fullscreenHidden = false

    private(set) var isVisible = true
    private(set) var postRect = CGRect.zero

    var onInteract: (() -> Void)?
    var onChange: (() -> Void)?

    /// Where the cat stands on the left side of the post, facing right to scratch it.
    var scratchX: CGFloat { postRect.minX - 22 * scale }

    override init() {
        window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                         styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        super.init()
        let d = UserDefaults.standard
        if d.object(forKey: "showScratchingPost") != nil {
            isVisible = d.bool(forKey: "showScratchingPost")
        }
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isFloatingPanel = true
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)))
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.contentView = view
    }

    func start() {
        place()
        if isVisible && !fullscreenHidden { window.orderFrontRegardless() }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
            guard let self, self.isVisible, !self.fullscreenHidden else { return }
            let p = NSEvent.mouseLocation
            if self.postRect.insetBy(dx: -6, dy: -6).contains(p) {
                self.jiggle(withSpark: false)
                self.onInteract?()
            }
        }
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.isVisible, !self.fullscreenHidden else { return }
            self.window.orderFrontRegardless()
        }
    }

    func dismiss() {
        animTimer?.invalidate()
        animTimer = nil
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        spaceObserver = nil
        window.orderOut(nil)
    }

    func setScale(_ scale: CGFloat) {
        self.scale = scale
        view.scale = scale
        place()
    }

    func setVisible(_ visible: Bool) {
        isVisible = visible
        UserDefaults.standard.set(visible, forKey: "showScratchingPost")
        if visible && !fullscreenHidden {
            place()
            window.orderFrontRegardless()
        } else {
            window.orderOut(nil)
        }
        onChange?()
    }

    func setFullscreenHidden(_ hidden: Bool) {
        guard fullscreenHidden != hidden else { return }
        fullscreenHidden = hidden
        if hidden || !isVisible {
            window.orderOut(nil)
        } else {
            place()
            window.orderFrontRegardless()
        }
    }

    func jiggle(withSpark: Bool) {
        view.swingAmp = 1.0
        if withSpark { view.scratchSpark = 1.0 }
        view.needsDisplay = true
        startAnim()
    }

    private func startAnim() {
        guard animTimer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            self.view.swingPhase += 0.42
            self.view.swingAmp = max(0, self.view.swingAmp - 0.025)
            self.view.scratchSpark = max(0, self.view.scratchSpark - 0.08)
            self.view.needsDisplay = true
            if self.view.swingAmp <= 0.01 && self.view.scratchSpark <= 0.01 {
                self.view.swingAmp = 0
                self.view.scratchSpark = 0
                timer.invalidate()
                self.animTimer = nil
            }
        }
        RunLoop.main.add(t, forMode: .common)
        animTimer = t
    }

    func place() {
        let px = max(2, round(3.0 * scale))
        let totalW = px * 22
        let totalH = px * 34
        window.setContentSize(NSSize(width: totalW, height: totalH))

        let screens = NSScreen.screens
        let origin: NSPoint
        if screens.count > 1 {
            // Secondary monitor bottom-right corner
            let sec = screens[1].frame
            origin = NSPoint(x: sec.maxX - totalW - 14, y: sec.minY + 2)
        } else {
            // Single-monitor fallback: neatly to the left of the bowls
            let pri = screens.first?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
            origin = NSPoint(x: pri.maxX - totalW - max(130, 150 * scale), y: pri.minY + 2)
        }
        window.setFrameOrigin(origin)
        postRect = CGRect(x: origin.x + px * 2, y: origin.y, width: px * 18, height: px * 30)
        view.needsDisplay = true
    }
}

// MARK: - Toggleable Floating Needs Monitor HUD

struct CatNeedSnapshot {
    let name: String
    let state: String
    let energy: Double
    let hunger: Double
    let thirst: Double
    let bladder: Double
    let mood: Double
}

final class NeedsMonitorView: NSView {
    var snapshots: [CatNeedSnapshot] = []
    var footerText: String = ""

    override var isOpaque: Bool { false }
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let bgRect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let cardPath = CGPath(roundedRect: bgRect, cornerWidth: 10, cornerHeight: 10, transform: nil)
        ctx.setFillColor(NSColor(srgbRed: 0.10, green: 0.11, blue: 0.15, alpha: 0.86).cgColor)
        ctx.addPath(cardPath)
        ctx.fillPath()
        ctx.setStrokeColor(NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.14).cgColor)
        ctx.setLineWidth(1)
        ctx.addPath(cardPath)
        ctx.strokePath()

        let padX: CGFloat = 11
        var y: CGFloat = 10

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .bold),
            .foregroundColor: NSColor.white
        ]
        let stateAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .medium),
            .foregroundColor: NSColor(srgbRed: 0.72, green: 0.78, blue: 0.88, alpha: 1)
        ]
        let labelAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .medium),
            .foregroundColor: NSColor(srgbRed: 0.82, green: 0.85, blue: 0.90, alpha: 1)
        ]
        let pctAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .medium),
            .foregroundColor: NSColor(srgbRed: 0.78, green: 0.82, blue: 0.88, alpha: 1)
        ]
        let footerAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .medium),
            .foregroundColor: NSColor(srgbRed: 0.68, green: 0.73, blue: 0.80, alpha: 1)
        ]

        func drawBar(_ label: String, value: Double, color: NSColor, threshold: Double? = nil) {
            let clamped = min(100, max(0, value))
            NSAttributedString(string: label, attributes: labelAttrs).draw(at: NSPoint(x: padX, y: y - 1))

            let barX: CGFloat = padX + 56
            let barW: CGFloat = bounds.width - padX * 2 - 56 - 32
            let barH: CGFloat = 6
            let barY: CGFloat = y + 3

            let track = CGPath(roundedRect: CGRect(x: barX, y: barY, width: barW, height: barH),
                               cornerWidth: 3, cornerHeight: 3, transform: nil)
            ctx.setFillColor(NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.12).cgColor)
            ctx.addPath(track)
            ctx.fillPath()

            let fillW = max(clamped > 0.5 ? 3 : 0, barW * CGFloat(clamped / 100.0))
            if fillW > 0 {
                let fillPath = CGPath(roundedRect: CGRect(x: barX, y: barY, width: fillW, height: barH),
                                      cornerWidth: 3, cornerHeight: 3, transform: nil)
                ctx.setFillColor(color.cgColor)
                ctx.addPath(fillPath)
                ctx.fillPath()
            }

            if let th = threshold {
                let tx = barX + barW * CGFloat(th / 100.0)
                ctx.setFillColor(NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.55).cgColor)
                ctx.fill(CGRect(x: tx, y: barY - 1, width: 1, height: barH + 2))
            }

            let pctStr = NSAttributedString(string: "\(Int(clamped.rounded()))%", attributes: pctAttrs)
            let pctSz = pctStr.size()
            pctStr.draw(at: NSPoint(x: bounds.width - padX - pctSz.width, y: y - 1))
            y += 15
        }

        for (idx, snap) in snapshots.enumerated() {
            if idx > 0 {
                ctx.setFillColor(NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.10).cgColor)
                ctx.fill(CGRect(x: padX, y: y + 2, width: bounds.width - padX * 2, height: 1))
                y += 9
            }
            NSAttributedString(string: snap.name, attributes: titleAttrs).draw(at: NSPoint(x: padX, y: y))
            let stStr = NSAttributedString(string: snap.state, attributes: stateAttrs)
            let stSz = stStr.size()
            stStr.draw(at: NSPoint(x: bounds.width - padX - stSz.width, y: y + 1))
            y += 18

            let energyCol: NSColor
            if snap.energy < 22 { energyCol = NSColor(srgbRed: 0.98, green: 0.42, blue: 0.42, alpha: 1) }
            else if snap.energy < 40 { energyCol = NSColor(srgbRed: 0.98, green: 0.78, blue: 0.34, alpha: 1) }
            else { energyCol = NSColor(srgbRed: 0.36, green: 0.88, blue: 0.54, alpha: 1) }

            let hungerCol = snap.hunger >= 68
                ? NSColor(srgbRed: 1.0, green: 0.44, blue: 0.34, alpha: 1)
                : NSColor(srgbRed: 1.0, green: 0.65, blue: 0.34, alpha: 1)
            let thirstCol = snap.thirst >= 68
                ? NSColor(srgbRed: 0.24, green: 0.76, blue: 1.0, alpha: 1)
                : NSColor(srgbRed: 0.40, green: 0.80, blue: 1.0, alpha: 1)
            let litterCol = snap.bladder >= 68
                ? NSColor(srgbRed: 0.32, green: 0.92, blue: 0.70, alpha: 1)
                : NSColor(srgbRed: 0.45, green: 0.86, blue: 0.72, alpha: 1)
            let moodCol = NSColor(srgbRed: 0.98, green: 0.50, blue: 0.68, alpha: 1)

            drawBar("Energy",   value: snap.energy,  color: energyCol)
            drawBar("Hunger",   value: snap.hunger,  color: hungerCol, threshold: 68)
            drawBar("Thirst",   value: snap.thirst,  color: thirstCol, threshold: 68)
            drawBar("Bathroom", value: snap.bladder, color: litterCol, threshold: 68)
            drawBar("Mood",     value: snap.mood,    color: moodCol)
        }

        if !footerText.isEmpty {
            ctx.setFillColor(NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.10).cgColor)
            ctx.fill(CGRect(x: padX, y: y + 1, width: bounds.width - padX * 2, height: 1))
            y += 6
            let fStr = NSAttributedString(string: footerText, attributes: footerAttrs)
            fStr.draw(at: NSPoint(x: padX, y: y))
        }
    }
}

final class NeedsMonitor: NSObject {
    private let window: NSPanel
    private let view = NeedsMonitorView()
    private var timer: Timer?
    private var spaceObserver: NSObjectProtocol?
    private var fullscreenHidden = false

    private(set) var isVisible = true
    var dataProvider: (() -> ([CatNeedSnapshot], String))?

    override init() {
        window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 224, height: 120),
                         styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        super.init()
        let d = UserDefaults.standard
        if d.object(forKey: "showNeedsMonitor") != nil {
            isVisible = d.bool(forKey: "showNeedsMonitor")
        }
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.hidesOnDeactivate = false
        window.isFloatingPanel = true
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)))
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.contentView = view
    }

    func start() {
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.isVisible, !self.fullscreenHidden else { return }
            self.window.orderFrontRegardless()
        }
        applyVisibility()
    }

    func dismiss() {
        stopTimer()
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        spaceObserver = nil
        window.orderOut(nil)
    }

    func setVisible(_ visible: Bool) {
        isVisible = visible
        UserDefaults.standard.set(visible, forKey: "showNeedsMonitor")
        applyVisibility()
    }

    func setFullscreenHidden(_ hidden: Bool) {
        guard fullscreenHidden != hidden else { return }
        fullscreenHidden = hidden
        applyVisibility()
    }

    func refreshNow() {
        guard isVisible && !fullscreenHidden, let data = dataProvider?() else { return }
        view.snapshots = data.0
        view.footerText = data.1
        let count = max(1, data.0.count)
        let perCatH: CGFloat = 18 + 5 * 15 // 93
        let sepH: CGFloat = count > 1 ? CGFloat(count - 1) * 9 : 0
        let totalH: CGFloat = 10 + CGFloat(count) * perCatH + sepH + 24 + 6
        let totalW: CGFloat = 224
        if abs(window.frame.height - totalH) > 0.5 || abs(window.frame.width - totalW) > 0.5 {
            window.setContentSize(NSSize(width: totalW, height: totalH))
            place()
        }
        view.needsDisplay = true
    }

    private func applyVisibility() {
        if isVisible && !fullscreenHidden {
            refreshNow()
            place()
            window.orderFrontRegardless()
            startTimer()
        } else {
            stopTimer()
            window.orderOut(nil)
        }
    }

    private func startTimer() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.refreshNow() }
        t.tolerance = 0.05
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func place() {
        let screen = NSScreen.screens.first ?? NSScreen.main
        let vf = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(x: vf.maxX - window.frame.width - 14, y: vf.maxY - window.frame.height - 12)
        window.setFrameOrigin(origin)
    }
}

// MARK: - Startup Cat House Intro

/// Cozy pixel-art cat house that pops up on launch, lets the cat(s) walk out of its
/// doorway with a cheerful greeting, and gently fades away.
final class CatHouseView: NSView {
    var scale: CGFloat = 1
    var isOccupied = false
    var zzzPhase: CGFloat = 0

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let px = max(2, round(4.0 * scale))

        func rect(_ gx: Int, _ gy: Int, _ gw: Int, _ gh: Int, _ color: NSColor) {
            ctx.setFillColor(color.cgColor)
            ctx.fill(CGRect(x: CGFloat(gx) * px, y: CGFloat(gy) * px, width: CGFloat(gw) * px, height: CGFloat(gh) * px))
        }

        let outline  = NSColor(srgbRed: 0.14, green: 0.11, blue: 0.11, alpha: 1)
        let wall     = NSColor(srgbRed: 0.95, green: 0.87, blue: 0.77, alpha: 1)
        let wallDark = NSColor(srgbRed: 0.84, green: 0.74, blue: 0.61, alpha: 1)
        let wallHi   = NSColor(srgbRed: 0.99, green: 0.95, blue: 0.88, alpha: 1)
        let roof     = NSColor(srgbRed: 0.84, green: 0.36, blue: 0.24, alpha: 1)
        let roofDark = NSColor(srgbRed: 0.66, green: 0.24, blue: 0.14, alpha: 1)
        let roofHi   = NSColor(srgbRed: 0.94, green: 0.50, blue: 0.37, alpha: 1)
        let wood     = NSColor(srgbRed: 0.55, green: 0.35, blue: 0.23, alpha: 1)
        let interior = NSColor(srgbRed: 0.11, green: 0.08, blue: 0.10, alpha: 1)
        let innerHi  = NSColor(srgbRed: 0.19, green: 0.14, blue: 0.17, alpha: 1)
        let emblem   = NSColor(srgbRed: 0.96, green: 0.45, blue: 0.52, alpha: 1)
        let mat      = NSColor(srgbRed: 0.78, green: 0.56, blue: 0.35, alpha: 1)
        let grass    = NSColor(srgbRed: 0.42, green: 0.68, blue: 0.38, alpha: 1)

        // Base body outline & walls (34 x 28 grid)
        rect(3, 0, 28, 18, outline)
        rect(4, 1, 26, 16, wall)
        rect(4, 1, 26, 1, wallDark)
        rect(4, 5, 26, 1, wallDark)
        rect(4, 9, 26, 1, wallDark)
        rect(4, 13, 26, 1, wallDark)
        rect(4, 15, 26, 2, wallDark)   // eave shadow
        rect(5, 2, 2, 12, wallHi)      // subtle sunlit edge

        // Cute gabled roof (widening from peak at y=25 down to eaves at y=16)
        for step in 0..<10 {
            let gy = 16 + step
            let inset = step
            let gw = 34 - inset * 2
            guard gw >= 6 else { break }
            rect(inset, gy, gw, 1, outline)
            if gw > 2 {
                let fillCol: NSColor
                if step == 0 { fillCol = roofDark }
                else if step % 3 == 1 { fillCol = roofHi }
                else { fillCol = roof }
                rect(inset + 1, gy, gw - 2, 1, fillCol)
            }
        }
        // Top cap outline
        rect(10, 25, 14, 1, outline)

        // Cute cat-ear peaks on top of the roof!
        // Left ear
        rect(8, 23, 5, 1, outline); rect(9, 24, 4, 1, outline); rect(10, 25, 3, 1, outline); rect(11, 26, 2, 1, outline)
        rect(9, 23, 3, 1, roof); rect(10, 24, 2, 1, roofHi); rect(11, 25, 1, 1, emblem)
        // Right ear
        rect(21, 23, 5, 1, outline); rect(21, 24, 4, 1, outline); rect(21, 25, 3, 1, outline); rect(21, 26, 2, 1, outline)
        rect(22, 23, 3, 1, roof); rect(22, 24, 2, 1, roofHi); rect(22, 25, 1, 1, emblem)

        // Cozy arched doorway at bottom center
        rect(10, 0, 14, 12, wood)
        rect(11, 12, 12, 1, wood)
        rect(12, 13, 10, 1, wood)
        rect(11, 0, 12, 11, interior)
        rect(12, 11, 10, 1, interior)
        rect(13, 12, 8, 1, interior)
        rect(12, 1, 2, 9, innerHi)
        if isOccupied {
            // Warm cozy glow inside the doorway + gentle sleeping Zzz above the roof
            let glow = NSColor(srgbRed: 0.98, green: 0.76, blue: 0.38, alpha: 0.48)
            rect(12, 1, 10, 9, glow)
            rect(13, 10, 8, 2, NSColor(srgbRed: 0.98, green: 0.76, blue: 0.38, alpha: 0.28))
            let zT = zzzPhase.truncatingRemainder(dividingBy: 1.0)
            let zAlpha = zT < 0.2 ? (zT / 0.2) : (zT > 0.7 ? (1 - zT) / 0.3 : 1.0)
            let zAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: max(10, 12 * scale), weight: .bold),
                .foregroundColor: NSColor(srgbRed: 0.78, green: 0.88, blue: 1.0, alpha: max(0, zAlpha)),
                .strokeColor: NSColor(srgbRed: 0.14, green: 0.18, blue: 0.32, alpha: max(0, zAlpha) * 0.9),
                .strokeWidth: -3.0
            ]
            let zX = 17 * px + sin(zT * .pi * 2) * 5 * scale
            let zY = 23 * px + zT * 14 * scale
            NSAttributedString(string: "Z", attributes: zAttrs).draw(at: NSPoint(x: zX, y: zY))
        }

        // Little heart/paw crest above doorway
        rect(16, 15, 2, 1, emblem)
        rect(15, 16, 4, 1, emblem)
        rect(15, 17, 1, 1, emblem)
        rect(18, 17, 1, 1, emblem)

        // Welcome mat & tiny grass tufts
        rect(11, 0, 12, 1, mat)
        rect(2, 0, 2, 2, grass)
        rect(30, 0, 2, 2, grass)
    }
}

final class CatHouse: NSObject {
    private let window: NSPanel
    private let view = CatHouseView()
    private var timer: Timer?
    private var age: TimeInterval = 0
    private let holdDuration: TimeInterval
    private var baseOrigin = NSPoint.zero

    let centerX: CGFloat

    init(at centerX: CGFloat, floorY: CGFloat, scale: CGFloat, holdDuration: TimeInterval) {
        self.centerX = centerX
        self.holdDuration = holdDuration
        let px = max(2, round(4.0 * scale))
        let w = px * 34
        let h = px * 28
        window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: w, height: h),
                         styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        super.init()
        view.scale = scale
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isFloatingPanel = true
        // One level below the cat so the cat steps cleanly in front out of the doorway.
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)))
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.contentView = view
        window.alphaValue = 0

        baseOrigin = NSPoint(x: centerX - w / 2, y: floorY + 2)
        window.setFrameOrigin(NSPoint(x: baseOrigin.x, y: baseOrigin.y - 10))
    }

    func play() {
        window.orderFrontRegardless()
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.step() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func dismiss() {
        timer?.invalidate()
        timer = nil
        window.orderOut(nil)
    }

    private func step() {
        age += 1.0 / 60.0
        let fadeIn = 0.42
        let fadeOutStart = fadeIn + holdDuration
        let fadeOut = 0.65

        if age < fadeIn {
            let u = CGFloat(age / fadeIn)
            let ease = 1 - pow(1 - u, 3)
            window.alphaValue = ease
            window.setFrameOrigin(NSPoint(x: baseOrigin.x, y: baseOrigin.y - (1 - ease) * 10))
        } else if age < fadeOutStart {
            window.alphaValue = 1
            window.setFrameOrigin(baseOrigin)
        } else if age < fadeOutStart + fadeOut {
            let u = CGFloat((age - fadeOutStart) / fadeOut)
            window.alphaValue = max(0, 1 - u)
            window.setFrameOrigin(NSPoint(x: baseOrigin.x, y: baseOrigin.y - u * 6))
        } else {
            dismiss()
        }
    }
}

/// Persistent cozy pixel-art cat house sitting on the primary display where cats can
/// probabilistically go curl up for a nap (and where they emerge on app launch).
final class CatHouseStation: NSObject {
    private let window: NSPanel
    private let view = CatHouseView()
    private var clickMonitor: Any?
    private var spaceObserver: NSObjectProtocol?
    private var animTimer: Timer?
    private var scale: CGFloat = 1
    private var fullscreenHidden = false

    private(set) var isVisible = true
    private(set) var isOccupied = false
    private(set) var houseRect = CGRect.zero

    var onWakeOccupant: (() -> Void)?
    var onChange: (() -> Void)?

    var doorwayX: CGFloat { houseRect.midX }

    override init() {
        window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                         styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        super.init()
        let d = UserDefaults.standard
        if d.object(forKey: "showCatHouse") != nil {
            isVisible = d.bool(forKey: "showCatHouse")
        }
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isFloatingPanel = true
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)))
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.contentView = view
    }

    func start() {
        place()
        if isVisible && !fullscreenHidden { window.orderFrontRegardless() }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
            guard let self, self.isVisible, !self.fullscreenHidden, self.isOccupied else { return }
            let p = NSEvent.mouseLocation
            if self.houseRect.insetBy(dx: -4, dy: -4).contains(p) {
                self.onWakeOccupant?()
            }
        }
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.isVisible, !self.fullscreenHidden else { return }
            self.window.orderFrontRegardless()
        }
    }

    func dismiss() {
        animTimer?.invalidate()
        animTimer = nil
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        spaceObserver = nil
        window.orderOut(nil)
    }

    func setScale(_ scale: CGFloat) {
        self.scale = scale
        view.scale = scale
        place()
    }

    func setVisible(_ visible: Bool) {
        isVisible = visible
        UserDefaults.standard.set(visible, forKey: "showCatHouse")
        if visible && !fullscreenHidden {
            place()
            window.orderFrontRegardless()
        } else {
            if isOccupied { onWakeOccupant?() }
            window.orderOut(nil)
        }
        onChange?()
    }

    func setFullscreenHidden(_ hidden: Bool) {
        guard fullscreenHidden != hidden else { return }
        fullscreenHidden = hidden
        if hidden || !isVisible {
            window.orderOut(nil)
        } else {
            place()
            window.orderFrontRegardless()
        }
    }

    func setOccupied(_ occupied: Bool) {
        guard isOccupied != occupied else { return }
        isOccupied = occupied
        view.isOccupied = occupied
        view.needsDisplay = true
        if occupied {
            startAnim()
        } else {
            animTimer?.invalidate()
            animTimer = nil
        }
    }

    private func startAnim() {
        guard animTimer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 20.0, repeats: true) { [weak self] _ in
            guard let self, self.isOccupied else { return }
            self.view.zzzPhase += 0.025
            self.view.needsDisplay = true
        }
        RunLoop.main.add(t, forMode: .common)
        animTimer = t
    }

    func place() {
        let px = max(2, round(4.0 * scale))
        let w = px * 34
        let h = px * 28
        window.setContentSize(NSSize(width: w, height: h))

        let screen = NSScreen.screens.first?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        // Sit nicely to the right of the litter box on the primary display.
        let origin = NSPoint(x: screen.minX + max(130, 150 * scale), y: screen.minY + 2)
        window.setFrameOrigin(origin)
        houseRect = CGRect(x: origin.x + px * 3, y: origin.y, width: px * 28, height: px * 26)
        view.needsDisplay = true
    }
}

/// Autonomous needs-driven goal for the Utility AI.
enum CatGoal {
    case none
    case goEat
    case eating
    case begFood
    case goDrink
    case drinking
    case begWater
    case goLitter
    case usingLitter
    case begLitter
    case goScratch
    case scratching
    case goSleepInHouse
    case sleepingInHouse
}

// MARK: - The pet

final class CatPet: NSObject {

    // MARK: tuning
    private let walkSpeed: CGFloat = 56
    private let trotSpeed: CGFloat = 125
    private let runSpeed: CGFloat = 310
    private let stalkSpeed: CGFloat = 28
    private var speedScale: CGFloat { 0.55 + 0.45 * view.scale }
    private let defaultJumpHeight: CGFloat = 120
    private let defaultJumpDuration: TimeInterval = 0.55
    private let rollHeight: CGFloat = 90
    private let rollDuration: TimeInterval = 0.75
    private let fadeDuration: TimeInterval = 0.11
    private let pounceSpeed: CGFloat = 360
    /// Further apart than this the cats can't see each other, so they only follow.
    private let greetRange: CGFloat = 520
    // The ball game.
    /// How close the cat has to be before it dives for the ball.
    private let ballCatchRange: CGFloat = 58
    /// How high above the floor the ball can be and still be caught.
    private let ballCatchHeight: CGFloat = 54
    /// How long the dive lasts.
    private let diveDuration: TimeInterval = 0.68
    /// When the ball reaches the cat's nose during the dive.
    private let diveContact: TimeInterval = 0.18
    /// How long the cat takes to lift the ball up into its mouth.
    private let carryLift: TimeInterval = 0.35
    /// How long the cat holds the ball before knocking it away.
    private let carryHold: TimeInterval = 0.95
    /// How long the paw swipe takes.
    private let batTime: TimeInterval = 0.40
    // The wild bird. The leaps are in screen points, not scaled with the cat:
    // a small cat jumps the same height as a big one, it just has less to
    // reach with.
    /// How close the bird has to be, sideways, before the cat leaps for it.
    private let birdLeapRange: CGFloat = 200
    /// The highest the cat can leap and still hope to reach the bird.
    private let birdMaxLeap: CGFloat = 300
    /// How near the bird has to come to the cat's paws to be caught.
    private let birdCatchRadius: CGFloat = 46
    /// How near the bird has to come before it shoots away from the cat.
    private let birdStartleRange: CGFloat = 100
    /// How long the cat takes to eat the bird.
    private let birdEatTime: TimeInterval = 1.9
    /// How long the cat chases the bird before it gives up.
    private let birdHuntTime: TimeInterval = 6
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
    private let personality: CatPersonality
    /// Where this cat aims relative to the cursor (unscaled), so two cats don't stack.
    private let baseTargetOffset: CGFloat
    private var targetOffset: CGFloat { baseTargetOffset * view.scale }
    private let window: NSPanel
    private let view = PetView()
    /// The unscaled size of the biggest frame.
    private var baseSize = CGSize(width: 10, height: 10)
    /// Extra transparent headroom above the cat for floating Zzz / hearts / break pill.
    private var particleHeadroom: CGFloat { max(32, 52 * view.scale) }
    /// Keyed "r<row>c<col>", so a sheet cut into more columns just works.
    private var frames: [String: CGImage] = [:]
    private var action: Action = .idle
    private var clip = Action.idle.clip(for: .cocoa)
    private var clipTime: TimeInterval = 0
    private var framePos = 0
    private var fade: CGFloat = 1
    private var facingLeft = false
    /// Clean fade-out / invisible reposition / fade-in when crossing between displays
    /// (prevents macOS separate-Spaces window clipping, Retina->1x flash, and floor height jump).
    private enum MonitorCrossPhase { case none, fadingOut, fadingIn }
    private var crossPhase: MonitorCrossPhase = .none
    private var crossTime: TimeInterval = 0
    private var crossCooldown: TimeInterval = 0
    private var crossTargetX: CGFloat = 0
    private var crossScreenMinX: CGFloat = 0
    private var crossScreenMaxX: CGFloat = 0
    private var smoothedFloorY: CGFloat?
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
    private var glanceCooldown: TimeInterval = 0
    private var mouseStillFor: TimeInterval = 0
    private var dartUntil: TimeInterval = 0
    private var clock: TimeInterval = 0
    private var lastTickTime: TimeInterval = 0
    private var lastMouse = NSEvent.mouseLocation

    // MARK: user-rhythm & desktop awareness
    weak var bowls: BowlStation?
    weak var litterBox: LitterBoxStation?
    weak var scratchingPost: ScratchingPostStation?
    weak var catHouse: CatHouseStation?
    weak var needsMonitor: NeedsMonitor?
    var autoHideFullscreen = false {
        didSet { if !autoHideFullscreen && isFullscreenHidden { setFullscreenHidden(false) } }
    }
    var walkOnWindows = true {
        didSet { if !walkOnWindows && isPerched { hopDown() } }
    }
    /// Pomodoro break interval in minutes (0 = disabled).
    var breakMinutes: Int = 25 {
        didSet { if breakMinutes == 0 { activeWorkFor = 0 } }
    }
    /// Only one cat leads break reminders when both are on screen.
    var isBreakGuide = true

    // MARK: Utility AI internal needs (0...100)
    private(set) var energy: Double = 80
    private(set) var hunger: Double = 25
    private(set) var thirst: Double = 20
    private(set) var bladder: Double = 18
    private(set) var boredom: Double = 35
    private(set) var mood: Double = 70

    private var goal: CatGoal = .none
    private var goalUntil: TimeInterval = 0
    private var begCooldown: TimeInterval = 0
    private var litterBegCooldown: TimeInterval = 0
    private var scratchCooldown: TimeInterval = 0
    private var scratchPulseIn: TimeInterval = 0
    private var goalFxIn: TimeInterval = 0
    private var litterStage = 0
    private(set) var inHouse = false
    private var needBubbleCooldown: TimeInterval = 8
    private var needsSaveIn: TimeInterval = 30
    private var wakeEnergyTarget: Double = 90
    private var postWakeCheck = false

    // MARK: startup house emergence intro
    private var introActive = false
    private var introDelay: TimeInterval = 0
    private var introWalkTime: TimeInterval = 0
    private var introWalkDuration: TimeInterval = 1.05
    private var introDir: CGFloat = 1

    private var isFullscreenHidden = false
    private var desktopCheckIn: TimeInterval = 0
    private var visibleLedges: [WindowLedge] = []
    private var perchLedge: WindowLedge?
    private var perchUntil: TimeInterval = 0
    private var perchCooldown: TimeInterval = 12
    private var hoppingSurface = false
    private var hopFromX: CGFloat = 0
    private var hopToX: CGFloat = 0
    private var hopFromY: CGFloat = 0
    private var hopToY: CGFloat = 0
    private var sleepTargetX: CGFloat = 0
    private var activeWorkFor: TimeInterval = 0
    private var breakNudgePlay = false

    // MARK: particles
    private var particles: [Particle] = []
    private var zzzCooldown: TimeInterval = 0.8
    private var heartCooldown: TimeInterval = 0.2
    private var hadParticles = false

    private var lastOrigin: NSPoint?
    private var lastDrawnImage: CGImage?
    private var lastDrawnPrevious: CGImage?
    private var lastDrawnFade: CGFloat = -1
    private var lastDrawnFacingLeft = false
    private var lastDrawnRotation: CGFloat = 0
    private var lastDrawnScale: CGFloat = -1

    private var isPerched: Bool { perchLedge != nil }

    // Personality- and mood-modulated parameters.
    /// Continuous multiplier (~0.35 when grumpy at 25% -> ~1.05 at 70% -> ~1.60 when ecstatic at 100%).
    private var moodPlayBias: Double {
        if mood < 45 {
            return 0.35 + max(0, mood - 25.0) / 20.0 * 0.45
        } else if mood > 80 {
            return 1.15 + min(20.0, mood - 80.0) / 20.0 * 0.45
        }
        return 0.80 + (mood - 45.0) / 35.0 * 0.35
    }

    private var effectiveAttentionChance: Double {
        min(0.92, max(0.10, (0.18 + 0.36 * personality.affection) * moodPlayBias))
    }
    private var effectivePettingSleep: TimeInterval {
        (7.5 - 3.5 * personality.affection) * (1.12 - 0.22 * (mood / 100.0))
    }

    /// Human-readable status for the menu bar header.
    var statusSummary: String {
        return "\(sheet.title): \(currentStateLabel) · Energy \(Int(energy.rounded()))%"
    }

    var currentStateLabel: String {
        if isAway { return "Out roaming" }
        switch goal {
        case .goEat:       return "Going to eat"
        case .eating:      return "Eating"
        case .begFood:     return "Wants food"
        case .goDrink:     return "Going to drink"
        case .drinking:    return "Drinking"
        case .begWater:    return "Wants water"
        case .goLitter:    return "Going to litter"
        case .usingLitter: return "Using litter"
        case .begLitter:   return "Needs clean litter"
        case .goScratch:   return "Going to scratch"
        case .scratching:  return "Scratching"
        case .goSleepInHouse:  return "Going to house"
        case .sleepingInHouse: return "Sleeping in house"
        case .none:        break
        }
        if action == .sleep { return "Napping" }
        if petting { return "Purring" }
        if isPerched { return "On window" }
        if ballPlay != .none { return "Chasing the ball" }
        if social != .none { return "Playing together" }
        if action == .play || action == .zoom || action == .chase { return "Playful" }
        if action == .walk { return "Walking" }
        if action == .trot { return "Trotting" }
        if action == .run { return "Running" }
        if action == .lounge { return "Lounging" }
        if action == .sit { return mood < 45 ? "Grumpy" : "Sitting" }
        if mood >= 82 { return "Happy" }
        if mood < 45 { return "Grumpy" }
        return "Chilling"
    }

    var needSnapshot: CatNeedSnapshot {
        CatNeedSnapshot(
            name: sheet.title,
            state: currentStateLabel,
            energy: energy,
            hunger: hunger,
            thirst: thirst,
            bladder: bladder,
            mood: mood
        )
    }

    /// The other cat, when two are on screen.
    weak var partner: CatPet?
    private var social: Social = .none
    private var socialUntil: TimeInterval = 0
    private var socialCooldown: TimeInterval = 0
    /// When the current session began: the mirror routine is timed off the
    /// cat that started it, so both cats change move at the same moment.
    private var socialStart: TimeInterval = 0
    private var lastMirrorStep = -1
    /// In a game of chase, whether this cat is the one doing the chasing.
    private var isChaser = false
    /// In a game of chase, when the next pounce is allowed.
    private var pounceReadyAt: TimeInterval = 0
    /// The stage of the mount-and-bite. The biter keeps it; the cat being
    /// bitten reads it off the other cat.
    private(set) var biteStage: BiteStage = .off
    private var biteStart: TimeInterval = 0
    private var biteFromX: CGFloat = 0
    private var biteToX: CGFloat = 0
    private var biteFrame = -1
    private var biteKickAt: TimeInterval = 0
    private var biteKickEnd: TimeInterval = 0

    // MARK: the ball
    /// The ball the user throws and the cats play with.
    weak var ball: BallToy?
    private var ballPlay: BallPlay = .none
    /// Time spent in the current stage of the ball game.
    private var ballT: TimeInterval = 0
    /// Where the ball was, and where the cat was, when the dive started.
    private var ballCatchFrom = CGPoint.zero
    private var ballCatchFromX: CGFloat = 0
    private var ballCatchToX: CGFloat = 0
    /// Where the ball was picked up from, so it can be lifted into the mouth.
    private var ballCarryFrom = CGPoint.zero
    /// The cat will not go after the ball again until this time.
    private var ballChaseAt: TimeInterval = 0
    /// How many times this cat has fetched the ball since the user threw it.
    private var ballCatches = 0
    /// The wild bird, when there is one on screen.
    weak var bird: BirdToy?
    /// What the cat is doing with the bird.
    private var birdPlay: BirdPlay = .none
    /// Time spent in the current stage of the bird game.
    private var birdT: TimeInterval = 0
    /// When the cat stops hunting the bird.
    private var birdHuntUntil: TimeInterval = 0
    /// The cat will not go after the bird again until this time.
    private var birdCooldown: TimeInterval = 0
    /// Told when the cat goes into (or out of) a fullscreen app.
    var onFullscreenChange: ((Bool) -> Void)?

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
    private var spaceObserver: NSObjectProtocol?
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
        self.personality = sheet.personality
        self.baseTargetOffset = targetOffset
        self.clip = Action.idle.clip(for: sheet)
        window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                         styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        super.init()
        loadNeeds()
        configureWindow()
        loadFrames()
    }

    private func loadNeeds() {
        let d = UserDefaults.standard
        let p = "needs_\(sheet.rawValue)_"
        energy  = d.object(forKey: p + "energy")  != nil ? min(100, max(5, d.double(forKey: p + "energy")))  : (sheet == .cocoa ? 82 : 68)
        hunger  = d.object(forKey: p + "hunger")  != nil ? min(100, max(0, d.double(forKey: p + "hunger")))  : 28
        thirst  = d.object(forKey: p + "thirst")  != nil ? min(100, max(0, d.double(forKey: p + "thirst")))  : 24
        bladder = d.object(forKey: p + "bladder") != nil ? min(100, max(0, d.double(forKey: p + "bladder"))) : 18
        boredom = d.object(forKey: p + "boredom") != nil ? min(100, max(0, d.double(forKey: p + "boredom"))) : 35
        mood    = d.object(forKey: p + "mood")    != nil ? min(100, max(25, d.double(forKey: p + "mood")))   : 70
    }

    func saveNeeds() {
        let d = UserDefaults.standard
        let p = "needs_\(sheet.rawValue)_"
        d.set(energy, forKey: p + "energy")
        d.set(hunger, forKey: p + "hunger")
        d.set(thirst, forKey: p + "thirst")
        d.set(bladder, forKey: p + "bladder")
        d.set(boredom, forKey: p + "boredom")
        d.set(mood, forKey: p + "mood")
    }

    /// Called when the user clicks the cat house while occupied (or hides the house).
    func wakeFromHouse() {
        guard inHouse else { return }
        exitHouse(withWakeCheck: false)
    }

    private func exitHouse(withWakeCheck: Bool) {
        inHouse = false
        catHouse?.setOccupied(false)
        goal = .none
        window.alphaValue = 1
        postWakeCheck = withWakeCheck
        spawnParticle(.heart)
        setAction(.stretch)
        decisionIn = 2.0
        placeWindow(forceDisplay: true)
        window.orderFrontRegardless()
    }

    /// Called when the user clicks the scratching post: a bored/awake cat notices the jiggling toy!
    func notifyScratchPostClicked() {
        guard !isAway && !isFullscreenHidden && action != .sleep && !petting && goal == .none else { return }
        guard energy > 28 && (boredom > 20 || Double.random(in: 0...1) < 0.55) else { return }
        pendingSleep = false
        endSocial()
        endBallPlay()
        endBirdPlay()
        scratchCooldown = 0
        if isPerched { hopDown() }
        goal = .goScratch
        decisionIn = 0.5
    }

    /// Called when the user cleans the litter box: a cat that needs it notices and heads over!
    func notifyLitterCleaned() {
        guard !isAway && !isFullscreenHidden else { return }
        mood = min(100, mood + 4)
        litterBegCooldown = 0
        if bladder > 42 {
            pendingSleep = false
            endSocial()
            endBallPlay()
            endBirdPlay()
            spawnParticle(.heart)
            if isPerched { hopDown() }
            goal = .goLitter
            decisionIn = 0.5
        }
    }

    /// Called when the user refills a bowl: a hungry or thirsty cat notices and trots over!
    func notifyBowlRefilled(food: Bool, water: Bool) {
        guard !isAway && !isFullscreenHidden else { return }
        if food && hunger > 40 {
            mood = min(100, mood + 6)
            begCooldown = 0
            pendingSleep = false
            endSocial()
            endBallPlay()
            endBirdPlay()
            spawnParticle(.heart)
            if isPerched { hopDown() }
            goal = .goEat
            decisionIn = 0.5
        } else if water && thirst > 40 {
            mood = min(100, mood + 4)
            begCooldown = 0
            pendingSleep = false
            endSocial()
            endBallPlay()
            endBirdPlay()
            spawnParticle(.heart)
            if isPerched { hopDown() }
            goal = .goDrink
            decisionIn = 0.5
        }
    }

    // MARK: setup

    private func configureWindow() {
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isFloatingPanel = true
        // Stay one level above statusBar so clicking the menu bar, Dock, or fullscreen apps doesn't push the cat behind.
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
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
        let catH = baseSize.height * scale
        view.catHeight = catH
        window.setContentSize(NSSize(width: baseSize.width * scale, height: catH + particleHeadroom))
        let b = bounds
        if b.hi >= b.lo {
            x = min(max(x, b.lo), b.hi)
        }
        placeWindow(forceDisplay: true)
    }

    var statusImage: NSImage? {
        guard let first = frames["r0c0"] ?? frames.values.first else { return nil }
        let h: CGFloat = 18
        let w = max(1, round(h * CGFloat(first.width) / CGFloat(first.height)))
        return NSImage(cgImage: first, size: NSSize(width: w, height: h))
    }

    func start(fromHouseAt houseX: CGFloat? = nil, delay: TimeInterval = 0, walkDirection: CGFloat = 1) {
        // Start either inside the startup cat house doorway or on the cursor's screen.
        let mouse = NSEvent.mouseLocation
        if let houseX {
            x = houseX
            introActive = true
            introDelay = delay
            introWalkTime = 0
            introDir = walkDirection >= 0 ? 1 : -1
            direction = introDir
            facingLeft = introDir < 0
            window.alphaValue = 0
        } else {
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main {
                x = screen.frame.midX + targetOffset * 2
            } else {
                x = Self.world.midX + targetOffset * 2
            }
            window.alphaValue = 1
        }
        let b = bounds
        if b.hi >= b.lo {
            x = min(max(x, b.lo), b.hi)
        }
        crossPhase = .none
        crossCooldown = 0
        smoothedFloorY = Self.floor(at: x) + 2
        lastMouse = mouse
        view.current = currentImage
        view.fade = fade
        placeWindow(forceDisplay: true)
        window.orderFrontRegardless()

        // The window ignores mouse events, so clicks are picked up globally.
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, !self.isAway, !self.isFullscreenHidden else { return }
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

        // Keep the cat on top when switching into or out of fullscreen Spaces.
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, !self.isAway, !self.isFullscreenHidden else { return }
            self.window.orderFrontRegardless()
        }

        startTicking()
    }

    private func startTicking() {
        guard tickTimer == nil else { return }
        lastTickTime = ProcessInfo.processInfo.systemUptime
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = 1.0 / 240.0
        RunLoop.main.add(t, forMode: .common)
        tickTimer = t
    }

    private func stopTicking() {
        tickTimer?.invalidate()
        tickTimer = nil
    }

    /// Take the cat off the screen for good (used when switching cats).
    func dismiss() {
        if inHouse { inHouse = false; catHouse?.setOccupied(false) }
        saveNeeds()
        stopTicking()
        reactTimer?.invalidate()
        reactTimer = nil
        wakeTimer?.invalidate()
        wakeTimer = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        spaceObserver = nil
        endBallPlay()
        endBirdPlay()
        partner = nil
        catRect = .zero
        window.orderOut(nil)
    }

    // MARK: going away

    /// Double click: the cat slips off for 15 to 45 minutes.
    func vanish() {
        guard !isAway else { return }
        isAway = true
        isFullscreenHidden = false
        if inHouse { inHouse = false; catHouse?.setOccupied(false) }
        social = .none
        biteStage = .off
        biteKickAt = 0
        goal = .none
        endBallPlay()
        endBirdPlay()
        pendingSleep = false
        saveNeeds()
        perchLedge = nil
        hoppingSurface = false
        pressing = false
        petting = false
        pettedFor = 0
        particles.removeAll()
        view.particles = []
        catRect = .zero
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
        isFullscreenHidden = false
        introActive = false
        crossPhase = .none
        crossCooldown = 0
        smoothedFloorY = Self.floor(at: x) + 2
        window.alphaValue = 1
        awayUntil = nil
        pendingSleep = false
        perchLedge = nil
        hoppingSurface = false
        pressing = false
        petting = false
        pettedFor = 0
        mouseStillFor = 0
        desktopCheckIn = 0
        lastMouse = NSEvent.mouseLocation
        setAction(.stretch)
        placeWindow(forceDisplay: true)
        window.orderFrontRegardless()
        startTicking()
        onAwayChange?()
    }

    private func setFullscreenHidden(_ hidden: Bool) {
        guard isFullscreenHidden != hidden else { return }
        isFullscreenHidden = hidden
        onFullscreenChange?(hidden)
        if hidden {
            pressing = false
            petting = false
            pettedFor = 0
            perchLedge = nil
            hoppingSurface = false
            crossPhase = .none
            particles.removeAll()
            view.particles = []
            catRect = .zero
            window.orderOut(nil)
        } else if !isAway {
            placeWindow(forceDisplay: true)
            window.orderFrontRegardless()
        }
    }

    /// Queries visible on-screen windows (front-to-back) to detect fullscreen media/games
    /// and collect unoccluded window top-edge ledges the cat can hop onto and leap between.
    private func pollDesktopState() {
        let myPID = ProcessInfo.processInfo.processIdentifier
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        let screens = NSScreen.screens
        guard let primaryHeight = screens.first?.frame.height else { return }
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []

        var detectedFullscreen = false
        var detectedLedges: [WindowLedge] = []
        var higherRects: [CGRect] = []
        var checkedFront = false
        let catW = baseSize.width * view.scale
        let catH = baseSize.height * view.scale

        for w in list {
            guard let ownerPID = w[kCGWindowOwnerPID as String] as? pid_t,
                  ownerPID != myPID,
                  (w[kCGWindowLayer as String] as? Int ?? -1) == 0,
                  let b = w[kCGWindowBounds as String] as? [String: Any],
                  let qx = b["X"] as? Double, let qy = b["Y"] as? Double,
                  let qw = b["Width"] as? Double, let qh = b["Height"] as? Double,
                  qw >= 200, qh >= 120 else { continue }
            if let alpha = w[kCGWindowAlpha as String] as? Double, alpha <= 0.01 { continue }

            let appMinY = primaryHeight - CGFloat(qy + qh)
            let appTopY = primaryHeight - CGFloat(qy)
            let rectX = CGFloat(qx)
            let rectW = CGFloat(qw)
            let rectH = CGFloat(qh)
            let winRect = CGRect(x: rectX, y: appMinY, width: rectW, height: rectH)

            // Frontmost normal window covering an entire display -> fullscreen.
            if !checkedFront && ownerPID == frontPID {
                checkedFront = true
                if screens.contains(where: { s in
                    rectW >= s.frame.width - 2 && rectH >= s.frame.height - 2
                        && abs(rectX - s.frame.minX) <= 2 && abs(appMinY - s.frame.minY) <= 2
                }) {
                    detectedFullscreen = true
                    break
                }
            }

            if detectedLedges.count < 6 {
                let midX = rectX + rectW / 2
                let topProbeLeft = CGPoint(x: rectX + rectW * 0.25, y: appTopY - 4)
                let topProbeMid  = CGPoint(x: midX, y: appTopY - 4)
                let topProbeRight = CGPoint(x: rectX + rectW * 0.75, y: appTopY - 4)
                let covered = higherRects.contains { r in
                    r.contains(topProbeMid) && (r.contains(topProbeLeft) || r.contains(topProbeRight))
                }
                if !covered,
                   let screen = screens.first(where: { midX >= $0.frame.minX && midX <= $0.frame.maxX }) ?? NSScreen.main {
                    let hasHeadroom = appTopY + catH + 8 <= screen.frame.maxY - 24
                    let aboveFloor = appTopY > screen.frame.minY + 70
                    let wideEnough = rectW >= max(240, catW * 2.2)
                    if hasHeadroom && aboveFloor && wideEnough {
                        let winID = UInt32((w[kCGWindowNumber as String] as? Int) ?? 0)
                        if winID != 0 {
                            detectedLedges.append(WindowLedge(id: winID, minX: rectX, maxX: rectX + rectW, topY: appTopY))
                        }
                    }
                }
            }
            higherRects.append(winRect)
        }

        if autoHideFullscreen {
            setFullscreenHidden(detectedFullscreen)
            if isBreakGuide {
                bowls?.setFullscreenHidden(detectedFullscreen)
                litterBox?.setFullscreenHidden(detectedFullscreen)
                scratchingPost?.setFullscreenHidden(detectedFullscreen)
                catHouse?.setFullscreenHidden(detectedFullscreen)
                needsMonitor?.setFullscreenHidden(detectedFullscreen)
            }
        } else if isFullscreenHidden {
            setFullscreenHidden(false)
            if isBreakGuide {
                bowls?.setFullscreenHidden(false)
                litterBox?.setFullscreenHidden(false)
                scratchingPost?.setFullscreenHidden(false)
                catHouse?.setFullscreenHidden(false)
                needsMonitor?.setFullscreenHidden(false)
            }
        }

        visibleLedges = detectedFullscreen ? [] : detectedLedges

        // Keep perched cat riding along if its window moved (even when another window gets focus),
        // or hop down if its window vanished/became covered.
        if let current = perchLedge {
            if !walkOnWindows || detectedFullscreen {
                hopDown()
            } else if let fresh = visibleLedges.first(where: { $0.id == current.id }) {
                perchLedge = fresh
                let b = bounds
                if b.hi >= b.lo { x = min(max(x, b.lo), b.hi) }
            } else {
                hopDown()
            }
        }
    }

    private func hopUp(to ledge: WindowLedge) {
        let currentY = currentSurfaceY
        perchLedge = ledge
        perchUntil = clock + Double.random(in: 16...34)
        let b = bounds
        let targetX = min(max(x, b.lo), b.hi)
        hopFromX = x
        hopToX = targetX
        hopFromY = currentY
        hopToY = ledge.topY
        hoppingSurface = true
        pendingSleep = false
        endSocial()
        setAction(.jump)
        jumpHeight = 70
        jumpDuration = 0.55
        facingLeft = targetX < x
    }

    private func hopDown() {
        guard let ledge = perchLedge else { return }
        let startY = ledge.topY
        perchLedge = nil
        perchCooldown = clock + Double.random(in: 14...28)
        hopFromX = x
        hopToX = x
        hopFromY = startY
        hopToY = Self.floor(at: x) + 2
        hoppingSurface = true
        setAction(.jump)
        jumpHeight = 55
        jumpDuration = 0.5
    }

    private static func screen(at x: CGFloat) -> NSScreen? {
        let screens = NSScreen.screens
        if let s = screens.first(where: { x >= $0.frame.minX && x <= $0.frame.maxX }) {
            return s
        }
        return screens.min(by: { abs($0.frame.midX - x) < abs($1.frame.midX - x) })
    }

    private func currentScreenBounds(at x: CGFloat) -> (lo: CGFloat, hi: CGFloat) {
        let half = window.frame.width / 2
        let frame = Self.screen(at: x)?.frame ?? Self.world
        return (min(frame.minX + half, frame.maxX - half),
                max(frame.minX + half, frame.maxX - half))
    }

    private var currentSurfaceY: CGFloat {
        if let ledge = perchLedge { return ledge.topY }
        return smoothedFloorY ?? (Self.floor(at: x) + 2)
    }

    private func triggerBreakReminder(mouse: CGPoint) {
        endSocial()
        endBallPlay()
        endBirdPlay()
        pendingSleep = false
        facingLeft = mouse.x < x
        breakNudgePlay = true
        setAction(.stretch)
        spawnParticle(.breakHint, label: "¿pausa?")
        spawnParticle(.heart)
    }

    // MARK: particles

    private func spawnParticle(_ kind: ParticleKind, label: String = "") {
        let size = window.frame.size
        let catH = baseSize.height * view.scale
        let headOffsetX: CGFloat = (facingLeft ? -1 : 1) * min(size.width * 0.16, 18 * view.scale)
        let startX = size.width / 2 + headOffsetX + CGFloat.random(in: -6...6)
        let startY: CGFloat
        let lifetime: TimeInterval
        let pSize: CGFloat
        let text: String

        switch kind {
        case .zzz:
            startY = catH * 0.62
            lifetime = 2.0
            pSize = max(10, 14 * view.scale)
            text = Bool.random() ? "z" : "Z"
        case .heart:
            startY = catH * 0.78
            lifetime = 1.5
            pSize = max(9, 13 * view.scale)
            text = ""
        case .breakHint:
            startY = catH * 0.92
            lifetime = 3.8
            pSize = max(10, 11 * view.scale)
            text = label.isEmpty ? "¿pausa?" : label
        case .needFood, .needWater, .needLitter:
            startY = catH * 0.92
            lifetime = 3.2
            pSize = max(10, 11 * view.scale)
            text = label
        case .crumb, .splash, .sand:
            startY = catH * 0.20 + CGFloat.random(in: -3...6)
            lifetime = 0.65
            pSize = max(3, 5 * view.scale)
            text = ""
        case .feather:
            startY = catH * 0.72 + CGFloat.random(in: -8...8)
            lifetime = 1.8
            pSize = max(4, 8 * view.scale)
            text = ""
        }

        let fxX: CGFloat
        if kind == .crumb || kind == .splash || kind == .sand {
            let frontX: CGFloat = (facingLeft ? -1 : 1) * min(size.width * 0.28, 34 * view.scale)
            fxX = size.width / 2 + frontX + CGFloat.random(in: -8...8)
        } else {
            fxX = startX
        }

        particles.append(Particle(
            kind: kind,
            x: fxX,
            y: startY,
            driftPhase: CGFloat.random(in: 0 ... .pi * 2),
            age: 0,
            lifetime: lifetime,
            size: pSize,
            label: text
        ))
        if particles.count > 10 { particles.removeFirst(particles.count - 10) }
    }

    private func updateParticles(_ dt: TimeInterval) {
        if action == .sleep {
            zzzCooldown -= dt
            if zzzCooldown <= 0 {
                zzzCooldown = Double.random(in: 1.2...1.8)
                spawnParticle(.zzz)
            }
        } else {
            zzzCooldown = 0.6
        }

        if petting {
            heartCooldown -= dt
            if heartCooldown <= 0 {
                heartCooldown = max(0.35, 0.75 - 0.35 * personality.affection)
                spawnParticle(.heart)
            }
        } else {
            heartCooldown = 0.25
        }

        guard !particles.isEmpty else { return }
        for i in particles.indices.reversed() {
            particles[i].age += dt
            if particles[i].age >= particles[i].lifetime {
                particles.remove(at: i)
                continue
            }
            let kind = particles[i].kind
            if kind == .feather {
                // A feather falls slowly, turning over as it goes.
                let u = CGFloat(particles[i].age / particles[i].lifetime)
                particles[i].y -= 34 * CGFloat(dt) * (1 - 0.5 * u)
                particles[i].x += sin(CGFloat(particles[i].age) * 4.0 + particles[i].driftPhase) * 22 * CGFloat(dt)
            } else if kind == .crumb || kind == .splash || kind == .sand {
                let u = CGFloat(particles[i].age / particles[i].lifetime)
                // Little parabolic hop up and down like flying kibble, droplets, or sand grains!
                let vy: CGFloat = (1 - 2 * u) * 58 * view.scale
                let vx: CGFloat = cos(particles[i].driftPhase) * 26 * view.scale
                particles[i].y += vy * CGFloat(dt)
                particles[i].x += vx * CGFloat(dt)
            } else {
                let isPill = kind != .heart && kind != .zzz
                let rise: CGFloat = isPill ? 11 : 22
                particles[i].y += rise * CGFloat(dt)
                if !isPill {
                    particles[i].x += sin(CGFloat(particles[i].age) * 3.5 + particles[i].driftPhase) * 14 * CGFloat(dt)
                }
            }
        }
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
        let matching = screens.filter { x >= $0.frame.minX && x <= $0.frame.maxX }
        if let lowest = matching.min(by: { $0.frame.minY < $1.frame.minY }) {
            return lowest.frame.minY
        }
        return screens.min(by: { abs($0.frame.midX - x) < abs($1.frame.midX - x) })?.frame.minY ?? 0
    }

    // MARK: frame

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let rawDt = now - lastTickTime
        lastTickTime = now
        guard rawDt >= 0.001 else { return }
        let dt = min(rawDt, 0.1)

        clock += dt
        desktopCheckIn -= dt
        if desktopCheckIn <= 0 {
            desktopCheckIn = 0.4
            pollDesktopState()
        }
        if isFullscreenHidden { return }

        let mouse = NSEvent.mouseLocation
        let moved = hypot(mouse.x - lastMouse.x, mouse.y - lastMouse.y)
        lastMouse = mouse
        mouseStillFor = moved > 1.5 ? 0 : mouseStillFor + dt
        cooldown = max(0, cooldown - dt)
        glanceCooldown = max(0, glanceCooldown - dt)
        crossCooldown = max(0, crossCooldown - dt)

        // Pomodoro / gentle break nudge after continuous active work.
        if isBreakGuide && breakMinutes > 0 {
            if mouseStillFor < 45 {
                activeWorkFor += dt
                if activeWorkFor >= Double(breakMinutes * 60) {
                    activeWorkFor = 0
                    triggerBreakReminder(mouse: mouse)
                }
            } else if mouseStillFor >= 180 {
                activeWorkFor = 0
            }
        }

        // Handle startup emergence from the cozy cat house.
        if introActive {
            if introDelay > 0 {
                introDelay -= dt
                window.alphaValue = 0
                return
            }
            introWalkTime += dt
            let fadeIn = min(1, CGFloat(introWalkTime / 0.35))
            window.alphaValue = fadeIn
            direction = introDir
            facingLeft = introDir < 0
            setAction(.walk)
            advanceClip(dt)
            move(dt, mouse: mouse)
            updateParticles(dt)
            placeWindow()
            if introWalkTime >= introWalkDuration {
                introActive = false
                window.alphaValue = 1
                spawnParticle(.heart)
                setAction(.stretch)
                decisionIn = 2.5
            }
            return
        }

        // Evolve internal needs (dynamic pace) for Utility AI.
        updateNeeds(dt)
        updateNeedBubbles(dt)

        // A darting cursor nearby occasionally catches an awake, bored cat's eye.
        if moved / dt > 450 { dartUntil = clock + 1.2 }

        stroke(mouse, dt)
        advanceClip(dt)
        move(dt, mouse: mouse)
        if goal != .none { goalStep(dt, mouse: mouse) }

        // Only react to the cursor occasionally when awake, nearby, energetic, and bored.
        // Never wake a sleeping cat just for moving the mouse, don't break a bite mid-mount,
        // and don't pull the cat off the ball or the bird it is after.
        if cooldown == 0, goal == .none, social != .bite, !pendingSleep, !petting, !hoppingSurface,
           action != .sleep, ballPlay == .none, birdPlay == .none, clock < dartUntil {
            let distToCursor = abs(mouse.x - x)
            if distToCursor < 420 && abs(aim(at: mouse).x - x) > 95 && energy > 30 && boredom > 20 {
                switch action {
                case .idle, .walk, .run, .trot, .sit, .play, .stalk, .zoom:
                    cooldown = Double.random(in: 10...18)
                    let chance = (0.08 + 0.24 * personality.curiosity * (boredom / 100.0)) * moodPlayBias
                    if Double.random(in: 0...1) < chance {
                        if isPerched {
                            hopDown()
                        } else {
                            setAction(.chase)
                        }
                    }
                default:
                    break
                }
            }
        }
        decide(dt, mouse: mouse)
        socialStep(dt)
        ballStep(dt)
        birdStep(dt)
        stepMonitorCross(dt)
        updateParticles(dt)
        placeWindow()
    }

    /// Time-of-day circadian bias: cats are naturally crepuscular (active mornings & evenings,
    /// sleepier around midday and late at night).
    private var circadianEnergyBias: Double {
        let hour = Calendar.current.component(.hour, from: Date())
        if (7...10).contains(hour) || (17...22).contains(hour) { return 0.20 }
        if (13...16).contains(hour) || hour >= 23 || hour < 6 { return -0.25 }
        return 0.0
    }

    private func updateNeeds(_ dt: TimeInterval) {
        switch action {
        case .sleep:
            energy = min(100, energy + 0.65 * dt)
            hunger = min(100, hunger + 0.015 * dt)
            thirst = min(100, thirst + 0.018 * dt)
            boredom = max(0, boredom - 0.30 * dt)
        case .lounge:
            // Resting awake (cat loaf): gently recovers a little energy without sleeping.
            energy = min(100, energy + 0.16 * dt)
            hunger = min(100, hunger + 0.028 * dt)
            thirst = min(100, thirst + 0.034 * dt)
            boredom = min(100, boredom + (petting ? -2.5 : 0.22) * dt)
        case .run, .chase, .zoom, .jump, .roll, .pounce:
            energy = max(0, energy - 1.10 * dt)
            hunger = min(100, hunger + 0.068 * dt)
            thirst = min(100, thirst + 0.082 * dt)
            boredom = max(0, boredom - 3.0 * dt)
        case .walk, .trot, .stalk:
            energy = max(0, energy - 0.45 * dt)
            hunger = min(100, hunger + 0.050 * dt)
            thirst = min(100, thirst + 0.060 * dt)
            boredom = min(100, boredom + 0.12 * dt)
        case .play:
            energy = max(0, energy - 0.65 * dt)
            hunger = min(100, hunger + 0.055 * dt)
            thirst = min(100, thirst + 0.065 * dt)
            boredom = max(0, boredom - 2.6 * dt)
        default:
            energy = max(0, energy - 0.08 * dt)
            hunger = min(100, hunger + 0.042 * dt)
            thirst = min(100, thirst + 0.050 * dt)
            boredom = min(100, boredom + (petting ? -2.5 : 0.55) * dt)
        }
        if petting || isPerched || social != .none || ballPlay != .none || birdPlay != .none {
            boredom = max(0, boredom - 2.2 * dt)
        }
        if petting {
            mood = min(100, mood + 1.6 * dt)
        } else if social != .none && mood < 92 {
            mood = min(92, mood + 0.18 * dt)
        } else {
            let dirtyLitter = (litterBox?.isVisible == true) && ((litterBox?.uses ?? 0) >= 3) && bladder >= 60
            let neglected = hunger >= 78 || thirst >= 78 || dirtyLitter || boredom >= 85
            if neglected {
                mood = max(25, mood - 0.035 * dt)
            } else if mood > 72 && action != .sleep {
                mood = max(72, mood - 0.008 * dt)
            }
        }
        bladder = min(100, bladder + (action == .sleep ? 0.012 : 0.028) * dt)
        needsSaveIn -= dt
        if needsSaveIn <= 0 {
            needsSaveIn = 30
            saveNeeds()
        }
    }

    /// Shows a discreet, periodic thought bubble above the cat when hungry, thirsty, or needing a clean litter box.
    private func updateNeedBubbles(_ dt: TimeInterval) {
        needBubbleCooldown = max(0, needBubbleCooldown - dt)
        guard needBubbleCooldown == 0 else { return }
        guard !isAway && !isFullscreenHidden && !introActive && !petting && action != .sleep else { return }
        guard goal == .none || goal == .begFood || goal == .begWater || goal == .begLitter else { return }
        // Avoid stacking two pills on top of each other.
        let hasPill = particles.contains { $0.kind != .heart && $0.kind != .zzz }
        guard !hasPill else { return }

        let dirtyLitter = (litterBox?.isVisible == true) && ((litterBox?.uses ?? 0) >= 3)
        let foodEmpty = (bowls?.isVisible == true) && ((bowls?.foodLevel ?? 1) <= 0.04)
        let waterEmpty = (bowls?.isVisible == true) && ((bowls?.waterLevel ?? 1) <= 0.04)

        var chosen: (ParticleKind, String, Double)?
        func consider(_ kind: ParticleKind, _ label: String, _ score: Double) {
            if chosen == nil || score > chosen!.2 {
                chosen = (kind, label, score)
            }
        }
        if dirtyLitter && bladder >= 48 {
            consider(.needLitter, "¿limpias?", bladder + 18)
        }
        if hunger >= 60 {
            consider(.needFood, foodEmpty ? "¡comida!" : "hambre", hunger + (foodEmpty ? 12 : 0))
        }
        if thirst >= 60 {
            consider(.needWater, waterEmpty ? "¡agua!" : "sed", thirst + (waterEmpty ? 12 : 0))
        }
        if !dirtyLitter && (litterBox?.isVisible == true) && bladder >= 68 {
            consider(.needLitter, "arenero", bladder)
        }

        if let pick = chosen {
            spawnParticle(pick.0, label: pick.1)
            needBubbleCooldown = Double.random(in: 14...22)
        } else {
            needBubbleCooldown = 4.0
        }
    }

    private func goalStep(_ dt: TimeInterval, mouse: CGPoint) {
        if hoppingSurface { return }

        switch goal {
        case .goEat, .eating, .begFood, .goDrink, .drinking, .begWater:
            guard let station = bowls, station.isVisible else {
                goal = .none
                return
            }
            switch goal {
            case .goEat:
                let bowlSpan = currentScreenBounds(at: station.foodRect.midX)
                let targetX = min(max(station.foodEatX, bowlSpan.lo), bowlSpan.hi)
                let dx = targetX - x
                if abs(dx) > 18 {
                    direction = dx < 0 ? -1 : 1
                    facingLeft = direction < 0
                    let fast = abs(dx) > 260 && energy > 35
                    setAction(fast ? .trot : .walk)
                    step(direction * (fast ? trotSpeed : walkSpeed) * speedScale * CGFloat(dt))
                } else if station.foodLevel > 0.04 {
                    facingLeft = false
                    goal = .eating
                    goalUntil = clock + 4.5
                    goalFxIn = 0.15
                    setAction(.eat)
                    spawnParticle(.breakHint, label: "ñam")
                } else {
                    facingLeft = mouse.x < x
                    goal = .begFood
                    goalUntil = clock + 5.0
                    setAction(.play)
                    spawnParticle(.needFood, label: "¡comida!")
                }

            case .eating:
                facingLeft = false
                goalFxIn -= dt
                if goalFxIn <= 0 {
                    goalFxIn = 0.28
                    spawnParticle(.crumb)
                }
                if clock >= goalUntil {
                    if station.consumeFood(0.25) {
                        hunger = max(0, hunger - 75)
                        bladder = min(100, bladder + 30)
                        energy = min(100, energy + 8)
                        mood = min(100, mood + 10)
                        spawnParticle(.heart)
                        saveNeeds()
                    }
                    goal = .none
                    setAction(.stretch)
                    decisionIn = 3.0
                }

            case .begFood:
                if station.foodLevel > 0.04 {
                    goal = .goEat
                } else if clock >= goalUntil {
                    mood = max(25, mood - 3)
                    begCooldown = clock + 50
                    goal = .none
                    setAction(.sit)
                    decisionIn = 4.0
                }

            case .goDrink:
                let bowlSpan = currentScreenBounds(at: station.waterRect.midX)
                let targetX = min(max(station.waterDrinkX, bowlSpan.lo), bowlSpan.hi)
                let dx = targetX - x
                if abs(dx) > 18 {
                    direction = dx < 0 ? -1 : 1
                    facingLeft = direction < 0
                    let fast = abs(dx) > 260 && energy > 35
                    setAction(fast ? .trot : .walk)
                    step(direction * (fast ? trotSpeed : walkSpeed) * speedScale * CGFloat(dt))
                } else if station.waterLevel > 0.04 {
                    facingLeft = false
                    goal = .drinking
                    goalUntil = clock + 3.8
                    goalFxIn = 0.15
                    setAction(.drink)
                    spawnParticle(.breakHint, label: "glup")
                } else {
                    facingLeft = mouse.x < x
                    goal = .begWater
                    goalUntil = clock + 5.0
                    setAction(.play)
                    spawnParticle(.needWater, label: "¡agua!")
                }

            case .drinking:
                facingLeft = false
                goalFxIn -= dt
                if goalFxIn <= 0 {
                    goalFxIn = 0.26
                    spawnParticle(.splash)
                }
                if clock >= goalUntil {
                    if station.consumeWater(0.20) {
                        thirst = max(0, thirst - 80)
                        bladder = min(100, bladder + 36)
                        mood = min(100, mood + 6)
                        spawnParticle(.heart)
                        saveNeeds()
                    }
                    goal = .none
                    setAction(.idle)
                    decisionIn = 2.5
                }

            case .begWater:
                if station.waterLevel > 0.04 {
                    goal = .goDrink
                } else if clock >= goalUntil {
                    mood = max(25, mood - 3)
                    begCooldown = clock + 50
                    goal = .none
                    setAction(.sit)
                    decisionIn = 4.0
                }
            default:
                break
            }

        case .goLitter, .usingLitter, .begLitter:
            guard let box = litterBox, box.isVisible else {
                goal = .none
                return
            }
            switch goal {
            case .goLitter:
                let boxSpan = currentScreenBounds(at: box.boxRect.midX)
                let targetX = min(max(box.useX, boxSpan.lo), boxSpan.hi)
                let dx = targetX - x
                if abs(dx) > 18 {
                    direction = dx < 0 ? -1 : 1
                    facingLeft = direction < 0
                    let fast = abs(dx) > 260 && energy > 35
                    setAction(fast ? .trot : .walk)
                    step(direction * (fast ? trotSpeed : walkSpeed) * speedScale * CGFloat(dt))
                } else if box.uses < 3 {
                    facingLeft = false
                    goal = .usingLitter
                    goalUntil = clock + 4.8
                    litterStage = 0
                    goalFxIn = 0.12
                    setAction(.dig)
                    spawnParticle(.breakHint, label: "rasca...")
                } else {
                    facingLeft = mouse.x < x
                    goal = .begLitter
                    goalUntil = clock + 5.0
                    setAction(.sit)
                    spawnParticle(.needLitter, label: "¿limpias?")
                }

            case .usingLitter:
                facingLeft = false
                let remaining = goalUntil - clock
                // 3 realistic feline stages: dig (0..1.5s) -> squat (1.5..3.2s) -> cover/bury (3.2..4.8s)
                if remaining > 3.3 {
                    setAction(.dig)
                    goalFxIn -= dt
                    if goalFxIn <= 0 {
                        goalFxIn = 0.18
                        spawnParticle(.sand)
                    }
                } else if remaining > 1.6 {
                    if litterStage < 1 {
                        litterStage = 1
                        setAction(.lounge)
                    }
                } else {
                    if litterStage < 2 {
                        litterStage = 2
                        setAction(.dig)
                        spawnParticle(.breakHint, label: "tapando...")
                    }
                    goalFxIn -= dt
                    if goalFxIn <= 0 {
                        goalFxIn = 0.16
                        spawnParticle(.sand)
                    }
                }
                if clock >= goalUntil {
                    if box.recordUse() {
                        bladder = 0
                        mood = min(100, mood + 6)
                        spawnParticle(.heart)
                        saveNeeds()
                    }
                    goal = .none
                    setAction(.stretch)
                    decisionIn = 3.0
                }

            case .begLitter:
                if box.uses < 3 {
                    goal = .goLitter
                } else if clock >= goalUntil {
                    mood = max(25, mood - 3)
                    litterBegCooldown = clock + 45
                    goal = .none
                    setAction(.idle)
                    decisionIn = 4.0
                }
            default:
                break
            }

        case .goScratch, .scratching:
            guard let post = scratchingPost, post.isVisible else {
                goal = .none
                return
            }
            switch goal {
            case .goScratch:
                let postSpan = currentScreenBounds(at: post.postRect.midX)
                let targetX = min(max(post.scratchX, postSpan.lo), postSpan.hi)
                let dx = targetX - x
                if abs(dx) > 18 {
                    direction = dx < 0 ? -1 : 1
                    facingLeft = direction < 0
                    let fast = abs(dx) > 260 && energy > 35
                    setAction(fast ? .trot : .walk)
                    step(direction * (fast ? trotSpeed : walkSpeed) * speedScale * CGFloat(dt))
                } else {
                    facingLeft = false
                    goal = .scratching
                    goalUntil = clock + 4.5
                    scratchPulseIn = 0
                    setAction(.play)
                    post.jiggle(withSpark: true)
                    spawnParticle(.breakHint, label: "¡shhhk!")
                }

            case .scratching:
                facingLeft = false
                scratchPulseIn -= dt
                if scratchPulseIn <= 0 {
                    scratchPulseIn = 0.65
                    post.jiggle(withSpark: true)
                }
                if clock >= goalUntil {
                    boredom = max(0, boredom - 55)
                    mood = min(100, mood + 8)
                    scratchCooldown = clock + 45
                    spawnParticle(.heart)
                    saveNeeds()
                    goal = .none
                    setAction(.stretch)
                    decisionIn = 3.0
                }
            default:
                break
            }

        case .goSleepInHouse, .sleepingInHouse:
            guard let house = catHouse, house.isVisible else {
                if inHouse { exitHouse(withWakeCheck: false) }
                else { goal = .none }
                return
            }
            if goal == .goSleepInHouse {
                let hSpan = currentScreenBounds(at: house.houseRect.midX)
                let targetX = min(max(house.doorwayX, hSpan.lo), hSpan.hi)
                let dx = targetX - x
                if abs(dx) > 18 {
                    direction = dx < 0 ? -1 : 1
                    facingLeft = direction < 0
                    let fast = abs(dx) > 260 && energy > 20
                    setAction(fast ? .trot : .walk)
                    step(direction * (fast ? trotSpeed : walkSpeed) * speedScale * CGFloat(dt))
                } else if !house.isOccupied {
                    inHouse = true
                    house.setOccupied(true)
                    goal = .sleepingInHouse
                    setAction(.sleep)
                    particles.removeAll()
                    view.particles = []
                    catRect = .zero
                    window.alphaValue = 0
                } else {
                    // House got taken while walking over: curl up on the floor nearby instead.
                    goal = .none
                    sleepTargetX = pickSleepSpot()
                    pendingSleep = true
                    direction = sleepTargetX < x ? -1 : 1
                    setAction(.walk)
                }
            } else {
                // Cozy bonus rest while napping inside the cat house.
                energy = min(100, energy + 0.18 * dt)
                window.alphaValue = 0
                if energy >= wakeEnergyTarget {
                    exitHouse(withWakeCheck: true)
                }
            }

        case .none:
            break
        }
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
            goal = .none
            endSocial()                    // a stroke comes before the other cat
            endBallPlay()                  // ...and before the ball
            endBirdPlay()                  // ...and before the bird
            setAction(.sit)
        }
        if petting {
            pettedFor += dt
            if pettedFor > effectivePettingSleep, action == .sit { setAction(.sleep) }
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
            view.fade = fade
            if fade >= 1 {
                view.previous = nil
            }
        }
        view.current = currentImage
    }

    /// How long the frame on screen stays there.
    private func frameDuration(_ pos: Int) -> TimeInterval {
        if pos < clip.holds.count { return clip.holds[pos] }
        return 1.0 / clip.fps
    }

    private var currentImage: CGImage? {
        let col: Int
        if framePos < clip.intro.count {
            col = clip.intro[framePos]
        } else {
            let idx = min(framePos - clip.intro.count, clip.cols.count - 1)
            col = clip.cols[idx]
        }
        return frames["r\(clip.row)c\(col)"]
    }

    private func endOfClip() {
        switch action {
        // Jump ends in `move` once the arc lands, so longer jumps (leapfrog) aren't cut short mid-air.
        case .stretch:
            if breakNudgePlay {
                breakNudgePlay = false
                setAction(.play)
                decisionIn = 2.4
            } else if postWakeCheck {
                postWakeCheck = false
                if let post = scratchingPost, post.isVisible, clock >= scratchCooldown,
                   Double.random(in: 0...1) < 0.55 {
                    if isPerched { hopDown() }
                    goal = .goScratch
                    decisionIn = 1.0
                } else {
                    setAction(.idle)
                    decisionIn = 0.6
                }
            } else {
                setAction(.idle)
            }
        case .pounce:
            setAction(.idle)
        default: break
        }
    }

    // MARK: movement

    private func move(_ dt: TimeInterval, mouse: CGPoint) {
        jumpOffset = 0                   // set again by the actions that leave the ground
        let spd = speedScale
        switch action {
        case .walk:
            facingLeft = direction < 0
            let stepPhase = Double(framePos) + clipTime * clip.fps
            jumpOffset = abs(sin(stepPhase * .pi / 2.5)) * 2.5 * view.scale
            if goal == .none && social == .none && ballPlay == .none && birdPlay == .none {
                step(direction * walkSpeed * spd * CGFloat(dt))
            }
        case .trot:
            facingLeft = direction < 0
            let stepPhase = Double(framePos) + clipTime * clip.fps
            jumpOffset = abs(sin(stepPhase * .pi / 2.5)) * 4.0 * view.scale
            if goal == .none && social == .none && ballPlay == .none && birdPlay == .none {
                step(direction * trotSpeed * spd * CGFloat(dt))
            }
        case .stalk:
            if goal == .eating || goal == .drinking { break }
            // Creep along low, then spring.
            facingLeft = direction < 0
            step(direction * stalkSpeed * spd * CGFloat(dt))
            if clock >= stalkUntil { startPounce(speed: pounceSpeed * spd) }
        case .zoom:
            // Zoomies: sprint about, doubling back at random, bouncing along.
            zoomFlipIn -= dt
            if zoomFlipIn <= 0 {
                direction = -direction
                zoomFlipIn = Double.random(in: 0.35...1.1)
            }
            facingLeft = direction < 0
            jumpOffset = abs(sin(clock * 13)) * 16 * view.scale
            step(direction * runSpeed * 1.35 * spd * CGFloat(dt))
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
            if goal == .none && social == .none && ballPlay == .none && birdPlay == .none {
                step(direction * runSpeed * spd * CGFloat(dt))
            }
        case .chase:
            let target = aim(at: mouse)
            // The cursor can sit past the end of the cat's stretch of screen:
            // chase the closest point on it, so the cat never runs in circles or against a seam.
            let chaseBounds = (Self.screen(at: mouse.x) == Self.screen(at: x)) ? currentScreenBounds(at: x) : bounds
            let dx = min(max(target.x, chaseBounds.lo), chaseBounds.hi) - x
            if abs(dx) > 26 {
                direction = dx < 0 ? -1 : 1
                facingLeft = direction < 0
                step(direction * runSpeed * spd * CGFloat(dt))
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
            if hoppingSurface {
                x = hopFromX + (hopToX - hopFromX) * CGFloat(t)
            } else if jumpVX != 0 {
                step(jumpVX * CGFloat(dt))
            }
            if t >= 1 {
                hoppingSurface = false
                setAction(.idle)
            }
        default:
            break
        }

        // Occasional, unhurried glance only when the cursor actually moves right next to the cat
        // (both horizontally and vertically), with a cooldown so it never flips like a weathervane.
        if goal == .none && !petting && social == .none && glanceCooldown == 0
            && (action == .idle || action == .sit || action == .lounge) && mouseStillFor < 0.25 {
            let catCenterY = currentSurfaceY + baseSize.height * view.scale * 0.5
            let dx = mouse.x - x
            let dy = mouse.y - catCenterY
            let wantLeft = dx < 0
            if hypot(dx, dy) < 150 && abs(dx) > 36 && wantLeft != facingLeft {
                glanceCooldown = Double.random(in: 5.0...8.5)
                let glanceChance = min(0.85, (0.25 + 0.35 * personality.curiosity) * moodPlayBias)
                if Double.random(in: 0...1) < glanceChance {
                    facingLeft = wantLeft
                }
            }
        }
    }

    /// Spring forward, in the direction the cat is travelling.
    private func startPounce(speed: CGFloat) {
        setAction(.pounce)
        guard speed != 0 else { return }  // on the spot: keep facing where it was
        facingLeft = direction < 0
        lunge = direction * speed
    }

    private func stepMonitorCross(_ dt: TimeInterval) {
        let dur: TimeInterval = 0.16
        switch crossPhase {
        case .fadingOut:
            crossTime += dt
            window.alphaValue = max(0, CGFloat(1 - crossTime / dur))
            if crossTime >= dur {
                window.alphaValue = 0
                x = crossTargetX
                smoothedFloorY = Self.floor(at: x) + 2
                // The bird turns up where the cats are, so it follows them over.
                bird?.spawnScreen = Self.screen(at: x)
                // Move window onto the destination display while invisible so
                // macOS separate-Spaces clipping & Retina->1x backing switch happen invisibly.
                placeWindow(forceDisplay: true)
                crossPhase = .fadingIn
                crossTime = 0
            }
        case .fadingIn:
            crossTime += dt
            window.alphaValue = min(1, CGFloat(crossTime / dur))
            if crossTime >= dur {
                window.alphaValue = 1
                crossPhase = .none
                crossCooldown = 2.2
            }
        case .none:
            let targetFloor = Self.floor(at: x) + 2
            if let cur = smoothedFloorY {
                let diff = targetFloor - cur
                smoothedFloorY = abs(diff) < 0.5 ? targetFloor : cur + diff * CGFloat(min(1, dt * 14.0))
            } else {
                smoothedFloorY = targetFloor
            }
            if !introActive && !inHouse && window.alphaValue < 1 {
                window.alphaValue = 1
            }
        }
    }

    private func step(_ delta: CGFloat) {
        if crossPhase == .fadingOut { return }
        let b = bounds
        let span = b.hi - b.lo
        guard span > 1 else { return }
        let oldX = x
        x += delta

        if crossPhase == .fadingIn {
            let half = window.frame.width / 2
            let loS = min(crossScreenMinX + half, crossScreenMaxX - half)
            let hiS = max(crossScreenMinX + half, crossScreenMaxX - half)
            x = min(max(x, loS), hiS)
            return
        }

        if pendingSleep {
            // Trotting off to bed: stop at the corner of the current display (or window).
            if (direction >= 0 && x >= sleepTargetX) || (direction < 0 && x <= sleepTargetX) {
                x = min(max(sleepTargetX, b.lo), b.hi)
                startSleeping()
                return
            }
            if x < b.lo {
                x = b.lo
                startSleeping()
            } else if x > b.hi {
                x = b.hi
                startSleeping()
            }
            return
        }

        // Clean edge-to-edge transition across internal seams between monitors:
        // fade out cleanly at the inner edge of the current screen, hop invisibly onto
        // the adjacent screen at its exact floor height & scale, and fade back in.
        if !isPerched && !hoppingSurface && action != .jump && action != .roll,
           let cur = Self.screen(at: oldX) {
            let half = window.frame.width / 2
            let screens = NSScreen.screens
            let goingRightSeam = delta > 0 && x > cur.frame.maxX - half
            let goingLeftSeam = delta < 0 && x < cur.frame.minX + half
            if goingRightSeam || goingLeftSeam {
                let next = goingRightSeam
                    ? screens.first(where: { $0 != cur && abs($0.frame.minX - cur.frame.maxX) <= 6 })
                    : screens.first(where: { $0 != cur && abs($0.frame.maxX - cur.frame.minX) <= 6 })
                if let next {
                    // Never cross away from a goal or chase target that is already on the current monitor.
                    var targetOnCurrentScreen = false
                    if (goal == .goEat || goal == .goDrink), let station = bowls {
                        let gx = goal == .goEat ? station.foodRect.midX : station.waterRect.midX
                        if Self.screen(at: gx) == cur { targetOnCurrentScreen = true }
                    } else if goal == .goLitter, let box = litterBox {
                        if Self.screen(at: box.boxRect.midX) == cur { targetOnCurrentScreen = true }
                    } else if goal == .goScratch, let post = scratchingPost {
                        if Self.screen(at: post.postRect.midX) == cur { targetOnCurrentScreen = true }
                    } else if goal == .goSleepInHouse, let house = catHouse {
                        if Self.screen(at: house.houseRect.midX) == cur { targetOnCurrentScreen = true }
                    } else if action == .chase {
                        if Self.screen(at: lastMouse.x) == cur { targetOnCurrentScreen = true }
                    } else if ballPlay == .chase, let b = ball {
                        // Don't walk off to another display while the ball is right here.
                        if Self.screen(at: b.pos.x) == cur { targetOnCurrentScreen = true }
                    } else if birdPlay == .hunt, let b = bird {
                        // Nor while the bird is.
                        if Self.screen(at: b.pos.x) == cur { targetOnCurrentScreen = true }
                    }

                    let edgeX = goingRightSeam ? (cur.frame.maxX - half) : (cur.frame.minX + half)
                    if targetOnCurrentScreen {
                        x = edgeX
                        return
                    }
                    if crossCooldown > 0 {
                        // Hold inside current monitor during cooldown so it never ping-pongs across the seam.
                        x = edgeX
                        if goal == .none && social == .none && action != .chase {
                            direction = goingRightSeam ? -1 : 1
                        }
                        return
                    }
                    let nextLo = min(next.frame.minX + half, next.frame.maxX - half)
                    let nextHi = max(next.frame.minX + half, next.frame.maxX - half)
                    x = edgeX
                    crossPhase = .fadingOut
                    crossTime = 0
                    crossTargetX = goingRightSeam
                        ? min(nextHi, nextLo + 14)
                        : max(nextLo, nextHi - 14)
                    crossScreenMinX = next.frame.minX
                    crossScreenMaxX = next.frame.maxX
                    return
                }
            }
        }

        // Solid outer walls: turn around at the edges of the desktop (or window)
        // instead of teleporting from the far right monitor to the far left one.
        if x > b.hi {
            x = b.hi
            direction = -1
            lunge = 0
            jumpVX = 0
        } else if x < b.lo {
            x = b.lo
            direction = 1
            lunge = 0
            jumpVX = 0
        }
    }

    /// The stretch the cat can walk on: either the active window's top edge
    /// when perched, or the whole desktop minus half a cat at each end.
    private var bounds: (lo: CGFloat, hi: CGFloat) {
        let half = window.frame.width / 2
        if let ledge = perchLedge {
            return (min(ledge.minX + half, ledge.maxX - half),
                    max(ledge.minX + half, ledge.maxX - half))
        }
        let world = Self.world
        return (min(world.minX + half, world.maxX - half),
                max(world.minX + half, world.maxX - half))
    }

    // MARK: decisions

    private func decide(_ dt: TimeInterval, mouse: CGPoint) {
        decisionIn -= dt
        guard decisionIn <= 0 else { return }
        let loWait = max(2.2, 3.8 - personality.energy * 1.1)
        let hiWait = max(5.0, 8.0 - personality.energy * 1.6)
        decisionIn = Double.random(in: loWait...hiWait)

        if social != .none || petting || hoppingSurface || goal != .none || crossPhase != .none
            || ballPlay != .none || birdPlay != .none { return }

        // Real autonomous naps: moving the mouse does NOT wake the cat!
        // It wakes naturally once rested (or if clicked / bowl refilled while hungry).
        if action == .sleep {
            if energy >= wakeEnergyTarget {
                pendingSleep = false
                postWakeCheck = true
                setAction(.stretch)
            }
            return
        }
        // Don't interrupt a chase, a one-shot animation, or trotting off to bed.
        if action == .chase || action == .pounce || action == .jump
            || action == .stretch || action == .roll || pendingSleep { return }

        // Finished hanging out on top of a window: hop back down to the floor.
        if isPerched && clock >= perchUntil {
            hopDown()
            return
        }

        // Utility AI: check real internal needs first!
        let circadian = circadianEnergyBias

        // 1. Litter Box, Hunger & Thirst -> walk to the litter box (left) or bowls (right) on its own.
        if let box = litterBox, box.isVisible {
            let canBegLitter = clock >= litterBegCooldown
            if bladder >= 68 && (box.uses < 3 || canBegLitter) {
                if isPerched { hopDown() }
                goal = .goLitter
                return
            }
        }
        if let station = bowls, station.isVisible {
            let canBeg = clock >= begCooldown
            let wantsFood = hunger >= 68 && (station.foodLevel > 0.04 || canBeg)
            let wantsWater = thirst >= 68 && (station.waterLevel > 0.04 || canBeg)
            if wantsFood || wantsWater {
                let pickFood = wantsFood && (!wantsWater || hunger >= thirst)
                if isPerched { hopDown() }
                goal = pickFood ? .goEat : .goDrink
                return
            }
        }

        // 2. Tiredness -> probabilistically head to the cozy cat house or pick a non-overlapping floor/window spot.
        let sleepTrigger = 26.0 + 18.0 * personality.laziness - circadian * 14.0
        if energy < sleepTrigger {
            wakeEnergyTarget = min(98, 86.0 + 10.0 * personality.laziness + Double.random(in: -4...6))
            if let house = catHouse, house.isVisible, !house.isOccupied, partner?.goal != .goSleepInHouse {
                let houseChance = 0.45 + 0.25 * personality.laziness
                if Double.random(in: 0...1) < houseChance {
                    if isPerched { hopDown() }
                    goal = .goSleepInHouse
                    return
                }
            }
            if isPerched {
                startSleeping()
            } else {
                sleepTargetX = pickSleepSpot()
                pendingSleep = true
                direction = sleepTargetX < x ? -1 : 1
                let far = abs(sleepTargetX - x) > 320 && energy > 15
                setAction(far ? .trot : .walk)
            }
            return
        }

        // 2.5. Bored cat heads over to the scratching post on its own!
        if let post = scratchingPost, post.isVisible,
           boredom >= 58 && energy > 32 && clock >= scratchCooldown {
            if isPerched { hopDown() }
            goal = .goScratch
            return
        }

        // 3. Curious cats hop onto visible windows or leap directly from one window to another!
        if walkOnWindows && energy > 38 {
            if let current = perchLedge {
                // Already perched: look for another visible window on the same display within leap reach.
                let curScreen = Self.screen(at: x)
                let candidates = visibleLedges.filter { other in
                    guard other.id != current.id else { return false }
                    let mid = (other.minX + other.maxX) / 2
                    guard Self.screen(at: mid) == curScreen else { return false }
                    let clampedX = min(max(x, other.minX), other.maxX)
                    return abs(clampedX - x) <= 340 && abs(other.topY - current.topY) <= 260
                }
                let leapChance = 0.22 + 0.28 * personality.curiosity
                if let nextLedge = candidates.randomElement(), Double.random(in: 0...1) < leapChance {
                    hopUp(to: nextLedge)
                    return
                }
            } else if clock >= perchCooldown {
                let curScreen = Self.screen(at: x)
                let candidates = visibleLedges.filter { ledge in
                    let mid = (ledge.minX + ledge.maxX) / 2
                    return Self.screen(at: mid) == curScreen && x >= ledge.minX - 280 && x <= ledge.maxX + 280
                }
                let perchChance = 0.10 + 0.22 * personality.curiosity + 0.10 * (boredom / 100.0)
                if let ledge = candidates.randomElement(), Double.random(in: 0...1) < perchChance {
                    hopUp(to: ledge)
                    return
                }
            }
        }

        // 4. Two cats on screen: say hello, play, or curl up together.
        if let other = partner, cooldown == 0, clock >= socialCooldown, isFree {
            if other.action == .sleep, !other.isAway, !other.isPerched, energy < 65,
               Double.random(in: 0...1) < 0.25 + 0.30 * personality.affection {
                join(.cuddle, chaser: true, for: Double.random(in: 20...40))
                return
            }
            let effectiveSocial = min(0.92, (0.35 + 0.35 * ((personality.energy + personality.affection) / 2)) * max(0.45, moodPlayBias))
            if other.isFree && energy > 35 && Double.random(in: 0...1) < effectiveSocial {
                startSocial(with: other)
                return
            }
        }

        // 5. Autonomous utility-weighted free roam (driven by energy, boredom, mood, circadian rhythm & personality).
        let energyFactor = energy / 100.0
        let boreFactor = boredom / 100.0
        let activeBoost = max(0.3, energyFactor + circadian)
        let playMood = moodPlayBias
        let sulkBoost = mood < 45 ? (1.0 + (45.0 - mood) / 20.0 * 0.65) : 1.0
        let wIdle    = (0.22 + 0.24 * personality.laziness + 0.18 * (1 - energyFactor)) * sulkBoost
        let wWalk    = (0.18 + 0.14 * personality.energy) * activeBoost
        let wTrot    = (0.04 + 0.10 * personality.energy) * activeBoost * playMood
        let wRun     = (isPerched || energy < 55) ? 0.0 : (0.03 + 0.08 * personality.energy) * activeBoost * playMood
        let wSit     = (0.12 + 0.16 * personality.laziness + 0.12 * (1 - energyFactor)) * sulkBoost
        let wLounge  = (0.12 + 0.22 * personality.laziness + 0.18 * (1 - energyFactor)) * sulkBoost
        let wPlay    = (0.04 + 0.10 * personality.energy + 0.12 * boreFactor) * energyFactor * playMood
        let wStretch = 0.06 + 0.05 * personality.laziness
        let wZoom    = (isPerched || energy < 55) ? 0.0 : (0.01 + 0.09 * personality.energy * boreFactor) * playMood
        let wStalk   = (0.02 + 0.08 * personality.curiosity * boreFactor) * energyFactor * max(0.6, playMood)
        let total = wIdle + wWalk + wTrot + wRun + wSit + wLounge + wPlay + wStretch + wZoom + wStalk
        var r = Double.random(in: 0..<total)

        if r < wIdle {
            if Double.random(in: 0...1) < 0.25 { facingLeft.toggle(); glanceCooldown = Double.random(in: 3.5...6.0) }
            setAction(.idle); return
        }; r -= wIdle
        if r < wWalk { setAction(.walk); direction = Bool.random() ? 1 : -1; return }; r -= wWalk
        if r < wTrot { setAction(.trot); direction = Bool.random() ? 1 : -1; return }; r -= wTrot
        if r < wRun {
            setAction(.run)
            direction = Bool.random() ? 1 : -1
            decisionIn = Double.random(in: 1.8...3.4)
            return
        }; r -= wRun
        if r < wSit {
            if Double.random(in: 0...1) < 0.25 { facingLeft.toggle(); glanceCooldown = Double.random(in: 3.5...6.0) }
            setAction(.sit); return
        }; r -= wSit
        if r < wLounge {
            if Double.random(in: 0...1) < 0.25 { facingLeft.toggle(); glanceCooldown = Double.random(in: 3.5...6.0) }
            setAction(.lounge)
            decisionIn = Double.random(in: 6.5...14.0)
            return
        }; r -= wLounge
        if r < wPlay {
            if mood >= 82 && Double.random(in: 0...1) < 0.35 { spawnParticle(.heart) }
            setAction(.play); return
        }; r -= wPlay
        if r < wStretch { setAction(.stretch); return }; r -= wStretch
        if r < wZoom {
            if mood >= 82 && Double.random(in: 0...1) < 0.35 { spawnParticle(.heart) }
            zoomFlipIn = Double.random(in: 0.4...1.0); setAction(.zoom); return
        }
        // Stalk: only aim at cursor if nearby, otherwise stalk an imaginary bug.
        direction = abs(mouse.x - x) < 360 ? (mouse.x < x ? -1 : 1) : (Bool.random() ? 1 : -1)
        stalkUntil = clock + Double.random(in: 1.5...3)
        setAction(.stalk)
    }

    /// Picks a sleep spot on the current screen that doesn't overlap the other cat if it's already sleeping there.
    private func pickSleepSpot() -> CGFloat {
        let span = currentScreenBounds(at: x)
        var target = span.hi - 16
        if let other = partner, !other.isAway, !other.isPerched, !other.inHouse,
           (other.action == .sleep || other.pendingSleep) {
            let otherX = other.pendingSleep ? other.sleepTargetX : other.x
            let minGap = max(135 * view.scale, window.frame.width * 0.75)
            if abs(target - otherX) < minGap {
                if otherX - minGap >= span.lo {
                    target = otherX - minGap
                } else if otherX + minGap <= span.hi {
                    target = otherX + minGap
                }
            }
        }
        return min(max(target, span.lo), span.hi)
    }

    private func startSleeping() {
        pendingSleep = false
        wakeEnergyTarget = min(98, 86.0 + 10.0 * personality.laziness + Double.random(in: -4...6))
        setAction(.sleep)
    }

    private func react(to point: CGPoint) {
        // Clicking directly on a sleeping cat wakes it gently with a stretch.
        if action == .sleep {
            pendingSleep = false
            goal = .none
            cooldown = 2.0
            facingLeft = point.x < x
            setAction(.stretch)
            return
        }
        // Cat attitude: modulated by affection and current mood.
        guard Double.random(in: 0...1) < effectiveAttentionChance else {
            // A grumpy cat deliberately turns away when ignoring your click!
            facingLeft = mood < 45 ? (point.x >= x) : (point.x < x)
            return
        }
        endSocial()                       // the user always comes first
        endBallPlay()
        endBirdPlay()
        goal = .none
        pendingSleep = false
        cooldown = 2.0
        mood = min(100, mood + 3)
        if mood >= 80 { spawnParticle(.heart) }
        facingLeft = point.x < x
        switch Int.random(in: 0..<5) {
        case 0: setAction(.jump)
        case 1: startPounce(speed: 0)
        case 2: setAction(.play)
        case 3: direction = point.x < x ? -1 : 1; setAction(.roll)
        default: zoomFlipIn = Double.random(in: 0.4...1.0); setAction(.zoom)
        }
    }

    // MARK: the ball

    /// The ball went flying: go and get it. A ball the user threw always
    /// gets picked up again, even if the cat had lost interest in it.
    func notifyBallThrown(byCat: Bool) {
        guard !isAway, !isFullscreenHidden, !inHouse, !petting, !pendingSleep else { return }
        guard action != .sleep, ballPlay == .none else { return }
        if byCat, clock < ballChaseAt { return }
        goal = .none
        endSocial()
        endBirdPlay()
        ballPlay = .chase
        ballT = 0
        ballCatches = 0
    }

    /// The user took the ball out of the cat's mouth.
    func letBallGo() {
        ballPlay = .none
        ballChaseAt = clock + 1.0
        if action == .dive { setAction(.idle) }
        decisionIn = 1.5
    }

    /// The cat has lost interest in the ball.
    private func endBallPlay() {
        guard ballPlay != .none else { return }
        ballPlay = .none
        ballChaseAt = clock + 1.2
        if ball?.holder === self {
            ball?.releaseBall(velocity: CGPoint(x: (facingLeft ? -1 : 1) * 90, y: 130))
        }
        if action == .dive { setAction(.idle) }
        decisionIn = 1.5
    }

    /// How far in front of the cat's centre its face is, and how high off the
    /// floor the nose is, in points at full size. Measured from the nose in the
    /// contact frame of the paw row (row 6) of each sheet.
    private var ballFaceOffset: CGPoint {
        sheet == .cocoa ? CGPoint(x: 55, y: 40) : CGPoint(x: 63, y: 45)
    }

    /// Where the nose sits in a sitting frame (row 3, column 4), as a fraction
    /// of the frame, so the ball keeps up with the head while the cat sits.
    private var ballMouthFraction: CGPoint {
        sheet == .cocoa ? CGPoint(x: 0.586, y: 0.67) : CGPoint(x: 0.56, y: 0.70)
    }

    /// The size of the frame on screen right now, unscaled.
    private var currentFrameSize: CGSize {
        guard let img = currentImage else { return baseSize }
        return CGSize(width: CGFloat(img.width), height: CGFloat(img.height))
    }

    /// Where the cat's face is, in world coordinates.
    private func facePoint() -> CGPoint {
        let s = view.scale
        let dx = ballFaceOffset.x * s + ballForward
        return CGPoint(x: x + (facingLeft ? -dx : dx),
                       y: currentSurfaceY + jumpOffset + ballFaceOffset.y * s)
    }

    /// Where the ball sits in the cat's mouth, in world coordinates.
    private func mouthPoint() -> CGPoint {
        let s = view.scale
        let size = currentFrameSize
        let f = ballMouthFraction
        let dx = size.width * (f.x - 0.5) * s + ballForward
        let dy = size.height * f.y * s
        return CGPoint(x: x + (facingLeft ? -dx : dx),
                       y: currentSurfaceY + jumpOffset + dy)
    }

    /// A bigger ball sits further forward, so its near edge stays against the
    /// cat's nose instead of covering its face.
    private var ballForward: CGFloat {
        max(0, (ball?.radius ?? 14 * view.scale) - 14 * view.scale)
    }

    /// Runs every frame while the cat is playing with the ball.
    private func ballStep(_ dt: TimeInterval) {
        guard ballPlay != .none, let ball else { return }
        ballT += dt
        switch ballPlay {
        case .none: break
        case .chase:
            if ballT > 14 { endBallPlay(); break }   // the ball got away
            chaseBall(ball, dt)
        case .dive:  diveBall(ball)
        case .carry: carryBall(ball)
        case .bat:   batBall(ball)
        }
    }

    /// Run after the ball, and wait for it to come down.
    private func chaseBall(_ ball: BallToy, _ dt: TimeInterval) {
        guard ball.isVisible else { endBallPlay(); return }
        if clock < ballChaseAt {
            // Still getting its breath back after batting the ball away.
            setAction(.sit)
            return
        }
        // The other cat has it: go over and watch.
        if let holder = ball.holder, holder !== self {
            let dx = ball.pos.x - x
            direction = dx < 0 ? -1 : 1
            facingLeft = direction < 0
            if abs(dx) > window.frame.width * 1.1 {
                setAction(.trot)
                step(direction * trotSpeed * speedScale * CGFloat(dt))
            } else {
                setAction(.sit)
            }
            return
        }

        let dx = ball.pos.x - x
        direction = dx < 0 ? -1 : 1
        facingLeft = direction < 0
        let dist = abs(dx)
        let low = ball.pos.y - CatPet.floor(at: ball.pos.x) < ballCatchHeight * view.scale

        // The cat dives for the ball when it is a lunge away, or when the ball
        // is already under its feet (a ball in the corner is out of reach).
        let half = window.frame.width / 2
        if (dist < ballCatchRange * view.scale || dist < half) && low {
            startBallDive(ball)
            return
        }
        if dist > 240 {
            setAction(.run)
            step(direction * runSpeed * speedScale * CGFloat(dt))
        } else if dist > 22 {
            setAction(.trot)
            step(direction * trotSpeed * speedScale * CGFloat(dt))
        } else {
            // Right underneath it: wait for it to come down.
            setAction(.sit)
        }
    }

    /// Dive for the ball and land on it.
    private func startBallDive(_ ball: BallToy) {
        ballCatches += 1
        guard ball.catchBall(by: self) else { return }
        ballPlay = .dive
        ballT = 0
        ballCatchFrom = ball.pos
        ballCatchFromX = x
        // Slide forward so that the cat's face lands exactly on the ball. The
        // cat never slides backwards: it dives onto a ball it is standing on.
        let target = ball.pos.x - (facePoint().x - x)
        ballCatchToX = direction > 0 ? max(target, x) : min(target, x)
        setAction(.dive)
    }

    /// The dive itself: the cat slides onto the ball and the ball drops
    /// into its face.
    private func diveBall(_ ball: BallToy) {
        let t = min(1, ballT / diveDuration)
        let e = CGFloat(smooth(t))
        let b = bounds
        x = min(max(ballCatchFromX + (ballCatchToX - ballCatchFromX) * e, b.lo), b.hi)
        let face = facePoint()
        let ce = CGFloat(smooth(min(1, ballT / diveContact)))
        ball.pos = CGPoint(x: ballCatchFrom.x + (face.x - ballCatchFrom.x) * ce,
                           y: ballCatchFrom.y + (face.y - ballCatchFrom.y) * ce)
        if t >= 1 {
            ballPlay = .carry
            ballT = 0
            ballCarryFrom = face
            setAction(.sit)
        }
    }

    /// The cat holds the ball in its mouth.
    private func carryBall(_ ball: BallToy) {
        let mouth = mouthPoint()
        if ballT < carryLift {
            // Picking the ball up off the floor and lifting it.
            let e = CGFloat(smooth(ballT / carryLift))
            ball.pos = CGPoint(x: ballCarryFrom.x + (mouth.x - ballCarryFrom.x) * e,
                               y: ballCarryFrom.y + (mouth.y - ballCarryFrom.y) * e)
        } else {
            ball.pos = mouth
        }
        if ballT >= carryHold {
            ballPlay = .bat
            ballT = 0
            setAction(.play)
        }
    }

    /// The cat knocks the ball away again.
    private func batBall(_ ball: BallToy) {
        ball.pos = mouthPoint()
        if ballT >= batTime {
            let s = view.scale
            ball.releaseBall(velocity: CGPoint(x: (facingLeft ? -1 : 1) * 330 * s, y: 290 * s))
            ballChaseAt = clock + 1.4
            decisionIn = 1.5
            // The cat goes after it again, unless it has had enough.
            if ballCatches >= 3 {
                ballPlay = .none
                ballChaseAt = clock + 45
            } else {
                ballPlay = .chase
                ballT = 0
            }
        }
    }

    // MARK: the bird

    /// Runs every frame, watching the bird (when there is one).
    private func birdStep(_ dt: TimeInterval) {
        guard let bird, bird.isOnScreen else {
            endBirdPlay()
            return
        }
        birdT += dt
        switch birdPlay {
        case .none:
            if clock >= birdCooldown, canSpotBird(bird) { startBirdHunt() }
        case .hunt:
            huntBird(bird, dt)
        case .leap:
            leapBird(bird, dt)
        case .caught:
            eatBird(bird)
        }
    }

    /// Whether the cat is in a state where it would look up at a bird.
    private func canSpotBird(_ bird: BirdToy) -> Bool {
        guard !isAway, !isFullscreenHidden, !inHouse, !petting, !pendingSleep,
              action != .sleep, action != .lounge, action != .jump, action != .pounce,
              social == .none, ballPlay == .none,
              !hoppingSurface, crossPhase == .none else { return false }
        // A cat on its way somewhere will chase the bird, but a cat that is
        // eating, drinking or asleep is not going to be pulled off.
        let onItsWay = goal == .goEat || goal == .goDrink || goal == .goLitter
            || goal == .goScratch || goal == .goSleepInHouse
        guard goal == .none || onItsWay else { return false }
        // A cat only notices a bird on its own display.
        guard Self.screen(at: x) == Self.screen(at: bird.pos.x) else { return false }
        // A bird is too interesting to ignore.
        return Double.random(in: 0...1) < 0.75 + 0.25 * personality.curiosity
    }

    /// The cat spots the bird and goes for it.
    private func startBirdHunt() {
        // The bird is worth more than the errand the cat was on.
        goal = .none
        birdPlay = .hunt
        birdT = 0
        birdHuntUntil = clock + birdHuntTime
    }

    /// The cat runs at the bird, and leaps for it when it is close enough.
    private func huntBird(_ bird: BirdToy, _ dt: TimeInterval) {
        // The other cat has it: go over and watch it eat instead.
        if let holder = bird.holder, holder !== self {
            let dx = holder.x - x
            direction = dx < 0 ? -1 : 1
            facingLeft = direction < 0
            if abs(dx) > window.frame.width * 1.1 {
                setAction(.trot)
                step(direction * trotSpeed * speedScale * CGFloat(dt))
            } else {
                setAction(.sit)
            }
            return
        }
        let dx = bird.pos.x - x
        direction = dx < 0 ? -1 : 1
        facingLeft = direction < 0
        let dist = abs(dx)
        // It has spotted it: leap for the bird if it is overhead and in reach.
        if birdT > 0.3, bird.pos.y - reachPoint().y > 10, dist < birdLeapRange {
            startBirdLeap(bird)
            return
        }
        // Run at it.
        if dist > 260 {
            setAction(.run)
            step(direction * runSpeed * speedScale * CGFloat(dt))
        } else if dist > 40 {
            setAction(.trot)
            step(direction * trotSpeed * speedScale * CGFloat(dt))
        } else if bird.pos.y < reachPoint().y - 10 {
            // The bird is down among the cat's feet: swat at it.
            setAction(.play)
        } else {
            setAction(.sit)
        }
        // A bird that comes too close shoots away, up and out of reach.
        let reach = reachPoint()
        if hypot(bird.pos.x - reach.x, bird.pos.y - reach.y) < birdStartleRange {
            bird.startle()
        }
        if clock >= birdHuntUntil { endBirdPlay() }
    }

    /// The cat leaps for the bird. It only reaches so far, so a bird that is
    /// too high is simply missed.
    private func startBirdLeap(_ bird: BirdToy) {
        let dx = bird.pos.x - x
        facingLeft = dx < 0
        // Leap as high as the bird, but no higher than the cat can manage.
        let wanted = bird.pos.y - currentSurfaceY - reachHeight
        let height = min(max(wanted, 70), birdMaxLeap)
        // Aim to arrive under the bird, where its paws will be.
        let under = bird.pos.x - (facingLeft ? -1 : 1) * reachForward
        let duration: TimeInterval = 0.55
        birdPlay = .leap
        birdT = 0
        setAction(.jump)
        jumpHeight = height
        jumpDuration = duration
        jumpVX = max(-700, min(700, (under - x) / (duration * 0.5)))
    }

    /// The cat is in the air, bending its leap towards the bird.
    private func leapBird(_ bird: BirdToy, _ dt: TimeInterval) {
        // Track the bird, sideways and up: the cat reaches for where it is
        // going, not where it was. The paws are what have to arrive, so the
        // steering is done on the reach, not on the cat.
        let reach = reachPoint()
        jumpVX = max(-700, min(700, jumpVX + (bird.pos.x - reach.x) * CGFloat(dt) * 5))
        let wanted = bird.pos.y - currentSurfaceY - reachHeight
        jumpHeight = min(max(jumpHeight + (wanted - jumpHeight) * CGFloat(min(1, dt * 4)), 40), birdMaxLeap)
        // Only one cat gets the bird.
        if bird.holder == nil, hypot(reach.x - bird.pos.x, reach.y - bird.pos.y) < birdCatchRadius {
            birdPlay = .caught
            birdT = 0
            bird.hold(by: self, at: reach)
            spawnParticle(.heart)
            return
        }
        if action != .jump {
            // Landed, and missed it: the bird gets away.
            bird.startle()
            endBirdPlay()
        }
    }

    /// The cat has the bird in its paws, and eats it. It is still in the air
    /// when it catches it, so it lands first.
    private func eatBird(_ bird: BirdToy) {
        bird.hold(by: self, at: reachPoint())
        if action != .jump { setAction(.eat) }
        if birdT > birdEatTime {
            bird.devour()
            mood = min(100, mood + 5)
            // A puff of feathers.
            for _ in 0..<4 { spawnParticle(.feather) }
            endBirdPlay()
        }
    }

    /// How far in front of the cat it reaches, and how high off the floor the
    /// reach is: the cat catches the bird with its head, not its feet.
    private var reachForward: CGFloat { baseSize.width * view.scale * 0.30 }
    private var reachHeight: CGFloat { baseSize.height * view.scale * 0.72 }

    /// Where the cat's front paws reach, in world coordinates.
    private func reachPoint() -> CGPoint {
        let dx = reachForward
        return CGPoint(x: x + (facingLeft ? -dx : dx),
                       y: currentSurfaceY + jumpOffset + reachHeight)
    }

    /// The cat has lost interest in the bird.
    private func endBirdPlay() {
        guard birdPlay != .none else { return }
        birdPlay = .none
        birdCooldown = clock + Double.random(in: 8...18)
        // The bird goes free if this cat was holding it.
        if bird?.holder === self { bird?.escape() }
        if action == .play || action == .eat { setAction(.idle) }
        decisionIn = 1.5
    }

    // MARK: cat-to-cat

    /// True while this cat can be socialised with: on screen, on the floor, awake,
    /// not already busy with the other cat, and not mid one-shot animation.
    var isFree: Bool {
        !isAway && !isFullscreenHidden && !introActive && !inHouse && !isPerched && !hoppingSurface && !pendingSleep && !petting
            && goal == .none && social == .none && ballPlay == .none && birdPlay == .none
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
        lastMirrorStep = -1
        isChaser = chaser
        pendingSleep = false
        switch kind {
        case .greet: setAction(.walk)
        case .play:  direction = Bool.random() ? 1 : -1; setAction(.run)
        case .parade: if chaser { direction = Bool.random() ? 1 : -1 }; setAction(.trot)
        case .bite:
            // The biter goes in for the kill. The cat being bitten sits and watches it coming.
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
            || action == .trot || action == .zoom || action == .stalk
            || action == .crouch || action == .mount || action == .bite
            || action == .pinned || action == .kicked {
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
            } else if clock >= socialUntil {
                endSocial()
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
                step(direction * runSpeed * speedScale * CGFloat(dt))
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
            // Curl up side-by-side for a nap without overlapping.
            if near > width * 0.95 {
                approach(dx, near, dt)
            } else if near < width * 0.72 {
                backOff(dx, dt)          // too close: take a step back so both cats stay visible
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
                step(direction * speed * speedScale * CGFloat(dt))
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
                let stepIdx = max(0, Int((lead.clock - lead.socialStart) / 1.4))
                let next = moves[stepIdx % moves.count]
                // Trigger each step once so one-shot moves don't repeat inside a single slot.
                if stepIdx != lastMirrorStep, action != .jump, action != .pounce, action != .stretch {
                    lastMirrorStep = stepIdx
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

    private var pinnedWidth: CGFloat {
        CGFloat(frames["r4c0"]?.width ?? Int(baseSize.width))
    }

    private var biteHeadWidth: CGFloat {
        CGFloat(frames["r6c4"]?.width ?? Int(baseSize.width))
    }

    private var rideHeight: CGFloat {
        biteRide * pinnedWidth * view.scale
    }

    private func mountSpot(on other: CatPet) -> CGFloat {
        let neck = (biteNeck - 0.5) * pinnedWidth * view.scale
        let head = (biteHead - 0.5) * biteHeadWidth * view.scale
        return other.x + (wrappedDx(to: other.x) < 0 ? head - neck : neck - head)
    }

    private func smooth(_ t: Double) -> Double {
        t * t * (3 - 2 * t)
    }

    /// The biter: up to the other cat, on top of it, and biting its neck.
    private func biteStep(_ dt: TimeInterval, _ other: CatPet) {
        let dx = wrappedDx(to: other.x)
        let near = abs(dx)
        let w = window.frame.width
        let mirrored = dx < 0

        switch biteStage {
        case .stalk:
            if clock >= socialUntil {
                endSocial()
            } else if near > w * 0.45 {
                direction = dx < 0 ? -1 : 1
                facingLeft = direction < 0
                setAction(.trot)
                step(direction * trotSpeed * speedScale * CGFloat(dt))
            } else {
                biteStage = .crouch
                biteStart = clock
                setAction(.crouch)
            }

        case .crouch:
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
            x = biteToX
            jumpOffset = rideHeight
            if framePos != biteFrame {
                biteFrame = framePos
                if framePos == 0 {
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
        step(direction * (speed > 0 ? speed : fast ? runSpeed : walkSpeed) * speedScale * CGFloat(dt))
    }

    /// Too close together: step back, still looking at the other cat.
    private func backOff(_ dx: CGFloat, _ dt: TimeInterval) {
        direction = dx < 0 ? 1 : -1
        facingLeft = dx < 0
        setAction(.walk)
        step(direction * walkSpeed * speedScale * CGFloat(dt))
    }

    private func face(_ dx: CGFloat) {
        if abs(dx) > 4 { facingLeft = dx < 0 }
    }

    /// Horizontal distance to the other cat across the desktop (no edge wrap).
    private func wrappedDx(to otherX: CGFloat) -> CGFloat {
        otherX - x
    }

    // MARK: transitions

    private func setAction(_ next: Action) {
        guard next != action else { return }
        // "Trotting off to bed" only means anything while trotting. Anything
        // else (a chase, a click, the other cat) cancels the trip, or the flag
        // would keep the cat from wrapping round the edge and from socialising.
        if next != .walk && next != .run { pendingSleep = false }
        if next != .jump { hoppingSurface = false }
        // Whatever the last leap or lunge left behind, the new action starts clean.
        rotation = 0
        lunge = 0
        jumpVX = 0
        jumpHeight = defaultJumpHeight
        jumpDuration = defaultJumpDuration
        if next == .jump || next == .roll { jumpT = 0 }
        if next == .idle || next == .sit { glanceCooldown = max(glanceCooldown, 2.5) }
        view.previous = currentImage
        action = next
        clip = next.clip(for: sheet)
        clipTime = 0
        framePos = 0
        fade = 0
        view.fade = 0
        view.current = currentImage
    }

    // MARK: placement

    private func placeWindow(forceDisplay: Bool = false) {
        if inHouse {
            catRect = .zero
            return
        }
        view.facingLeft = facingLeft
        view.rotation = rotation
        let size = window.frame.size
        let baseY: CGFloat
        if hoppingSurface && action == .jump {
            let t = CGFloat(min(1, max(0, jumpT / jumpDuration)))
            baseY = hopFromY + (hopToY - hopFromY) * t
        } else {
            baseY = currentSurfaceY
        }
        let feetY = baseY + jumpOffset
        // The frame is drawn bottom-aligned, so the window's bottom edge is the
        // cat's feet.
        let origin = NSPoint(x: x - size.width / 2, y: feetY)
        if forceDisplay || origin != lastOrigin {
            window.setFrameOrigin(origin)
            lastOrigin = origin
        }

        let hasParticles = !particles.isEmpty
        let current = currentImage
        let visualChanged = forceDisplay
            || hasParticles
            || hadParticles
            || current !== lastDrawnImage
            || view.previous !== lastDrawnPrevious
            || fade != lastDrawnFade
            || facingLeft != lastDrawnFacingLeft
            || rotation != lastDrawnRotation
            || view.scale != lastDrawnScale
        if visualChanged {
            view.current = current
            view.fade = fade
            view.particles = particles
            view.needsDisplay = true
            lastDrawnImage = current
            lastDrawnPrevious = view.previous
            lastDrawnFade = fade
            lastDrawnFacingLeft = facingLeft
            lastDrawnRotation = rotation
            lastDrawnScale = view.scale
            hadParticles = hasParticles
        }

        // Where the cat actually is, for click tests (excluding particle headroom).
        if let image = current {
            let w = CGFloat(image.width) * view.scale, h = CGFloat(image.height) * view.scale
            catRect = CGRect(x: origin.x + (size.width - w) / 2,
                             y: origin.y,
                             width: w, height: h)
        }
    }
}
