import Foundation
import CoreGraphics

/// Geometric route type describing how an architectural edge should be drawn.
public enum EdgeRoute: Equatable, Sendable {
    case directBezier(start: CGPoint, end: CGPoint, control1: CGPoint, control2: CGPoint)
    case waypoints([CGPoint])
}

/// High-performance geometric edge router calculating obstacle avoidance and perimeter routes around node bodies.
public struct EdgeRouteCalculator: Sendable {
    public static let defaultMargin: CGFloat = 20.0
    public static let defaultStub: CGFloat = 24.0

    /// Computes a collision-free geometric route between source and target port coordinates.
    public static func computeRoute(
        from start: CGPoint,
        to end: CGPoint,
        sourceNode: CanvasNode? = nil,
        targetNode: CanvasNode? = nil,
        allNodes: [CanvasNode] = [],
        margin: CGFloat = defaultMargin,
        stub: CGFloat = defaultStub
    ) -> EdgeRoute {
        // 1. Check for reverse flow (loopback / target to the left or vertically adjacent)
        let isReverseFlow = (start.x + stub) > (end.x - stub)

        if isReverseFlow {
            return .waypoints(
                computeReverseFlowWaypoints(
                    start: start,
                    end: end,
                    sourceNode: sourceNode,
                    targetNode: targetNode,
                    allNodes: allNodes,
                    margin: margin,
                    stub: stub
                )
            )
        }

        // 2. Forward flow: check if intermediate obstacles block the direct corridor
        let obstacles = findCorridorObstacles(
            from: start,
            to: end,
            sourceNode: sourceNode,
            targetNode: targetNode,
            allNodes: allNodes,
            margin: margin,
            stub: stub
        )

        if !obstacles.isEmpty {
            return .waypoints(
                computeObstacleAvoidanceWaypoints(
                    start: start,
                    end: end,
                    obstacles: obstacles,
                    allNodes: allNodes,
                    margin: margin,
                    stub: stub
                )
            )
        }

        // 3. Clear forward path: smooth direct cubic Bezier
        let dx = max(abs(end.x - start.x) * 0.5, 48.0)
        let control1 = CGPoint(x: start.x + dx, y: start.y)
        let control2 = CGPoint(x: end.x - dx, y: end.y)
        return .directBezier(start: start, end: end, control1: control1, control2: control2)
    }

    // MARK: - Reverse Flow Routing

    private static func computeReverseFlowWaypoints(
        start: CGPoint,
        end: CGPoint,
        sourceNode: CanvasNode?,
        targetNode: CanvasNode?,
        allNodes: [CanvasNode],
        margin: CGFloat,
        stub: CGFloat
    ) -> [CGPoint] {
        let involvedNodes = [sourceNode, targetNode].compactMap { $0 }

        // Find rightmost and leftmost horizontal clearance extents
        let srcMaxX: CGFloat = sourceNode.map { CGFloat($0.positionX + $0.width) + margin } ?? (start.x + stub)
        let dstMinX: CGFloat = targetNode.map { CGFloat($0.positionX) - margin } ?? (end.x - stub)
        let rightX: CGFloat = max(start.x + stub, srcMaxX)
        let leftX: CGFloat = min(end.x - stub, dstMinX)

        // Find vertical boundaries of involved nodes
        let minY: CGFloat = involvedNodes.map { CGFloat($0.positionY) - margin }.min() ?? (min(start.y, end.y) - margin)
        let maxY: CGFloat = involvedNodes.map { CGFloat($0.positionY + $0.height) + margin }.max() ?? (max(start.y, end.y) + margin)

        // Determine whether to route over top or below bottom
        let midY = (start.y + end.y) / 2.0
        let preferAbove = midY <= (minY + maxY) / 2.0
        var detourY: CGFloat = preferAbove ? minY : maxY

        // Dynamic channel search: step outward if another node sits in the clearance corridor
        for _ in 0..<10 {
            let testRect = CGRect(
                x: min(leftX, rightX),
                y: detourY - 6,
                width: max(1, abs(rightX - leftX)),
                height: 12
            )
            let hasConflict = allNodes.contains { n in
                if n.id == sourceNode?.id || n.id == targetNode?.id { return false }
                let nr = CGRect(x: n.positionX, y: n.positionY, width: n.width, height: n.height)
                    .insetBy(dx: -margin, dy: -margin)
                return nr.intersects(testRect)
            }
            if !hasConflict { break }
            if preferAbove {
                detourY -= (margin + 12)
            } else {
                detourY += (margin + 12)
            }
        }

        return [
            start,
            CGPoint(x: rightX, y: start.y),
            CGPoint(x: rightX, y: detourY),
            CGPoint(x: leftX, y: detourY),
            CGPoint(x: leftX, y: end.y),
            end
        ]
    }

    // MARK: - Forward Obstacle Avoidance Routing

    private static func findCorridorObstacles(
        from start: CGPoint,
        to end: CGPoint,
        sourceNode: CanvasNode?,
        targetNode: CanvasNode?,
        allNodes: [CanvasNode],
        margin: CGFloat,
        stub: CGFloat
    ) -> [CanvasNode] {
        let corridorRect = CGRect(
            x: start.x + stub,
            y: min(start.y, end.y) - margin,
            width: max(1, (end.x - stub) - (start.x + stub)),
            height: max(margin * 2, abs(end.y - start.y) + margin * 2)
        )

        return allNodes.filter { node in
            if node.id == sourceNode?.id || node.id == targetNode?.id { return false }
            let nodeRect = CGRect(x: node.positionX, y: node.positionY, width: node.width, height: node.height)
            return nodeRect.intersects(corridorRect)
        }
    }

    private static func computeObstacleAvoidanceWaypoints(
        start: CGPoint,
        end: CGPoint,
        obstacles: [CanvasNode],
        allNodes: [CanvasNode],
        margin: CGFloat,
        stub: CGFloat
    ) -> [CGPoint] {
        let minX: CGFloat = obstacles.map { CGFloat($0.positionX) - margin }.min() ?? (start.x + stub)
        let maxX: CGFloat = obstacles.map { CGFloat($0.positionX + $0.width) + margin }.max() ?? (end.x - stub)
        let minY: CGFloat = obstacles.map { CGFloat($0.positionY) - margin }.min() ?? (min(start.y, end.y) - margin)
        let maxY: CGFloat = obstacles.map { CGFloat($0.positionY + $0.height) + margin }.max() ?? (max(start.y, end.y) + margin)

        let midY = (start.y + end.y) / 2.0
        let preferAbove = abs(minY - midY) <= abs(maxY - midY)
        var detourY: CGFloat = preferAbove ? minY : maxY

        // Clearance channel search
        for _ in 0..<10 {
            let testRect = CGRect(x: minX, y: detourY - 6, width: max(1, maxX - minX), height: 12)
            let hasConflict = allNodes.contains { n in
                if obstacles.contains(where: { $0.id == n.id }) { return false }
                let nr = CGRect(x: n.positionX, y: n.positionY, width: n.width, height: n.height)
                    .insetBy(dx: -margin, dy: -margin)
                return nr.intersects(testRect)
            }
            if !hasConflict { break }
            if preferAbove {
                detourY -= (margin + 12)
            } else {
                detourY += (margin + 12)
            }
        }

        return [
            start,
            CGPoint(x: max(start.x + stub, minX), y: start.y),
            CGPoint(x: max(start.x + stub, minX), y: detourY),
            CGPoint(x: min(end.x - stub, maxX), y: detourY),
            CGPoint(x: min(end.x - stub, maxX), y: end.y),
            end
        ]
    }
}
