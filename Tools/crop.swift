// Crops a region out of an image: swift crop.swift <in> <out> <x> <y> <w> <h>
// Pixel coordinates, origin top-left.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count == 7 else { print("usage: crop <in> <out> <x> <y> <w> <h>"); exit(1) }
let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil)!
let img = CGImageSourceCreateImageAtIndex(src, 0, nil)!
let x = Int(args[3])!, y = Int(args[4])!, cw = Int(args[5])!, ch = Int(args[6])!
let w = img.width, h = img.height
let sx = max(0, min(x, w - 1)), sy = max(0, min(y, h - 1))
let sw = min(cw, w - sx), sh = min(ch, h - sy)
var px = [UInt8](repeating: 0, count: sw * sh * 4)
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: &px, width: sw, height: sh, bitsPerComponent: 8, bytesPerRow: sw * 4, space: cs,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(img, in: CGRect(x: -sx, y: -(h - sy - sh), width: w, height: h))
guard let out = ctx.makeImage() else { exit(1) }
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[2]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, out, nil)
CGImageDestinationFinalize(dest)
print("cropped \(sw)x\(sh) from \(w)x\(h)")
