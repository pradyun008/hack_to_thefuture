import CoreGraphics
import Foundation

extension Floor {
    /// The middle of each window of room `r`: a connected run of window cells
    /// with a cell of the room right beside it.
    func windowSpots(inRoom r: Int) -> [CGPoint] {
        let c = cellSize
        let at = { (col: Int, row: Int) in CGPoint(x: (Double(col) + 0.5) * c, y: (Double(row) + 0.5) * c) }
        var seen = Set<Int>()
        var spots: [CGPoint] = []
        for row in 0..<rows {
            for col in 0..<cols where !seen.contains(row * cols + col) && kind(at: at(col, row)) == .window {
                var stack = [(col, row)]
                seen.insert(row * cols + col)
                var cells: [(Int, Int)] = []
                var touches = false
                while let (x, y) = stack.popLast() {
                    cells.append((x, y))
                    for dy in -1...1 {
                        for dx in -1...1 where dx != 0 || dy != 0 {
                            let nx = x + dx, ny = y + dy
                            guard nx >= 0, ny >= 0, nx < cols, ny < rows else { continue }
                            let q = at(nx, ny)
                            if kind(at: q) == .window {
                                if seen.insert(ny * cols + nx).inserted { stack.append((nx, ny)) }
                            } else if dx == 0 || dy == 0, roomIndex(at: q) == r {
                                touches = true
                            }
                        }
                    }
                }
                guard touches else { continue }
                let n = Double(cells.count)
                spots.append(CGPoint(x: cells.map { (Double($0.0) + 0.5) * c }.reduce(0, +) / n,
                                     y: cells.map { (Double($0.1) + 0.5) * c }.reduce(0, +) / n))
            }
        }
        return spots
    }
}
