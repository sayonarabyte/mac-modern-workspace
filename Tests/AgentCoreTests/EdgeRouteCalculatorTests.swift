import XCTest
@testable import AgentCore

final class EdgeRouteCalculatorTests: XCTestCase {
    func testClearForwardPathReturnsDirectBezier() {
        let nodeA = CanvasNode(
            id: "nodeA",
            title: "Node A",
            positionX: 0,
            positionY: 100,
            width: 200,
            height: 100,
            docSlug: "node-a"
        )
        let nodeB = CanvasNode(
            id: "nodeB",
            title: "Node B",
            positionX: 400,
            positionY: 100,
            width: 200,
            height: 100,
            docSlug: "node-b"
        )

        let start = CGPoint(x: 200, y: 150) // right of A
        let end = CGPoint(x: 400, y: 150)   // left of B

        let route = EdgeRouteCalculator.computeRoute(
            from: start,
            to: end,
            sourceNode: nodeA,
            targetNode: nodeB,
            allNodes: [nodeA, nodeB]
        )

        if case .directBezier(let s, let e, let c1, let c2) = route {
            XCTAssertEqual(s, start)
            XCTAssertEqual(e, end)
            XCTAssertGreaterThan(c1.x, s.x)
            XCTAssertLessThan(c2.x, e.x)
        } else {
            XCTFail("Expected directBezier for unblocked forward route")
        }
    }

    func testReverseFlowRoutesAroundPerimeter() {
        // Node B is on the right, Node A is on the left
        // Edge goes BACKWARDS from Node B to Node A
        let nodeA = CanvasNode(
            id: "nodeA",
            title: "Node A",
            positionX: 50,
            positionY: 100,
            width: 200,
            height: 100,
            docSlug: "node-a"
        )
        let nodeB = CanvasNode(
            id: "nodeB",
            title: "Node B",
            positionX: 450,
            positionY: 100,
            width: 200,
            height: 100,
            docSlug: "node-b"
        )

        let start = CGPoint(x: 650, y: 150) // right output of Node B
        let end = CGPoint(x: 50, y: 150)    // left input of Node A

        let route = EdgeRouteCalculator.computeRoute(
            from: start,
            to: end,
            sourceNode: nodeB,
            targetNode: nodeA,
            allNodes: [nodeA, nodeB]
        )

        if case .waypoints(let wps) = route {
            XCTAssertGreaterThanOrEqual(wps.count, 4)
            XCTAssertEqual(wps.first, start)
            XCTAssertEqual(wps.last, end)

            // Right extent must clear Node B's right edge
            let rightX = wps[1].x
            XCTAssertGreaterThanOrEqual(rightX, 650)

            // Left extent must clear Node A's left edge
            let leftX = wps[3].x
            XCTAssertLessThanOrEqual(leftX, 50)

            // Detour Y must be outside the vertical bounds of the nodes (100 to 200)
            let detourY = wps[2].y
            let outsideBounds = detourY <= 100 || detourY >= 200
            XCTAssertTrue(outsideBounds, "Detour Y \(detourY) must route around the node body, not through [100, 200]")
        } else {
            XCTFail("Expected waypoints for reverse flow route")
        }
    }

    func testForwardFlowWithIntermediateObstacleAvoidsObstacle() {
        let nodeA = CanvasNode(
            id: "nodeA",
            title: "Node A",
            positionX: 0,
            positionY: 100,
            width: 150,
            height: 100,
            docSlug: "node-a"
        )
        let obstacle = CanvasNode(
            id: "obs",
            title: "Obstacle Node",
            positionX: 250,
            positionY: 80,
            width: 150,
            height: 120,
            docSlug: "obs"
        )
        let nodeB = CanvasNode(
            id: "nodeB",
            title: "Node B",
            positionX: 500,
            positionY: 100,
            width: 150,
            height: 100,
            docSlug: "node-b"
        )

        let start = CGPoint(x: 150, y: 150) // right of A
        let end = CGPoint(x: 500, y: 150)   // left of B

        let route = EdgeRouteCalculator.computeRoute(
            from: start,
            to: end,
            sourceNode: nodeA,
            targetNode: nodeB,
            allNodes: [nodeA, obstacle, nodeB]
        )

        if case .waypoints(let wps) = route {
            XCTAssertGreaterThanOrEqual(wps.count, 4)
            let detourY = wps[2].y
            // Obstacle is from y=80 to y=200. Detour Y must clear it
            let clearsObstacle = detourY <= 80 || detourY >= 200
            XCTAssertTrue(clearsObstacle, "Detour Y \(detourY) must clear obstacle [80, 200]")
        } else {
            XCTFail("Expected obstacle-avoidance waypoints when obstacle is in the direct corridor")
        }
    }
}
