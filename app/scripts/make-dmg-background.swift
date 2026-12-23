// SPDX-License-Identifier: GPL-2.0-only
//
// Draws the picture behind the icons in the disk image window: a dark desk with two pools of light,
// a warm one for the app and a cool one for the Applications folder.
//
//   make-dmg-background <output.tiff> <width> <height> <left icon x> <right icon x> <icon y>

import AppKit

typealias Vec = SIMD3<Float>

let arguments = CommandLine.arguments
guard arguments.count == 7, let width = Int(arguments[2]), let height = Int(arguments[3]),
    let leftX = Float(arguments[4]), let rightX = Float(arguments[5]), let iconY = Float(arguments[6])
else {
    FileHandle.standardError.write(Data("usage: make-dmg-background <output.tiff> <width> <height> <left x> <right x> <icon y>\n".utf8))
    exit(64)
}

// Finder writes the icon names in black or white, depending on the user's theme, and does not look at the picture.
// These two colours have a luminance of about 0.18, where both black and white text have a contrast above 4.
let warm = Vec(0.500, 0.113, 0.018), cool = Vec(0.010, 0.198, 0.420)
let room = Vec(0.0085, 0.0068, 0.0060)

func light(x: Float, y: Float) -> Vec {
    /// A flat ellipse of light on the desk: even where the name is, soft at the edge.
    func pool(_ centre: Float) -> Float {
        let dx = (x - centre) / 112, dy = (y - (iconY + 76)) / 41
        let d = dx * dx + dy * dy
        return 1.04 / (1 + powf(d, 2.1) * 1.5)
    }
    /// What the lit desk throws back at the wall.
    func haze(_ centre: Float) -> Float {
        let dx = (x - centre) / 150, dy = (y - (iconY + 20)) / 130
        return 0.075 * exp(-(dx * dx + dy * dy))
    }
    return room + warm * (pool(leftX) + haze(leftX)) + cool * (pool(rightX) + haze(rightX))
}

func encoded(_ x: Float) -> Float { x <= 0.0031308 ? 12.92 * x : 1.055 * powf(x, 1 / 2.4) - 0.055 }

func picture(scale: Int) -> NSBitmapImageRep {
    let w = width * scale, h = height * scale
    let context = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let bytes = context.data!.assumingMemoryBound(to: UInt8.self)
    for y in 0..<h {
        for x in 0..<w {
            let color = light(x: (Float(x) + 0.5) / Float(scale), y: (Float(y) + 0.5) / Float(scale))
            // A fixed noise pattern hides banding in the dark gradients.
            var hash = UInt32(truncatingIfNeeded: (y * w + x) &* 374_761_393)
            hash = (hash ^ (hash >> 13)) &* 1_274_126_177
            let noise = Float((hash ^ (hash >> 16)) & 0xFFFF) / 65535
            for channel in 0..<3 {
                bytes[(y * w + x) * 4 + channel] = UInt8(min(max(encoded(color[channel]) * 255 + noise, 0), 255))
            }
        }
    }

    // The arrow from the app to the folder. Core Graphics counts y from the bottom.
    context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    let middle = CGFloat(leftX + rightX) / 2, y = CGFloat(height) - CGFloat(iconY), half: CGFloat = 30, head: CGFloat = 11
    context.move(to: CGPoint(x: middle - half, y: y))
    context.addLine(to: CGPoint(x: middle + half, y: y))
    context.move(to: CGPoint(x: middle + half - head, y: y + head))
    context.addLine(to: CGPoint(x: middle + half, y: y))
    context.addLine(to: CGPoint(x: middle + half - head, y: y - head))
    context.setLineWidth(3)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.replacePathWithStrokedPath()
    context.clip()
    let colors = [CGColor(srgbRed: 1, green: 0.62, blue: 0.36, alpha: 1), CGColor(srgbRed: 0.45, green: 0.83, blue: 1, alpha: 1)]
    context.drawLinearGradient(
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!,
        start: CGPoint(x: middle - half, y: y), end: CGPoint(x: middle + half, y: y), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

    let result = NSBitmapImageRep(cgImage: context.makeImage()!)
    result.size = NSSize(width: width, height: height) // the same size in points makes the second one the Retina version
    return result
}

guard let tiff = NSBitmapImageRep.representationOfImageReps(in: [picture(scale: 1), picture(scale: 2)], using: .tiff, properties: [.compressionMethod: NSBitmapImageRep.TIFFCompression.lzw.rawValue])
else { exit(1) }
try tiff.write(to: URL(fileURLWithPath: arguments[1]))
