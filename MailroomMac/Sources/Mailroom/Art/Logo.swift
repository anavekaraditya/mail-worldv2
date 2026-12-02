import AppKit
import ImageIO
import SwiftUI

/// The Mailroom mark, drawn as the app icon's scene: a corner of the office, a tall lit doorway,
/// and an envelope that has just come through it. `t` runs the opening animation from 0 to 1; at 1 it matches the icon.
enum Logo {
    private static func ease(_ x: CGFloat) -> CGFloat { let x = min(max(x, 0), 1); return x * x * (3 - 2 * x) }
    private static func span(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat { ease((t - a) / (b - a)) }
    private static func mix(_ a: CGPoint, _ b: CGPoint, _ k: CGFloat) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k) }

    /// Draws in a y-up context into a square of `side` points.
    static func draw(_ g: CGContext, side: CGFloat, t: CGFloat = 1) {
        g.saveGState(); defer { g.restoreGState() }
        g.scaleBy(x: side / 1024, y: side / 1024)
        // The scene is laid out in the generated artwork's own 1254-pixel, top-down space,
        // with its tile (22 to 1232) placed on the macOS icon grid (100 to 924).
        let k: CGFloat = 824 / 1210
        g.translateBy(x: 100 - 22 * k, y: 924 + 22 * k); g.scaleBy(x: k, y: -k)
        g.setLineJoin(.round); g.setLineCap(.round)
        let ink = cg(Palette.ink)
        func poly(_ pts: [(CGFloat, CGFloat)], _ fill: UInt32, _ a: CGFloat = 1) {
            g.beginPath(); g.addLines(between: pts.map { CGPoint(x: $0.0, y: $0.1) }); g.closePath(); g.setFillColor(cg(fill, a)); g.fillPath()
        }
        func line(_ pts: [(CGFloat, CGFloat)], _ w: CGFloat = 10, _ c: CGColor? = nil) {
            g.beginPath(); g.addLines(between: pts.map { CGPoint(x: $0.0, y: $0.1) }); g.setStrokeColor(c ?? ink); g.setLineWidth(w); g.strokePath()
        }

        let tile = CGPath(roundedRect: CGRect(x: 22, y: 22, width: 1210, height: 1210), cornerWidth: 230, cornerHeight: 230, transform: nil)
        g.saveGState(); g.addPath(tile); g.clip()
        let lights = 0.35 + 0.65 * span(t, 0, 0.3)
        // Ceiling, left wall, right wall.
        g.setFillColor(cg(0x3E040F)); g.fill(CGRect(x: 0, y: 0, width: 1254, height: 1254))
        poly([(0, 180), (600, 292), (1254, 110), (1254, 1254), (0, 1254)], 0x8E0A1E)
        poly([(600, 292), (1254, 110), (1254, 1254), (600, 1254)], 0x86091C)
        g.setFillColor(cg(0x0B0003, 0.55 * (1 - lights))); g.fill(CGRect(x: 0, y: 0, width: 1254, height: 1254))
        line([(60, 188), (600, 292), (1180, 130)]); line([(600, 292), (600, 905)])
        line([(1086, 878), (1254, 918)])

        // Doorway: a lit jamb, then the sky.
        poly([(780, 372), (1092, 268), (1092, 884), (780, 846)], 0xA30E27)
        g.saveGState()
        let sky = [(856, 392), (1086, 322), (1086, 852), (856, 828)] as [(CGFloat, CGFloat)]
        g.beginPath(); g.addLines(between: sky.map { CGPoint(x: $0.0, y: $0.1) }); g.closePath(); g.clip()
        g.setFillColor(cg(0x1D2A44)); g.fill(CGRect(x: 800, y: 250, width: 400, height: 700))
        g.setAlpha(0.2 + 0.8 * span(t, 0, 0.28))
        g.setFillColor(cg(0x2EB5EA)); g.fill(CGRect(x: 800, y: 250, width: 400, height: 700))
        g.setFillColor(cg(0xFBD97A)); g.fillEllipse(in: CGRect(x: 985, y: 405, width: 70, height: 70))
        g.setStrokeColor(ink); g.setLineWidth(4); g.strokeEllipse(in: CGRect(x: 985, y: 405, width: 70, height: 70))
        let cloud = CGMutablePath()
        cloud.addRoundedRect(in: CGRect(x: 884, y: 515, width: 118, height: 26), cornerWidth: 13, cornerHeight: 13)
        cloud.addEllipse(in: CGRect(x: 908, y: 488, width: 44, height: 44)); cloud.addEllipse(in: CGRect(x: 938, y: 496, width: 40, height: 38))
        g.addPath(cloud); g.setFillColor(cg(0xFFFFFF)); g.fillPath()
        g.restoreGState()
        line([(780, 372), (1092, 268), (1092, 884)]); line([(780, 372), (780, 846)]); line([(780, 372), (856, 392), (856, 828)], 6)

        // Daylight across the floor, reaching out as the door opens.
        let reach = span(t, 0.12, 0.55)
        let near1 = mix(CGPoint(x: 870, y: 840), CGPoint(x: 95, y: 1060), reach), near2 = mix(CGPoint(x: 1080, y: 852), CGPoint(x: 620, y: 1200), reach)
        let flare = span(t, 0.76, 0.84) - span(t, 0.84, 1) * 0.6
        g.beginPath(); g.addLines(between: [CGPoint(x: 856, y: 828), CGPoint(x: 1086, y: 852), near2, near1]); g.closePath()
        g.setFillColor(cg(0xFF8AA2)); g.fillPath()
        if flare > 0 {
            g.beginPath(); g.addLines(between: [CGPoint(x: 856, y: 828), CGPoint(x: 1086, y: 852), near2, near1]); g.closePath()
            g.setFillColor(cg(0xFFFFFF, 0.25 * flare)); g.fillPath()
        }

        // Envelope: comes out of the doorway small and far, and glides to the front.
        let fly = span(t, 0.28, 0.8)
        let from = CGPoint(x: 975, y: 610), to = CGPoint(x: 662, y: 762), via = CGPoint(x: 820, y: 560)
        let u = 1 - fly
        let pos = CGPoint(x: u * u * from.x + 2 * u * fly * via.x + fly * fly * to.x, y: u * u * from.y + 2 * u * fly * via.y + fly * fly * to.y)
        let land = span(t, 0.78, 0.83) - span(t, 0.83, 0.92)
        let size = 0.18 + 0.82 * fly
        // Speed lines trail behind it, then rest in the doorway as in the icon.
        let trail = t >= 1 ? 1 : span(t, 0.3, 0.45)
        for (i, l) in [((900, 625), (1032, 585)), ((902, 680), (1016, 642)), ((906, 735), (996, 702))].enumerated() where trail > 0 {
            let a = CGPoint(x: l.0.0, y: l.0.1), b = CGPoint(x: l.1.0, y: l.1.1)
            let shift = (1 - fly) * 40 * CGFloat(i + 1)
            line([(a.x + shift, a.y), (a.x + shift + (b.x - a.x) * trail, a.y + (b.y - a.y) * trail)], 14, cg(0xFFFFFF, 0.95))
        }
        guard fly > 0 else { g.restoreGState(); g.addPath(tile); g.setStrokeColor(ink); g.setLineWidth(30); g.strokePath(); return }
        g.saveGState()
        g.translateBy(x: pos.x, y: pos.y)
        g.rotate(by: -0.19 + (1 - fly) * 0.5 + sin(t * 40) * 0.06 * (1 - fly))
        g.scaleBy(x: size * (1 + land * 0.1), y: size * (1 - land * 0.14))
        g.setAlpha(span(t, 0.28, 0.36))
        let body = CGPath(roundedRect: CGRect(x: -215, y: -132, width: 430, height: 264), cornerWidth: 20, cornerHeight: 20, transform: nil)
        g.addPath(body); g.setFillColor(cg(0xFBF0E7)); g.fillPath()
        g.addPath(body); g.setStrokeColor(ink); g.setLineWidth(12); g.strokePath()
        line([(-205, -118), (0, 12), (205, -118)], 7); line([(-205, 122), (-40, -2)], 7); line([(205, 122), (40, -2)], 7)
        let seal = CGMutablePath()
        for i in 0...64 { let a = CGFloat(i) / 64 * 2 * .pi, r = 60 + 4 * sin(a * 7); let p = CGPoint(x: cos(a) * r + 8, y: sin(a) * r + 8); i == 0 ? seal.move(to: p) : seal.addLine(to: p) }
        seal.closeSubpath()
        g.addPath(seal); g.setFillColor(cg(0x2EB5EA)); g.fillPath()
        g.addPath(seal); g.setStrokeColor(ink); g.setLineWidth(7); g.strokePath()
        g.restoreGState()
        g.restoreGState()
        g.addPath(tile); g.setStrokeColor(ink); g.setLineWidth(30); g.strokePath()
    }

    static func image(_ px: Int, t: CGFloat = 1) -> CGImage {
        let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        draw(ctx, side: CGFloat(px), t: t)
        return ctx.makeImage()!
    }

    /// Fits a supplied square artwork to the macOS icon grid. The background around the tile is
    /// traced in from the edges and made clear, stopping at the tile's ink outline, then the standard margin is added.
    static func fitted(_ art: CGImage, _ px: Int) -> CGImage {
        let w = art.width, h = art.height
        let buf = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        buf.draw(art, in: CGRect(x: 0, y: 0, width: w, height: h))
        let p = buf.data!.bindMemory(to: UInt8.self, capacity: w * h * 4)
        func light(_ i: Int) -> Bool { Int(p[i * 4]) + Int(p[i * 4 + 1]) + Int(p[i * 4 + 2]) >= 330 }
        var seen = [Bool](repeating: false, count: w * h), stack: [Int] = []
        for x in 0..<w { stack += [x, (h - 1) * w + x] }
        for y in 0..<h { stack += [y * w, y * w + w - 1] }
        var minX = w, maxX = 0, minY = h, maxY = 0
        while let i = stack.popLast() {
            guard !seen[i] else { continue }
            seen[i] = true
            guard light(i) else { let x = i % w, y = i / w; minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y); continue }
            for k in 0..<4 { p[i * 4 + k] = 0 }
            let x = i % w
            if x > 0 { stack.append(i - 1) }; if x < w - 1 { stack.append(i + 1) }
            if i >= w { stack.append(i - w) }; if i < w * (h - 1) { stack.append(i + w) }
        }
        let clean = buf.makeImage()!
        let box = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
        let out = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        out.interpolationQuality = .high
        let k = CGFloat(px) * 824 / 1024 / max(box.width, box.height), inset = CGFloat(px) * 100 / 1024
        // Context rows here run bottom-up, matching the buffer, so the box needs no flip.
        out.draw(clean, in: CGRect(x: inset - box.minX * k, y: inset - box.minY * k, width: CGFloat(w) * k, height: CGFloat(h) * k))
        return out.makeImage()!
    }

    /// Writes an .iconset folder that iconutil turns into the app icon, from supplied artwork or the drawn mark.
    static func iconset(_ folder: URL, from art: URL? = nil) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let source = try art.map { u -> CGImage in
            guard let s = CGImageSourceCreateWithURL(u as CFURL, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil) else { throw CocoaError(.fileReadCorruptFile) }
            return i
        }
        for s in [16, 32, 128, 256, 512] {
            for k in [1, 2] {
                let rep = NSBitmapImageRep(cgImage: source.map { fitted($0, s * k) } ?? image(s * k))
                try rep.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent("icon_\(s)x\(s)\(k == 2 ? "@2x" : "").png"))
            }
        }
    }
}

