// Extracts animation frames from a cat sprite sheet:
//   - detects the grid from the artwork itself: 8 rows (the animations) and
//     however many columns the sheet was drawn with (the sheet's rows/columns
//     are not a uniform grid, so cell bounds are found from the content bands)
//   - knocks out the gray backdrop and its soft drop shadow, keeping the cat's
//     near-black outline, warm fur, pink ears and blue eyes
//   - trims each frame to its opaque bounds and writes
//     <outdir>/<prefix>r<row>c<col>.png
//
// Usage: swift Tools/extract_frames.swift <sheet> <out-dir> [scale] [prefix]

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// MARK: - pixel buffer

struct Bitmap {
    var w: Int, h: Int
    var data: [UInt8]
}

func load(_ path: String) -> Bitmap? {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
    let w = img.width, h = img.height
    var data = [UInt8](repeating: 0, count: w * h * 4)
    guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
          let ctx = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                              space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    return Bitmap(w: w, h: h, data: data)
}

/// Wraps raw top-down RGBA bytes in a CGImage (CGImage rows run top-down).
func makeCGImage(_ px: [UInt8], w: Int, h: Int) -> CGImage? {
    guard let cs = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    let provider = CGDataProvider(data: Data(px) as CFData)!
    return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                    space: cs,
                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                    provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
}

struct RGB {
    var r: Double, g: Double, b: Double
    var luma: Double { 0.299 * r + 0.587 * g + 0.114 * b }
    var neutral: Bool { abs(b - r) <= 12 }
    /// Cat pixels are warm (R > B: fur, patch, nose, ears) or near-black
    /// (outline, tail, whiskers). The backdrop and its shadow are neutral.
    var isCat: Bool { r - b > 12 || luma < 55 }
}

@inline(__always)
func rgb(_ px: [UInt8], _ i: Int) -> RGB {
    RGB(r: Double(px[i]), g: Double(px[i+1]), b: Double(px[i+2]))
}

/// Contiguous runs of content, separated by (near) empty columns/rows.
func bands(_ counts: [Int], minGap: Int) -> [(Int, Int)] {
    var out: [(Int, Int)] = []
    var start: Int? = nil
    for (i, c) in counts.enumerated() {
        if c > 0 && start == nil { start = i }
        if c == 0, let s = start {
            if i - s >= minGap { out.append((s, i - 1)) }
            start = nil
        }
    }
    if let s = start { out.append((s, counts.count - 1)) }
    return out
}

/// Clears the backdrop in `cell` (RGBA, top-down, premultiplied) in place.
func clearBackdrop(_ cell: inout [UInt8], cw: Int, ch: Int) {
    var backdrop = [Bool](repeating: false, count: cw * ch)
    for i in 0..<(cw * ch) {
        let c = rgb(cell, i * 4)
        if c.neutral && c.luma >= 55 { backdrop[i] = true }
    }
    var seen = [Bool](repeating: false, count: cw * ch)
    var stack: [(Int, Int)] = []
    func push(_ x: Int, _ y: Int) {
        if x < 0 || y < 0 || x >= cw || y >= ch { return }
        let i = y * cw + x
        if seen[i] || !backdrop[i] { return }
        seen[i] = true
        stack.append((x, y))
    }
    for x in 0..<cw { push(x, 0); push(x, ch - 1) }
    for y in 0..<ch { push(0, y); push(cw - 1, y) }
    while let (x, y) = stack.popLast() {
        push(x + 1, y); push(x - 1, y); push(x, y + 1); push(x, y - 1)
    }
    for i in 0..<(cw * ch) where seen[i] {
        cell[i * 4] = 0; cell[i * 4 + 1] = 0; cell[i * 4 + 2] = 0; cell[i * 4 + 3] = 0
    }
}

// MARK: - main

let args = CommandLine.arguments
guard args.count >= 3 else { print("usage: extract_frames <sheet> <outdir> [scale] [prefix]"); exit(1) }
let sheetPath = args[1], outDir = args[2]
let scale = args.count > 3 ? (Double(args[3]) ?? 1.0) : 1.0
let prefix = args.count > 4 ? args[4] : ""

guard let sheet = load(sheetPath) else { print("cannot load \(sheetPath)"); exit(1) }
let (W, H) = (sheet.w, sheet.h)
print("sheet: \(W)x\(H)")

// Content profile -> grid.
var colCount = [Int](repeating: 0, count: W)
var rowCount = [Int](repeating: 0, count: H)
for y in 0..<H {
    for x in 0..<W {
        let i = (y * W + x) * 4
        if rgb(sheet.data, i).isCat { colCount[x] += 1; rowCount[y] += 1 }
    }
}
let colBands = bands(colCount, minGap: 20)
let rowBands = bands(rowCount, minGap: 12)
print("cols: \(colBands.map { "\($0.0)-\($0.1)" }.joined(separator: " "))")
print("rows: \(rowBands.map { "\($0.0)-\($0.1)" }.joined(separator: " "))")
guard colBands.count >= 2, rowBands.count == 8 else { print("unexpected grid: \(colBands.count)x\(rowBands.count) (want 8 rows)"); exit(1) }

try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

for (row, ry) in rowBands.enumerated() {
    for (col, cx) in colBands.enumerated() {
        let cw = cx.1 - cx.0 + 1, ch = ry.1 - ry.0 + 1
        var cell = [UInt8](repeating: 0, count: cw * ch * 4)
        for y in 0..<ch {
            let s = ((ry.0 + y) * W + cx.0) * 4
            let d = (y * cw) * 4
            for k in 0..<(cw * 4) { cell[d + k] = sheet.data[s + k] }
            for x in 0..<cw { cell[d + x * 4 + 3] = 255 }
        }
        clearBackdrop(&cell, cw: cw, ch: ch)

        // trim to opaque bounds
        var minX = cw, maxX = -1, minY = ch, maxY = -1
        for y in 0..<ch {
            for x in 0..<cw where cell[(y * cw + x) * 4 + 3] > 0 {
                if x < minX { minX = x }; if x > maxX { maxX = x }
                if y < minY { minY = y }; if y > maxY { maxY = y }
            }
        }
        guard maxX >= 0 else { print("EMPTY r\(row)c\(col)"); continue }
        let tw = maxX - minX + 1, th = maxY - minY + 1
        var cropped = [UInt8](repeating: 0, count: tw * th * 4)
        for y in 0..<th {
            let s = ((minY + y) * cw + minX) * 4
            let d = (y * tw) * 4
            for k in 0..<(tw * 4) { cropped[d + k] = cell[s + k] }
        }
        guard let cg = makeCGImage(cropped, w: tw, h: th) else { exit(1) }

        let outW = max(1, Int((Double(tw) * scale).rounded()))
        let outH = max(1, Int((Double(th) * scale).rounded()))
        var final = cg
        if scale != 1.0 {
            guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
                  let ctx = CGContext(data: nil, width: outW, height: outH, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { exit(1) }
            ctx.interpolationQuality = .high
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: outW, height: outH))
            guard let scaled = ctx.makeImage() else { exit(1) }
            final = scaled
        }

        let outURL = URL(fileURLWithPath: outDir).appendingPathComponent(String(format: "%@r%dc%d.png", prefix, row, col))
        guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) else { exit(1) }
        CGImageDestinationAddImage(dest, final, nil)
        guard CGImageDestinationFinalize(dest) else { exit(1) }
        print("r\(row)c\(col)  \(tw)x\(th) -> \(outW)x\(outH)")
    }
}
