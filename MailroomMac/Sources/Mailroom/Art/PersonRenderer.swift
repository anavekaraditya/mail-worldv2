import AppKit
import SpriteKit
import MailroomCore

enum Pose: String, CaseIterable { case seated, dozing, blink, frontA, frontB, backA, backB }

/// Builds any person from parts. Used by both the office and the creator preview.
enum PersonRenderer {
    static let size = CGSize(width: 130, height: 190)
    static let anchor = CGPoint(x: 65, y: 14)

    static func sprite(_ look: Look, _ pose: Pose) -> SKSpriteNode {
        ArtKit.sprite("person-\(look.skin)-\(look.hair)-\(look.hairColor)-\(look.outfit)-\(look.accent)-\(look.accessory)-\(pose)", size, anchor: anchor) { draw($0, look, pose) }
    }
    static func image(_ look: Look, _ pose: Pose) -> NSImage {
        NSImage(cgImage: ArtKit.image(size, anchor: anchor) { draw($0, look, pose) }, size: size)
    }

    private static func rr(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: min(r, w / 2), cornerHeight: min(r, h / 2), transform: nil)
    }
    private static func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath { CGPath(ellipseIn: CGRect(x: x, y: y, width: w, height: h), transform: nil) }
    private static func curve(_ a: CGPoint, _ c: CGPoint, _ b: CGPoint) -> CGPath { let p = CGMutablePath(); p.move(to: a); p.addQuadCurve(to: b, control: c); return p }
    private static func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    static func draw(_ pen: Pen, _ look: Look, _ pose: Pose) {
        let back = pose == .backA || pose == .backB
        let seated = pose == .seated || pose == .dozing || pose == .blink
        let step: CGFloat = pose == .frontA || pose == .backA ? 1 : -1
        let cloth = look.accent, dark = shade(cloth, 0.72)
        if !seated {
            for side in [-1, 1] as [CGFloat] {
                let lift = side == step ? 7.0 : 0
                pen.path(rr(side * 10 - 8, lift + 6, 16, 32, 6), cg(0x3A2A34))
                pen.path(rr(side * 10 - 11, lift, 20, 11, 5), cg(0x241218))
            }
        }
        let y0: CGFloat = seated ? 18 : 32
        if look.hair == .long { pen.path(rr(-34, y0 + 18, 68, 78, 26), cg(shade(look.hairColor, 0.85))) }
        // Torso: soft trapezoid.
        let torso = CGMutablePath()
        torso.move(to: pt(-23, y0)); torso.addLine(to: pt(23, y0))
        torso.addCurve(to: pt(12, y0 + 46), control1: pt(25, y0 + 26), control2: pt(22, y0 + 44))
        torso.addLine(to: pt(-12, y0 + 46))
        torso.addCurve(to: pt(-23, y0), control1: pt(-22, y0 + 44), control2: pt(-25, y0 + 26)); torso.closeSubpath()
        pen.path(torso, cg(look.outfit == .overalls ? 0xD9CEC8 : cloth))
        pen.g.saveGState(); pen.g.addPath(torso); pen.g.clip()
        pen.poly([pt(9, y0 - 2), pt(30, y0 - 2), pt(30, y0 + 50), pt(15, y0 + 50)], cg(0x1B0A10, 0.18), stroke: nil)
        if !back { clothes(pen, look, y0, dark) }
        pen.g.restoreGState()
        pen.path(torso, nil)
        // Arms
        let sleeve = look.outfit == .overalls ? 0xD9CEC8 : cloth
        if seated {
            let drop: CGFloat = pose == .dozing ? -3 : 0
            pen.path(curve(pt(20, y0 + 36), pt(32, y0 + 14), pt(10, y0 + 10 + drop)), nil, width: 17)
            pen.path(curve(pt(20, y0 + 36), pt(32, y0 + 14), pt(10, y0 + 10 + drop)), nil, stroke: cg(shade(sleeve, 0.86)), width: 13)
            pen.path(curve(pt(-18, y0 + 36), pt(-32, y0 + 16), pt(-18, y0 + 9 + drop)), nil, width: 17)
            pen.path(curve(pt(-18, y0 + 36), pt(-32, y0 + 16), pt(-18, y0 + 9 + drop)), nil, stroke: cg(sleeve), width: 13)
            for x in [-14, 6] as [CGFloat] { pen.path(oval(x - 7, y0 + 3 + drop, 14, 12), cg(look.skin)) }
        } else {
            for side in [-1, 1] as [CGFloat] {
                let s = side * step * 6
                let hand = pt(side * 26, y0 + 8 + s)
                pen.path(oval(hand.x - 6, hand.y - 7, 12, 12), cg(look.skin))
                pen.path(curve(pt(side * 18, y0 + 38), pt(side * 30, y0 + 28), pt(hand.x, hand.y + 6)), nil, width: 17)
                pen.path(curve(pt(side * 18, y0 + 38), pt(side * 30, y0 + 28), pt(hand.x, hand.y + 6)), nil, stroke: cg(sleeve), width: 13)
            }
        }
        pen.g.saveGState()
        pen.g.translateBy(x: pose == .dozing ? -5 : 0, y: y0 + 72 + (pose == .dozing ? -7 : 0))
        if pose == .dozing { pen.g.rotate(by: 0.2) }
        head(pen, look, back: back, pose: pose)
        pen.g.restoreGState()
    }

    private static func clothes(_ pen: Pen, _ look: Look, _ y: CGFloat, _ dark: UInt32) {
        switch look.outfit {
        case .hoodie:
            pen.path(curve(pt(-17, y + 42), pt(-3, y + 26), pt(13, y + 42)), nil, width: 1.8)
            pen.stroke([pt(-7, y + 33), pt(-8, y + 22)], cg(Palette.ink), 1.5); pen.stroke([pt(2, y + 33), pt(2, y + 21)], cg(Palette.ink), 1.5)
            pen.path(rr(-16, y + 4, 26, 14, 5), cg(dark), width: 1.5)
        case .shirt:
            pen.poly([pt(-14, y + 48), pt(-3, y + 34), pt(-10, y + 28)], cg(0xF7F3EF), width: 1.5)
            pen.poly([pt(10, y + 48), pt(-3, y + 34), pt(5, y + 28)], cg(0xF7F3EF), width: 1.5)
            pen.poly([pt(-3, y + 34), pt(1, y + 28), pt(-2, y + 4), pt(-7, y + 28)], cg(0x2E1A22), width: 1.3)
        case .cardigan:
            pen.poly([pt(-11, y + 48), pt(-3, y + 14), pt(8, y + 48)], cg(0xF7F3EF), width: 1.6)
            pen.stroke([pt(-3, y + 16), pt(-3, y)], cg(Palette.ink), 1.6)
            for d in [5, 11] as [CGFloat] { pen.path(oval(-0.5, y + d - 2, 3.4, 3.4), cg(dark), width: 0.9) }
        case .overalls:
            pen.path(rr(-18, y - 6, 34, 32, 4), cg(look.accent), width: 1.7)
            pen.stroke([pt(-14, y + 25), pt(-14, y + 46)], cg(look.accent), 6); pen.stroke([pt(11, y + 25), pt(11, y + 46)], cg(look.accent), 6)
            pen.path(rr(-9, y + 8, 16, 11, 2), cg(dark), width: 1.3)
        }
    }

    /// Head is centered on the origin, looking down-left.
    private static func head(_ pen: Pen, _ look: Look, back: Bool, pose: Pose) {
        let hair = cg(look.hairColor), hi = cg(shade(look.hairColor, 1.45), 0.8)
        if look.hair == .bob { pen.path(rr(-35, -26, 70, 52, 24), hair) }
        if look.hair == .bun { pen.path(oval(0, 24, 26, 24), hair) }
        pen.path(oval(-36, -9, 13, 17), cg(shade(look.skin, 0.93)))
        pen.path(oval(23, -9, 13, 17), cg(shade(look.skin, 0.85)))
        let skull = rr(-31, -28, 62, 56, 27)
        pen.path(skull, cg(look.skin))
        pen.g.saveGState(); pen.g.addPath(skull); pen.g.clip()
        pen.path(oval(6, -44, 50, 90), cg(0x1B0A10, 0.13), stroke: nil)
        pen.g.restoreGState(); pen.path(skull, nil)

        if back {
            pen.path(rr(-32, -22, 64, 52, 25), hair)
            pen.path(curve(pt(-18, 18), pt(-4, 26), pt(12, 19)), nil, stroke: hi, width: 3)
            if look.hair == .curls { curls(pen, hair, low: true) }
            if look.hair == .long { pen.path(rr(-32, -52, 64, 82, 25), hair) }
        } else {
            face(pen, look, pose)
            fringe(pen, look, hair, hi)
        }
        switch look.accessory {
        case .none: break
        case .glasses where !back:
            for x in [-22, -1] as [CGFloat] { pen.path(rr(x, -13, 18, 16, 6), cg(0xFFFFFF, 0.14), width: 2) }
            pen.stroke([pt(-4, -5), pt(-1, -5)], cg(Palette.ink), 2); pen.stroke([pt(17, -4), pt(28, -1)], cg(Palette.ink), 2)
        case .glasses: break
        case .headphones:
            let band = CGMutablePath(); band.addArc(center: pt(0, -2), radius: 35, startAngle: 0.1, endAngle: .pi - 0.1, clockwise: false)
            pen.path(band, nil, width: 8); pen.path(band, nil, stroke: cg(0xD9CEC8), width: 4.5)
            pen.path(rr(-41, -14, 13, 24, 6), cg(look.accent)); pen.path(rr(28, -14, 13, 24, 6), cg(look.accent))
        case .cap:
            let dome = CGMutablePath(); dome.move(to: pt(-32, 8)); dome.addCurve(to: pt(32, 8), control1: pt(-30, 44), control2: pt(30, 44)); dome.closeSubpath()
            pen.path(dome, cg(look.accent))
            if !back { pen.path(curve(pt(-40, 6), pt(-12, 22), pt(18, 8)), cg(shade(look.accent, 0.7))) }
        }
    }

    private static func face(_ pen: Pen, _ look: Look, _ pose: Pose) {
        let cheek = cg(0xD6455A, 0.32)
        pen.path(oval(-25, -17, 12, 7), cheek, stroke: nil); pen.path(oval(7, -17, 12, 7), cheek, stroke: nil)
        if pose == .dozing || pose == .blink {
            pen.path(curve(pt(-19, -5), pt(-14, -11), pt(-9, -5)), nil, width: 2.4)
            pen.path(curve(pt(3, -5), pt(8, -11), pt(13, -5)), nil, width: 2.4)
        } else {
            for x in [-14, 8] as [CGFloat] {
                pen.path(oval(x - 3.2, -11, 6.4, 9.5), cg(Palette.ink), stroke: nil)
                pen.path(oval(x - 2.4, -5.6, 2.6, 2.8), cg(0xFFFFFF), stroke: nil)
            }
        }
        pen.path(curve(pt(-5, -11), pt(-9, -14), pt(-4, -15)), nil, width: 1.6)
        if pose == .dozing { pen.path(oval(-6, -23, 6, 5), cg(0x5A1A24), width: 1.3) }
        else { pen.path(curve(pt(-9, -20), pt(-3, -24), pt(3, -20)), nil, width: 1.9) }
    }

    private static func fringe(_ pen: Pen, _ look: Look, _ hair: CGColor, _ hi: CGColor) {
        let p = CGMutablePath()
        p.move(to: pt(-33, -4))
        p.addCurve(to: pt(0, 36), control1: pt(-38, 24), control2: pt(-22, 36))
        p.addCurve(to: pt(33, -4), control1: pt(24, 36), control2: pt(38, 24))
        switch look.hair {
        case .crop:
            p.addQuadCurve(to: pt(22, 9), control: pt(27, 6)); p.addLine(to: pt(14, 5)); p.addLine(to: pt(6, 11)); p.addLine(to: pt(-4, 5)); p.addLine(to: pt(-14, 11)); p.addLine(to: pt(-25, 6))
        case .swoop:
            p.addQuadCurve(to: pt(21, 14), control: pt(26, 8)); p.addQuadCurve(to: pt(-30, 2), control: pt(0, 2))
        case .bob:
            p.addLine(to: pt(25, 4)); p.addLine(to: pt(-27, 4))
        case .long:
            p.addQuadCurve(to: pt(-3, 22), control: pt(24, 10)); p.addQuadCurve(to: pt(-27, 0), control: pt(-20, 14))
        case .bun:
            p.addQuadCurve(to: pt(2, 20), control: pt(26, 18)); p.addQuadCurve(to: pt(-27, 4), control: pt(-20, 18))
        case .curls:
            p.addQuadCurve(to: pt(-26, 6), control: pt(0, 14))
        }
        p.closeSubpath()
        pen.path(p, hair)
        if look.hair == .curls { curls(pen, hair, low: false) }
        else { pen.path(curve(pt(-19, 21), pt(-8, 30), pt(7, 27)), nil, stroke: hi, width: 3) }
        if look.hair == .bun { pen.path(curve(pt(6, 38), pt(12, 44), pt(20, 40)), nil, stroke: hi, width: 2) }
    }
    private static func curls(_ pen: Pen, _ hair: CGColor, low: Bool) {
        for (x, y) in [(-28, 6), (-24, 20), (-10, 30), (7, 31), (21, 23), (28, 8)] as [(CGFloat, CGFloat)] { pen.path(oval(x - 11, y - 10, 22, 20), hair, width: 1.8) }
        for (x, y) in [(-14, 14), (1, 17), (15, 13)] as [(CGFloat, CGFloat)] { pen.path(oval(x - 10, y - 8, 20, 18), hair, stroke: cg(Palette.ink, 0.5), width: 1.4) }
    }
}