/// Plays at launch. The door lights, the envelope flies in and the name types out. Then the view steps into the logo's
/// little room and hands over to the office, which comes in from a little farther away, so one room becomes the other.
/// Later launches the same day play a shorter version. Click to skip.
struct Splash: View {
    /// When each part runs, in seconds since the opening started.
    struct Clock {
        var quick = false, calm = false
        static let full = 1.9, leave = 0.9
        /// Where the logo's own animation starts. The quick version joins it as the envelope comes through the door, and runs faster.
        var from: Double { calm ? 1 : quick ? 0.3 : 0 }
        var intro: Double { calm ? 0 : quick ? Self.full * 0.7 / 1.6 : Self.full }
        var leaves: Double { intro + (calm ? 0.5 : 0.3) }
        var leave: Double { calm ? 0.35 : Self.leave }
        func t(_ e: Double) -> Double { intro == 0 ? 1 : from + (1 - from) * min(1, e / intro) }
        func x(_ e: Double, leftAt: Double) -> Double { min(max((e - leftAt) / leave, 0), 1) }
    }

    var leaving: () -> Void = {}
    var done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("openedAt") private var openedAt = 0.0
    @State private var start = Date()
    @State private var clock: Clock?
    @State private var leftAt: Double?
    @State private var told = false
    @State private var finished = false

