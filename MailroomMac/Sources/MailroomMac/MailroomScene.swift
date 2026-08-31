import SpriteKit
import AppKit

final class MailroomScene: SKScene {
    weak var store: MailroomStore?
    private var player = SKShapeNode(circleOfRadius: 20)
    private var courier = SKShapeNode(circleOfRadius: 18)
    private var mail: SKShapeNode?
    private var lastUpdate: TimeInterval = 0
    private var target: CGPoint?
    private var targetTile: (Int, Int)?
    private let gridSize = 10
    private let tileWidth: CGFloat = 106
    private let tileHeight: CGFloat = 48
    private let gridOrigin = CGPoint(x: 640, y: 40)
    private var targetMarker: SKShapeNode?
    private var managerAlert: SKShapeNode?
    private var greetedAgent: String?
    private var pendingRouteCategory: String?
    private var courierParcel: SKShapeNode?
    private var playerWalking = false
    private var hoverTip: SKNode?
    private var agents: [String: SKNode] = [:]
    private var agentHomes: [String: CGPoint] = [:]
    private var busyAgents: Set<String> = []
    private var floorTiles: [String: SKSpriteNode] = [:]
    private var hoveredFloorTile: String?

    override func didMove(to view: SKView) {
        backgroundColor = SKColor(red: 0.72, green: 0.63, blue: 0.55, alpha: 1)
        scaleMode = .aspectFit
        drawRoom()
        // Geometry-only baseline: actors and props are added in later phases.
        courier.isHidden = true
        isUserInteractionEnabled = true
        // SpriteView may receive didMove before SwiftUI attaches its window;
        // request focus again on the next run-loop turn for reliable arrows.
        DispatchQueue.main.async { [weak view] in
            view?.window?.makeFirstResponder(view)
            view?.window?.acceptsMouseMovedEvents = true
        }
    }

    private func drawRoom() {
        let floor = SKShapeNode(path: polygon([[110, 260], [640, 505], [1170, 260], [640, 40]]))
        floor.fillColor = SKColor(red: 0.92, green: 0.71, blue: 0.36, alpha: 1); floor.strokeColor = .clear; floor.zPosition = -1; addChild(floor)
        drawTiledFloor()
        let wallHeight: CGFloat = 220
        let back = SKShapeNode(path: polygon([[110, 260], [640, 505], [640, 505 + wallHeight], [110, 260 + wallHeight]])); back.fillColor = SKColor(red: 0.94, green: 0.87, blue: 0.73, alpha: 1); back.strokeColor = SKColor(red: 0.72, green: 0.56, blue: 0.39, alpha: 1); back.lineWidth = 3; back.zPosition = 1; addChild(back)
        let right = SKShapeNode(path: polygon([[640, 505], [1170, 260], [1170, 260 + wallHeight], [640, 505 + wallHeight]])); right.fillColor = SKColor(red: 0.91, green: 0.82, blue: 0.66, alpha: 1); right.strokeColor = SKColor(red: 0.72, green: 0.56, blue: 0.39, alpha: 1); right.lineWidth = 3; right.zPosition = 1; addChild(right)
        addWallTrim(from: CGPoint(x: 110, y: 260), to: CGPoint(x: 640, y: 505))
        addWallTrim(from: CGPoint(x: 640, y: 505), to: CGPoint(x: 1170, y: 260))
        addWallCap(from: CGPoint(x: 110, y: 260 + wallHeight), to: CGPoint(x: 640, y: 505 + wallHeight))
        addWallCap(from: CGPoint(x: 640, y: 505 + wallHeight), to: CGPoint(x: 1170, y: 260 + wallHeight))
        let corner = SKShapeNode(); let cornerPath = CGMutablePath(); cornerPath.move(to: CGPoint(x: 640, y: 505)); cornerPath.addLine(to: CGPoint(x: 640, y: 505 + wallHeight)); corner.path = cornerPath; corner.strokeColor = SKColor(red: 0.70, green: 0.54, blue: 0.37, alpha: 1); corner.lineWidth = 5; corner.zPosition = 2; addChild(corner)
        // First production wall element: the supplied three-pane window.
        // Its artwork already contains the left-wall isometric perspective.
        addProp("WINDOW", slice: "window", at: CGPoint(x: 300, y: 465), color: .cyan)
        // Door sits on the second floor tile from the right-hand wall edge.
        addDoorFromSheet(at: CGPoint(x: 1050, y: 280))
        // Place the supplied woven mat on the floor just inside the threshold.
        // Its center is offset toward the room (lower scene Y) so it reads as
        // resting on the tiles rather than attached to or floating from the wall.
        addDoorMatAsset(at: CGPoint(x: 1062, y: 210))
        // Props are intentionally omitted while we rebuild the room in phases.
        // The baseline scene contains only the floor, walls, grid, and actors;
        // each asset will be reintroduced after its scale and wall depth are
        // validated in isolation.
    }

