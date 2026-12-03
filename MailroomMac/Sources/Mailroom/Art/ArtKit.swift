import AppKit
import SpriteKit
import MailroomCore

enum Palette {
    static let black: UInt32 = 0x1A0206, crimson: UInt32 = 0x8E0A1E, lit: UInt32 = 0xC2324A
    static let paper: UInt32 = 0xEFE9E4, desk: UInt32 = 0xA58D86, sky: UInt32 = 0x35B8E8, ink: UInt32 = 0x1B0A10
}

func cg(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}
func shade(_ hex: UInt32, _ k: CGFloat) -> UInt32 {
    func f(_ s: UInt32) -> UInt32 { UInt32(max(0, min(255, CGFloat(hex >> s & 255) * k))) << s }
    return f(16) | f(8) | f(0)
}

/// 2:1 isometric space. +c runs down-right, +r runs down-left, z is up.
enum Iso {
    static let w: CGFloat = 128, h: CGFloat = 64
    /// Callable projection, so drawings can write q(c, r, z) and still omit z.
    struct Projection { func callAsFunction(_ c: CGFloat, _ r: CGFloat, _ z: CGFloat = 0) -> CGPoint { Iso.p(c, r, z) } }
    static let q = Projection()
    static func p(_ c: CGFloat, _ r: CGFloat, _ z: CGFloat = 0) -> CGPoint { CGPoint(x: (c - r) * w / 2, y: -(c + r) * h / 2 + z) }
    static func p(_ t: Tile) -> CGPoint { p(CGFloat(t.c) + 0.5, CGFloat(t.r) + 0.5) }
    static func tile(_ q: CGPoint) -> Tile {
        let a = q.x / (w / 2), b = -q.y / (h / 2)
        return Tile(Int(floor((a + b) / 2)), Int(floor((b - a) / 2)))
    }
    static func z(_ q: CGPoint) -> CGFloat { 1000 - q.y }
}

/// Ink-outlined drawing in isometric space.
struct Pen {
    let g: CGContext
    var line: CGFloat = 2.2

    func poly(_ pts: [CGPoint], _ fill: CGColor?, stroke: CGColor? = cg(Palette.ink), width: CGFloat? = nil) {
        g.beginPath(); g.addLines(between: pts); g.closePath()
        paint(fill, stroke, width)
    }
    func path(_ p: CGPath, _ fill: CGColor?, stroke: CGColor? = cg(Palette.ink), width: CGFloat? = nil) {
        g.beginPath(); g.addPath(p); paint(fill, stroke, width)
    }
    private func paint(_ fill: CGColor?, _ stroke: CGColor?, _ width: CGFloat?) {
        g.setLineWidth(width ?? line); g.setLineJoin(.round); g.setLineCap(.round)
        if let fill { g.setFillColor(fill) }
        if let stroke { g.setStrokeColor(stroke) }
        switch (fill, stroke) {
        case (nil, nil): g.beginPath()
        case (_?, nil): g.fillPath()
        case (nil, _?): g.strokePath()
        default: g.drawPath(using: .fillStroke)
        }
    }
    func stroke(_ pts: [CGPoint], _ color: CGColor = cg(Palette.ink), _ width: CGFloat = 2) {
        g.beginPath(); g.addLines(between: pts); paint(nil, color, width)
    }
    /// Top, left-facing (+r) and right-facing (+c) sides of a box.
    func box(_ c0: CGFloat, _ r0: CGFloat, _ c1: CGFloat, _ r1: CGFloat, _ z0: CGFloat, _ z1: CGFloat, _ hex: UInt32) {
        let q = Iso.q
        poly([q(c0, r1, z0), q(c1, r1, z0), q(c1, r1, z1), q(c0, r1, z1)], cg(shade(hex, 0.80)))
        poly([q(c1, r0, z0), q(c1, r1, z0), q(c1, r1, z1), q(c1, r0, z1)], cg(shade(hex, 0.58)))
        poly([q(c0, r0, z1), q(c1, r0, z1), q(c1, r1, z1), q(c0, r1, z1)], cg(hex))
    }
}

/// Draws once at 3x and caches. Origin of every drawing is `anchor` inside `size`.
enum ArtKit {
    private static var cache: [String: SKTexture] = [:]
    static let scale: CGFloat = 3

