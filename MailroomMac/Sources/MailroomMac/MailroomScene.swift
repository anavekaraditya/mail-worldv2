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
    private var route: [(Int, Int)] = []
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
    private var pathMapOverlay: SKNode?
    private var textureCache: [String: SKTexture] = [:]
    private weak var doorNode: SKSpriteNode?
    private var doorIsOpen = false
    private var doorHingePosition = CGPoint.zero

    override func didMove(to view: SKView) {
        backgroundColor = SKColor(red: 0.72, green: 0.63, blue: 0.55, alpha: 1)
        scaleMode = .aspectFit
        addExteriorBackground()
        drawRoom()
        addUserCharacter()
        addCourierCharacter()
        addMaraCharacter()
        addFinCharacter()
        addCleoCharacter()
        addTobyCharacter()
        courier.isHidden = true
        isUserInteractionEnabled = true
        // SpriteView may receive didMove before SwiftUI attaches its window;
        // request focus again on the next run-loop turn for reliable arrows.
        DispatchQueue.main.async { [weak view] in
            view?.window?.makeFirstResponder(view)
            view?.window?.acceptsMouseMovedEvents = true
        }
    }

    private func addExteriorBackground() {
        guard let texture = cachedTexture(named: "bg") else { return }
        let backdrop = SKSpriteNode(texture: texture)
        // Fill the 1280x800 scene while preserving the illustration's aspect;
        // the slight vertical crop keeps the sky and buildings behind the room.
        backdrop.size = CGSize(width: 1280, height: 853)
        backdrop.position = CGPoint(x: 640, y: 400)
        backdrop.zPosition = -20
        backdrop.name = "exterior-background"
        addChild(backdrop)
    }

    private func cachedTexture(named name: String) -> SKTexture? {
        cachedTexture(named: name, directory: nil)
    }

    private func cachedTexture(named name: String, directory: String?) -> SKTexture? {
        let cacheKey = directory.map { "\($0)/\(name)" } ?? name
        if let texture = textureCache[cacheKey] { return texture }
        let url = Bundle.module.url(forResource: name, withExtension: "png", subdirectory: directory)
            ?? Bundle.module.url(forResource: name, withExtension: "png")
        guard let url, let image = NSImage(contentsOf: url) else { return nil }
        let texture = SKTexture(image: image)
        textureCache[cacheKey] = texture
        return texture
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
        addProp("WINDOW", slice: "window", at: CGPoint(x: 300, y: 470), color: .cyan)
        // Matching notice board mounted beside the window on the left wall.
        addBoard(at: CGPoint(x: 490, y: 560))
        // Door sits on the second floor tile from the right-hand wall edge.
        addDoorFromSheet(at: CGPoint(x: 1050, y: 280))
        // Place the supplied woven mat on the floor just inside the threshold.
        // Its center is offset toward the room (lower scene Y) so it reads as
        // resting on the tiles rather than attached to or floating from the wall.
        addBookshelfUnitsOnRightWall()
        // A grounded plant softens the back corner without blocking the room's
        // navigation space or the wall-mounted assets.
        addPlantAsset(at: CGPoint(x: 640, y: 458))
        addDeskAssets()
        addConferenceTable()
        addAdditionalRoomAssets()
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
        if let texture = cachedTexture(named: slice) {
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
            let sprite = SKSpriteNode(texture: texture); sprite.size = size; node = sprite
        } else {
            let fallback = SKShapeNode(rectOf: CGSize(width: title == "BOOKCASE" ? 150 : 90, height: title == "BOOKCASE" ? 170 : 90), cornerRadius: 10); fallback.fillColor = color.withAlphaComponent(0.9); fallback.strokeColor = .white.withAlphaComponent(0.18); node = fallback
        }
        node.position = point
        node.zPosition = (title == "DOOR" || title == "BOOKCASE") ? 2.6 : 1000 - point.y
        // Wall props follow the two angled wall planes instead of floating
        // square to the camera.
        if title == "WINDOW" { node.zRotation = 0.05 }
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
        guard let sheet = cachedTexture(named: "door") else { return }
        // The supplied sheet is eight columns by four rows. Its visual rows
        // are closed, opening, open, and closing; SpriteKit addresses them
        // from the bottom, so convert the row index when making each frame.
        let frames = (0..<32).map { index -> SKTexture in
            let column = index % 8
            let visualRow = index / 8
            let pixelInsetX = 0.5 / 1536.0
            let pixelInsetY = 0.5 / 1024.0
            let y = CGFloat(3 - visualRow) / 4.0 + pixelInsetY
            return SKTexture(rect: CGRect(x: CGFloat(column) / 8.0 + pixelInsetX,
                                          y: y,
                                          width: 1.0 / 8.0 - 2 * pixelInsetX,
                                          height: 1.0 / 4.0 - 2 * pixelInsetY), in: sheet)
        }
        let frame = frames[0]
        let door = SKSpriteNode(texture: frame)
        door.size = CGSize(width: 170, height: 220)
        // Anchor at the hinge-side floor contact so every animation frame
        // stays attached to the same wall opening rather than drifting with
        // the changing transparent bounds in the source sheet.
        door.anchorPoint = CGPoint(x: 0.12, y: 0.04)
        // The tile point is the floor contact point; lift by half the visible
        // door height so the threshold meets the wall/floor seam.
        // Mirror the asset for the right-wall mounting so the door faces left,
        // toward the room. Shift the anchor by the same amount to preserve the
        // doorway's existing center position.
        door.xScale = -1
        door.position = CGPoint(x: tilePoint.x + 65, y: tilePoint.y)
        doorHingePosition = door.position
        // The supplied door art already contains the room's isometric
        // perspective. Keep the frame upright so it sits flush with the wall
        // treatment instead of introducing a second, exaggerated tilt.
        door.zRotation = 0
        door.zPosition = 2.7
        door.name = "entry-door"
        door.userData = NSMutableDictionary(dictionary: ["frames": frames])
        doorNode = door
        addChild(door)
    }

    private func toggleDoor() {
        guard let door = doorNode,
              let frames = door.userData?["frames"] as? [SKTexture] else { return }
        door.removeAllActions()
        let opening = Array(frames[8..<16])
        let closing = Array(frames[24..<32])
        // The artwork's transparent padding changes as the leaf swings. Keep
        // the jamb fixed by compensating the horizontal in-cell offset.
        let openingOffsets = Array(repeating: CGFloat(0), count: opening.count)
        let closingOffsets = Array(repeating: CGFloat(0), count: closing.count)
        if doorIsOpen {
            door.run(doorFrameSequence(closing, offsets: closingOffsets))
            doorIsOpen = false
        } else {
            door.run(.sequence([
                doorFrameSequence(opening, offsets: openingOffsets),
                .wait(forDuration: 1.2),
                doorFrameSequence(closing, offsets: closingOffsets),
                .run { [weak self] in self?.doorIsOpen = false }
            ]))
            doorIsOpen = true
        }
    }

    private func openDoorForDelivery() {
        guard let door = doorNode,
              let frames = door.userData?["frames"] as? [SKTexture], !doorIsOpen else { return }
        door.removeAllActions()
        door.run(doorFrameSequence(Array(frames[8..<16]), offsets: Array(repeating: CGFloat(0), count: 8)))
        doorIsOpen = true
    }

    private func closeDoorAfterDelivery() {
        guard let door = doorNode,
              let frames = door.userData?["frames"] as? [SKTexture], doorIsOpen else { return }
        door.removeAllActions()
        door.run(doorFrameSequence(Array(frames[24..<32]), offsets: Array(repeating: CGFloat(0), count: 8)))
        doorIsOpen = false
    }

    private func doorFrameSequence(_ frames: [SKTexture], offsets: [CGFloat]) -> SKAction {
        let steps = frames.enumerated().map { index, frame in
            SKAction.sequence([
                .run { [weak self] in
                    guard let self, let door = self.doorNode else { return }
                    door.texture = frame
                    door.position = CGPoint(x: self.doorHingePosition.x + offsets[index], y: self.doorHingePosition.y)
                },
                .wait(forDuration: 0.07)
            ])
        }
        return .sequence(steps)
    }

    private func addDoorMatAsset(at point: CGPoint) {
        guard let texture = cachedTexture(named: "doormat") else { return }
        let mat = SKSpriteNode(texture: texture)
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

    private func addPlantAsset(at point: CGPoint) {
        guard let texture = cachedTexture(named: "plant1") else { return }
        let plant = SKSpriteNode(texture: texture)
        plant.size = CGSize(width: 142, height: 171)
        // The source includes a soft contact shadow near its bottom edge;
        // anchor close to that edge so the pot rests on the floor coordinate.
        plant.anchorPoint = CGPoint(x: 0.5, y: 0.04)
        plant.position = point
        // Render in front of the wall seam/cap so the corner line does not
        // cut through the foliage, while staying behind the door and shelves.
        plant.zPosition = 2.35
        plant.name = "corner-plant"
        addChild(plant)
    }

    private func addBoard(at point: CGPoint) {
        guard let texture = cachedTexture(named: "board") else { return }
        let board = SKSpriteNode(texture: texture)
        board.size = CGSize(width: 190, height: 126)
        board.position = point
        board.zPosition = 2.42
        board.name = "notice-board"
        addChild(board)
    }

    private func addBookshelfUnitsOnRightWall() {
        guard let texture = cachedTexture(named: "bookshelf") else { return }
        // Mount a single unit near the fifth tile from the right edge.
        for (index, x) in [850.0].enumerated() {
            let shelf = SKSpriteNode(texture: texture)
            shelf.size = CGSize(width: 128, height: 94)
            shelf.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            // Keep the supplied artwork upright; its native perspective
            // provides the wall-facing appearance.
            shelf.zRotation = 0
            shelf.position = CGPoint(x: x, y: 520)
            shelf.zPosition = 2.62 + CGFloat(index) * 0.001
            shelf.name = "bookshelf-\(index + 1)"
            addChild(shelf)
        }
    }

    private func addDeskAssets() {
        let desks: [(String, CGPoint, CGSize)] = [
            // Window-side workstation.
            ("desk1", CGPoint(x: 400, y: 330), CGSize(width: 195, height: 130)),
            // Board-side workstation, offset below the wall prop.
            ("desk2", CGPoint(x: 580, y: 350), CGSize(width: 170, height: 156)),
            // Bookshelf-side workstation, kept clear of the doorway.
            ("desk3", CGPoint(x: 800, y: 260), CGSize(width: 170, height: 156)),
            // Single central workstation; the right-front path remains open.
            ("desk4", CGPoint(x: 640, y: 180), CGSize(width: 170, height: 156))
        ]
        for (name, point, size) in desks {
            guard let texture = cachedTexture(named: name) else { continue }
            let desk = SKSpriteNode(texture: texture)
            desk.size = size
            desk.anchorPoint = CGPoint(x: 0.5, y: 0.08)
            desk.position = point
            desk.zPosition = 1000 - point.y
            desk.name = name
            addChild(desk)
        }
    }

    private func addConferenceTable() {
        guard let texture = cachedTexture(named: "conftable") else { return }
        let table = SKSpriteNode(texture: texture)
        table.size = CGSize(width: 220, height: 147)
        table.anchorPoint = CGPoint(x: 0.5, y: 0.08)
        // Left-front edge, leaving a clear center aisle and door approach.
        table.position = CGPoint(x: 350, y: 170)
        table.zPosition = 1000 - table.position.y
        table.name = "conference-table"
        addChild(table)
    }

    private func addAdditionalRoomAssets() {
        // Floor props stay around the perimeter so the center and doorway
        // remain comfortable routes for walking characters.
        // Keep the stand just behind the wall-mounted door in the render
        // stack, while preserving its floor position.
        addRoomAsset("umbrella-stand", at: CGPoint(x: 985, y: 330), size: CGSize(width: 66, height: 112), anchor: CGPoint(x: 0.5, y: 0.06), z: 2.65)
        // Left corner floor tile (the first tile on the front-left edge).
        addRoomAsset("plant-table", at: CGPoint(x: 185, y: 265), size: CGSize(width: 76, height: 108), anchor: CGPoint(x: 0.5, y: 0.06), z: 735)

        // Wall decor is placed above the furniture band and rendered in front
        // of the wall surface, matching the notice board treatment.
        addRoomAsset("wall-art", at: CGPoint(x: 760, y: 610), size: CGSize(width: 82, height: 108), anchor: CGPoint(x: 0.5, y: 0.5), z: 2.43)
    }

    private func addRoomAsset(_ name: String, at point: CGPoint, size: CGSize, anchor: CGPoint, z: CGFloat) {
        guard let texture = cachedTexture(named: name) else { return }
        let asset = SKSpriteNode(texture: texture)
        asset.size = size
        asset.anchorPoint = anchor
        asset.position = point
        asset.zPosition = z
        asset.name = name
        addChild(asset)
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
        guard let texture = cachedTexture(named: slice) else { return }
        let tile = SKSpriteNode(texture: texture); tile.position = point; tile.size = size; tile.zPosition = 0; addChild(tile)
    }

    private func drawTiledFloor() {
        // This supplied asset is already a complete raised wooden plank tile;
        // cache it once so the 100 floor cells share a single texture.
        let tileTexture = cachedTexture(named: "floorTile")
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
        guard col >= 0, col < gridSize, row >= 0, row < gridSize else { return nil }
        return (col, row)
    }
    private func isTileWalkable(_ tile: (Int, Int)) -> Bool {
        tile.0 >= 0 && tile.0 < gridSize && tile.1 >= 0 && tile.1 < gridSize && isWalkable(tileToWorld(col: tile.0, row: tile.1))
    }
    private func findPath(from start: (Int, Int), to goal: (Int, Int)) -> [(Int, Int)]? {
        guard isTileWalkable(start), isTileWalkable(goal) else { return nil }
        let key: ((Int, Int)) -> String = { "\($0.0):\($0.1)" }
        var queue = [start], head = 0
        var previous: [String: (Int, Int)?] = [key(start): nil]
        let directions = [(1, 0), (-1, 0), (0, 1), (0, -1)]
        while head < queue.count {
            let current = queue[head]; head += 1
            if current == goal {
                var path: [(Int, Int)] = []; var step: (Int, Int)? = goal
                while let tile = step { path.append(tile); step = previous[key(tile)] ?? nil }
                return path.reversed()
            }
            for direction in directions {
                let next = (current.0 + direction.0, current.1 + direction.1)
                let nextKey = key(next)
                guard isTileWalkable(next), previous[nextKey] == nil, next != start else { continue }
                previous[nextKey] = current; queue.append(next)
            }
        }
        return nil
    }
    @discardableResult
    private func requestRoute(to destination: (Int, Int)) -> Bool {
        guard let path = findPath(from: nearestTile(to: player.position), to: destination) else { return false }
        route = Array(path.dropFirst()); targetTile = destination
        target = route.first.map { tileToWorld(col: $0.0, row: $0.1) }
        if route.isEmpty { playerWalking = false; playAnimation(player, row: 2) }
        return true
    }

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
        player = person("YOU", color: .systemOrange); player.position = CGPoint(x: 640, y: 270); player.zPosition = 2000 - player.position.y; addChild(player)
        courier = person("COURIER", color: .systemBlue); courier.position = CGPoint(x: 1090, y: 330); courier.zPosition = 1700; addChild(courier)
    }

    private func addUserCharacter() {
        player = person("YOU", color: .systemOrange)
        // Start on the front/bottom corner tile of the floor grid.
        player.position = tileToWorld(col: 0, row: 0)
        player.zPosition = 2000 - player.position.y
        playAnimation(player, row: 2)
        addChild(player)
    }

    private func addCourierCharacter() {
        courier = person("COURIER", color: .systemBlue)
        courier.position = CGPoint(x: 1090, y: 330)
        courier.zPosition = 1700
        addChild(courier)
    }

    private func addMaraCharacter() {
        let mara = person("MARA", color: .systemRed, showLabel: false)
        let position = tileToWorld(col: 7, row: 7)
        mara.position = position
        mara.zPosition = 2000 - position.y
        agents["mara"] = mara
        agentHomes["mara"] = position
        addChild(mara)
        // Mara's clipboard/envelope pose keeps her visibly working while
        // remaining upright with both feet planted on the floor tile.
        playAnimation(mara, row: 3)
    }

    private func addFinCharacter() {
        let fin = person("FIN", color: .systemYellow, showLabel: false)
        // Right-middle: two tiles from the right wall and three forward from
        // the rear corner, clear of the bookshelf-side desk.
        let position = tileToWorld(col: 8, row: 6)
        fin.position = position
        fin.zPosition = 2000 - position.y
        agents["fin"] = fin
        agentHomes["fin"] = position
        addChild(fin)
        // Keep Fin oriented toward Mara while retaining his stationary,
        // invoice-folder-and-coffee pose.
        playAnimation(fin, row: 2)
        if let sprite = fin.userData?["sprite"] as? SKSpriteNode { sprite.xScale = -1 }
    }

    private func addCleoCharacter() {
        let cleo = person("CLEO", color: .systemTeal, showLabel: false)
        // Left-middle: two tiles in from the left wall and three forward from
        // the rear corner, clear of the window-side desk.
        let position = tileToWorld(col: 2, row: 6)
        cleo.position = position
        cleo.zPosition = 2000 - position.y
        agents["cleo"] = cleo
        agentHomes["cleo"] = position
        addChild(cleo)
        // The standing calendar pose keeps the notebook visible while she
        // faces slightly toward Mara in the rear-center.
        playAnimation(cleo, row: 2)
        if let sprite = cleo.userData?["sprite"] as? SKSpriteNode { sprite.xScale = 1 }
    }

    private func addTobyCharacter() {
        let toby = person("TOBY", color: .systemPurple, showLabel: false)
        // Front-right: about two tiles behind the front border and three tiles
        // in from the right edge, clear of the nearby desk.
        let position = tileToWorld(col: 7, row: 3)
        toby.position = position
        toby.zPosition = 2000 - position.y
        agents["toby"] = toby
        agentHomes["toby"] = position
        addChild(toby)
        playAnimation(toby, row: 2)
        // Face inward toward the center of the room.
        if let sprite = toby.userData?["sprite"] as? SKSpriteNode { sprite.xScale = -1 }
    }

    private func person(_ name: String, color: SKColor, showLabel: Bool = true) -> SKShapeNode {
        let node = SKShapeNode(circleOfRadius: 20); node.fillColor = color; node.strokeColor = .white.withAlphaComponent(0.8); node.lineWidth = 3
        let shadow = SKShapeNode(ellipseOf: CGSize(width: 48, height: 14))
        shadow.fillColor = .black.withAlphaComponent(0.2); shadow.strokeColor = .clear; shadow.position = CGPoint(x: 0, y: -18); shadow.zPosition = -2
        node.addChild(shadow)
        let sheetName = "\(name.lowercased() == "you" ? "user_male" : name.lowercased())-normalized"
        if let sheet = cachedTexture(named: sheetName, directory: "characters-normalized") {
            // Extract the fixed 8x6 atlas cells once. The sheets are authored on
            // a consistent 256px grid; preserving that grid avoids pose zooming
            // and keeps every character on the same baseline.
            // The supplied courier atlas is 7x6; the user atlas is 8x6.
            let lowerName = name.lowercased()
            let columns = ["courier", "fin", "cleo", "toby"].contains(lowerName) ? 7 : 8
            let frames = atlasFrames(from: sheet, columns: columns)
            let frame = frames[0]
            let sprite = SKSpriteNode(texture: frame); sprite.size = CGSize(width: 112, height: 156); sprite.position = CGPoint(x: 0, y: 60); node.addChild(sprite)
            node.userData = NSMutableDictionary(dictionary: ["sprite": sprite, "sheet": sheet, "frames": frames, "columns": columns])
            playAnimation(node, row: 0)
            node.fillColor = .clear; node.strokeColor = .clear
        }
        if showLabel {
            let label = SKLabelNode(text: name); label.fontName = "Menlo-Bold"; label.fontSize = 8; label.fontColor = .white; label.position = CGPoint(x: 0, y: -34); label.horizontalAlignmentMode = .center; node.addChild(label)
        }
        return node
    }

    override func mouseDown(with event: NSEvent) {
        let point = event.location(in: self)
        if let door = doorNode, door.calculateAccumulatedFrame().insetBy(dx: -12, dy: -12).contains(point) {
            toggleDoor()
            return
        }
        for (id, node) in agents where node.calculateAccumulatedFrame().insetBy(dx: -18, dy: -18).contains(point) {
            store?.selectedAgent = id
            greetedAgent = nil
            // Selecting a specialist also walks the user to the nearest open tile.
            let approach = CGPoint(x: node.position.x, y: node.position.y - 62)
            if let tile = worldToTile(approach) {
                if requestRoute(to: tile) { showTargetMarker(at: tileToWorld(col: tile.0, row: tile.1)) }
            }
            return
        }
        if let tile = worldToTile(point), requestRoute(to: tile) { setFloorHover(tile); showTargetMarker(at: tileToWorld(col: tile.0, row: tile.1)) }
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
        if event.keyCode == 35 { togglePathMap(); return } // P toggles the walkability map.
        let current = nearestTile(to: player.position)
        var col = current.0, row = current.1
        switch event.keyCode {
        case 123, 0: col -= 1       // ← / A
        case 124, 2: col += 1       // → / D
        case 125, 1: row -= 1       // ↓ / S
        case 126, 13: row += 1      // ↑ / W
        default: return
        }
        guard col >= 0, row >= 0, col < gridSize, row < gridSize else { return }
        if requestRoute(to: (col, row)) { showTargetMarker(at: tileToWorld(col: col, row: row)) }
    }

    private func playAnimation(_ node: SKNode, row: Int) {
        guard let data = node.userData,
              let sprite = data["sprite"] as? SKSpriteNode,
              let frames = data["frames"] as? [SKTexture] else { return }
        let columns = data["columns"] as? Int ?? 8
        let safeRow = max(0, min(5, row))
        let rowFrames = Array(frames[(safeRow * columns)..<(safeRow * columns + columns)])
        sprite.removeAllActions()
        // Lower the processing pose behind the desk to sell a seated posture;
        // restore the taller placement for walking and handoff states.
        sprite.position = CGPoint(x: 0, y: row == 3 ? 42 : 60)
        sprite.setScale(row == 3 ? 0.92 : 1.0)
        // The standing row contains multiple near-identical poses, but cycling
        // them makes an idle character visibly sway. Keep one frame fixed while
        // preserving animated rows for walking and work states.
        if row == 2 {
            sprite.texture = rowFrames[0]
            return
        }
        sprite.run(.repeatForever(.animate(with: rowFrames, timePerFrame: row == 3 ? 0.24 : 0.12, resize: false, restore: false)))
    }

    private func atlasFrames(from sheet: SKTexture, columns: Int) -> [SKTexture] {
        (0..<6).flatMap { row in
            (0..<columns).map { column in
                return SKTexture(rect: CGRect(x: CGFloat(column) / CGFloat(columns),
                                              y: CGFloat(5 - row) / 6.0,
                                              width: 1.0 / CGFloat(columns),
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
    override func update(_ currentTime: TimeInterval) {
        guard let target else { return }
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 0.05); lastUpdate = currentTime
        let dx = target.x - player.position.x, dy = target.y - player.position.y
        let distance = max(1, sqrt(dx * dx + dy * dy))
        if distance < 4 {
            player.position = target
            if !route.isEmpty {
                route.removeFirst()
                self.target = route.first.map { tileToWorld(col: $0.0, row: $0.1) }
            } else {
                self.target = nil; targetTile = nil; targetMarker?.removeFromParent()
                if playerWalking { playerWalking = false; playAnimation(player, row: 2) }
                if let id = store?.selectedAgent, greetedAgent != id, let node = agents[id] { showCallout("READY", on: node); greetedAgent = id }
            }
        } else {
            if !playerWalking { playerWalking = true; setFacing(player, dx: dx, dy: dy) }
            let next = CGPoint(x: player.position.x + dx / distance * CGFloat(dt) * 150,
                               y: player.position.y + dy / distance * CGFloat(dt) * 150)
            if isWalkable(next) { player.position = next }
            else { route.removeAll(); self.target = nil; targetTile = nil; playerWalking = false; playAnimation(player, row: 2) }
        }
        player.zPosition = 2000 - player.position.y
    }

    func triggerDelivery() {
        guard mail == nil, courier.isHidden else { return }
        courier.isHidden = false
        courier.removeAllActions()
        courier.position = CGPoint(x: 1090, y: 330)
        courier.zPosition = 1700
        let doorWasOpen = doorIsOpen
        openDoorForDelivery()
        let parcel = SKShapeNode(rectOf: CGSize(width: 26, height: 18), cornerRadius: 3)
        parcel.fillColor = .white; parcel.strokeColor = .systemRed; parcel.lineWidth = 1.5
        parcel.position = CGPoint(x: 28, y: 48); parcel.zPosition = 20
        courier.addChild(parcel); courierParcel = parcel
        // Approach the manager's desk from the door, keeping the courier on
        // the open aisle rather than cutting through the workstations.
        let inbound = [CGPoint(x: 1030, y: 300), CGPoint(x: 900, y: 270),
                       CGPoint(x: 760, y: 300), CGPoint(x: 650, y: 340),
                       CGPoint(x: 580, y: 385)]
        let outbound = inbound.dropLast().reversed() + [CGPoint(x: 1090, y: 330)]
        let walkIn = inbound.map { faceAndWalk(courier, to: $0, duration: 0.28) }
        let walkOut = outbound.map { faceAndWalk(courier, to: $0, duration: 0.28) }
        courier.run(.sequence((doorWasOpen ? [] : [.wait(forDuration: 0.58)]) + walkIn + [
            .run { [weak self] in self?.playAnimation(self?.courier ?? SKNode(), row: 3) },
            .wait(forDuration: 0.55),
            .run { [weak self] in self?.spawnMail() },
            .wait(forDuration: 0.35),
            .run { [weak self] in if let self { self.playAnimation(self.courier, row: 0) } }
        ] + walkOut + [
            .run { [weak self] in self?.closeDoorAfterDelivery() },
            .wait(forDuration: 0.58),
            .hide()
        ]))
    }
    private func spawnMail() {
        courierParcel?.removeFromParent()
        courierParcel = nil
        let m: SKShapeNode
        if let texture = cachedTexture(named: "mail-states-01") {
            let sprite = SKShapeNode(rectOf: CGSize(width: 46, height: 34), cornerRadius: 6)
            sprite.fillColor = .white; sprite.strokeColor = .systemRed; sprite.lineWidth = 2
            let envelope = SKSpriteNode(texture: texture); envelope.size = CGSize(width: 42, height: 30); sprite.addChild(envelope)
            m = sprite
        } else { m = SKShapeNode(rectOf: CGSize(width: 34, height: 22), cornerRadius: 4); m.fillColor = .white; m.strokeColor = .systemRed }
        // Mail lands on the manager's desk after the courier handoff.
        m.position = CGPoint(x: 580, y: 385); m.zPosition = 1000; addChild(m); mail = m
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

    private func togglePathMap() {
        if let pathMapOverlay {
            pathMapOverlay.removeFromParent()
            self.pathMapOverlay = nil
            return
        }
        let overlay = SKNode(); overlay.name = "walkability-map"; overlay.zPosition = 1.45
        for row in 0..<gridSize {
            for col in 0..<gridSize {
                let center = tileToWorld(col: col, row: row)
                let tile = SKShapeNode(path: polygon([
                    [center.x, center.y + tileHeight / 2],
                    [center.x + tileWidth / 2, center.y],
                    [center.x, center.y - tileHeight / 2],
                    [center.x - tileWidth / 2, center.y]
                ]))
                let walkable = isTileWalkable((col, row))
                tile.fillColor = walkable ? .systemGreen.withAlphaComponent(0.20) : .systemRed.withAlphaComponent(0.28)
                tile.strokeColor = walkable ? .systemGreen.withAlphaComponent(0.65) : .systemRed.withAlphaComponent(0.75)
                tile.lineWidth = 1.5
                tile.name = "path-\(col)-\(row)-\(walkable ? "open" : "blocked")"
                overlay.addChild(tile)
            }
        }
        addChild(overlay)
        pathMapOverlay = overlay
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
        let onCorner = floor.contains { hypot(point.x - $0[0], point.y - $0[1]) < 1.0 }
        guard pointInPolygon(point, floor) || onCorner else { return false }
        // Keep this collision map in the same coordinate space as the current
        // furniture layout. The doorway and the main center aisle remain open.
        let obstacles = [
            CGRect(x: 355, y: 315, width: 90, height: 38), // desk1 contact
            CGRect(x: 545, y: 333, width: 80, height: 38), // desk2 contact
            CGRect(x: 755, y: 245, width: 90, height: 38), // desk3 contact
            CGRect(x: 605, y: 165, width: 90, height: 38), // desk4 contact
            CGRect(x: 310, y: 160, width: 120, height: 42), // conference table contact
            CGRect(x: 172, y: 258, width: 32, height: 32), // plant table contact
            CGRect(x: 978, y: 328, width: 24, height: 28), // umbrella stand contact
            CGRect(x: 628, y: 455, width: 24, height: 25) // corner plant contact
        ]
        return !obstacles.contains { $0.contains(point) }
    }

    private func pointInPolygon(_ point: CGPoint, _ points: [[CGFloat]]) -> Bool {
        var inside = false; var j = points.count - 1
        for i in points.indices { let xi = points[i][0], yi = points[i][1], xj = points[j][0], yj = points[j][1]; let intersects = ((yi > point.y) != (yj > point.y)) && (point.x < (xj - xi) * (point.y - yi) / max(0.0001, yj - yi) + xi); if intersects { inside.toggle() }; j = i }
        return inside
    }

    private func polygon(_ points: [[CGFloat]]) -> CGPath { let p = CGMutablePath(); p.move(to: CGPoint(x: points[0][0], y: points[0][1])); for point in points.dropFirst() { p.addLine(to: CGPoint(x: point[0], y: point[1])) }; p.closeSubpath(); return p }
}