    private func addWallPanels(from start: CGPoint, to end: CGPoint) {
        let height: CGFloat = 145
        let panelFill = SKColor(red: 0.94, green: 0.86, blue: 0.70, alpha: 1)
        let panelStroke = SKColor(red: 0.82, green: 0.69, blue: 0.49, alpha: 0.7)
        for index in 0..<3 {
            let t0 = CGFloat(index) / 3.0, t1 = CGFloat(index + 1) / 3.0
            let a = CGPoint(x: start.x + (end.x - start.x) * t0, y: start.y + (end.y - start.y) * t0)
            let b = CGPoint(x: start.x + (end.x - start.x) * t1, y: start.y + (end.y - start.y) * t1)
            let panel = SKShapeNode(path: polygon([[a.x, a.y], [b.x, b.y], [b.x, b.y + height], [a.x, a.y + height]]))
            panel.fillColor = panelFill; panel.strokeColor = panelStroke; panel.lineWidth = 1.5; panel.zPosition = 2.3; addChild(panel)
            // Kit-style lower green plinth with a warm wood cap.
            let plinth = SKShapeNode(path: polygon([[a.x, a.y], [b.x, b.y], [b.x, b.y + 25], [a.x, a.y + 25]]))
            plinth.fillColor = SKColor(red: 0.28, green: 0.39, blue: 0.23, alpha: 1); plinth.strokeColor = .clear; plinth.zPosition = 2.42; addChild(plinth)
            let cap = SKShapeNode(); let capPath = CGMutablePath(); capPath.move(to: CGPoint(x: a.x, y: a.y + 25)); capPath.addLine(to: CGPoint(x: b.x, y: b.y + 25)); cap.path = capPath; cap.strokeColor = SKColor(red: 0.78, green: 0.48, blue: 0.20, alpha: 1); cap.lineWidth = 9; cap.lineCap = .round; cap.zPosition = 2.55; addChild(cap)
            // Inset highlight makes each unit feel like a finished wall panel.
            let inset = SKShapeNode(); let insetPath = CGMutablePath(); insetPath.move(to: CGPoint(x: a.x + 10, y: a.y + 43)); insetPath.addLine(to: CGPoint(x: b.x - 10, y: b.y + 43)); insetPath.addLine(to: CGPoint(x: b.x - 10, y: b.y + height - 16)); insetPath.addLine(to: CGPoint(x: a.x + 10, y: a.y + height - 16)); insetPath.closeSubpath(); inset.path = insetPath; inset.fillColor = .clear; inset.strokeColor = SKColor(red: 1, green: 0.96, blue: 0.84, alpha: 0.42); inset.lineWidth = 2; inset.zPosition = 2.5; addChild(inset)
            let seam = SKShapeNode(); let seamPath = CGMutablePath(); seamPath.move(to: b); seamPath.addLine(to: CGPoint(x: b.x, y: b.y + height)); seam.path = seamPath; seam.strokeColor = SKColor(red: 0.67, green: 0.52, blue: 0.35, alpha: 0.55); seam.lineWidth = 3; seam.zPosition = 2.5; addChild(seam)
        }
        addWallTrim(from: CGPoint(x: start.x, y: start.y + height), to: CGPoint(x: end.x, y: end.y + height))
        addWallTrim(from: start, to: end)
    }

    private func addProp(_ title: String, slice: String, at point: CGPoint, color: SKColor) {
        let node: SKNode
        if let url = Bundle.module.url(forResource: slice, withExtension: "png"), let image = NSImage(contentsOf: url) {
            let sizes: [String: CGSize] = [
                "BOOKCASE": CGSize(width: 112, height: 155), "DOOR": CGSize(width: 120, height: 205),
                "WINDOW": CGSize(width: 280, height: 190), "WHITEBOARD": CGSize(width: 150, height: 82), "WALL LAMP": CGSize(width: 42, height: 54), "WALL CORNER": CGSize(width: 180, height: 235),
                "COAT RACK": CGSize(width: 72, height: 130), "MEETING TABLE": CGSize(width: 170, height: 112),
                "MAIL CART": CGSize(width: 96, height: 128), "FILING CABINET": CGSize(width: 82, height: 116),
                "PAPER STACKS": CGSize(width: 64, height: 70), "ENVELOPE TRAY": CGSize(width: 82, height: 58),
                "DESK LAMP": CGSize(width: 70, height: 75), "BOXES": CGSize(width: 70, height: 60),
                "MANAGER DESK": CGSize(width: 168, height: 112), "FINANCE DESK": CGSize(width: 154, height: 106),
                "CALENDAR DESK": CGSize(width: 150, height: 104), "TASKS DESK": CGSize(width: 154, height: 106),
                "APPLICATIONS DESK": CGSize(width: 150, height: 104), "USER DESK": CGSize(width: 154, height: 106)
            ]
            let size = sizes[title] ?? CGSize(width: 118, height: 92)
            let sprite = SKSpriteNode(texture: SKTexture(image: image)); sprite.size = size; node = sprite
        } else {
            let fallback = SKShapeNode(rectOf: CGSize(width: title == "BOOKCASE" ? 150 : 90, height: title == "BOOKCASE" ? 170 : 90), cornerRadius: 10); fallback.fillColor = color.withAlphaComponent(0.9); fallback.strokeColor = .white.withAlphaComponent(0.18); node = fallback
        }
        node.position = point
        node.zPosition = (title == "DOOR" || title == "BOOKCASE") ? 2.6 : 1000 - point.y
        // Wall props follow the two angled wall planes instead of floating
        // square to the camera.
        if title == "WINDOW" { node.zRotation = 0.20 }
        if ["WHITEBOARD", "COAT RACK", "WALL LAMP"].contains(title) { node.zRotation = 0.0 }
        // The generated room assets already contain their isometric perspective;
        // keep them upright in the scene and let the wall plane provide depth.
        if !["WINDOW", "WHITEBOARD", "COAT RACK", "WALL LAMP", "WALL CORNER", "DOOR", "BOOKCASE"].contains(title) {
            let shadow = SKShapeNode(ellipseOf: CGSize(width: 72, height: 18))
            let contactY: CGFloat = title == "DOOR" ? -96 : (title == "BOOKCASE" ? -73 : -42)
            shadow.fillColor = .black.withAlphaComponent(0.14); shadow.strokeColor = .clear; shadow.position = CGPoint(x: 0, y: contactY); shadow.zPosition = -1
            node.addChild(shadow)
        }
        addChild(node)
    }

