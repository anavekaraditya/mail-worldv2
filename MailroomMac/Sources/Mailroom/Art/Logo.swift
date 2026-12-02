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

/// Plays once at launch: the door lights, the envelope flies in, the name appears. Click to skip.
struct Splash: View {
    var done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var leaving = false
    static let length = 1.9

    var body: some View {
        TimelineView(.animation) { tl in
            let t = reduceMotion ? 1 : min(1, tl.date.timeIntervalSince(start) / Self.length)
            VStack(spacing: 18) {
                Canvas { c, size in
                    c.withCGContext { g in g.translateBy(x: 0, y: size.height); g.scaleBy(x: 1, y: -1); Logo.draw(g, side: size.width, t: t) }
                }
                .frame(width: 260, height: 260)
                Text("MAILROOM").font(.title(34)).kerning(4).foregroundStyle(Color.paper)
                    .opacity(Double(max(0, min(1, (t - 0.7) / 0.2))))
                    .offset(y: CGFloat(max(0, 0.9 - t)) * 30)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(0x0B0003))
            .onChange(of: t >= 1) { if t >= 1 { finish(after: reduceMotion ? 0.6 : 0.35) } }
        }
        .opacity(leaving ? 0 : 1)
        .contentShape(Rectangle())
        .onTapGesture { finish(after: 0) }
        .accessibilityElement(children: .ignore).accessibilityLabel("Mailroom is opening")
        .accessibilityAddTraits(.isButton).accessibilityHint("Skips the opening")
    }

    private func finish(after delay: Double) {
        guard !leaving else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            withAnimation(.easeOut(duration: reduceMotion ? 0.2 : 0.45)) { leaving = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: done)
        }
    }
}
