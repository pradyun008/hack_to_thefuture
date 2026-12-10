import CoreGraphics
import Foundation

/// Walking routes on the wall grid. Directions used to aim in a straight line at
/// the next door, which in L-shaped rooms and at door frames pointed into walls.
/// These search the same grid the walker collides with, so every route is one
/// the walker can actually take.
///
/// The search runs on 0.5 ft nodes, each covering 2×2 map cells and blocked if
/// any of them blocks. Moving next to a wall costs extra, so routes run through
/// the middle of doorways instead of scraping their frames.
final class NavGrid {
    static let size = 0.5
    let cols, rows: Int
    /// Open nodes.
    let free: [Bool]
    /// Nodes (8-way) to the nearest blocked node, capped at 3. Blocked nodes are 0.
    let clearance: [UInt8]

    init(_ floor: Floor) {
        let s = Self.size
        cols = Int((Double(floor.cols) * floor.cellSize / s).rounded(.up))
        rows = Int((Double(floor.rows) * floor.cellSize / s).rounded(.up))
        var free = [Bool](repeating: false, count: cols * rows)
        for r in 0..<rows {
            for c in 0..<cols {
                let x = Double(c) * s, y = Double(r) * s
                free[r * cols + c] = [0.125, 0.375].allSatisfy { dx in
                    [0.125, 0.375].allSatisfy { dy in floor.obstacle(at: CGPoint(x: x + dx, y: y + dy)) == nil }
                }
            }
        }
        // Breadth-first outward from every blocked node.
        var clearance = [UInt8](repeating: 3, count: cols * rows)
        var queue: [Int] = []
        for i in free.indices where !free[i] { clearance[i] = 0; queue.append(i) }
        var head = 0
        while head < queue.count {
            let i = queue[head]; head += 1
            let d = clearance[i]
            guard d < 2 else { continue }
            let c = i % cols, r = i / cols
            for dy in -1...1 {
                for dx in -1...1 where dx != 0 || dy != 0 {
                    let cc = c + dx, rr = r + dy
                    guard cc >= 0, rr >= 0, cc < cols, rr < rows else { continue }
                    let n = rr * cols + cc
                    if clearance[n] > d + 1 { clearance[n] = d + 1; queue.append(n) }
                }
            }
        }
        self.free = free
        self.clearance = clearance
    }

    func center(_ i: Int) -> CGPoint {
        CGPoint(x: (Double(i % cols) + 0.5) * Self.size, y: (Double(i / cols) + 0.5) * Self.size)
    }

    func node(at p: CGPoint) -> Int? {
        let c = Int(floor(p.x / Self.size)), r = Int(floor(p.y / Self.size))
        guard c >= 0, r >= 0, c < cols, r < rows else { return nil }
        return r * cols + c
    }

    /// Extra cost of stepping onto a node next to a wall.
    func weight(_ i: Int) -> Double {
        switch clearance[i] {
        case 1: 3
        case 2: 1.5
        default: 1
        }
    }
}

extension Floor {
    /// The free node nearest `p`, within 1 ft, that `p` can see in a straight line.
    private func entry(_ p: CGPoint) -> Int? {
        let g = nav
        guard let home = g.node(at: p) else { return nil }
        let c0 = home % g.cols, r0 = home / g.cols
        var best: (node: Int, d: Double)?
        for r in max(0, r0 - 2)...min(g.rows - 1, r0 + 2) {
            for c in max(0, c0 - 2)...min(g.cols - 1, c0 + 2) {
                let i = r * g.cols + c
                guard g.free[i] else { continue }
                let d = p.distance(to: g.center(i))
                if d <= 1, d < (best?.d ?? .infinity), isClear(p, g.center(i)) { best = (i, d) }
            }
        }
        return best?.node
    }

