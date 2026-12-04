// Drives the mouse for testing the pet.
//   swift mouse.swift move <x> <y>     warp the pointer
//   swift mouse.swift click <x> <y>    warp + click
//   swift mouse.swift dblclick <x> <y> warp + double click
//   swift mouse.swift jitter <n>        jiggle the pointer around the current spot
import Foundation
import CoreGraphics

let args = CommandLine.arguments
guard args.count >= 2 else { print("usage: mouse move|click|dblclick|jitter ..."); exit(1) }

func warp(_ x: Double, _ y: Double) {
    CGWarpMouseCursorPosition(CGPoint(x: x, y: y))
    CGAssociateMouseAndMouseCursorPosition(1)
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
default:
    exit(1)
}