    private func addWallTrim(from start: CGPoint, to end: CGPoint) {
        let trim = SKShapeNode(); let path = CGMutablePath(); path.move(to: start); path.addLine(to: end); trim.path = path
        trim.strokeColor = SKColor(red: 0.77, green: 0.58, blue: 0.36, alpha: 1); trim.lineWidth = 9; trim.lineCap = .round; trim.zPosition = 2.2; addChild(trim)
    }

    private func addWallCap(from start: CGPoint, to end: CGPoint) {
        let cap = SKShapeNode(); let path = CGMutablePath(); path.move(to: start); path.addLine(to: end); cap.path = path
        cap.strokeColor = SKColor(red: 0.99, green: 0.97, blue: 0.88, alpha: 1); cap.lineWidth = 11; cap.lineCap = .round; cap.zPosition = 2.2; addChild(cap)
    }

    private func addDoorFromSheet(at tilePoint: CGPoint) {
        guard let url = Bundle.module.url(forResource: "door", withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return }
        let sheet = SKTexture(image: image)
        // Top-left cell is the closed static pose; SpriteKit rects use a
        // bottom-left origin, so select the fourth (top) row.
        let frame = SKTexture(rect: CGRect(x: 0, y: 3.0 / 4.0, width: 1.0 / 8.0, height: 1.0 / 4.0), in: sheet)
        let door = SKSpriteNode(texture: frame)
        door.size = CGSize(width: 126, height: 220)
        // The tile point is the floor contact point; lift by half the visible
        // door height so the threshold meets the wall/floor seam.
        door.position = CGPoint(x: tilePoint.x, y: tilePoint.y + 108)
        door.zPosition = 2.7
        door.name = "entry-door"
        addChild(door)
    }

    private func addDoorMatAsset(at point: CGPoint) {
        guard let url = Bundle.module.url(forResource: "doormat", withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return }
        let mat = SKSpriteNode(texture: SKTexture(image: image))
        // Preserve the asset's isometric proportions while sizing it to one
        // floor unit in front of the doorway.
        mat.size = CGSize(width: 112, height: 75)
        mat.position = point
        // Floor tiles are below 0.9; this keeps the mat visible above the tile
        // tops while remaining in front of the wall and behind the door.
        mat.zPosition = 1.05
        mat.name = "door-mat"
        addChild(mat)
    }

    private func addDoorMat(at point: CGPoint) {
        let mat = SKShapeNode(path: polygon([[point.x, point.y + 18], [point.x + 58, point.y], [point.x, point.y - 18], [point.x - 58, point.y]]))
        mat.fillColor = SKColor(red: 0.38, green: 0.27, blue: 0.19, alpha: 1); mat.strokeColor = SKColor(red: 0.62, green: 0.44, blue: 0.29, alpha: 1); mat.lineWidth = 3; mat.zPosition = 0.95; addChild(mat)
        let inner = SKShapeNode(path: polygon([[point.x, point.y + 11], [point.x + 43, point.y], [point.x, point.y - 11], [point.x - 43, point.y]]))
        inner.fillColor = .clear; inner.strokeColor = SKColor(red: 0.75, green: 0.58, blue: 0.38, alpha: 0.65); inner.lineWidth = 2; inner.zPosition = 0.96; addChild(inner)
    }

