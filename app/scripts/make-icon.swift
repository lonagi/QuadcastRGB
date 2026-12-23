// SPDX-License-Identifier: GPL-2.0-only
//
// Draws the QuadCast Light icon: a QuadCast S in a dark room, lit only by its own two lights.
// The scene is ray marched, so the light on the wall and the desk falls off the way real light does.
//
//   swiftc -O scripts/make-icon.swift -o /tmp/make-icon && /tmp/make-icon Resources
//
// Writes AppIcon.icns and AppIcon-1024.png into the given folder.

import AppKit
import SwiftUI

typealias Vec = SIMD3<Float>

func dot(_ a: Vec, _ b: Vec) -> Float { (a * b).sum() }
func length(_ a: Vec) -> Float { dot(a, a).squareRoot() }
func normalize(_ a: Vec) -> Vec { a / length(a) }
func cross(_ a: Vec, _ b: Vec) -> Vec {
    Vec(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}
func clamp(_ x: Float, _ low: Float = 0, _ high: Float = 1) -> Float { min(max(x, low), high) }
func smoothstep(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = clamp((x - a) / (b - a))
    return t * t * (3 - 2 * t)
}
func mix<T: SIMD>(_ a: T, _ b: T, _ t: Float) -> T where T.Scalar == Float { a + (b - a) * t }

// MARK: - What changes with the icon size

/// Small sizes are not scaled-down copies: they come closer, lose the honeycomb and the cords, and get thicker rings.
struct Look {
    var pixels: Int
    /// Side of the rounded square, in pixels.
    var plate: Float
    /// How much of the scene the plate shows, in scene units. The body of the mic is 1 wide.
    var view: Float
    /// Distance between grille holes in scene units. 0 draws a smooth lit surface.
    var holePitch: Float
    /// Half the height of the rings of the shock mount.
    var ring: Float
    /// Clamps, cords and bars of the shock mount.
    var hasDetails: Bool
    var roomLight: Float
    /// Highlights on metal. Below 48 pixels they turn into stray dots.
    var shine: Float
    var spill: Float

    static func forSize(_ pixels: Int) -> Look {
        switch pixels {
        case ...16: Look(pixels: pixels, plate: 14, view: 2.8, holePitch: 0, ring: 0.1, hasDetails: false, roomLight: 3.5, shine: 0, spill: 1.2)
        case ...32: Look(pixels: pixels, plate: 28, view: 2.9, holePitch: 0, ring: 0.075, hasDetails: false, roomLight: 3, shine: 0, spill: 1.15)
        case ...64: Look(pixels: pixels, plate: 52, view: 3.0, holePitch: 0.225, ring: 0.06, hasDetails: false, roomLight: 3, shine: 0.4, spill: 1.1)
        case ...128: Look(pixels: pixels, plate: 104, view: 3.1, holePitch: 0.143, ring: 0.052, hasDetails: true, roomLight: 1.6, shine: 0.8, spill: 1.05)
        case ...256: Look(pixels: pixels, plate: 206, view: 3.2, holePitch: 0.1047, ring: 0.0465, hasDetails: true, roomLight: 1.2, shine: 1, spill: 1)
        default: Look(
            pixels: pixels, plate: 824 * Float(pixels) / 1024, view: 3.2, holePitch: 0.0748, ring: 0.0465, hasDetails: true, roomLight: 1, shine: 1, spill: 1)
        }
    }
}

// MARK: - The mic

let warm = Vec(1.00, 0.150, 0.010)
let cool = Vec(0.004, 0.400, 0.840)

/// Measured on photos of the real one. 1 is the width of its body, y goes up from the desk.
enum Mic {
    static let radius: Float = 0.5
    static let bottom: Float = 0.6
    static let top: Float = 4.56
    static let shoulder: Float = 0.16
    static let capSeam: Float = 4.32
    static let grilleBottom: Float = 2.63
    static let grilleTop: Float = 4.15
    static let middle: Float = 3.39
    static let clamps: [Float] = [2.375, 1.33]
    static let rings: [Float] = [2.03, 1.675]
    static let ringRadius: Float = 0.948
    static let ringWidth: Float = 0.15
}

enum Part { case grille, metal, cord }

func box(_ d: Vec, rounding: Float) -> Float {
    let e = d + Vec(repeating: rounding)
    return length(Vec(max(e.x, 0), max(e.y, 0), max(e.z, 0))) + min(max(e.x, max(e.y, e.z)), 0) - rounding
}

func rod(_ p: Vec, from a: Vec, to b: Vec, radius: Float) -> Float {
    let along = b - a
    return length(p - a - along * clamp(dot(p - a, along) / dot(along, along))) - radius
}

/// Distance to the nearest surface of the mic, and which part it is.
func micDistance(_ p: Vec, _ look: Look) -> (Float, Part) {
    let around = (p.x * p.x + p.z * p.z).squareRoot()
    let half = (Mic.top - Mic.bottom) / 2
    let body = box(Vec(around - Mic.radius, abs(p.y - Mic.bottom - half) - half, -1), rounding: Mic.shoulder)

    var metal: Float = .greatestFiniteMagnitude
    for y in Mic.rings {
        metal = min(metal, box(Vec(abs(around - Mic.ringRadius + Mic.ringWidth / 2) - Mic.ringWidth / 2, abs(p.y - y) - look.ring, -1), rounding: 0.014))
    }
    var cord: Float = .greatestFiniteMagnitude
    if look.hasDetails {
        let side = Vec(abs(p.x), p.y, p.z)
        for y in Mic.clamps {
            metal = min(metal, box(Vec(abs(side.x - 0.513) - 0.104, abs(p.y - y) - 0.093, abs(p.z - 0.06) - 0.17), rounding: 0.016))
            // The plate in front ends before the cords.
            let plate = max(box(Vec(abs(around - Mic.radius) - 0.02, abs(p.y - y) - 0.093, -1), rounding: 0.006), side.x - 0.335)
            metal = min(metal, max(plate, -p.z))
        }
        let bar = Vec(side.x - 0.625, 0, abs(p.z) - 0.57)
        metal = min(metal, max(length(bar) - 0.05, abs(p.y - (Mic.rings[0] + Mic.rings[1]) / 2) - 0.15))
        for (clamp, ring, way) in [(Mic.clamps[0], Mic.rings[0], Float(1)), (Mic.clamps[1], Mic.rings[1], -1)] {
            cord = min(cord, rod(side, from: Vec(0.46, clamp - 0.07 * way, 0.25), to: Vec(0.80, ring + 0.04 * way, 0.34), radius: 0.021))
            cord = min(cord, rod(side, from: Vec(0.379, clamp + 0.02 * way, 0.37), to: Vec(0.379, ring + 0.04 * way, 0.80), radius: 0.021))
        }
    }
    if cord < body && cord < metal { return (cord, .cord) }
    if metal < body { return (metal, .metal) }
    return (body, p.y > Mic.grilleBottom && p.y < Mic.grilleTop && around > 0.4 ? .grille : .metal)
}

func traceMic(from o: Vec, along d: Vec, start: Float, end: Float, _ look: Look) -> (Vec, Part)? {
    var t = start
    while t < end {
        let p = o + d * t
        let (gap, part) = micDistance(p, look)
        if gap < 0.0007 { return (p, part) }
        t += gap
    }
    return nil
}

func micNormal(_ p: Vec, _ look: Look) -> Vec {
    let e: Float = 0.0012
    func d(_ q: Vec) -> Float { micDistance(q, look).0 }
    return normalize(Vec(
        d(p + Vec(e, 0, 0)) - d(p - Vec(e, 0, 0)),
        d(p + Vec(0, e, 0)) - d(p - Vec(0, e, 0)),
        d(p + Vec(0, 0, e)) - d(p - Vec(0, 0, e))))
}

// MARK: - Light

/// The lit capsule as a stack of round lamps: accurate enough for soft light on big surfaces.
struct Lamp { var y: Float; var color: Vec }
let lamps: [Lamp] = {
    let count = 14
    return (0..<count).map { i in
        let y = Mic.grilleBottom + (Mic.grilleTop - Mic.grilleBottom) * (Float(i) + 0.5) / Float(count)
        return Lamp(y: y, color: lightColor(at: y) * (2 / Float(count)))
    }
}()

/// Each light sits at one end of the window, in the middle they mix.
func lightColor(at y: Float) -> Vec {
    let part = (y - Mic.grilleBottom) / (Mic.grilleTop - Mic.grilleBottom)
    return mix(cool, warm, smoothstep(0.22, 0.78, part))
}

/// Light from the mic arriving at a point and leaving towards the eye.
func micLight(at p: Vec, normal n: Vec, toEye v: Vec, diffuse: Vec, gloss: Float, roughness: Float) -> Vec {
    var sum = Vec.zero
    for lamp in lamps {
        let toLamp = Vec(0, lamp.y, 0) - p
        let d2 = dot(toLamp, toLamp), d = d2.squareRoot()
        let l = toLamp / d
        let facing = dot(n, l)
        let falloff = powf(Mic.radius * Mic.radius / max(d2, Mic.radius * Mic.radius), 1.3)
        // A big lamp still lights surfaces that face slightly away from its centre.
        let wrap = 0.35 * Mic.radius / d
        let diffuseTerm = max(facing + wrap, 0) / (1 + wrap)
        let h = normalize(l + v)
        let alpha = min(roughness * roughness + 0.5 * Mic.radius / d, 1)
        let nh = max(dot(n, h), 0)
        let base = nh * nh * (alpha * alpha - 1) + 1
        let lobe = roughness * roughness * alpha / (base * base)
        let fresnel = gloss + (1 - gloss) * powf(1 - max(dot(v, h), 0), 5)
        sum += lamp.color * falloff * (diffuse * diffuseTerm + Vec(repeating: lobe * fresnel * max(facing, 0) * 0.9))
    }
    return sum
}

/// A dim neutral lamp high on the left, so the metal parts have a shape of their own.
func roomLight(normal n: Vec, toEye v: Vec, albedo: Float, shine: Float) -> Vec {
    let l = normalize(Vec(-0.55, 0.85, 0.75))
    let h = normalize(l + v)
    let diffuse = albedo * max(dot(n, l) * 0.75 + 0.25, 0)
    let highlight = 0.55 * shine * powf(max(dot(n, h), 0), 38)
    return Vec(1.0, 0.94, 0.88) * (diffuse + highlight)
}

// MARK: - Surfaces

/// How open the grille is at a point of its surface: 1 in the middle of a hole, 0 on the metal.
func grilleHole(_ p: Vec, pitch: Float) -> Float {
    let u = atan2f(p.x, p.z) * Mic.radius
    let rowHeight = pitch * 0.8660254
    // Whole rows only, centred in the window.
    let rows = ((Mic.grilleTop - Mic.grilleBottom) / rowHeight).rounded(.down)
    let v = (p.y - Mic.middle) / rowHeight + (rows - 1) / 2
    var nearest: Float = .greatestFiniteMagnitude
    var hex: Float = 0
    let j0 = v.rounded()
    for j in [j0 - 1, j0, j0 + 1] where j >= 0 && j < rows {
        let shift: Float = Int(j) & 1 == 0 ? 0 : 0.5
        let i = (u / pitch - shift).rounded()
        let dx = abs(u - (i + shift) * pitch), dy = abs(v - j) * rowHeight
        let d = dx * dx + dy * dy
        if d < nearest {
            nearest = d
            hex = max(dx, dx * 0.5 + dy * 0.8660254)
        }
    }
    let size = pitch * 0.4
    return nearest < pitch * pitch && hex < size ? 1 - 0.3 * (hex / size) * (hex / size) : 0
}

func shadeGrille(_ p: Vec, _ n: Vec, _ v: Vec, _ look: Look) -> Vec {
    let color = lightColor(at: p.y)
    let side = p.x / 0.46
    let glow = 0.42 + 0.58 * expf(-side * side)
    let facing = max(dot(n, v), 0)

    if look.holePitch == 0 { return color * (1.9 * glow) + Vec(repeating: 0.03 * glow) }
    let open = grilleHole(p, pitch: look.holePitch)
    // Seen from the side, the thickness of the metal closes the holes.
    let through = powf(facing, 0.6)
    let lit = color * (2.3 * glow * through * open) + Vec(repeating: 0.05 * glow * glow * through * open)
    let metal = roomLight(normal: n, toEye: v, albedo: 0.012, shine: look.shine) * 0.55 + color * (0.05 * glow)
    return open > 0 ? lit : metal
}

func shadeMetal(_ p: Vec, _ n: Vec, _ v: Vec, _ look: Look, part: Part) -> Vec {
    let own = micLight(at: p, normal: n, toEye: v, diffuse: Vec(repeating: part == .cord ? 0.3 : 0.07), gloss: part == .cord ? 0 : 0.30, roughness: 0.38)
    // The body itself is only grazed by its own light.
    let isBody = (p.x * p.x + p.z * p.z).squareRoot() < Mic.radius + 0.004
    var color = own * (isBody ? 0.3 : 1.5) * look.spill + roomLight(normal: n, toEye: v, albedo: part == .cord ? 0.11 : 0.017 * look.roomLight, shine: part == .cord ? 0 : look.shine)
    if part == .cord { return color }
    // The seam between the cap and the body.
    if length(Vec(p.x, 0, p.z)) > 0.47, abs(p.y - Mic.capSeam) < 0.007 { color *= 0.25 }
    // Polished metal shows the lit wall on its edges and the mic on its flat top.
    let mirrored = n * (2 * dot(n, v)) - v
    let fresnel = 0.16 + 0.84 * powf(1 - max(dot(n, v), 0), 4)
    var smooth = look
    smooth.holePitch = 0 // too small to see in a reflection, only noise
    if let (q, hit) = traceMic(from: p, along: mirrored, start: 0.02, end: 3, look) {
        if hit == .grille { color += shadeGrille(q, micNormal(q, look), -mirrored, smooth) * fresnel }
    } else if mirrored.z < -0.05 || mirrored.y < -0.05 {
        let (q, m) = Room.hit(from: p, along: mirrored)
        color += Room.shade(q, m, -mirrored, look) * fresnel
    }
    return color
}

/// Desk and wall, joined by a soft curve so there is no hard horizon.
enum Room {
    static let wallZ: Float = -1.25
    static let bend: Float = 0.70

    static func hit(from o: Vec, along d: Vec) -> (Vec, Vec) {
        if d.y < 0 {
            let p = o + d * (-o.y / d.y)
            if p.z > wallZ + bend { return (p, Vec(0, 1, 0)) }
        }
        let wall = o + d * ((wallZ - o.z) / d.z)
        if wall.y > bend { return (wall, Vec(0, 0, 1)) }
        // Quarter cylinder around the line y = bend, z = wallZ + bend.
        let cy = o.y - bend, cz = o.z - wallZ - bend
        let a = d.y * d.y + d.z * d.z, b = cy * d.y + cz * d.z, c = cy * cy + cz * cz - bend * bend
        let t = (-b + max(b * b - a * c, 0).squareRoot()) / a
        let p = o + d * t
        return (p, normalize(Vec(0, bend - p.y, wallZ + bend - p.z)))
    }

    static func shade(_ p: Vec, _ n: Vec, _ v: Vec, _ look: Look) -> Vec {
        let light = micLight(
            at: p, normal: n, toEye: v, diffuse: Vec(0.36, 0.34, 0.33), gloss: 0, roughness: 0.6)
        // The upper light owns the upper wall, the lower light the rest. Left to physics alone they would average to grey.
        let height = smoothstep(2.0, 4.7, p.y)
        let split = Vec(0.04 + 1.36 * height * height, 0.62 + 0.38 * abs(2 * height - 1), 0.10 + 1.35 * (1 - height) * (1 - height))
        let distance = expf(-0.46 * (p.x * p.x + 0.62 * (p.y - Mic.middle) * (p.y - Mic.middle)))
        let desk = 1 + 1.1 * smoothstep(0.3, 1, n.y)
        return light * split * look.spill * desk * (0.35 + 7.6 * distance) + Vec(0.0056, 0.0045, 0.0040) * (0.3 + 0.7 * distance)
    }
}

// MARK: - Camera and rendering

struct Picture {
    var side: Int
    var pixels: [SIMD4<Float>]
    init(side: Int) { self.side = side; pixels = Array(repeating: .zero, count: side * side) }
}

func render(_ look: Look) -> Picture {
    let side = look.pixels
    let samples = side >= 512 ? 5 : 8
    let unit = look.plate / look.view
    // Some wall above the mic, and the rings at the lower edge of the plate.
    let middle = Mic.top + 0.36 - look.view / 2
    let target = Vec(0, middle, 0), eye = Vec(0, middle + 1.5, 12)
    let distance = length(target - eye)
    let forward = normalize(target - eye)
    let right = normalize(cross(forward, Vec(0, 1, 0)))
    let up = cross(right, forward)
    let centre = Float(side) / 2

    @Sendable func color(_ x: Float, _ y: Float) -> Vec {
        let d = normalize(forward * distance + right * ((x - centre) / unit) + up * ((centre - y) / unit))
        if let (p, part) = traceMic(from: eye, along: d, start: distance - 2.4, end: distance + 1.6, look) {
            let n = micNormal(p, look)
            return part == .grille ? shadeGrille(p, n, -d, look) : shadeMetal(p, n, -d, look, part: part)
        }
        let (p, n) = Room.hit(from: eye, along: d)
        return Room.shade(p, n, -d, look)
    }

    var picture = Picture(side: side)
    picture.pixels.withUnsafeMutableBufferPointer { buffer in
        nonisolated(unsafe) let out = buffer
        DispatchQueue.concurrentPerform(iterations: side) { y in // every row writes only its own pixels
            for x in 0..<side {
                var sum = Vec.zero
                for sy in 0..<samples {
                    for sx in 0..<samples {
                        sum += color(
                            Float(x) + (Float(sx) + 0.5) / Float(samples),
                            Float(y) + (Float(sy) + 0.5) / Float(samples))
                    }
                }
                out[y * side + x] = SIMD4(sum / Float(samples * samples), 1)
            }
        }
    }
    return picture
}

/// Three passes of a box filter: close to a Gaussian and independent of the radius.
func blurred(_ picture: Picture, sigma: Float) -> Picture {
    let side = picture.side
    let radius = max(Int((sigma * 1.0).rounded()), 1)
    var source = picture.pixels, target = source
    func pass(step: Int, line: Int) {
        for l in 0..<side {
            let start = l * line
            var sum = SIMD4<Float>.zero
            for i in -radius...radius { sum += source[start + min(max(i, 0), side - 1) * step] }
            for i in 0..<side {
                target[start + i * step] = sum / Float(2 * radius + 1)
                sum += source[start + min(i + radius + 1, side - 1) * step] - source[start + max(i - radius, 0) * step]
            }
        }
        swap(&source, &target)
    }
    for _ in 0..<3 { pass(step: 1, line: side); pass(step: side, line: 1) }
    var result = picture
    result.pixels = source
    return result
}

/// The glare a bright lamp leaves in a camera lens.
func withGlare(_ picture: Picture) -> Picture {
    var result = picture
    let scale = Float(picture.side) / 1024
    for (sigma, amount) in [(Float(9), Float(0.10)), (34, 0.055), (110, 0.05)] where sigma * scale >= 0.8 {
        let halo = blurred(picture, sigma: sigma * scale)
        for i in result.pixels.indices { result.pixels[i] += halo.pixels[i] * amount }
    }
    return result
}

// MARK: - Finishing

func context(_ side: Int) -> CGContext {
    CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func encoded(_ x: Float) -> Float {
    let film = 1 - expf(-1.25 * max(x, 0))
    return film <= 0.0031308 ? 12.92 * film : 1.055 * powf(film, 1 / 2.4) - 0.055
}

func image(of picture: Picture) -> CGImage {
    let side = picture.side
    let target = context(side)
    let bytes = target.data!.assumingMemoryBound(to: UInt8.self)
    for i in 0..<side * side {
        // One step of noise hides banding in the dark gradients. A fixed hash keeps the file reproducible.
        var hash = UInt32(truncatingIfNeeded: i &* 374_761_393)
        hash = (hash ^ (hash >> 13)) &* 1_274_126_177
        let noise = Float((hash ^ (hash >> 16)) & 0xFFFF) / 65535
        for channel in 0..<3 {
            bytes[i * 4 + channel] = UInt8(clamp(encoded(picture.pixels[i][channel]) * 255 + noise, 0, 255))
        }
        bytes[i * 4 + 3] = 255
    }
    return target.makeImage()!
}

/// Cuts the picture to the macOS icon shape and adds the shadow and the lit edge.
func finished(_ look: Look) -> CGImage {
    let side = CGFloat(look.pixels), plate = CGFloat(look.plate)
    let frame = CGRect(x: (side - plate) / 2, y: (side - plate) / 2, width: plate, height: plate)
    func shape(inset: CGFloat) -> CGPath {
        RoundedRectangle(cornerRadius: plate * 0.225 - inset, style: .continuous).path(in: frame.insetBy(dx: inset, dy: inset)).cgPath
    }
    let target = context(look.pixels)
    let scale = side / 1024

    target.saveGState()
    if look.pixels > 32 {
        target.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 24 * scale, color: CGColor(gray: 0, alpha: 0.45))
    }
    target.addPath(shape(inset: 0))
    target.setFillColor(CGColor(gray: 0.03, alpha: 1))
    target.fillPath()
    target.restoreGState()

    target.addPath(shape(inset: 0))
    target.clip()
    target.draw(image(of: withGlare(render(look))), in: CGRect(x: 0, y: 0, width: side, height: side))

    // A hairline on the edge, lit by the nearest half of the mic.
    let line = max(2.5 * scale, 0.5)
    target.addPath(shape(inset: 0))
    target.addPath(shape(inset: line))
    target.clip(using: .evenOdd)
    let colors = [CGColor(srgbRed: 1, green: 0.62, blue: 0.42, alpha: 0.42), CGColor(srgbRed: 0.9, green: 0.8, blue: 0.8, alpha: 0.13), CGColor(srgbRed: 0.42, green: 0.72, blue: 1, alpha: 0.30)]
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: [0, 0.5, 1])!
    target.drawLinearGradient(gradient, start: CGPoint(x: side / 2, y: frame.maxY), end: CGPoint(x: side / 2, y: frame.minY), options: [])
    return target.makeImage()!
}

func write(_ image: CGImage, to url: URL) throws {
    guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    try data.write(to: url)
}

// MARK: - Run

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: make-icon <output folder>\n".utf8))
    exit(64)
}
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("QuadCast Light-\(UUID().uuidString).iconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }

let names: [Int: [String]] = [
    16: ["16x16"], 32: ["16x16@2x", "32x32"], 64: ["32x32@2x"], 128: ["128x128"],
    256: ["128x128@2x", "256x256"], 512: ["256x256@2x", "512x512"], 1024: ["512x512@2x"],
]
for (pixels, files) in names {
    let picture = finished(.forSize(pixels))
    for file in files { try write(picture, to: iconset.appendingPathComponent("icon_\(file).png")) }
    if pixels == 1024 { try write(picture, to: output.appendingPathComponent("AppIcon-1024.png")) }
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["--convert", "icns", "--output", output.appendingPathComponent("AppIcon.icns").path, iconset.path]
try iconutil.run()
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
