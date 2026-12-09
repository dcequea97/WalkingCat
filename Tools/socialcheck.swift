// Checks that the two cats actually seek each other out.
//   1. set both cats:  defaults write com.local.desktopcat catChoice -int 2
//   2. launch DesktopCat, then:  swift Tools/socialcheck.swift [seconds]
// Fails (exit 1) if, in the time given, the two cats never get close enough
// to be doing something together (greet / follow / play).
// Move the mouse now and then while it runs: a mouse left still for 16 s sends
// both cats off to bed, and sleeping cats don't socialise.
import Foundation
import CoreGraphics

let seconds = Double(CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "90") ?? 90
let owner = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "Desktop Cat"

/// The pet windows currently on screen.
func windows() -> [CGRect] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .optionIncludingWindow], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.compactMap { w in
        guard (w[kCGWindowOwnerName as String] as? String) == owner,
              let b = w[kCGWindowBounds as String] as? [String: Any],
              let x = b["X"] as? Double, let y = b["Y"] as? Double,
              let ww = b["Width"] as? Double, let hh = b["Height"] as? Double else { return nil }
        return CGRect(x: x, y: y, width: ww, height: hh)
    }
}

let deadline = Date().addingTimeInterval(seconds)
var closest = Double.greatestFiniteMagnitude
var samples = 0
var gap = 0.0
/// When a bite was seen: one cat on top of the other.
var biteAt: TimeInterval?

while Date() < deadline {
    let ws = windows()
    guard ws.count == 2 else {
        // A cat that has been sent away is off screen: that is not a failure.
        Thread.sleep(forTimeInterval: 0.5)
        continue
    }
    gap = ws[0].width * 1.5
    let d = abs(ws[0].midX - ws[1].midX)
    closest = min(closest, d)
    samples += 1

    // A bite: the cats overlap, and one of them is riding on top of the other
    // (its window sits well above the other one's feet).
    let overlap = min(ws[0].maxX, ws[1].maxX) - max(ws[0].minX, ws[1].minX)
    let riding = abs(ws[0].maxY - ws[1].maxY)
    var note = ""
    if overlap > 40 && riding > 20 {
        note = "  ← one cat is on top of the other"
        if biteAt == nil { biteAt = seconds - deadline.timeIntervalSinceNow }
    }
    print(String(format: "t=%5.1fs  cats %4.0f pt apart  %@%@", seconds - deadline.timeIntervalSinceNow, d, d <= gap ? "together" : "", note))
    Thread.sleep(forTimeInterval: 0.5)
}

guard samples > 0 else {
    print("no two cat windows on screen — is DesktopCat running with both cats?")
    exit(2)
}
if closest <= gap {
    print(String(format: "OK: the cats came within %.0f pt of each other", closest))
    if let biteAt {
        print(String(format: "and one climbed on top of the other at t=%.1fs", biteAt))
    } else {
        print("no bite seen this time — it is a random move, so it does not fail the check")
    }
    exit(0)
}
print(String(format: "FAIL: the cats never came closer than %.0f pt", closest))
exit(1)