    private func addPlant(at point: CGPoint, scale: CGFloat) {
        let plant = SKNode(); plant.position = point; plant.zPosition = 1000 - point.y
        let pot = SKShapeNode(ellipseOf: CGSize(width: 34 * scale, height: 16 * scale))
        pot.fillColor = SKColor(red: 0.72, green: 0.45, blue: 0.25, alpha: 1); pot.strokeColor = .clear; pot.position = CGPoint(x: 0, y: 2 * scale); plant.addChild(pot)
        let bowl = SKShapeNode(path: polygon([[-14 * scale, 4 * scale], [14 * scale, 4 * scale], [9 * scale, -17 * scale], [-9 * scale, -17 * scale]]))
        bowl.fillColor = SKColor(red: 0.82, green: 0.57, blue: 0.32, alpha: 1); bowl.strokeColor = .clear; plant.addChild(bowl)
        let leafColor = SKColor(red: 0.29, green: 0.48, blue: 0.30, alpha: 1)
        for (x, y, rotation) in [(-9, 18, -0.55), (0, 27, 0.0), (9, 18, 0.55)] {
            let leaf = SKShapeNode(ellipseOf: CGSize(width: 13 * scale, height: 31 * scale)); leaf.fillColor = leafColor; leaf.strokeColor = .clear; leaf.position = CGPoint(x: CGFloat(x) * scale, y: CGFloat(y) * scale); leaf.zRotation = CGFloat(rotation); plant.addChild(leaf)
        }
        addChild(plant)
    }

    private func addFloorAsset(_ slice: String, at point: CGPoint, size: CGSize) {
        guard let url = Bundle.module.url(forResource: slice, withExtension: "png"), let image = NSImage(contentsOf: url) else { return }
        let tile = SKSpriteNode(texture: SKTexture(image: image)); tile.position = point; tile.size = size; tile.zPosition = 0; addChild(tile)
    }

    private func drawTiledFloor() {
        let tileTexture: SKTexture? = {
            guard let url = Bundle.module.url(forResource: "floorTile", withExtension: "png"), let image = NSImage(contentsOf: url) else { return nil }
            // This supplied asset is already a complete raised wooden plank
            // tile with transparent surroundings; use the full tile so each
            // 10x10 cell retains its beveled edge and thickness.
            return SKTexture(image: image)
        }()
        let fasciaLeft = SKShapeNode(path: polygon([[110, 260], [640, 40], [640, 2], [110, 222]])); fasciaLeft.fillColor = SKColor(red: 0.33, green: 0.42, blue: 0.28, alpha: 1); fasciaLeft.strokeColor = .clear; fasciaLeft.zPosition = -0.8; addChild(fasciaLeft)
        let fasciaRight = SKShapeNode(path: polygon([[640, 40], [1170, 260], [1170, 222], [640, 2]])); fasciaRight.fillColor = SKColor(red: 0.29, green: 0.38, blue: 0.25, alpha: 1); fasciaRight.strokeColor = .clear; fasciaRight.zPosition = -0.8; addChild(fasciaRight)
        addFloorBorder(from: CGPoint(x: 110, y: 260), to: CGPoint(x: 640, y: 40))
        addFloorBorder(from: CGPoint(x: 640, y: 40), to: CGPoint(x: 1170, y: 260))
        for row in 0..<gridSize {
            for col in 0..<gridSize {
                let center = tileToWorld(col: col, row: row), halfW = tileWidth / 2, halfH = tileHeight / 2
                if let tileTexture {
                    let tile = SKSpriteNode(texture: tileTexture); tile.position = center
                    // Fit the complete asset to one projected cell. Keeping
                    // the sprite within the cell bounds prevents adjacent
                    // tiles from overlapping while the transparent corners
                    // preserve the continuous diamond-shaped floor.
                    tile.size = CGSize(width: tileWidth, height: tileHeight)
                    // Isometric depth follows the diagonal world Y, not a
                    // single grid row. Larger Y is closer to the viewer, so
                    // front tiles always draw above tiles behind them.
                    // Keep the tile surface above the base floor polygon while
                    // reserving the higher layers for walls and future props.
                    // SpriteKit's Y axis points upward, while the near edge of
                    // this isometric room is the lower-Y side. Near tiles must
                    // therefore receive the higher z value.
                    tile.zPosition = 0.90 - center.y * 0.001
                    tile.name = "floor-\(col)-\(row)"
                    floorTiles["\(col):\(row)"] = tile
                    addChild(tile)
                } else {
                    let tile = SKShapeNode(path: polygon([[center.x, center.y + halfH], [center.x + halfW, center.y], [center.x, center.y - halfH], [center.x - halfW, center.y]])); tile.fillColor = .systemYellow; tile.strokeColor = .brown; tile.zPosition = -0.5; addChild(tile)
                }
            }
        }
    }

