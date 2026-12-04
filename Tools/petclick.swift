// Finds the pet's window and clicks it, in one go, so the cat cannot walk
// away between locating and clicking.
//   swift petclick.swift          single click
//   swift petclick.swift dbl      double click
import Foundation
import CoreGraphics
import AppKit

func catBounds() -> CGRect? {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    for w in list where (w[kCGWindowOwnerName as String] as? String) == "Desktop Cat" {
        guard let b = w[kCGWindowBounds as String] as? [String: Any] else { continue }
        return CGRect(x: b["X"] as! Double, y: b["Y"] as! Double,
                      width: b["Width"] as! Double, height: b["Height"] as! Double)
    }
    return nil
}

func click(_ p: CGPoint, count: Int) {
    let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: p, mouseButton: .left)
    let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: p, mouseButton: .left)
    down?.setIntegerValueField(.mouseEventClickState, value: Int64(count))
    up?.setIntegerValueField(.mouseEventClickState, value: Int64(count))
    down?.post(tap: .cghidEventTap)
    Thread.sleep(forTimeInterval: 0.04)
    up?.post(tap: .cghidEventTap)
}

guard let b = catBounds() else { print("no pet window on screen"); exit(1) }
// Window bounds are in Quartz's top-left origin, which is also what
// CGWarpMouseCursorPosition and CGEvent expect.
let target = CGPoint(x: b.midX, y: b.minY + b.height / 3)
print("clicking pet at \(target) (window \(b))")

CGWarpMouseCursorPosition(target)
CGAssociateMouseAndMouseCursorPosition(1)
Thread.sleep(forTimeInterval: 0.05)

if CommandLine.arguments.count > 1 && CommandLine.arguments[1] == "dbl" {
    click(target, count: 1)
    Thread.sleep(forTimeInterval: 0.08)
    click(target, count: 2)
} else {
    click(target, count: 1)
}
Thread.sleep(forTimeInterval: 0.5)
print("pet window now:", catBounds().map { "\($0)" } ?? "gone")