    var body: some View {
        TimelineView(.animation(paused: finished)) { tl in
            let c = clock ?? Clock(calm: reduceMotion)
            let e = tl.date.timeIntervalSince(start), at = leftAt ?? c.leaves
            let x = c.x(e, leftAt: at)
            Frame(t: c.t(e), x: x, calm: c.calm)
                .onChange(of: e >= at) { _, now in if now { begin() } }
                .onChange(of: x >= 1) { _, now in if now, !finished { finished = true; done() } }
        }
        .contentShape(Rectangle())
        .onTapGesture { guard !told else { return }; leftAt = Date().timeIntervalSince(start); begin() }
        .allowsHitTesting(!told)
        .onAppear {
            let now = Date().timeIntervalSince1970
            clock = Clock(quick: now - openedAt < 8 * 3600, calm: reduceMotion)
            openedAt = now; start = Date()
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Mailroom is opening")
        .accessibilityAddTraits(.isButton).accessibilityHint("Skips the opening")
    }

    private func begin() { guard !told else { return }; told = true; leaving() }

    /// One moment of the opening: `t` runs the logo, `x` the step into the office, both 0 to 1.
    struct Frame: View {
        var t: Double, x: Double, calm = false
        static let side: CGFloat = 260
        /// Where the view heads as it steps in: the icon's doorway, as a share of the icon from its top left. The office lies through it.
        static let focus = CGPoint(x: 0.65, y: 0.45)
        /// The icon's artwork and its doorway, in its own 1024-pixel, top-down space.
        static let art: CGImage? = {
            let packaged = Bundle.main.url(forResource: "Mailroom", withExtension: "icns")
            // Builds run from the source tree read the artwork the package is made from.
            let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../AppIcon-v5.png").standardized
            for u in [packaged, source].compactMap({ $0 }) {
                var r = CGRect(x: 0, y: 0, width: 1024, height: 1024)
                if let c = NSImage(contentsOf: u)?.cgImage(forProposedRect: &r, context: nil, hints: nil) { return c }
            }
            return nil
        }()
        static let door = CGRect(x: 520, y: 225, width: 292, height: 472)
        /// The doorway's sky, taken from the artwork's own blue pixels, so its light stops exactly at the envelope in front of it.
        static let sky: CGImage? = {
            guard let art else { return nil }
            let n = 1024, rgb = CGColorSpace(name: CGColorSpace.sRGB)!
            guard let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                  let m = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
            c.draw(art, in: CGRect(x: 0, y: 0, width: n, height: n))
            let p = c.data!.bindMemory(to: UInt8.self, capacity: n * n * 4), q = m.data!.bindMemory(to: UInt8.self, capacity: n * n)
            // Rows run from the top in both buffers, matching `door`.
            for y in Int(door.minY)..<Int(door.maxY) {
                for x in Int(door.minX)..<Int(door.maxX) {
                    let i = (y * n + x) * 4, blue = Int(p[i + 2]) - Int(p[i])
                    q[y * n + x] = UInt8(min(255, max(0, (blue - 70) * 3)))
                }
            }
            return m.makeImage()
        }()
        /// The tile fills this share of the artwork, so the icon is drawn a little larger than `side` to make the tile `side` wide.
        static let tile: CGFloat = 910 / 1024

        /// A smooth rise to 1 that overshoots slightly before it rests.
        private static func settle(_ v: Double) -> Double { let v = min(max(v, 0), 1); let c = 1.9; return 1 + (c + 1) * pow(v - 1, 3) + c * pow(v - 1, 2) }

        /// Draws the icon into a y-up square of `side`, its doorway lighting up as `t` runs.
        static func icon(_ g: CGContext, side: CGFloat, t: Double) {
            let full = side / tile, inset = (full - side) / 2
            let box = CGRect(x: -inset, y: -inset, width: full, height: full)
            if let art { g.interpolationQuality = .high; g.draw(art, in: box) }
            else { Logo.draw(g, side: side, t: t) }
            // Daylight swells in the doorway, then settles to the icon's own blue.
            let glow = ease((t - 0.3) / 0.18) - ease((t - 0.55) / 0.3)
            guard let sky, glow > 0 else { return }
            g.saveGState()
            g.clip(to: box, mask: sky)
            g.setFillColor(cg(0xFFFFFF, 0.55 * glow)); g.fill(box)
            g.restoreGState()
        }

        private static func ease(_ v: Double) -> Double { let v = min(max(v, 0), 1); return v * v * (3 - 2 * v) }

        /// Types out one letter at a time, like the room's dot-matrix signs. One run of text, so the face's letters join as it designs them.
        private static func name(_ t: Double) -> Text {
            "MAILROOM".enumerated().reduce(Text("")) { line, l in
                line + Text(String(l.element)).foregroundColor(Color.paper.opacity(ease((t - 0.66 - Double(l.offset) * 0.03) / 0.08)))
            }
        }

        var body: some View {
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height, side = Self.side
                let logo = CGRect(x: w / 2 - side / 2, y: h / 2 - side / 2 - 34, width: side, height: side)
                // Grows until the logo's room is far wider than the window, so its edges leave before it has faded.
                let reach = max(w, h) * 2.2 / side
                let grow = calm ? 1 : 1 + (reach - 1) * pow(x, 1.6)
                ZStack {
                    // The icon is nearly gone before the room shows through, so the two are never both half there.
                    Color(0x0B0003).opacity(1 - Self.ease((x - 0.1) / 0.45))
                    Canvas { c, _ in
                        c.withCGContext { g in
                            let f = CGPoint(x: logo.minX + Self.focus.x * side, y: logo.minY + Self.focus.y * side)
                            g.translateBy(x: f.x, y: f.y); g.scaleBy(x: grow, y: grow); g.translateBy(x: -f.x, y: -f.y)
                            // Rises into place with a little overshoot.
                            let k = calm ? 1 : Self.ease(t / 0.38), pop = calm ? 1 : 0.88 + 0.12 * Self.settle(t / 0.42)
                            g.translateBy(x: logo.midX, y: logo.midY + (1 - k) * 14); g.scaleBy(x: pop, y: -pop); g.translateBy(x: -side / 2, y: -side / 2)
                            g.setAlpha(k)
                            Self.icon(g, side: side, t: calm ? 1 : t)
                        }
                    }
                    .opacity(calm ? 1 - Self.ease(x / 0.6) : 1 - Self.ease((x - 0.02) / 0.3))
                    // Semibold: at this size the face's bolder weights show seams where its dot shapes overlap.
                    Self.name(t).font(DisplayFont.ready ? .custom(DisplayFont.family, size: 46).weight(.semibold) : .title(34)).kerning(4)
                    .position(x: w / 2, y: logo.maxY + 42)
                    .opacity(1 - Self.ease(x / 0.3)).offset(y: 14 * x)
                }
            }
        }
    }
}