    private func addFloorBorder(from start: CGPoint, to end: CGPoint) {
        let band = SKShapeNode(); let bandPath = CGMutablePath(); bandPath.move(to: start); bandPath.addLine(to: end); band.path = bandPath
        band.strokeColor = SKColor(red: 0.28, green: 0.38, blue: 0.24, alpha: 1); band.lineWidth = 22; band.lineCap = .round; band.zPosition = 0.04; addChild(band)
        let inset = SKShapeNode(); let insetPath = CGMutablePath(); insetPath.move(to: start); insetPath.addLine(to: end); inset.path = insetPath
        inset.strokeColor = SKColor(red: 0.75, green: 0.51, blue: 0.24, alpha: 1); inset.lineWidth = 5; inset.lineCap = .round; inset.zPosition = 0.08; addChild(inset)
    }

    private func tileToWorld(col: Int, row: Int) -> CGPoint { CGPoint(x: gridOrigin.x + CGFloat(col - row) * tileWidth / 2, y: gridOrigin.y + CGFloat(col + row) * tileHeight / 2) }
    private func worldToTile(_ point: CGPoint) -> (Int, Int)? {
        let dx = (point.x - gridOrigin.x) / tileWidth, dy = (point.y - gridOrigin.y) / tileHeight
        let col = Int(round(dx + dy)), row = Int(round(dy - dx))
        guard col >= 0, col < gridSize, row >= 0, row < gridSize, !isBlocked(col: col, row: row) else { return nil }
        return (col, row)
    }
    private func isBlocked(col: Int, row: Int) -> Bool { ["9:7","10:7","11:7","14:8","15:8","5:10","6:10","7:10","4:14","5:14","14:14","15:14","16:14"].contains("\(col):\(row)") }

    private func addAgents() {
        let data: [(String, CGPoint, SKColor)] = [("MARA", CGPoint(x: 640, y: 405), .systemRed), ("FIN", CGPoint(x: 865, y: 345), .systemYellow), ("CLEO", CGPoint(x: 395, y: 335), .systemTeal), ("TOBY", CGPoint(x: 780, y: 225), .systemPurple), ("JUNE", CGPoint(x: 400, y: 215), .systemGreen)]
        for (name, point, color) in data {
            let node = person(name, color: color)
            node.position = point
            // Mara sits behind the manager desk; the desk occludes her lower body.
            node.zPosition = 2000 - point.y
            agents[name.lowercased()] = node; agentHomes[name.lowercased()] = point
            addChild(node)
            // Keep characters in the foreground layer. Their seated/work pose
            // communicates desk depth; placing the whole node behind furniture
            // clips the sprite and makes the character disappear.
            node.zPosition = 2000 - point.y
            playAnimation(node, row: 3)
        }
        player = person("YOU", color: .systemOrange); player.position = CGPoint(x: 640, y: 100); player.zPosition = 1900; addChild(player)
        courier = person("COURIER", color: .systemBlue); courier.position = CGPoint(x: 1090, y: 330); courier.zPosition = 1700; addChild(courier)
    }

    private func person(_ name: String, color: SKColor) -> SKShapeNode {
        let node = SKShapeNode(circleOfRadius: 20); node.fillColor = color; node.strokeColor = .white.withAlphaComponent(0.8); node.lineWidth = 3
        let shadow = SKShapeNode(ellipseOf: CGSize(width: 48, height: 14))
        shadow.fillColor = .black.withAlphaComponent(0.2); shadow.strokeColor = .clear; shadow.position = CGPoint(x: 0, y: -18); shadow.zPosition = -2
        node.addChild(shadow)
        if let url = Bundle.module.url(forResource: "\(name.lowercased() == "you" ? "user_male" : name.lowercased())-normalized", withExtension: "png"), let image = NSImage(contentsOf: url) {
            let sheet = SKTexture(image: image)
            // Extract the fixed 8x6 atlas cells once. The sheets are authored on
            // a consistent 256px grid; preserving that grid avoids pose zooming
            // and keeps every character on the same baseline.
            let frames = atlasFrames(from: sheet)
            let frame = frames[0]
            let sprite = SKSpriteNode(texture: frame); sprite.size = CGSize(width: 112, height: 156); sprite.position = CGPoint(x: 0, y: 60); node.addChild(sprite)
            node.userData = NSMutableDictionary(dictionary: ["sprite": sprite, "sheet": sheet, "frames": frames])
            playAnimation(node, row: 0)
            node.fillColor = .clear; node.strokeColor = .clear
        }
        let label = SKLabelNode(text: name); label.fontName = "Menlo-Bold"; label.fontSize = 8; label.fontColor = .white; label.position = CGPoint(x: 0, y: -34); label.horizontalAlignmentMode = .center; node.addChild(label); return node
    }