    static func image(_ size: CGSize, anchor: CGPoint, scale: CGFloat = ArtKit.scale, _ draw: (Pen) -> Void) -> CGImage {
        let g = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        g.scaleBy(x: scale, y: scale); g.translateBy(x: anchor.x, y: anchor.y)
        draw(Pen(g: g))
        return g.makeImage()!
    }
    static func sprite(_ key: String, _ size: CGSize, anchor: CGPoint, scale: CGFloat = ArtKit.scale, _ draw: (Pen) -> Void) -> SKSpriteNode {
        let t = cache[key] ?? {
            let t = SKTexture(cgImage: image(size, anchor: anchor, scale: scale, draw))
            t.usesMipmaps = true; cache[key] = t; return t
        }()
        let s = SKSpriteNode(texture: t, size: size)
        s.anchorPoint = CGPoint(x: anchor.x / size.width, y: anchor.y / size.height)
        return s
    }

    /// Soft radial glow, tinted by the caller.
    static func glow(_ hex: UInt32, _ radius: CGFloat, _ alpha: CGFloat) -> SKSpriteNode {
        let s = sprite("glow\(hex)-\(radius)", CGSize(width: radius * 2, height: radius * 2), anchor: CGPoint(x: radius, y: radius), scale: 1) { pen in
            let grad = CGGradient(colorsSpace: nil, colors: [cg(hex, 1), cg(hex, 0.35), cg(hex, 0)] as CFArray, locations: [0, 0.4, 1])!
            pen.g.drawRadialGradient(grad, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: radius, options: [])
        }
        s.alpha = alpha; s.blendMode = .add
        return s
    }

    // MARK: Furniture. Local origin is the back corner of the desk's first tile.
    static func shadow() -> SKSpriteNode {
        sprite("shadow", CGSize(width: 340, height: 230), anchor: CGPoint(x: 150, y: 170), scale: 1.5) { pen in
            let q = Iso.q
            pen.g.setShadow(offset: .zero, blur: 14, color: cg(0x120004, 0.9))
            pen.poly([q(0.05, 0.15, 0), q(1.95, 0.15, 0), q(2.1, 1.05, 0), q(0.25, 1.25, 0)], cg(0x120004, 0.55), stroke: nil)
        }
    }

    static func desk() -> SKSpriteNode {
        sprite("desk", CGSize(width: 280, height: 230), anchor: CGPoint(x: 100, y: 150)) { pen in
            let q = Iso.q, d = Palette.desk
            func leg(_ c: CGFloat, _ r: CGFloat) { pen.box(c, r, c + 0.07, r + 0.07, 0, 58, 0xD6C8C1) }
            leg(1.88, 0.1)
            // Modesty panel sits back under the top so the legs read in front.
            pen.poly([q(0.12, 0.8, 16), q(1.85, 0.8, 16), q(1.85, 0.8, 58), q(0.12, 0.8, 58)], cg(shade(d, 0.80)))
            pen.poly([q(1.85, 0.2, 16), q(1.85, 0.8, 16), q(1.85, 0.8, 58), q(1.85, 0.2, 58)], cg(shade(d, 0.52)))
            pen.poly([q(0.12, 0.8, 49), q(1.85, 0.8, 49), q(1.85, 0.8, 58), q(0.12, 0.8, 58)], cg(0x2A0A12, 0.4), stroke: nil)
            leg(0.05, 0.88); leg(1.88, 0.88)
            pen.box(0, 0.05, 2, 1, 58, 64, 0xE2D8D1)
            pen.stroke([q(0.06, 0.95, 64), q(1.94, 0.95, 64)], cg(0xFFFFFF, 0.5), 1)
        }
    }

