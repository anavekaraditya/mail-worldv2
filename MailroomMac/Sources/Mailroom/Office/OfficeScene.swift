import SpriteKit
import CoreImage
import MailroomCore

final class OfficeScene: SKScene {
    var onSelect: ((String) -> Void)?
    var onBackground: (() -> Void)?
    /// A click on a desk nobody sits at. The office offers to put someone there.
    var onEmptyDesk: (() -> Void)?
    private(set) var layout = OfficeLayout(highestSlot: 0)
    private var states: [DeskState] = []
    private var ready = false
    /// `cam` is a plain node: a real SKCameraNode renders wrongly under a scene-level shader.
    private let world = SKNode(), cam = SKNode()
    private var desks: [String: SKNode] = [:]
    private var beam: SKNode?, beamWide: SKNode?
    private var overlay = SKNode()
    private var hour: SKNode?, minute: SKNode?, second: SKNode?
    private let player = SKNode()
    private var playerLook = Look(skin: 0xF0C6A2, hair: .swoop, hairColor: 0x5A2A20, outfit: .overalls, accent: 0x3F6F86)
    private var route: [Tile] = []
    private var last: TimeInterval = 0
    private var stride: TimeInterval = 0
    private var dragFrom: CGPoint?, dragged = false
    /// Reduce Motion. Rebuilding drops every idle animation along with the film effect.
    var calm = false { didSet { if ready, calm != oldValue { finish(); rebuild() } } }

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        backgroundColor = NSColor(cgColor: cg(0x0B0003))!
    }
    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) { start(); DispatchQueue.main.async { [weak view] in view?.window?.makeFirstResponder(view) } }

    func start() {
        guard !ready else { return }
        ready = true
        addChild(world); addChild(cam); addChild(overlay)
        player.name = "player"; player.position = Iso.p(Tile(16, 8))
        rebuild()
        cam.position = home; cam.setScale(Self.homeScale * (parked && !calm ? Self.farther : 1))
        aim(); finish()
    }

    // MARK: Arrival
    /// The opening hands over to the room by stepping into it: the room starts this much farther away and comes in to its usual framing.
    static let farther: CGFloat = 1.32
    /// Held at the far framing while the opening covers the room.
    private(set) var parked = false
    func park() {
        parked = true
        guard ready, !calm else { return }
        cam.removeAction(forKey: "arrive"); cam.position = home; cam.setScale(Self.homeScale * Self.farther); aim()
    }
    /// The camera framing `p` of the way through the arrival, 0 to 1. Shared with the snapshot so it shows what the app does.
    func arrival(_ p: CGFloat) {
        let k = 1 - pow(1 - min(max(p, 0), 1), 3)
        cam.position = home; cam.setScale(Self.homeScale * (1 + (Self.farther - 1) * (1 - k))); aim()
    }
    func arrive(over seconds: Double) {
        guard parked else { return }
        parked = false
        guard ready, !calm else { if ready { arrival(1) }; return }
        cam.run(.customAction(withDuration: seconds) { [weak self] _, e in self?.arrival(e / CGFloat(seconds)) }, withKey: "arrive")
    }

    private func aim() {
        let k = 1 / cam.xScale
        world.setScale(k)
        world.position = CGPoint(x: size.width / 2 - cam.position.x * k, y: size.height / 2 - cam.position.y * k)
        overlay.position = CGPoint(x: size.width / 2, y: size.height / 2)
    }
    override func didEvaluateActions() { aim() }

    private static let homeScale: CGFloat = 1.2
    /// Frames the manager and the door.
    private var home: CGPoint { CGPoint(x: Iso.p(Tile(13, 6)).x - 10, y: Iso.p(Tile(13, 6)).y + 50) }

    override func didChangeSize(_ oldSize: CGSize) { if ready { aim(); finish() } }

    func apply(_ new: [DeskState]) {
        guard new != states else { return }
        states = new
        guard ready else { return }
        rebuild()
    }

    // MARK: Room
    private func rebuild() {
        layout = OfficeLayout(highestSlot: states.map(\.person.slot).max() ?? 0)
        // Envelopes in flight survive a redraw, so none is lost on its way.
        for n in world.children where n !== air { n.removeFromParent() }
        desks = [:]
        if air.parent == nil { air.zPosition = 5800; world.addChild(air) }
        floor(); wall(); light(); motes(); clutter()
        let bySlot = Dictionary(states.map { ($0.person.slot, shown($0)) }, uniquingKeysWith: { a, _ in a })
        for slot in layout.slots.indices { desk(slot, bySlot[slot]) }
        pillar()
        world.addChild(player)
        dressPlayer(.frontA)
    }

    private func floor() {
        let c = CGFloat(layout.cols), r = CGFloat(layout.depth)
        let base = SKShapeNode(path: path([Iso.p(-24, 0), Iso.p(c + 24, 0), Iso.p(c + 24, r + 24), Iso.p(-24, r + 24)]))
        base.fillColor = NSColor(cgColor: cg(0x7A0A1B))!; base.strokeColor = .clear; base.zPosition = 0
        world.addChild(base)
        let lines = CGMutablePath()
        for i in -24...(layout.cols + 24) { lines.move(to: Iso.p(CGFloat(i), 0)); lines.addLine(to: Iso.p(CGFloat(i), r + 24)) }
        for i in 0...(layout.depth + 24) { lines.move(to: Iso.p(-24, CGFloat(i))); lines.addLine(to: Iso.p(c + 24, CGFloat(i))) }
        let grid = SKShapeNode(path: lines); grid.strokeColor = NSColor(cgColor: cg(0xE0596E, 0.20))!; grid.lineWidth = 1; grid.zPosition = 1
        world.addChild(grid)
    }

    private let wallHeight: CGFloat = 430
    private func wall() {
        let c = CGFloat(layout.cols), q = Iso.q
        let face = SKShapeNode(path: path([q(-24, 0, 0), q(c + 24, 0, 0), q(c + 24, 0, wallHeight), q(-24, 0, wallHeight)]))
        face.fillColor = NSColor(cgColor: cg(0x6E0716))!; face.strokeColor = .clear; face.zPosition = 2
        world.addChild(face)
        let skirt = SKShapeNode(path: path([q(-24, 0, 0), q(c + 24, 0, 0), q(c + 24, 0, 16), q(-24, 0, 16)]))
        skirt.fillColor = NSColor(cgColor: cg(0x3F0410))!; skirt.strokeColor = NSColor(cgColor: cg(Palette.ink))!; skirt.lineWidth = 2; skirt.zPosition = 3
        world.addChild(skirt)
        // Upper wall falls into darkness.
        for i in 0..<8 {
            let z = 180 + CGFloat(i) * 32
            let band = SKShapeNode(path: path([q(-24, 0, z), q(c + 24, 0, z), q(c + 24, 0, wallHeight), q(-24, 0, wallHeight)]))
            band.fillColor = NSColor(cgColor: cg(0x0B0003, 0.22))!; band.strokeColor = .clear; band.zPosition = 4
            world.addChild(band)
        }
        door()
    }

    private func door() {
        let c0 = CGFloat(layout.door.c) - 0.15, c1 = c0 + 1.5, q = Iso.q
        let size = CGSize(width: 260, height: 400), a = CGPoint(x: 40, y: 130), o = q(c0, 0, 0)
        func l(_ c: CGFloat, _ z: CGFloat) -> CGPoint { let p = q(c, 0, z); return CGPoint(x: p.x - o.x, y: p.y - o.y) }
        let s = ArtKit.sprite("door", size, anchor: a) { pen in
            pen.poly([l(c0 - 0.12, 0), l(c1 + 0.12, 0), l(c1 + 0.12, 196), l(c0 - 0.12, 196)], cg(0x3A0410))
            let hole = [l(c0, 0), l(c1, 0), l(c1, 184), l(c0, 184)]
            pen.g.saveGState(); pen.g.addLines(between: hole); pen.g.clip()
            let grad = CGGradient(colorsSpace: nil, colors: [cg(0xBDEBFA), cg(Palette.sky), cg(0x1583C4)] as CFArray, locations: [0, 0.45, 1])!
            pen.g.drawLinearGradient(grad, start: CGPoint(x: 40, y: -60), end: CGPoint(x: 70, y: 190), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            // Far hills and one low sun, seen through the doorway.
            pen.path(CGPath(ellipseIn: CGRect(x: 46, y: 62, width: 34, height: 34), transform: nil), cg(0xFFF6DC, 0.95), stroke: nil)
            for (x, y, w) in [(8.0, 118.0, 44.0), (52, 22, 60)] as [(CGFloat, CGFloat, CGFloat)] {
                pen.path(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: 9), cornerWidth: 4.5, cornerHeight: 4.5, transform: nil), cg(0xFFFFFF, 0.85), stroke: nil)
                pen.path(CGPath(roundedRect: CGRect(x: x + 12, y: y + 7, width: w * 0.55, height: 8), cornerWidth: 4, cornerHeight: 4, transform: nil), cg(0xFFFFFF, 0.7), stroke: nil)
            }
            pen.g.restoreGState()
            pen.poly(hole, nil, width: 3)
            // Reveal on the near jamb
            pen.stroke([l(c0 + 0.05, 2), l(c0 + 0.05, 180)], cg(0xFFFFFF, 0.6), 2)
        }
        s.position = o; s.zPosition = 6; s.name = "door"
        world.addChild(s)
        // Sign is a mailroom marker, part of the wall plane.
        let sign = ArtKit.sprite("sign", CGSize(width: 120, height: 110), anchor: CGPoint(x: 10, y: 60)) { pen in
            let k = CGPoint(x: 64, y: -32)
            func m(_ u: CGFloat, _ z: CGFloat) -> CGPoint { CGPoint(x: k.x * u, y: k.y * u + z) }
            pen.poly([m(0, 0), m(1.25, 0), m(1.25, 38), m(0, 38)], cg(0x2A050C))
            pen.poly([m(0.06, 4), m(1.19, 4), m(1.19, 34), m(0.06, 34)], cg(0xD5243C), width: 1.2)
            pen.g.saveGState()
            pen.g.concatenate(CGAffineTransform(a: 1, b: -0.5, c: 0, d: 1, tx: 0, ty: 0))
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: "MAIL IN", attributes: [.font: NSFont.systemFont(ofSize: 15, weight: .black), .foregroundColor: NSColor(cgColor: cg(0xFFE3D6))!, .kern: 0.2]))
            pen.g.textPosition = CGPoint(x: 9, y: 14); CTLineDraw(line, pen.g); pen.g.restoreGState()
        }
        sign.position = q(c0 + 0.12, 0, 212); sign.zPosition = 7; world.addChild(sign)
        let halo = ArtKit.glow(0xFF3B4E, 130, 0.35); halo.position = q(c0 + 0.75, 0, 228); halo.zPosition = 8; world.addChild(halo)
    }

    /// Daylight from the doorway: a soft floor beam plus the air above it.
    private func light() {
        func shaft(_ spread: CGFloat, _ alpha: CGFloat) -> SKNode {
            let size = CGSize(width: 1900, height: 1500), a = CGPoint(x: 1400, y: 1200)
            let c0 = CGFloat(layout.door.c) - 0.1, c1 = c0 + 1.4, o = Iso.p(c0, 0)
            func l(_ c: CGFloat, _ r: CGFloat, _ z: CGFloat = 0) -> CGPoint { let p = Iso.p(c, r, z); return CGPoint(x: p.x - o.x, y: p.y - o.y) }
            let g = ArtKit.image(size, anchor: a, scale: 1) { pen in
                func fade(_ poly: [CGPoint], _ hex: UInt32, _ k: CGFloat, _ reach: CGFloat) {
                    pen.g.saveGState(); pen.g.addLines(between: poly); pen.g.clip()
                    let grad = CGGradient(colorsSpace: nil, colors: [cg(hex, k), cg(hex, k * 0.55), cg(hex, 0)] as CFArray, locations: [0, 0.45, 1])!
                    pen.g.drawLinearGradient(grad, start: l(c0 + 0.7, 0), end: l(c0 + 0.7, reach), options: [.drawsBeforeStartLocation]); pen.g.restoreGState()
                }
                fade([l(c0, 0), l(c1, 0), l(c1 + spread * 0.25, 17), l(c0 - spread, 17)], 0xE58BA6, 0.85, 12.5)
                fade([l(c0, 0, 184), l(c0, 0), l(c0 - spread, 17), l(c0 - spread * 0.9, 9, 60)], 0x8FC6F2, 0.28, 10)
                fade([l(c0, 0, 184), l(c1, 0, 184), l(c1, 0), l(c1 + spread * 0.25, 17), l(c0 - spread, 17)], 0x9FB8F0, 0.18, 8)
            }
            let soft = CIImage(cgImage: g).applyingGaussianBlur(sigma: 5).cropped(to: CGRect(origin: .zero, size: size))
            let out = CIContext().createCGImage(soft, from: CGRect(origin: .zero, size: size)) ?? g
            let s = SKSpriteNode(texture: SKTexture(cgImage: out), size: size)
            s.anchorPoint = CGPoint(x: a.x / size.width, y: a.y / size.height)
            s.position = o; s.blendMode = .add; s.alpha = alpha
            let holder = SKNode(); holder.addChild(s); return holder
        }
        let a = beam ?? shaft(2.6, 0.85), b = beamWide ?? shaft(4.6, 0.8)
        a.removeFromParent(); b.removeFromParent()
        a.zPosition = 9; b.zPosition = 9; b.alpha = beamWide == nil ? 0 : b.alpha
        beam = a; beamWide = b
        world.addChild(a); world.addChild(b)
    }

    func openDoor() {
        beamWide?.removeAllActions()
        beamWide?.run(.sequence([.fadeAlpha(to: 1, duration: calm ? 0 : 0.5), .wait(forDuration: 4), .fadeAlpha(to: 0, duration: calm ? 0 : 1.4)]))
    }

    private func clutter() {
        for (c, r, ball) in [(12.6, 8.5, false), (9.4, 7.6, false), (16.5, 9.4, true), (7.6, 12.6, true), (12.4, 11.5, false), (4.5, 4.4, true), (16.4, 4.6, false), (8.5, 4.3, true), (4.4, 8.6, false), (11.6, 4.5, true)] as [(CGFloat, CGFloat, Bool)] {
            let s = ArtKit.litter(ball); s.position = Iso.p(c, r); s.zPosition = 12; dim(s, at: s.position, 0.45); world.addChild(s)
        }
        for (c, r, full) in [(19.4, 2.5, false), (7.4, 10.6, true), (3.4, 14.5, true), (11.4, 14.4, false)] as [(CGFloat, CGFloat, Bool)] {
            let s = ArtKit.bin(full: full); s.position = Iso.p(c, r); s.zPosition = Iso.z(s.position); dim(s, at: s.position, 0.5); world.addChild(s)
        }
    }

    private func pillar() {
        let t = layout.column, q = Iso.q, height: CGFloat = 1100
        let base = q(CGFloat(t.c) + 0.5, CGFloat(t.r) + 0.5)
        let s = ArtKit.sprite("pillar", CGSize(width: 190, height: height + 80), anchor: CGPoint(x: 95, y: 50), scale: 2) { pen in
            pen.box(-0.52, -0.52, 0.52, 0.52, 0, height, 0x9C0C22)
            pen.path(CGPath(roundedRect: CGRect(x: 18, y: 96, width: 14, height: 34), cornerWidth: 6, cornerHeight: 6, transform: nil), cg(0x2E020A, 0.28), stroke: nil)
            let grad = CGGradient(colorsSpace: nil, colors: [cg(0x0B0003, 0), cg(0x0B0003, 0.85)] as CFArray, locations: [0.25, 1])!
            pen.g.saveGState(); pen.g.setBlendMode(.sourceAtop)
            pen.g.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: height), options: [])
            pen.g.restoreGState()
        }
        s.position = base; s.zPosition = Iso.z(base); world.addChild(s)
        let face = ArtKit.sprite("clock", CGSize(width: 80, height: 100), anchor: CGPoint(x: 40, y: 50)) { pen in
            pen.g.concatenate(CGAffineTransform(a: 0.86, b: 0.43, c: 0, d: 1, tx: 0, ty: 0))
            pen.path(CGPath(ellipseIn: CGRect(x: -31, y: -31, width: 62, height: 62), transform: nil), cg(0x2A0A10))
            pen.path(CGPath(ellipseIn: CGRect(x: -26, y: -26, width: 52, height: 52), transform: nil), cg(0xFFF4E2), width: 1.5)
            for i in 0..<12 { let a = CGFloat(i) * .pi / 6; pen.stroke([CGPoint(x: cos(a) * 20, y: sin(a) * 20), CGPoint(x: cos(a) * 23, y: sin(a) * 23)], cg(Palette.ink), i % 3 == 0 ? 2.4 : 1.2) }
        }
        face.position = CGPoint(x: 33, y: 232); face.zPosition = 1; s.addChild(face)
        // Right-hand column face rises to the right, so hands use the same skew.
        let plane = SKNode(); plane.position = face.position; plane.zPosition = 2; s.addChild(plane)
        let h = SKShapeNode(), m = SKShapeNode(), sec = SKShapeNode()
        for (n, w, c) in [(h, 3.0, Palette.ink), (m, 2.0, Palette.ink), (sec, 1.1, 0xD5243C)] as [(SKShapeNode, CGFloat, UInt32)] {
            n.strokeColor = NSColor(cgColor: cg(c))!; n.lineWidth = w; n.lineCap = .round; plane.addChild(n)
        }
        let pin = SKShapeNode(circleOfRadius: 1.8); pin.fillColor = NSColor(cgColor: cg(0xD5243C))!; pin.strokeColor = .clear; pin.zPosition = 1; plane.addChild(pin)
        sec.isHidden = calm; pin.isHidden = calm
        hour = h; minute = m; second = calm ? nil : sec; tick()
        plane.run(.repeatForever(.sequence([.wait(forDuration: calm ? 20 : 1), .run { [weak self] in self?.tick() }])))
        let glow = ArtKit.glow(0xFFD9A0, 110, 0.28); glow.position = face.position; glow.zPosition = 3; s.addChild(glow)
    }
    private func tick() {
        let d = Calendar.current.dateComponents([.hour, .minute, .second], from: Date())
        let ss = CGFloat(d.second ?? 0), mm = CGFloat(d.minute ?? 0) + ss / 60, hh = CGFloat((d.hour ?? 0) % 12) + mm / 60
        func hand(_ n: SKNode?, _ turn: CGFloat, _ len: CGFloat) {
            let a = .pi / 2 - turn * 2 * .pi, x = cos(a) * len, y = sin(a) * len
            let p = CGMutablePath(); p.move(to: .zero); p.addLine(to: CGPoint(x: x * 0.86, y: x * 0.43 + y)); (n as? SKShapeNode)?.path = p
        }
        hand(hour, hh / 12, 12); hand(minute, mm / 60, 18); hand(second, ss / 60, 21)
    }

    // MARK: Idle life
    /// Dust drifting through the daylight from the door.
    private func motes() {
        guard !calm else { return }
        let c = CGFloat(layout.door.c) + 0.6
        for _ in 0..<16 {
            let dot = SKShapeNode(circleOfRadius: .random(in: 1.1...2.2))
            dot.fillColor = NSColor(cgColor: cg(0xFFE9D8))!; dot.strokeColor = .clear; dot.blendMode = .add
            let r = CGFloat.random(in: 0.5...8), spread = 0.6 + r * 0.18
            dot.position = Iso.p(c + .random(in: -spread...spread * 0.4), r, .random(in: 10...170))
            dot.zPosition = 9.5; dot.alpha = 0
            world.addChild(dot)
            let drift = SKAction.repeatForever(.sequence([
                .group([.moveBy(x: .random(in: -14...14), y: .random(in: 6...22), duration: 4), .fadeAlpha(to: .random(in: 0.35...0.7), duration: 2)]),
                .group([.moveBy(x: .random(in: -14...14), y: .random(in: -22 ... -6), duration: 4), .fadeAlpha(to: 0.05, duration: 4)])
            ]))
            dot.run(.sequence([.wait(forDuration: .random(in: 0...4)), drift]))
        }
    }

    /// A little "z" that floats up from a sleeper's head and fades.
    private func snooze(from head: CGPoint, in group: SKNode, z: CGFloat) {
        func puff(_ size: CGFloat) -> SKAction {
            .run { [weak group] in
                guard let group else { return }
                let l = SKLabelNode(attributedText: NSAttributedString(string: "z", attributes: [
                    .font: NSFont.systemFont(ofSize: size, weight: .black), .foregroundColor: NSColor(cgColor: cg(Palette.paper))!,
                    .strokeColor: NSColor(cgColor: cg(Palette.ink))!, .strokeWidth: -4]))
                l.position = head; l.zPosition = z; l.alpha = 0; l.setScale(0.5)
                group.addChild(l)
                // Drifts out to the right so it clears the name tag above the head.
                let rise = SKAction.moveBy(x: 40, y: 34, duration: 2.6); rise.timingMode = .easeOut
                let sway = SKAction.sequence([.rotate(toAngle: 0.25, duration: 1.3), .rotate(toAngle: -0.15, duration: 1.3)])
                l.run(.sequence([
                    .group([rise, sway, .scale(to: 1, duration: 1.2), .sequence([.fadeIn(withDuration: 0.4), .wait(forDuration: 1.2), .fadeOut(withDuration: 1)])]),
                    .removeFromParent()]))
            }
        }
        group.run(.sequence([.wait(forDuration: .random(in: 0...2.5)), .repeatForever(.sequence([
            puff(18), .wait(forDuration: 0.7), puff(23), .wait(forDuration: 0.7), puff(29), .wait(forDuration: 3, withRange: 2)]))]))
    }

    /// Wisps rising from a hot mug.
    private func steam(from mug: CGPoint, in group: SKNode, z: CGFloat) {
        let wisp = ArtKit.sprite("steam", CGSize(width: 16, height: 30), anchor: CGPoint(x: 8, y: 2)) { pen in
            let p = CGMutablePath(); p.move(to: .zero)
            p.addCurve(to: CGPoint(x: 0, y: 24), control1: CGPoint(x: 6, y: 8), control2: CGPoint(x: -6, y: 16))
            pen.path(p, nil, stroke: cg(0xFFFFFF, 0.9), width: 2)
        }.texture!
        let rise = SKAction.run { [weak group] in
            guard let group else { return }
            let s = SKSpriteNode(texture: wisp, size: CGSize(width: 16, height: 30)); s.anchorPoint = CGPoint(x: 0.5, y: 0.07)
            s.position = CGPoint(x: mug.x + .random(in: -3...3), y: mug.y + 14); s.zPosition = z; s.alpha = 0; s.setScale(0.7)
            group.addChild(s)
            s.run(.sequence([.group([.moveBy(x: .random(in: -4...4), y: 18, duration: 1.8), .scaleX(to: 1.1, y: 1.3, duration: 1.8),
                                     .sequence([.fadeAlpha(to: 0.8, duration: 0.5), .fadeOut(withDuration: 1.3)])]), .removeFromParent()]))
        }
        group.run(.sequence([.wait(forDuration: .random(in: 0...1)), .repeatForever(.sequence([rise, .wait(forDuration: 0.9, withRange: 0.6)]))]))
    }

    // MARK: Desks
    /// Objects darken the further they are from the daylight.
    private func dim(_ s: SKSpriteNode, at q: CGPoint, _ k: CGFloat) { s.color = NSColor(cgColor: cg(0x3A0512))!; s.colorBlendFactor = k }

    private func inBeam(_ t: Tile) -> Bool {
        let mid = CGFloat(layout.door.c) + 0.6 - CGFloat(t.r) * 0.09
        return abs(CGFloat(t.c) + 1 - mid) < 1.2 + CGFloat(t.r) * 0.14 && t.r < 10
    }

    private func desk(_ slot: Int, _ state: DeskState?) {
        let t = layout.slots[slot], o = Iso.p(CGFloat(t.c), CGFloat(t.r))
        let group = SKNode(); group.position = o; group.zPosition = 0; world.addChild(group)
        let active = (state?.unseen ?? 0) > 0
        // Empty desks sink into the dark so the people stand out.
        let k: CGFloat = active ? 0 : state == nil ? (inBeam(t) ? 0.3 : 0.72) : (inBeam(t) ? 0.12 : 0.58)
        func put(_ s: SKSpriteNode, _ p: CGPoint, _ z: CGFloat, _ amount: CGFloat? = nil) { s.position = p; s.zPosition = z; dim(s, at: o, amount ?? k); group.addChild(s) }

        let shadow = ArtKit.shadow(); shadow.position = .zero; shadow.zPosition = 10; group.addChild(shadow)
        let deskZ = Iso.z(Iso.p(CGFloat(t.c) + 1, CGFloat(t.r) + 0.5)), seatZ = deskZ - 40
        let seat = Iso.p(1.45, -0.28)
        if active {
            let pool = ArtKit.glow(0xFFB08A, 200, 0.42); pool.position = Iso.p(1.2, 0.3); pool.yScale = 0.55; pool.zPosition = 11; pool.name = "pool"; group.addChild(pool)
        }
        put(ArtKit.chair(), CGPoint(x: seat.x + 10, y: seat.y + 8), seatZ)
        put(ArtKit.desk(), .zero, deskZ)
        put(ArtKit.computer(), .zero, deskZ + 2)
        if active {
            // Monitor light spills back toward the owner.
            let g = ArtKit.glow(0xBFE9FF, 90, 0.35); g.position = Iso.p(0.95, 0.1, 108); g.zPosition = seatZ + 3; group.addChild(g)
            if !calm {
                g.run(.repeatForever(.sequence([.fadeAlpha(to: 0.28, duration: 1.4), .fadeAlpha(to: 0.38, duration: 1.1),
                                                .wait(forDuration: 2, withRange: 3), .fadeAlpha(to: 0.22, duration: 0.06), .fadeAlpha(to: 0.35, duration: 0.1)])))
            }
        }
        guard let state else { return }
        let p = state.person
        let person = PersonRenderer.sprite(p.look, active ? .seated : .dozing)
        put(person, CGPoint(x: seat.x, y: seat.y + 12), seatZ + 2, active ? 0 : (inBeam(t) ? 0.22 : 0.45))
        person.name = p.id
        if active && !calm {
            let blink = PersonRenderer.sprite(p.look, .blink).texture!, open = person.texture!
            person.run(.repeatForever(.sequence([.wait(forDuration: 3.4, withRange: 2.6), .setTexture(blink), .wait(forDuration: 0.12), .setTexture(open)])))
        }
        if !active && !calm {
            // Slow breathing, then a trail of z's from the tilted head.
            let inhale = SKAction.scaleY(to: 1.025, duration: 1.7), exhale = SKAction.scaleY(to: 1, duration: 2.1)
            inhale.timingMode = .easeInEaseOut; exhale.timingMode = .easeInEaseOut
            person.run(.sequence([.wait(forDuration: .random(in: 0...1.5)), .repeatForever(.sequence([inhale, exhale]))]))
            snooze(from: CGPoint(x: seat.x + 30, y: seat.y + 112), in: group, z: seatZ + 5)
        }
        if state.open > 0 { put(ArtKit.papers(state.open), Iso.p(1.42, 0.48, 64), deskZ + 3) }
        let mug = Iso.p(1.80, 0.22, 64)
        put(ArtKit.mug(p.look.accent), mug, deskZ + 2.5)
        if active && !calm { steam(from: mug, in: group, z: deskZ + 2.6) }
        if state.urgent {
            let lamp = ArtKit.lamp(on: true); lamp.position = Iso.p(0.5, 0.88, 64); lamp.setScale(0.8); lamp.zPosition = deskZ + 3.5; group.addChild(lamp)
            let g = ArtKit.glow(0xFF4A3A, 120, 0.5); g.position = CGPoint(x: lamp.position.x + 12, y: lamp.position.y + 34); g.zPosition = deskZ + 4; group.addChild(g)
            if !calm { g.run(.repeatForever(.sequence([.fadeAlpha(to: 0.15, duration: 0.6), .fadeAlpha(to: 0.6, duration: 0.6)]))) }
        }
        tag(state, above: CGPoint(x: seat.x - 2, y: seat.y + 158), in: group, active: active)
        desks[p.id] = group
    }

    private func tag(_ s: DeskState, above p: CGPoint, in group: SKNode, active: Bool) {
        let l = SKLabelNode(attributedText: NSAttributedString(string: s.person.name, attributes: [.font: NSFont.systemFont(ofSize: 14, weight: .bold), .foregroundColor: NSColor(cgColor: cg(Palette.paper, active ? 1 : 0.75))!]))
        l.verticalAlignmentMode = .center; l.horizontalAlignmentMode = .left
        let count = s.unseen > 0 ? SKLabelNode(attributedText: NSAttributedString(string: "\(s.unseen)", attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .bold), .foregroundColor: NSColor(cgColor: cg(0x06222E))!])) : nil
        let cw = count.map { max(20, $0.frame.width + 12) } ?? 0
        let w = l.frame.width + 20 + (cw > 0 ? cw + 4 : 0)
        let pill = SKShapeNode(rectOf: CGSize(width: w, height: 26), cornerRadius: 8)
        pill.fillColor = NSColor(cgColor: cg(Palette.black, 0.86))!; pill.strokeColor = .clear
        pill.position = p; pill.zPosition = 6000; pill.name = s.person.id
        l.position = CGPoint(x: -w / 2 + 10, y: 0); l.zPosition = 1; pill.addChild(l)
        if let count {
            let b = SKShapeNode(rectOf: CGSize(width: cw, height: 18), cornerRadius: 6); b.fillColor = NSColor(cgColor: cg(Palette.sky))!; b.strokeColor = .clear
            b.position = CGPoint(x: w / 2 - cw / 2 - 5, y: 0); b.zPosition = 1
            count.verticalAlignmentMode = .center; count.zPosition = 1; b.addChild(count); pill.addChild(b)
        }
        group.addChild(pill)
    }

    // MARK: Mail flying in
    /// Emails saved for a desk whose envelope has not landed yet. The desk shows them only on landing.
    private var pending: [String: Int] = [:]
    private var queue: [String] = [], launching = false
    private let air = SKNode()
    private(set) var inAir = 0

    private func shown(_ s: DeskState) -> DeskState {
        guard let n = pending[s.person.id], n > 0 else { return s }
        var d = s; d.unseen = max(0, s.unseen - n); d.open = max(0, s.open - n)
        d.urgent = s.urgent && d.unseen > 0
        return d
    }

    /// The database already holds the email. This only shows it arriving.
    func deliver(to id: String) {
        guard ready, !calm else { return }
        pending[id, default: 0] += 1
        queue.append(id)
        if let s = states.first(where: { $0.person.id == id }) { redesk(s) }
        if !launching { launching = true; launchNext() }
    }

    /// One envelope at a time from the door, a little apart. A big batch shares envelopes so it never takes long.
    private func launchNext() {
        guard let id = queue.first else { launching = false; return }
        let batch = max(1, queue.count / 8)
        var take = 0
        queue.removeAll { take < batch && $0 == id ? { take += 1; return true }() : false }
        fly(take, to: id)
        run(.sequence([.wait(forDuration: queue.count > 12 ? 0.09 : 0.22), .run { [weak self] in self?.launchNext() }]))
    }

    private func fly(_ n: Int, to id: String) {
        guard let s = states.first(where: { $0.person.id == id }) else { land(n, id); return }
        let t = layout.slots[s.person.slot]
        let start = Iso.q(CGFloat(layout.door.c) + 0.6, 0.2, 120)
        let end = CGPoint(x: Iso.p(CGFloat(t.c), CGFloat(t.r)).x + Iso.p(1.42, 0.48, 64).x + 10, y: Iso.p(CGFloat(t.c), CGFloat(t.r)).y + Iso.p(1.42, 0.48, 64).y + 6)
        let mid = CGPoint(x: (start.x + end.x) / 2 + .random(in: -40...40), y: max(start.y, end.y) + 150 + .random(in: 0...60))
        let path = CGMutablePath(); path.move(to: start); path.addQuadCurve(to: end, control: mid)

        let letter = SKNode(); letter.position = start; letter.zPosition = 0
        for i in 0..<min(n, 3) {
            let e = ArtKit.envelope(); e.position = CGPoint(x: CGFloat(i) * 5, y: CGFloat(i) * 4); e.zPosition = CGFloat(-i)
            letter.addChild(e)
        }
        letter.setScale(0.4); letter.alpha = 0
        air.addChild(letter); inAir += 1
        let time = min(1.5, max(0.8, Double(hypot(end.x - start.x, end.y - start.y)) / 900))
        let go = SKAction.follow(path, asOffset: false, orientToPath: false, duration: time); go.timingMode = .easeInEaseOut
        // A paper flutter: the envelope tilts and flips like it is gliding.
        let flutter = SKAction.repeatForever(.sequence([.group([.rotate(toAngle: 0.25, duration: 0.18), .scaleX(to: 0.75, duration: 0.18)]),
                                                        .group([.rotate(toAngle: -0.2, duration: 0.18), .scaleX(to: 1, duration: 0.18)])]))
        letter.run(flutter, withKey: "flutter")
        letter.run(.sequence([
            .group([.fadeIn(withDuration: 0.15), .scale(to: 1, duration: 0.3), go]),
            .run { letter.removeAction(forKey: "flutter") },
            .group([.rotate(toAngle: 0, duration: 0.08), .scaleX(to: 1.25, y: 0.55, duration: 0.08)]),
            .run { [weak self] in self?.land(n, id) },
            .group([.fadeOut(withDuration: 0.18), .scale(to: 0.6, duration: 0.18)]),
            .removeFromParent()
        ]))
    }

    private func land(_ n: Int, _ id: String) {
        inAir = max(0, inAir - 1)
        pending[id] = max(0, (pending[id] ?? 0) - n)
        if pending[id] == 0 { pending[id] = nil }
        guard let s = states.first(where: { $0.person.id == id }) else { return }
        redesk(s)
        guard let g = desks[id] else { return }
        let puff = ArtKit.glow(Palette.sky, 70, 0.6); puff.position = Iso.p(1.42, 0.48, 70); puff.zPosition = 5700; puff.setScale(0.5)
        g.addChild(puff); puff.run(.sequence([.group([.scale(to: 1.4, duration: 0.35), .fadeOut(withDuration: 0.35)]), .removeFromParent()]))
    }

    /// Redraws one desk, much cheaper than the whole room.
    private func redesk(_ s: DeskState) {
        desks[s.person.id]?.removeFromParent(); desks[s.person.id] = nil
        desk(s.person.slot, shown(s))
    }

    // MARK: Film finish
    private func finish() {
        overlay.removeAllChildren()
        let dark = CGGradient(colorsSpace: nil, colors: [cg(0x0B0003, 0), cg(0x0B0003, 0.16), cg(0x0B0003, 0.88)] as CFArray, locations: [0.3, 0.6, 1])!
        let v = SKSpriteNode(texture: SKTexture(cgImage: ArtKit.image(CGSize(width: 512, height: 512), anchor: CGPoint(x: 256, y: 256), scale: 1) { pen in
            pen.g.drawRadialGradient(dark, startCenter: CGPoint(x: 30, y: 10), startRadius: 0, endCenter: .zero, endRadius: 350, options: [.drawsAfterEndLocation])
        }), size: CGSize(width: size.width + 4, height: size.height + 4))
        v.zPosition = 5500; overlay.addChild(v)
        guard !calm else { shader = nil; shouldEnableEffects = false; return }
        let fringe = SKShader(source: """
        void main() {
          vec2 d = v_tex_coord - vec2(0.5);
          float k = smoothstep(0.25, 0.72, length(d)) * 0.0014;
          vec4 base = texture2D(u_texture, v_tex_coord);
          float r = texture2D(u_texture, v_tex_coord + d * k * 2.0).r;
          float b = texture2D(u_texture, v_tex_coord - d * k * 2.0).b;
          float n = fract(sin(dot(v_tex_coord * 913.7, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
          gl_FragColor = vec4(vec3(r, base.g, b) + n * 0.035, 1.0);
        }
        """)
        shader = fringe; shouldEnableEffects = true
    }

    private func path(_ pts: [CGPoint]) -> CGPath { let p = CGMutablePath(); p.addLines(between: pts); p.closeSubpath(); return p }

    // MARK: Player
    private var dressed: Pose?
    private func dressPlayer(_ pose: Pose, flip: Bool = false) {
        if dressed != pose || player.children.isEmpty {
            player.removeAllChildren()
            let sh = SKShapeNode(ellipseOf: CGSize(width: 54, height: 20)); sh.fillColor = .black.withAlphaComponent(0.4); sh.strokeColor = .clear; sh.zPosition = -1; player.addChild(sh)
            player.addChild(PersonRenderer.sprite(playerLook, pose)); dressed = pose
        }
        (player.children.last as? SKSpriteNode)?.xScale = flip ? -1 : 1
        player.zPosition = Iso.z(player.position)
    }

    override func update(_ now: TimeInterval) {
        frames += 1
        let dt = last == 0 ? 0 : min(now - last, 0.05); last = now
        guard let next = route.first else { return }
        let goal = Iso.p(next), dx = goal.x - player.position.x, dy = goal.y - player.position.y, d = hypot(dx, dy)
        let step = CGFloat(dt) * 240
        stride += dt
        let a = Int(stride * 7) % 2 == 0
        dressPlayer(dy > 0 ? (a ? .backA : .backB) : (a ? .frontA : .frontB), flip: dx > 0)
        if d <= step { player.position = goal; route.removeFirst(); if route.isEmpty { dressPlayer(.frontA) } }
        else { player.position.x += dx / d * step; player.position.y += dy / d * step }
        player.zPosition = Iso.z(player.position)
    }

    private func walk(to t: Tile) { if let p = layout.path(from: Iso.tile(player.position), to: t) { route = Array(p.dropFirst()) } }

    func focus(_ id: String) {
        guard let s = states.first(where: { $0.person.id == id }) else { return }
        walk(to: Tile(layout.seat(s.person.slot).c - 1, layout.slots[s.person.slot].r + 1))
    }

    /// Slides the view so a desk stays visible beside the drawer.
    func show(_ id: String, inset: CGFloat) {
        guard let s = states.first(where: { $0.person.id == id }) else { return }
        let q = Iso.p(layout.seat(s.person.slot))
        cam.removeAction(forKey: "arrive")
        cam.run(.move(to: CGPoint(x: q.x + inset / 2 * cam.xScale, y: q.y - 20), duration: calm ? 0 : 0.35))
    }

    // MARK: Test probes
    private(set) var frames = 0
    /// How darkened someone's sprite is, and whether light pools at their desk.
    func lighting(_ id: String) -> (dim: CGFloat, spot: Bool)? {
        guard let g = desks[id], let n = g.children.first(where: { $0.name == id && $0 is SKSpriteNode }) as? SKSpriteNode else { return nil }
        return (n.colorBlendFactor, g.childNode(withName: "pool") != nil)
    }
    /// New mail the room is showing, which lags the database while envelopes fly.
    var shownUnseen: Int { states.reduce(0) { $0 + shown($1).unseen } }
    var playerTile: Tile { Iso.tile(player.position) }
    var viewCenter: CGPoint { cam.position }
    var viewScale: CGFloat { cam.xScale }
    /// Scene position of the middle of someone's head.
    func spot(_ id: String) -> CGPoint? {
        guard let g = desks[id], let n = g.children.first(where: { $0.name == id && $0 is SKSpriteNode }) else { return nil }
        return convert(CGPoint(x: n.position.x, y: n.position.y + 95), from: g)
    }
    func spot(_ t: Tile) -> CGPoint { convert(Iso.p(t), from: world) }

    // MARK: Input
    override func mouseDown(with e: NSEvent) { dragFrom = e.locationInWindow; dragged = false }
    override func mouseDragged(with e: NSEvent) {
        guard let from = dragFrom else { return }
        if !dragged, hypot(e.locationInWindow.x - from.x, e.locationInWindow.y - from.y) < 4 { return }
        dragged = true
        let now = e.locationInWindow
        pan((now.x - from.x) * cam.xScale, (from.y - now.y) * cam.yScale)
        dragFrom = now
    }
    override func mouseUp(with e: NSEvent) {
        defer { dragFrom = nil }
        guard !dragged else { return }
        let q = e.location(in: world)
        if let hit = states.first(where: { s in desks[s.person.id]?.children.contains { $0.name == s.person.id && $0.calculateAccumulatedFrame().contains(e.location(in: desks[s.person.id]!)) } ?? false }) {
            focus(hit.person.id); onSelect?(hit.person.id); return
        }
        let tile = Iso.tile(q), taken = Set(states.map(\.person.slot))
        if layout.slots.indices.contains(where: { !taken.contains($0) && (layout.slots[$0] == tile || Tile(layout.slots[$0].c + 1, layout.slots[$0].r) == tile) }) {
            onEmptyDesk?(); return
        }
        onBackground?(); walk(to: tile)
    }
    override func scrollWheel(with e: NSEvent) {
        if e.modifierFlags.contains(.command) { zoom(1 - e.scrollingDeltaY * 0.01) } else { pan(e.scrollingDeltaX * cam.xScale, e.scrollingDeltaY * cam.yScale) }
    }
    override func magnify(with e: NSEvent) { zoom(1 - e.magnification) }
    private func pan(_ dx: CGFloat, _ dy: CGFloat) {
        let c = CGFloat(layout.cols), r = CGFloat(layout.depth)
        cam.position.x = min(max(cam.position.x - dx, Iso.p(0, r).x), Iso.p(c, 0).x)
        cam.position.y = min(max(cam.position.y + dy, Iso.p(c, r).y), 120)
    }
    func zoom(_ k: CGFloat) { cam.removeAction(forKey: "arrive"); cam.setScale(min(max(cam.xScale * k, 0.55), 2.2)); aim() }
    func recenter() { cam.removeAction(forKey: "arrive"); cam.run(.group([.move(to: home, duration: calm ? 0 : 0.35), .scale(to: Self.homeScale, duration: calm ? 0 : 0.35)])) }

    override func keyDown(with e: NSEvent) {
        let t = Iso.tile(player.position)
        switch e.keyCode {
        case 123, 0: walk(to: Tile(t.c, t.r + 1))
        case 124, 2: walk(to: Tile(t.c, t.r - 1))
        case 125, 1: walk(to: Tile(t.c + 1, t.r))
        case 126, 13: walk(to: Tile(t.c - 1, t.r))
        case 24: zoom(0.85)
        case 27: zoom(1.18)
        case 29: recenter()
        case 53: onBackground?()
        default: super.keyDown(with: e)
        }
    }
}