    override func mouseDown(with event: NSEvent) {
        let point = event.location(in: self)
        for (id, node) in agents where node.calculateAccumulatedFrame().insetBy(dx: -18, dy: -18).contains(point) {
            store?.selectedAgent = id
            greetedAgent = nil
            // Selecting a specialist also walks the user to the nearest open tile.
            let approach = CGPoint(x: node.position.x, y: node.position.y - 62)
            if let tile = worldToTile(approach) {
                targetTile = tile; target = tileToWorld(col: tile.0, row: tile.1); showTargetMarker(at: target!)
            }
            return
        }
        if let tile = worldToTile(point) { targetTile = tile; target = tileToWorld(col: tile.0, row: tile.1); setFloorHover(tile); showTargetMarker(at: target!) }
    }
    override func mouseMoved(with event: NSEvent) {
        let point = event.location(in: self)
        hoverTip?.removeFromParent()
        hoverTip = nil
        if let tile = worldToTile(point) { setFloorHover(tile) } else { clearFloorHover() }
        guard let match = agents.first(where: { $0.value.calculateAccumulatedFrame().insetBy(dx: -10, dy: -10).contains(point) }) else { return }
        let names: [String: String] = ["mara": "Manager · triage & routing", "fin": "Payments · invoices", "cleo": "Scheduling · calendar", "toby": "Tasks · follow-ups", "june": "Applications · job updates"]
        let tip = SKLabelNode(text: names[match.key] ?? "Your mailroom avatar")
        tip.fontName = "Menlo-Bold"; tip.fontSize = 9; tip.fontColor = .white; tip.horizontalAlignmentMode = .center
        tip.position = CGPoint(x: match.value.position.x, y: match.value.position.y + 122); tip.zPosition = 3000
        addChild(tip); hoverTip = tip
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { store?.selectedAgent = nil; return } // Escape closes the panel.
        let current = nearestTile(to: player.position)
        var col = current.0, row = current.1
        switch event.keyCode {
        case 123, 0: col -= 1       // ← / A
        case 124, 2: col += 1       // → / D
        case 125, 1: row -= 1       // ↓ / S
        case 126, 13: row += 1      // ↑ / W
        default: return
        }
        guard col >= 0, row >= 0, col < gridSize, row < gridSize, !isBlocked(col: col, row: row) else { return }
        targetTile = (col, row); target = tileToWorld(col: col, row: row); showTargetMarker(at: target!)
    }

    private func playAnimation(_ node: SKNode, row: Int) {
        guard let data = node.userData,
              let sprite = data["sprite"] as? SKSpriteNode,
              let frames = data["frames"] as? [SKTexture] else { return }
        let safeRow = max(0, min(5, row))
        let rowFrames = Array(frames[(safeRow * 8)..<(safeRow * 8 + 8)])
        sprite.removeAllActions()
        // Lower the processing pose behind the desk to sell a seated posture;
        // restore the taller placement for walking and handoff states.
        sprite.position = CGPoint(x: 0, y: row == 3 ? 42 : 60)
        sprite.setScale(row == 3 ? 0.92 : 1.0)
        sprite.run(.repeatForever(.animate(with: rowFrames, timePerFrame: row == 3 ? 0.24 : 0.12, resize: false, restore: false)))
    }

