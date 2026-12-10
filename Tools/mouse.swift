// Drives the mouse for testing the pet.
//   swift mouse.swift move <x> <y>     warp the pointer
//   swift mouse.swift click <x> <y>    warp + click
//   swift mouse.swift dblclick <x> <y> warp + double click
//   swift mouse.swift jitter <n>        jiggle the pointer around the current spot
//   swift mouse.swift drag <x1> <y1> <x2> <y2> [steps]   press, drag, release (a throw)
import Foundation
import CoreGraphics

let args = CommandLine.arguments
guard args.count >= 2 else { print("usage: mouse move|click|dblclick|jitter|drag ..."); exit(1) }

func warp(_ x: Double, _ y: Double) {
    // The physical mouse must not take the cursor back mid-script, or the
    // pointer snaps to wherever the user is holding it.
    CGAssociateMouseAndMouseCursorPosition(0)
    CGWarpMouseCursorPosition(CGPoint(x: x, y: y))
}

func click(at x: Double, y: Double, count: Int) {
    let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                       mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left)
    let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,
                     mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left)
    down?.setIntegerValueField(.mouseEventClickState, value: Int64(count))
    up?.setIntegerValueField(.mouseEventClickState, value: Int64(count))
    down?.post(tap: .cghidEventTap)
    Thread.sleep(forTimeInterval: 0.04)
    up?.post(tap: .cghidEventTap)
}

switch args[1] {
case "move":
    warp(Double(args[2])!, Double(args[3])!)
case "click":
    let x = Double(args[2])!, y = Double(args[3])!
    warp(x, y)
    Thread.sleep(forTimeInterval: 0.05)
    if let move = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                          mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left) {
        move.post(tap: .cghidEventTap)
    }
    Thread.sleep(forTimeInterval: 0.05)
    click(at: x, y: y, count: 1)
case "dblclick":
    let x = Double(args[2])!, y = Double(args[3])!
    warp(x, y)
    Thread.sleep(forTimeInterval: 0.05)
    click(at: x, y: y, count: 1)
    Thread.sleep(forTimeInterval: 0.08)
    click(at: x, y: y, count: 2)
case "jitter":
    let n = Int(args[2])!
    let p = CGEvent(source: nil)?.location ?? .zero
    for i in 0..<n {
        warp(p.x + Double((i % 2) * 120), p.y + Double((i % 3) * 40))
        Thread.sleep(forTimeInterval: 0.02)
    }
case "drag":
    // Press at the first point, drag to the second, and let go: a throw.
    let x1 = Double(args[1])!, y1 = Double(args[2])!
    let x2 = Double(args[3])!, y2 = Double(args[4])!
    let steps = args.count > 5 ? Int(args[5])! : 12
    warp(x1, y1)
    Thread.sleep(forTimeInterval: 0.05)
    let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                       mouseCursorPosition: CGPoint(x: x1, y: y1), mouseButton: .left)
    down?.post(tap: .cghidEventTap)
    for i in 1...steps {
        let t = Double(i) / Double(steps)
        let x = x1 + (x2 - x1) * t, y = y1 + (y2 - y1) * t
        if let move = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                              mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left) {
            move.post(tap: .cghidEventTap)
        }
        warp(x, y)
        Thread.sleep(forTimeInterval: 0.012)
    }
    let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,
                     mouseCursorPosition: CGPoint(x: x2, y: y2), mouseButton: .left)
    up?.post(tap: .cghidEventTap)
default:
    exit(1)
}