    /// Flat panel seen from behind, with a slim tower. Local origin matches the desk.
    static func computer() -> SKSpriteNode {
        sprite("computer", CGSize(width: 280, height: 260), anchor: CGPoint(x: 100, y: 130)) { pen in
            let q = Iso.q, z: CGFloat = 64, w = Palette.paper
            pen.box(0.16, 0.3, 0.36, 0.8, z, z + 46, 0xDDD3CE)
            for i in 0..<3 { pen.stroke([q(0.21, 0.8, z + 38 - CGFloat(i) * 6), q(0.31, 0.8, z + 38 - CGFloat(i) * 6)], cg(Palette.ink), 1.3) }
            pen.path(CGPath(ellipseIn: CGRect(x: q(0.26, 0.8, z + 10).x - 2, y: q(0.26, 0.8, z + 10).y - 2, width: 4, height: 4), transform: nil), cg(0x8E0A1E), width: 1)
            // stand
            pen.box(0.62, 0.36, 1.02, 0.72, z, z + 4, 0xCFC3BD)
            pen.box(0.76, 0.46, 0.88, 0.56, z + 4, z + 24, 0xC2B5AF)
            // display back
            pen.box(0.44, 0.42, 1.2, 0.52, z + 18, z + 66, w)
            pen.poly([q(0.52, 0.52, z + 25), q(1.12, 0.52, z + 25), q(1.12, 0.52, z + 60), q(0.52, 0.52, z + 60)], cg(shade(w, 0.70)), width: 1.4)
            pen.poly([q(0.70, 0.52, z + 32), q(0.94, 0.52, z + 32), q(0.94, 0.52, z + 46), q(0.70, 0.52, z + 46)], cg(shade(w, 0.6)), width: 1.2)
            // cable
            let cable = CGMutablePath(); cable.move(to: q(0.36, 0.7, z + 12))
            cable.addCurve(to: q(0.74, 0.5, z + 8), control1: CGPoint(x: q(0.36, 1.0, z).x, y: q(0.36, 1.0, z).y), control2: q(0.6, 0.98, z))
            pen.path(cable, nil, width: 1.7)
            // keyboard, partly hidden behind the display
            pen.box(1.12, 0.14, 1.56, 0.34, z, z + 3, 0xD9CEC8)
        }
    }

    static func mug(_ accent: UInt32) -> SKSpriteNode {
        sprite("mug\(accent)", CGSize(width: 30, height: 34), anchor: CGPoint(x: 13, y: 5)) { pen in
            pen.path(CGPath(ellipseIn: CGRect(x: 6, y: 3, width: 10, height: 11), transform: nil), nil, width: 2)
            let b = CGMutablePath(); b.move(to: CGPoint(x: -8, y: 16)); b.addLine(to: CGPoint(x: -7, y: 1))
            b.addQuadCurve(to: CGPoint(x: 7, y: 1), control: CGPoint(x: 0, y: -4)); b.addLine(to: CGPoint(x: 8, y: 16)); b.closeSubpath()
            pen.path(b, cg(accent))
            pen.path(CGPath(ellipseIn: CGRect(x: -8, y: 12, width: 16, height: 8), transform: nil), cg(0x3A1A14), width: 1.6)
        }
    }

    /// Stack height shows how many emails are open.
    static func papers(_ count: Int) -> SKSpriteNode {
        let level = count == 0 ? 0 : min(6, 1 + count / 3)
        return sprite("papers\(level)", CGSize(width: 120, height: 150), anchor: CGPoint(x: 50, y: 70)) { pen in
            guard level > 0 else { return }
            let q = Iso.q, top = CGFloat(level) * 7
            if level == 1 {
                pen.poly([q(0, 0.02), q(0.42, 0.02), q(0.46, 0.42), q(0.04, 0.42)], cg(0xF7F3EF))
            } else {
                pen.box(0, 0, 0.44, 0.44, 0, top, 0xF4EEE9)
                var z: CGFloat = 4
                while z < top { pen.stroke([q(0, 0.44, z), q(0.44, 0.44, z), q(0.44, 0, z)], cg(0x6B5550, 0.55), 0.8); z += 3.5 }
            }
            for i in 0..<3 { let r = 0.12 + CGFloat(i) * 0.09; pen.stroke([q(0.08, r, top * (level == 1 ? 0 : 1)), q(0.34, r, top * (level == 1 ? 0 : 1))], cg(0x8E6A66), 1.1) }
        }
    }

    static func lamp(on: Bool) -> SKSpriteNode {
        sprite("lamp\(on)", CGSize(width: 60, height: 80), anchor: CGPoint(x: 26, y: 8)) { pen in
            pen.path(CGPath(ellipseIn: CGRect(x: -11, y: -5, width: 22, height: 11), transform: nil), cg(0x4A3438))
            pen.stroke([CGPoint(x: 0, y: 2), CGPoint(x: -9, y: 26), CGPoint(x: 7, y: 50)], cg(Palette.ink), 4)
            pen.poly([CGPoint(x: -2, y: 55), CGPoint(x: 12, y: 58), CGPoint(x: 26, y: 36), CGPoint(x: 4, y: 33)], cg(on ? 0xFF5A4A : 0x5A4448))
            pen.path(CGPath(ellipseIn: CGRect(x: 4, y: 30, width: 22, height: 9), transform: nil), cg(on ? 0xFFE9C8 : 0x2A1418), width: 1.6)
        }
    }