    private func atlasFrames(from sheet: SKTexture) -> [SKTexture] {
        (0..<6).flatMap { row in
            (0..<8).map { column in
                return SKTexture(rect: CGRect(x: CGFloat(column) / 8.0,
                                              y: CGFloat(5 - row) / 6.0,
                                              width: 1.0 / 8.0,
                                              height: 1.0 / 6.0), in: sheet)
            }
        }
    }
    private func faceAndWalk(_ node: SKNode, to destination: CGPoint, duration: TimeInterval) -> SKAction {
        .sequence([.run { [weak self, weak node] in
            guard let self, let node else { return }
            self.setFacing(node, dx: destination.x - node.position.x, dy: destination.y - node.position.y)
        }, .move(to: destination, duration: duration)])
    }
    private func setFacing(_ node: SKNode, dx: CGFloat, dy: CGFloat) {
        guard let sprite = node.userData?["sprite"] as? SKSpriteNode else { return }
        let horizontal = abs(dx) > abs(dy)
        let row = horizontal ? 0 : (dy >= 0 ? 1 : 0)
        sprite.xScale = dx < 0 ? -abs(sprite.xScale) : abs(sprite.xScale)
        playAnimation(node, row: row)
    }
    override func update(_ currentTime: TimeInterval) { guard let target else { return }; let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 0.05); lastUpdate = currentTime; let dx = target.x-player.position.x, dy = target.y-player.position.y, d = max(1, sqrt(dx*dx+dy*dy)); if d < 4 { self.target = nil; targetTile = nil; targetMarker?.removeFromParent(); if playerWalking { playerWalking = false; playAnimation(player, row: 3) }; if let id = store?.selectedAgent, greetedAgent != id, let node = agents[id] { showCallout("READY", on: node); greetedAgent = id } } else { if !playerWalking { playerWalking = true; setFacing(player, dx: dx, dy: dy) }; let next = CGPoint(x: player.position.x + dx/d*CGFloat(dt)*150, y: player.position.y + dy/d*CGFloat(dt)*150); if isWalkable(next) { player.position = next } else { self.target = nil; playerWalking = false; playAnimation(player, row: 3) }; player.zPosition = 2000 - player.position.y } }

    func triggerDelivery() {
        guard mail == nil, courier.isHidden else { return }
        courier.isHidden = false
        courier.removeAllActions()
        courier.position = CGPoint(x: 1090, y: 330)
        courier.zPosition = 1700
        let parcel = SKShapeNode(rectOf: CGSize(width: 26, height: 18), cornerRadius: 3)
        parcel.fillColor = .white; parcel.strokeColor = .systemRed; parcel.lineWidth = 1.5
        parcel.position = CGPoint(x: 28, y: 48); parcel.zPosition = 20
        courier.addChild(parcel); courierParcel = parcel
        let inbound = [(17, 1), (16, 3), (14, 5), (12, 6), (10, 8)].map { tileToWorld(col: $0.0, row: $0.1) }
        let outbound = [(12, 6), (14, 5), (16, 3), (17, 1)].map { tileToWorld(col: $0.0, row: $0.1) }
        let walkIn = inbound.map { faceAndWalk(courier, to: $0, duration: 0.28) }
        let walkOut = outbound.map { faceAndWalk(courier, to: $0, duration: 0.28) }
        courier.run(.sequence(walkIn + [
            .run { [weak self] in self?.spawnMail() },
            .wait(forDuration: 0.5)
        ] + walkOut + [.hide()]))
    }
    private func spawnMail() {
        courierParcel?.removeFromParent()
        courierParcel = nil
        let m: SKShapeNode
        if let url = Bundle.module.url(forResource: "mail-states-01", withExtension: "png"), let image = NSImage(contentsOf: url) {
            let sprite = SKShapeNode(rectOf: CGSize(width: 46, height: 34), cornerRadius: 6)
            sprite.fillColor = .white; sprite.strokeColor = .systemRed; sprite.lineWidth = 2
            let texture = SKTexture(image: image); let envelope = SKSpriteNode(texture: texture); envelope.size = CGSize(width: 42, height: 30); sprite.addChild(envelope)
            m = sprite
        } else { m = SKShapeNode(rectOf: CGSize(width: 34, height: 22), cornerRadius: 4); m.fillColor = .white; m.strokeColor = .systemRed }
        m.position = CGPoint(x: 640, y: 420); m.zPosition = 1000; addChild(m); mail = m
        managerAlert?.removeFromParent()
        let alert = SKShapeNode(circleOfRadius: 11)
        alert.fillColor = .systemRed; alert.strokeColor = .white; alert.lineWidth = 2
        let mark = SKLabelNode(text: "!"); mark.fontName = "Menlo-Bold"; mark.fontSize = 12; mark.fontColor = .white; mark.verticalAlignmentMode = .center; alert.addChild(mark)
        alert.position = CGPoint(x: 640, y: 520); alert.zPosition = 2200; addChild(alert); managerAlert = alert
        if let manager = agents["mara"] { showCallout("NEW MAIL", on: manager) }
        if let category = pendingRouteCategory {
            pendingRouteCategory = nil
            triggerRoute(category: category)
        }
    }
    func triggerRoute(category: String) {
        guard let manager = agents["mara"] else { return }
        guard let m = mail else {
            pendingRouteCategory = category
            return
        }
        let key = category == "payments" ? "fin" : category == "scheduling" ? "cleo" : category == "applications" ? "june" : category == "todos" ? "toby" : "mara"
        managerAlert?.run(.sequence([.fadeOut(withDuration: 0.15), .removeFromParent()]))
        managerAlert = nil
        if key == "mara" {
            manager.removeAllActions()
            playAnimation(manager, row: 3)
            showCallout(category == "urgent" ? "PRIORITY" : "PROCESSING", on: manager)
            m.run(.sequence([.move(to: CGPoint(x: manager.position.x, y: manager.position.y + 44), duration: 0.3), .wait(forDuration: 1.0), .fadeOut(withDuration: 0.25), .removeFromParent()])) { [weak self] in
                self?.mail = nil
            }
            return
        }
        guard let specialist = agents[key], let home = agentHomes[key], !busyAgents.contains(key) else { return }
        busyAgents.insert(key)
        specialist.removeAllActions()
        specialist.zPosition = 2000 - specialist.position.y
        playAnimation(specialist, row: 0)
        playAnimation(manager, row: 4)
        showCallout("CALLING", on: manager)
        manager.run(.sequence([.wait(forDuration: 1.45), .run { [weak self] in self?.playAnimation(manager, row: 3) }]))
        let managerPoint = CGPoint(x: manager.position.x + 28, y: manager.position.y - 22)
        specialist.run(.sequence([
            self.faceAndWalk(specialist, to: managerPoint, duration: 1.1),
            .wait(forDuration: 0.35),
            .run { [weak self] in
                guard let self else { return }
                self.showCallout("HANDOFF", on: specialist)
                m.removeAllActions()
                m.removeFromParent()
                specialist.addChild(m)
                m.position = CGPoint(x: 0, y: 54)
                m.run(.fadeIn(withDuration: 0.15))
            },
            .wait(forDuration: 0.35),
            .run { [weak self] in self?.playAnimation(specialist, row: 0) },
            self.faceAndWalk(specialist, to: home, duration: 1.25),
            .run { [weak self] in
                guard let self else { return }
                self.playAnimation(specialist, row: 3)
                self.showCallout("PROCESSING", on: specialist)
                m.run(.sequence([.wait(forDuration: 1.1), .fadeOut(withDuration: 0.25), .removeFromParent()])) { self.mail = nil }
            },
            .wait(forDuration: 1.25),
            .run { [weak self] in
                guard let self else { return }
                self.busyAgents.remove(key)
                specialist.removeAllActions()
                specialist.position = home
                specialist.zPosition = 2000 - home.y
                self.playAnimation(specialist, row: 3)
            }
        ]))
    }

    private func patrol(_ node: SKNode, around point: CGPoint) {
        playAnimation(node, row: 0)
        let offsets: [CGVector] = [CGVector(dx: -16, dy: 6), CGVector(dx: 14, dy: 10), CGVector(dx: 18, dy: -8), CGVector(dx: -12, dy: -6)]
        let moves = offsets.map { offset in SKAction.sequence([.move(to: CGPoint(x: point.x + offset.dx, y: point.y + offset.dy), duration: 1.8), .run { node.zPosition = 2000 - node.position.y }]) }
        node.run(.repeatForever(.sequence(moves)))
    }

    private func showTargetMarker(at point: CGPoint) {
        targetMarker?.removeFromParent()
        let marker = SKShapeNode(path: polygon([[point.x, point.y + tileHeight / 2], [point.x + tileWidth / 2, point.y], [point.x, point.y - tileHeight / 2], [point.x - tileWidth / 2, point.y]]))
        marker.fillColor = .clear; marker.strokeColor = .white.withAlphaComponent(0.9); marker.lineWidth = 2; marker.zPosition = 900; addChild(marker); targetMarker = marker
    }

    private func setFloorHover(_ tile: (Int, Int)) {
        let key = "\(tile.0):\(tile.1)"
        if hoveredFloorTile == key { return }
        clearFloorHover()
        floorTiles[key]?.color = .white
        floorTiles[key]?.colorBlendFactor = 0.16
        hoveredFloorTile = key
    }

    private func clearFloorHover() {
        guard let key = hoveredFloorTile, let tile = floorTiles[key] else { hoveredFloorTile = nil; return }
        tile.colorBlendFactor = 0
        hoveredFloorTile = nil
    }

    private func showCallout(_ text: String, on node: SKNode) {
        let callout = SKLabelNode(text: text); callout.fontName = "Menlo-Bold"; callout.fontSize = 9; callout.fontColor = .systemYellow; callout.position = CGPoint(x: 0, y: 92); callout.zPosition = 2000; node.addChild(callout)
        callout.run(.sequence([.wait(forDuration: 1.4), .fadeOut(withDuration: 0.2), .removeFromParent()]))
    }

    private func nearestTile(to point: CGPoint) -> (Int, Int) {
        let dx = (point.x - gridOrigin.x) / tileWidth, dy = (point.y - gridOrigin.y) / tileHeight
        return (max(0, min(gridSize - 1, Int(round(dx + dy)))), max(0, min(gridSize - 1, Int(round(dy - dx)))))
    }

    private func isWalkable(_ point: CGPoint) -> Bool {
        let floor = [[110, 260], [640, 505], [1170, 260], [640, 40]] as [[CGFloat]]
        guard pointInPolygon(point, floor) else { return false }
        let obstacles = [CGRect(x: 535, y: 355, width: 150, height: 82), CGRect(x: 800, y: 320, width: 140, height: 90), CGRect(x: 325, y: 300, width: 140, height: 90), CGRect(x: 710, y: 175, width: 140, height: 80), CGRect(x: 330, y: 165, width: 140, height: 80), CGRect(x: 250, y: 205, width: 160, height: 100), CGRect(x: 990, y: 300, width: 100, height: 130)]
        return !obstacles.contains { $0.insetBy(dx: -18, dy: -18).contains(point) }
    }

    private func pointInPolygon(_ point: CGPoint, _ points: [[CGFloat]]) -> Bool {
        var inside = false; var j = points.count - 1
        for i in points.indices { let xi = points[i][0], yi = points[i][1], xj = points[j][0], yj = points[j][1]; let intersects = ((yi > point.y) != (yj > point.y)) && (point.x < (xj - xi) * (point.y - yi) / max(0.0001, yj - yi) + xi); if intersects { inside.toggle() }; j = i }
        return inside
    }

    private func polygon(_ points: [[CGFloat]]) -> CGPath { let p = CGMutablePath(); p.move(to: CGPoint(x: points[0][0], y: points[0][1])); for point in points.dropFirst() { p.addLine(to: CGPoint(x: point[0], y: point[1])) }; p.closeSubpath(); return p }
}
