import Foundation

public struct Tile: Hashable, Sendable {
    public var c: Int, r: Int
    public init(_ c: Int, _ r: Int) { self.c = c; self.r = r }
}

/// Desk positions, walkable floor and paths, derived only from the number of desks needed.
/// A desk covers (c, r) and (c+1, r). Its owner sits behind it at (c+1, r-1).
public struct OfficeLayout: Equatable, Sendable {
    public static let across = 5, baseRows = 4, pitch = 4
    public let rows: Int
    public let slots: [Tile]
    public var cols: Int { Self.across * Self.pitch + 2 }
    public var depth: Int { rows * Self.pitch + 2 }
    public let column = Tile(7, 8)
    /// Door is on the r = 0 wall.
    public let door = Tile(14, 0)
    public let blocked: Set<Tile>

    public init(highestSlot: Int) {
        var order: [Tile] = []
        var rows = Self.baseRows
        let managerCell = (c: 3, r: 1)
        // Base rows fill outward from the manager. Later rows append, so saved slots never move.
        let base = (0..<Self.baseRows).flatMap { r in (0..<Self.across).map { (c: $0, r: r) } }
            .sorted { a, b in
                func d(_ t: (c: Int, r: Int)) -> Int { let x = t.c - managerCell.c, y = t.r - managerCell.r; return (x*x + y*y) * 100 + t.r * 10 + t.c }
                return d(a) < d(b)
            }
        order = base.map { Tile($0.c * Self.pitch + 1, $0.r * Self.pitch + 2) }
        while order.count <= highestSlot {
            order += (0..<Self.across).map { Tile($0 * Self.pitch + 1, rows * Self.pitch + 2) }
            rows += 1
        }
        self.rows = rows
        slots = order
        blocked = Set(order.flatMap { [$0, Tile($0.c + 1, $0.r)] } + [Tile(7, 8)])
    }

    public func seat(_ slot: Int) -> Tile { Tile(slots[slot].c + 1, slots[slot].r - 1) }
    public func isWalkable(_ t: Tile) -> Bool { t.c >= 0 && t.r >= 0 && t.c < cols && t.r < depth && !blocked.contains(t) }

    public func path(from start: Tile, to goal: Tile) -> [Tile]? {
        guard isWalkable(start), isWalkable(goal) else { return nil }
        var queue = [start], head = 0
        var previous: [Tile: Tile] = [:]
        var seen: Set<Tile> = [start]
        while head < queue.count {
            let now = queue[head]; head += 1
            if now == goal {
                var path = [goal]
                while let p = previous[path.last!] { path.append(p) }
                return path.reversed()
            }
            for (dc, dr) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let next = Tile(now.c + dc, now.r + dr)
                if isWalkable(next), seen.insert(next).inserted { previous[next] = now; queue.append(next) }
            }
        }
        return nil
    }
}
