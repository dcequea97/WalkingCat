// Prints the on-screen bounds of the pet's window (for testing).
//   swift whereis.swift [ownerName]
import Foundation
import CoreGraphics

let owner = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Desktop Cat"
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .optionIncludingWindow], kCGNullWindowID) as? [[String: Any]] ?? []
var found = false
for w in list {
    guard (w[kCGWindowOwnerName as String] as? String) == owner else { continue }
    let b = w[kCGWindowBounds as String] as! [String: Any]
    let x = b["X"] as! Double, y = b["Y"] as! Double
    let ww = b["Width"] as! Double, hh = b["Height"] as! Double
    let name = (w[kCGWindowName as String] as? String) ?? "(no name)"
    let onScreen = (w[kCGWindowIsOnscreen as String] as? Bool) ?? false
    print("window '\(name)' at x=\(x) y=\(y) w=\(ww) h=\(hh) onScreen=\(onScreen) → click at (\(x + ww / 2), \(y + hh / 3))")
    found = true
}
if !found { print("\(owner) has no window on screen") }
