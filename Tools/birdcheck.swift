// Checks that the cats actually hunt the bird.
//   1. launch DesktopCat (the Bird menu has "Call a bird" if you do not wait)
//   2. swift Tools/birdcheck.swift [seconds] [window owner]
// Fails (exit 1) if a bird turns up and no cat ever goes near it.
// The bird is a quick, random thing: it appears every 45-100 s and is gone in
// under fifteen, so give it a couple of minutes.
import Foundation
import CoreGraphics

let seconds = Double(CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "150") ?? 150
let owner = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "Desktop Cat"

/// The bird's window sits three levels above the status bar; the cats are one.
let birdLayer = Int(CGWindowLevelForKey(.statusWindow)) + 3
let catLayer = Int(CGWindowLevelForKey(.statusWindow)) + 1

struct Win {
    let x: CGFloat
    let y: CGFloat
    let w: CGFloat
    let h: CGFloat
    var midX: CGFloat { x + w / 2 }
    var midY: CGFloat { y + h / 2 }
}

/// The windows of one owner, by layer.
func windows() -> (bird: [Win], cats: [Win]) {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .optionIncludingWindow], kCGNullWindowID) as? [[String: Any]] ?? []
    var bird: [Win] = []
    var cats: [Win] = []
    for w in list {
        guard (w[kCGWindowOwnerName as String] as? String) == owner,
              let b = w[kCGWindowBounds as String] as? [String: Any],
              let x = b["X"] as? Double, let y = b["Y"] as? Double,
              let ww = b["Width"] as? Double, let hh = b["Height"] as? Double,
              let layer = w[kCGWindowLayer as String] as? Int else { continue }
        let win = Win(x: CGFloat(x), y: CGFloat(y), w: CGFloat(ww), h: CGFloat(hh))
        if layer == birdLayer { bird.append(win) }
        if layer == catLayer { cats.append(win) }
    }
    return (bird, cats)
}

let deadline = Date().addingTimeInterval(seconds)
var birdsSeen = 0
var closest = Double.greatestFiniteMagnitude
var samples = 0
/// When a cat was seen with the bird: close enough to have caught it.
var caughtAt: TimeInterval?

while Date() < deadline {
    let (bird, cats) = windows()
    if let b = bird.first, !cats.isEmpty {
        birdsSeen += 1
        let d = cats.map { hypot($0.midX - b.midX, $0.midY - b.midY) }.min() ?? .greatestFiniteMagnitude
        closest = min(closest, d)
        samples += 1
        if caughtAt == nil, d < 70 {
            caughtAt = seconds - deadline.timeIntervalSinceNow
            print(String(format: "t=%5.1fs  a cat has the bird (%.0f pt away)", caughtAt!, d))
        } else {
            print(String(format: "t=%5.1fs  bird at %4.0f,%4.0f  nearest cat %.0f pt away",
                         seconds - deadline.timeIntervalSinceNow, b.midX, b.midY, d))
        }
    }
    Thread.sleep(forTimeInterval: 0.25)
}

guard birdsSeen > 0 else {
    print("no bird turned up — is DesktopCat running? (Bird ▸ Call a bird to bring one along)")
    exit(2)
}
guard samples > 0 else {
    print("a bird turned up, but there was no cat on screen to hunt it")
    exit(2)
}
if closest < 150 {
    print(String(format: "OK: a cat went for the bird (closest %.0f pt)", closest))
    if let caughtAt {
        print(String(format: "and it caught the bird at t=%.1fs", caughtAt))
    } else {
        print("but it did not catch it this time — it is a random thing, so that does not fail the check")
    }
    exit(0)
}
print(String(format: "FAIL: the bird was never hunted (closest %.0f pt)", closest))
exit(1)
