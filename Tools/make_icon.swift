#!/usr/bin/env swift
// Builds the DesktopCat app icon: Cocoa and Mango sitting side by side on a
// macOS-style squircle.
//
//   swift Tools/make_icon.swift [frames-dir] [out.png]
//
// Renders at 1024x1024. Tools/make_iconset.sh turns that into the .icns.

import AppKit
import CoreGraphics

let framesDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Walking Cat/Resources/Frames"
let outPath = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "Sheets/app-icon.png"

let S = 1024.0
guard let ctx = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8,
                          bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    FileHandle.standardError.write("cannot create bitmap context\n".data(using: .utf8)!)
    exit(1)
}
ctx.setAllowsAntialiasing(true)
ctx.interpolationQuality = .high

// MARK: - helpers

/// Superellipse — the squircle macOS uses for app icons.
func squircle(_ rect: CGRect, n: CGFloat = 5) -> CGPath {
    let path = CGMutablePath()
    let (cx, cy) = (rect.midX, rect.midY)
    let (a, b) = (rect.width / 2, rect.height / 2)
    let steps = 1440
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let (ct, st) = (cos(t), sin(t))
        let x = cx + a * copysign(pow(abs(ct), 2 / n), ct)
        let y = cy + b * copysign(pow(abs(st), 2 / n), st)
        if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
    }
    path.closeSubpath()
    return path
}

func load(_ name: String) -> CGImage? {
    let path = "\(framesDir)/\(name)"
    guard let img = NSImage(contentsOfFile: path) else {
        FileHandle.standardError.write("cannot load \(path)\n".data(using: .utf8)!)
        return nil
    }
    var rect = CGRect(origin: .zero, size: img.size)
    return img.cgImage(forProposedRect: &rect, context: nil, hints: nil)
}

/// Draws `image` scaled to `height`, with its bottom-left at `x, y`.
func draw(_ image: CGImage, height: CGFloat, x: CGFloat, y: CGFloat) {
    let w = height * CGFloat(image.width) / CGFloat(image.height)
    ctx.draw(image, in: CGRect(x: x, y: y, width: w, height: height))
}

// MARK: - layout

let shapeSize: CGFloat = 824                       // macOS icon grid: 824 in a 1024 canvas
let shapeRect = CGRect(x: (S - shapeSize) / 2, y: (S - shapeSize) / 2, width: shapeSize, height: shapeSize)
let catHeight: CGFloat = 400
let baseline: CGFloat = 284                       // where the cats' feet land
let overlap: CGFloat = 46

guard let cocoa = load("a_r3c3.png"), let mango = load("b_r3c3.png") else {
    FileHandle.standardError.write("missing cat frames\n".data(using: .utf8)!)
    exit(1)
}

let cocoaW = catHeight * CGFloat(cocoa.width) / CGFloat(cocoa.height)
let mangoW = catHeight * CGFloat(mango.width) / CGFloat(mango.height)
let groupWidth = cocoaW + mangoW - overlap
let groupLeft = (S - groupWidth) / 2

// MARK: - squircle background (with its drop shadow)

let shape = squircle(shapeRect)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -20), blur: 30,
              color: NSColor.black.withAlphaComponent(0.36).cgColor)
ctx.addPath(shape)
ctx.setFillColor(NSColor.black.cgColor)
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(shape)
ctx.clip()
let top = NSColor(srgbRed: 0.498, green: 0.788, blue: 0.933, alpha: 1)   // #7FC9EE
let bottom = NSColor(srgbRed: 0.184, green: 0.435, blue: 0.749, alpha: 1) // #2F6FBF
let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                           colors: [top.cgColor, bottom.cgColor] as CFArray,
                           locations: [0, 1])!
ctx.drawLinearGradient(gradient,
                       start: CGPoint(x: S / 2, y: shapeRect.maxY),
                       end: CGPoint(x: S / 2, y: shapeRect.minY),
                       options: [])
ctx.restoreGState()

// MARK: - ground shadow under the cats

ctx.saveGState()
let shadowRect = CGRect(x: groupLeft + groupWidth * 0.15, y: baseline - 22,
                         width: groupWidth * 0.70, height: 44)
ctx.addEllipse(in: shadowRect)
ctx.clip()
let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                      colors: [NSColor.black.withAlphaComponent(0.20).cgColor,
                               NSColor.black.withAlphaComponent(0).cgColor] as CFArray,
                      locations: [0, 1])!
ctx.drawRadialGradient(fade,
                       startCenter: CGPoint(x: shadowRect.midX, y: shadowRect.midY), startRadius: 0,
                       endCenter: CGPoint(x: shadowRect.midX, y: shadowRect.midY), endRadius: shadowRect.width / 2,
                       options: [])
ctx.restoreGState()

// MARK: - the cats (Mango behind, Cocoa in front)

draw(mango, height: catHeight, x: groupLeft + cocoaW - overlap, y: baseline)
draw(cocoa, height: catHeight, x: groupLeft, y: baseline)

// MARK: - write it out

guard let out = ctx.makeImage() else { exit(1) }
let rep = NSBitmapImageRep(cgImage: out)
guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
try png.write(to: URL(fileURLWithPath: outPath))
print("wrote \(outPath)")