    /// No blocking cell on the straight line from `a` to `b`, checked every 0.1 ft.
    func isClear(_ a: CGPoint, _ b: CGPoint) -> Bool {
        let n = max(1, Int((a.distance(to: b) / 0.1).rounded(.up)))
        for k in 0...n {
            let t = Double(k) / Double(n)
            if obstacle(at: CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)) != nil { return false }
        }
        return true
    }

    /// The line from `a` to `b` is clear and keeps at least `keep` nodes of
    /// clearance all along it.
    private func isRoomy(_ a: CGPoint, _ b: CGPoint, keep: UInt8) -> Bool {
        guard isClear(a, b) else { return false }
        let g = nav
        let n = max(1, Int((a.distance(to: b) / 0.25).rounded(.up)))
        for k in 0...n {
            let t = Double(k) / Double(n)
            guard let i = g.node(at: CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)),
                  g.clearance[i] >= keep else { return false }
        }
        return true
    }

    /// Where to head for room `room`: its centre when that's open floor in the
    /// room, otherwise the roomiest open spot of the room nearest its centre.
    func target(ofRoom room: Int) -> CGPoint {
        let r = rooms[room].rect
        let c = CGPoint(x: r.midX, y: r.midY)
        if obstacle(at: c) == nil, roomIndex(at: c) == room { return c }
        let g = nav
        var best: (p: CGPoint, score: Double)?
        for i in g.free.indices where g.free[i] {
            let p = g.center(i)
            guard r.insetBy(dx: -0.5, dy: -0.5).contains(p), roomIndex(at: p) == room, obstacle(at: p) == nil else { continue }
            // Roomy spots first, then the nearest to the centre.
            let score = p.distance(to: c) + (g.clearance[i] >= 2 ? 0 : 1000)
            if score < (best?.score ?? .infinity) { best = (p, score) }
        }
        return best?.p ?? c
    }

    /// A walking route from `start` to `end`: the two points themselves with only
    /// the corners between them, every stretch clear of walls. Nil when either
    /// end is more than 1 ft from open floor or the two aren't connected.
    func path(from start: CGPoint, to end: CGPoint) -> (points: [CGPoint], feet: Double)? {
        guard let s = entry(start), let e = entry(end) else { return nil }
        if isClear(start, end), start.distance(to: end) < 1.5 || isRoomy(start, end, keep: 1) {
            return ([start, end], start.distance(to: end))
        }
        guard let nodes = search(from: s, to: e) else { return nil }
        let g = nav
        let raw = [start] + nodes.map(g.center) + [end]
        // Straighten: from each kept point, go as far along as a roomy straight
        // line allows. Lines touching the ends only need to be clear, since the
        // ends themselves may sit by a wall.
        var points = [start]
        var i = 0
        while i < raw.count - 1 {
            var j = i + 1
            var k = i + 2
            while k < raw.count {
                let ends = i == 0 || k == raw.count - 1
                let keep: UInt8 = ends ? 1 : 2
                if isRoomy(raw[i], raw[k], keep: keep) || (ends && isClear(raw[i], raw[k]) && k - i <= 3) {
                    j = k
                } else if k - j > 4 {
                    break
                }
                k += 1
            }
            points.append(raw[j])
            i = j
        }
        var feet = 0.0
        for (a, b) in zip(points, points.dropFirst()) { feet += a.distance(to: b) }
        return (points, feet)
    }

    /// A* over the nodes: 8-way, no cutting corners, wall-side nodes cost more.
    private func search(from s: Int, to e: Int) -> [Int]? {
        let g = nav
        let n = g.cols * g.rows
        var cost = [Double](repeating: .infinity, count: n)
        var from = [Int](repeating: -1, count: n)
        var done = [Bool](repeating: false, count: n)
        let ec = e % g.cols, er = e / g.cols
        func h(_ i: Int) -> Double {
            let dx = Double(abs(i % g.cols - ec)), dy = Double(abs(i / g.cols - er))
            return (max(dx, dy) + (2.squareRoot() - 1) * min(dx, dy))
        }
        var heap = Heap()
        cost[s] = 0
        heap.push(s, h(s))
        while let i = heap.pop() {
            if done[i] { continue }
            done[i] = true
            if i == e { break }
            let c = i % g.cols, r = i / g.cols
            for dy in -1...1 {
                for dx in -1...1 where dx != 0 || dy != 0 {
                    let cc = c + dx, rr = r + dy
                    guard cc >= 0, rr >= 0, cc < g.cols, rr < g.rows else { continue }
                    let j = rr * g.cols + cc
                    guard g.free[j], !done[j] else { continue }
                    if dx != 0, dy != 0, !g.free[r * g.cols + cc] || !g.free[rr * g.cols + c] { continue }
                    let step = (dx != 0 && dy != 0 ? 2.squareRoot() : 1) * g.weight(j)
                    if cost[i] + step < cost[j] {
                        cost[j] = cost[i] + step
                        from[j] = i
                        heap.push(j, cost[j] + h(j))
                    }
                }
            }
        }
        guard done[e] else { return nil }
        var nodes = [e]
        while let last = nodes.last, last != s { nodes.append(from[last]) }
        return nodes.reversed()
    }

    /// Walking feet from `start` to anywhere on this floor, from one search
    /// outward. Plain distances, without the wall-side cost. Nil where
    /// unreachable or more than 1 ft from open floor.
    func walkingDistances(from start: CGPoint) -> (CGPoint) -> Double? {
        guard let s = entry(start) else { return { _ in nil } }
        let g = nav
        let dist = distanceField(from: [(s, start.distance(to: g.center(s)))])
        return { [weak self] p in
            guard let self, let i = self.entry(p), dist[i].isFinite else { return nil }
            return dist[i] + p.distance(to: g.center(i))
        }
    }

    /// Feet to walk from any spot to the nearest open spot in `room`, by the
    /// node under the spot or a free neighbour, without line-of-sight checks:
    /// quick enough to ask thousands of times. Nil when the room can't be reached.
    func walkingDistances(toRoom room: Int) -> (CGPoint) -> Double? {
        let g = nav
        let seeds = g.free.indices.filter { g.free[$0] && roomIndex(at: g.center($0)) == room }.map { ($0, 0.0) }
        return roughLookup(distanceField(from: seeds))
    }

    /// Like `walkingDistances(from:)`, with the quick lookup of `walkingDistances(toRoom:)`.
    func roughWalkingDistances(from start: CGPoint) -> (CGPoint) -> Double? {
        guard let s = entry(start) else { return { _ in nil } }
        return roughLookup(distanceField(from: [(s, start.distance(to: nav.center(s)))]))
    }

    private func roughLookup(_ dist: [Double]) -> (CGPoint) -> Double? {
        let g = nav
        return { p in
            guard let home = g.node(at: p) else { return nil }
            let c0 = home % g.cols, r0 = home / g.cols
            var best = Double.infinity
            for r in max(0, r0 - 1)...min(g.rows - 1, r0 + 1) {
                for c in max(0, c0 - 1)...min(g.cols - 1, c0 + 1) {
                    let i = r * g.cols + c
                    if dist[i].isFinite { best = min(best, dist[i] + p.distance(to: g.center(i))) }
                }
            }
            return best.isFinite ? best : nil
        }
    }

    /// Plain Dijkstra over the grid from `seeds` (node, feet already walked).
    private func distanceField(from seeds: [(Int, Double)]) -> [Double] {
        let g = nav
        var dist = [Double](repeating: .infinity, count: g.cols * g.rows)
        var heap = Heap()
        for (s, d) in seeds where d < dist[s] { dist[s] = d; heap.push(s, d) }
        var done = [Bool](repeating: false, count: g.cols * g.rows)
        while let i = heap.pop() {
            if done[i] { continue }
            done[i] = true
            let c = i % g.cols, r = i / g.cols
            for dy in -1...1 {
                for dx in -1...1 where dx != 0 || dy != 0 {
                    let cc = c + dx, rr = r + dy
                    guard cc >= 0, rr >= 0, cc < g.cols, rr < g.rows else { continue }
                    let j = rr * g.cols + cc
                    guard g.free[j], !done[j] else { continue }
                    if dx != 0, dy != 0, !g.free[r * g.cols + cc] || !g.free[rr * g.cols + c] { continue }
                    let d = dist[i] + (dx != 0 && dy != 0 ? 2.squareRoot() : 1) * NavGrid.size
                    if d < dist[j] { dist[j] = d; heap.push(j, d) }
                }
            }
        }
        return dist
    }
}

/// A binary min-heap of node indices by priority.
/// A min-heap of node numbers by key.
struct Heap {
    private var items: [(node: Int, key: Double)] = []

    mutating func push(_ node: Int, _ key: Double) {
        items.append((node, key))
        var i = items.count - 1
        while i > 0 {
            let p = (i - 1) / 2
            guard items[p].key > items[i].key else { break }
            items.swapAt(p, i)
            i = p
        }
    }

    mutating func pop() -> Int? {
        guard let top = items.first else { return nil }
        let last = items.removeLast()
        if !items.isEmpty {
            items[0] = last
            var i = 0
            while true {
                let l = 2 * i + 1, r = l + 1
                var m = i
                if l < items.count, items[l].key < items[m].key { m = l }
                if r < items.count, items[r].key < items[m].key { m = r }
                if m == i { break }
                items.swapAt(m, i)
                i = m
            }
        }
        return top.node
    }
}