    static func chair() -> SKSpriteNode {
        sprite("chair", CGSize(width: 110, height: 130), anchor: CGPoint(x: 55, y: 20)) { pen in
            pen.stroke([CGPoint(x: 4, y: 4), CGPoint(x: 4, y: 30)], cg(Palette.ink), 6)
            pen.stroke([CGPoint(x: -16, y: 0), CGPoint(x: 4, y: 8), CGPoint(x: 24, y: -2)], cg(Palette.ink), 5)
            let back = CGPath(roundedRect: CGRect(x: -14, y: 26, width: 50, height: 58), cornerWidth: 16, cornerHeight: 16, transform: nil)
            pen.path(back, cg(0x54434B))
            pen.path(CGPath(roundedRect: CGRect(x: -6, y: 36, width: 32, height: 38), cornerWidth: 10, cornerHeight: 10, transform: nil), cg(0x6B5860), width: 1.4)
        }
    }

    static func bin(full: Bool) -> SKSpriteNode {
        sprite("bin\(full)", CGSize(width: 70, height: 90), anchor: CGPoint(x: 35, y: 12)) { pen in
            let b = CGMutablePath(); b.move(to: CGPoint(x: -21, y: 48)); b.addLine(to: CGPoint(x: -17, y: 4))
            b.addQuadCurve(to: CGPoint(x: 17, y: 4), control: CGPoint(x: 0, y: -10)); b.addLine(to: CGPoint(x: 21, y: 48)); b.closeSubpath()
            pen.path(b, cg(0x7B5A5C))
            let half = CGMutablePath(); half.move(to: CGPoint(x: 5, y: 46)); half.addLine(to: CGPoint(x: 5, y: -2)); half.addQuadCurve(to: CGPoint(x: 17, y: 4), control: CGPoint(x: 13, y: 0)); half.addLine(to: CGPoint(x: 21, y: 48)); half.closeSubpath()
            pen.path(half, cg(0x2A0A12, 0.35), stroke: nil)
            pen.path(CGPath(ellipseIn: CGRect(x: -21, y: 39, width: 42, height: 18), transform: nil), cg(0x33151B))
            if full { for (x, y, s) in [(-9.0, 46.0, 16.0), (7, 45, 17), (-1, 55, 16)] as [(CGFloat, CGFloat, CGFloat)] { ball(pen, x, y, s) } }
        }
    }
    private static func ball(_ pen: Pen, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat) {
        pen.poly((0..<7).map { i in let a = CGFloat(i) / 7 * 2 * .pi, k = s / 2 * (i % 2 == 0 ? 1.05 : 0.85); return CGPoint(x: x + cos(a) * k, y: y + sin(a) * k * 0.85) }, cg(0xEBDDD6), width: 1.5)
        pen.stroke([CGPoint(x: x - s * 0.2, y: y + 1), CGPoint(x: x + 1, y: y - s * 0.15), CGPoint(x: x + s * 0.25, y: y + s * 0.15)], cg(0x7A5B58), 1)
    }
    static func litter(_ crumpled: Bool) -> SKSpriteNode {
        sprite("litter\(crumpled)", CGSize(width: 80, height: 50), anchor: CGPoint(x: 40, y: 25)) { pen in
            if crumpled { ball(pen, 0, 4, 15) } else {
                let q = Iso.q
                pen.poly([q(-0.2, -0.12), q(0.2, -0.2), q(0.22, 0.16), q(-0.16, 0.24)], cg(0xCBA7A4, 0.85), width: 1.2)
                for i in 0..<3 { let r = -0.06 + CGFloat(i) * 0.09; pen.stroke([q(-0.1, r), q(0.12, r - 0.04)], cg(0x8E4A50), 1) }
            }
        }
    }

    static func envelope() -> SKSpriteNode {
        sprite("envelope", CGSize(width: 50, height: 40), anchor: CGPoint(x: 25, y: 20)) { pen in
            pen.poly([CGPoint(x: -18, y: -12), CGPoint(x: 18, y: -12), CGPoint(x: 18, y: 12), CGPoint(x: -18, y: 12)], cg(Palette.paper))
            pen.stroke([CGPoint(x: -18, y: 12), CGPoint(x: 0, y: -2), CGPoint(x: 18, y: 12)])
            pen.path(CGPath(ellipseIn: CGRect(x: -4, y: -5, width: 8, height: 8), transform: nil), cg(Palette.sky), width: 1.2)
        }
    }
}
