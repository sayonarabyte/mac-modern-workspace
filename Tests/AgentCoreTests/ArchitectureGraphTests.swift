import XCTest
@testable import AgentCore

final class ArchitectureGraphTests: XCTestCase {
    var tempDir: URL!
    var fileSystem: ArchitectureFileSystem!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ArchitectureGraphTests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        fileSystem = ArchitectureFileSystem(projectRootURL: tempDir)
    }

    override func tearDownWithError() throws {
        if let tempDir = tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
        try super.tearDownWithError()
    }

    // MARK: - Serialization & Models

    func testManifestJSONSerializationRoundTrip() throws {
        let node1 = CanvasNode(
            id: "node_1",
            title: "Input Interface",
            tier: 0,
            docSlug: "input-interface",
            boundaryPorts: [
                BoundaryPort(id: "p1", label: "Request", direction: .input),
                BoundaryPort(id: "p2", label: "Stream", direction: .output)
            ]
        )
        let node2 = CanvasNode(
            id: "node_2",
            title: "Processing Engine",
            tier: 0,
            docSlug: "processing-engine",
            boundaryPorts: [
                BoundaryPort(id: "p3", label: "Payload", direction: .input)
            ]
        )
        let edge = CanvasEdge(
            id: "edge_1",
            tier: 0,
            source: .nodePort(nodeId: "node_1", portId: "p2"),
            target: .nodePort(nodeId: "node_2", portId: "p3")
        )

        let manifest = CanvasManifest(
            schemaVersion: "1.0.0",
            revision: 4,
            viewportState: CanvasViewportState(panX: 10, panY: 20, zoomScale: 1.5),
            nodes: [node1, node2],
            edges: [edge]
        )

        let encoder = JSONEncoder()
        let data = try encoder.encode(manifest)
        let decoder = JSONDecoder()
        let decoded = try decoder.decode(CanvasManifest.self, from: data)

        XCTAssertEqual(decoded.schemaVersion, "1.0.0")
        XCTAssertEqual(decoded.revision, 4)
        XCTAssertEqual(decoded.viewportState?.zoomScale, 1.5)
        XCTAssertEqual(decoded.nodes.count, 2)
        XCTAssertEqual(decoded.edges.count, 1)
        XCTAssertEqual(decoded.edges[0].source, .nodePort(nodeId: "node_1", portId: "p2"))
    }

    func testNodeAnchorPointCalculation() {
        let node = CanvasNode(
            id: "node_test",
            title: "Test Node",
            tier: 0,
            positionX: 100,
            positionY: 200,
            width: 200,
            height: 100,
            docSlug: "test",
            boundaryPorts: [
                BoundaryPort(id: "in_1", label: "In1", direction: .input),
                BoundaryPort(id: "out_1", label: "Out1", direction: .output)
            ]
        )

        let inAnchor = node.anchorPoint(for: "in_1")
        XCTAssertNotNil(inAnchor)
        XCTAssertEqual(inAnchor?.x, 100.0) // Left edge
        XCTAssertEqual(inAnchor?.y, 250.0) // Middle of height (1 port: 100 / (1 + 1) = 50 -> 200 + 50)

        let outAnchor = node.anchorPoint(for: "out_1")
        XCTAssertNotNil(outAnchor)
        XCTAssertEqual(outAnchor?.x, 300.0) // Right edge (100 + 200)
        XCTAssertEqual(outAnchor?.y, 250.0)

        // Verify multi-port vertical slot centers match VStack equal-height distribution (0.25H and 0.75H)
        let multiPortNode = CanvasNode(
            id: "node_multi",
            title: "Multi Port",
            tier: 0,
            positionX: 0,
            positionY: 0,
            width: 200,
            height: 100,
            docSlug: "multi-port",
            boundaryPorts: [
                BoundaryPort(id: "in_top", label: "Top", direction: .input),
                BoundaryPort(id: "in_bottom", label: "Bottom", direction: .input)
            ]
        )
        XCTAssertEqual(multiPortNode.anchorPoint(for: "in_top")?.y, 25.0)
        XCTAssertEqual(multiPortNode.anchorPoint(for: "in_bottom")?.y, 75.0)
    }

    // MARK: - GraphValidator Invariants

    func testValidatorRejectsDepthLimitExceeded() {
        let invalidNode = CanvasNode(
            id: "node_deep",
            title: "Too Deep",
            tier: 2,
            docSlug: "too-deep"
        )
        let manifest = CanvasManifest(nodes: [invalidNode])

        XCTAssertThrowsError(try GraphValidator.validate(manifest: manifest)) { error in
            guard let valError = error as? GraphValidationError else {
                XCTFail("Expected GraphValidationError"); return
            }
            if case .depthLimitExceeded(let nodeId, let tier) = valError {
                XCTAssertEqual(nodeId, "node_deep")
                XCTAssertEqual(tier, 2)
            } else {
                XCTFail("Expected depthLimitExceeded, got \(valError)")
            }
        }
    }

    func testValidatorRejectsCrossTierTunneling() {
        let parent1 = CanvasNode(id: "p1", title: "Parent 1", tier: 0, docSlug: "p1")
        let parent2 = CanvasNode(id: "p2", title: "Parent 2", tier: 0, docSlug: "p2")
        let child1 = CanvasNode(
            id: "c1", title: "Child 1", tier: 1, parentId: "p1", docSlug: "c1",
            boundaryPorts: [BoundaryPort(id: "c1_out", label: "Out", direction: .output)]
        )
        let child2 = CanvasNode(
            id: "c2", title: "Child 2", tier: 1, parentId: "p2", docSlug: "c2",
            boundaryPorts: [BoundaryPort(id: "c2_in", label: "In", direction: .input)]
        )

        // Attempt direct cross-tier tunneling from child in p1 to child in p2
        let tunnelingEdge = CanvasEdge(
            id: "e_tunnel",
            tier: 1,
            parentComponentId: "p1",
            source: .nodePort(nodeId: "c1", portId: "c1_out"),
            target: .nodePort(nodeId: "c2", portId: "c2_in")
        )

        let manifest = CanvasManifest(nodes: [parent1, parent2, child1, child2], edges: [tunnelingEdge])
        XCTAssertThrowsError(try GraphValidator.validate(manifest: manifest)) { error in
            guard let valError = error as? GraphValidationError else {
                XCTFail("Expected GraphValidationError"); return
            }
            if case .crossTierTunneling = valError {
                // Succeeded in detecting cross-tier tunneling
            } else {
                XCTFail("Expected crossTierTunneling, got \(valError)")
            }
        }
    }

    func testValidatorDetectsCycles() {
        let n1 = CanvasNode(
            id: "n1", title: "N1", tier: 0, docSlug: "n1",
            boundaryPorts: [BoundaryPort(id: "n1_in", label: "In", direction: .input), BoundaryPort(id: "n1_out", label: "Out", direction: .output)]
        )
        let n2 = CanvasNode(
            id: "n2", title: "N2", tier: 0, docSlug: "n2",
            boundaryPorts: [BoundaryPort(id: "n2_in", label: "In", direction: .input), BoundaryPort(id: "n2_out", label: "Out", direction: .output)]
        )

        let e1 = CanvasEdge(id: "e1", tier: 0, source: .nodePort(nodeId: "n1", portId: "n1_out"), target: .nodePort(nodeId: "n2", portId: "n2_in"))
        let e2 = CanvasEdge(id: "e2", tier: 0, source: .nodePort(nodeId: "n2", portId: "n2_out"), target: .nodePort(nodeId: "n1", portId: "n1_in"))

        let manifest = CanvasManifest(nodes: [n1, n2], edges: [e1, e2])
        XCTAssertThrowsError(try GraphValidator.validate(manifest: manifest)) { error in
            guard let valError = error as? GraphValidationError else {
                XCTFail("Expected GraphValidationError"); return
            }
            if case .cycleDetected = valError {
                // Succeeded in detecting cycle
            } else {
                XCTFail("Expected cycleDetected, got \(valError)")
            }
        }
    }

    // MARK: - ArchitectureFileSystem & Quarantining

    func testFileSystemLoadEmptyFallbackAndSave() async throws {
        // Missing graph.json should return default envelope
        let initial = try await fileSystem.loadManifest()
        XCTAssertEqual(initial.schemaVersion, "1.0.0")
        XCTAssertEqual(initial.nodes.count, 0)

        // Save a valid manifest
        let node = CanvasNode(id: "test", title: "Saved Node", tier: 0, docSlug: "saved")
        let manifest = CanvasManifest(nodes: [node])
        try await fileSystem.saveManifest(manifest)

        // Reload
        let reloaded = try await fileSystem.loadManifest()
        XCTAssertEqual(reloaded.nodes.count, 1)
        XCTAssertEqual(reloaded.nodes[0].title, "Saved Node")
    }

    func testCorruptManifestQuarantine() async throws {
        // Write corrupted JSON
        let manifestURL = fileSystem.graphManifestURL
        try FileManager.default.createDirectory(at: fileSystem.architectureDirectoryURL, withIntermediateDirectories: true)
        try "{ this is corrupt json !!! ".write(to: manifestURL, atomically: true, encoding: .utf8)

        // Loading should throw and quarantine the file
        do {
            _ = try await fileSystem.loadManifest()
            XCTFail("Expected decoding failure")
        } catch {
            // Check that quarantine backup was created
            let backups = try? FileManager.default.contentsOfDirectory(atPath: fileSystem.backupDirectoryURL.path)
            XCTAssertNotNil(backups)
            XCTAssertTrue(backups?.contains(where: { $0.hasPrefix("corrupt-") }) ?? false)
        }
    }

    func testEnsureNodeDocumentAndSanitizeSlug() async throws {
        let slug = fileSystem.sanitizeSlug("Storage Subsystem @ V1!!")
        XCTAssertEqual(slug, "storage-subsystem-v1")

        let docURL = try await fileSystem.ensureNodeDocument(slug: slug, title: "Storage Subsystem")
        XCTAssertTrue(FileManager.default.fileExists(atPath: docURL.path))

        let content = try String(contentsOf: docURL, encoding: .utf8)
        XCTAssertTrue(content.contains("# Storage Subsystem"))
        XCTAssertTrue(content.contains("## Purpose & Responsibilities"))
    }

    // MARK: - DAGLayoutSolver

    func testDAGLayoutSolverPositionsComponentsDeterministically() {
        let comp1 = ProposedComponent(
            id: "comp_1",
            title: "Frontend Service",
            tier: 0,
            boundaryPorts: [BoundaryPort(id: "p1", label: "Out", direction: .output)]
        )
        let comp2 = ProposedComponent(
            id: "comp_2",
            title: "Backend API",
            tier: 0,
            boundaryPorts: [BoundaryPort(id: "p2", label: "In", direction: .input), BoundaryPort(id: "p3", label: "Out", direction: .output)]
        )
        let comp3 = ProposedComponent(
            id: "comp_3",
            title: "Database Cluster",
            tier: 0,
            boundaryPorts: [BoundaryPort(id: "p4", label: "In", direction: .input)]
        )

        let edge1 = CanvasEdge(
            id: "e1",
            tier: 0,
            source: .nodePort(nodeId: "comp_1", portId: "p1"),
            target: .nodePort(nodeId: "comp_2", portId: "p2")
        )
        let edge2 = CanvasEdge(
            id: "e2",
            tier: 0,
            source: .nodePort(nodeId: "comp_2", portId: "p3"),
            target: .nodePort(nodeId: "comp_3", portId: "p4")
        )

        let existing = CanvasManifest()
        let laidOut = DAGLayoutSolver.layout(
            proposedNodes: [comp1, comp2, comp3],
            proposedEdges: [edge1, edge2],
            existingManifest: existing
        )

        XCTAssertEqual(laidOut.count, 3)
        let node1 = laidOut.first(where: { $0.id == "comp_1" })!
        let node2 = laidOut.first(where: { $0.id == "comp_2" })!
        let node3 = laidOut.first(where: { $0.id == "comp_3" })!

        // Topological ordering requires X coordinates to be strictly increasing along edges:
        // comp_1 (Layer 0) < comp_2 (Layer 1) < comp_3 (Layer 2)
        XCTAssertLessThan(node1.positionX, node2.positionX)
        XCTAssertLessThan(node2.positionX, node3.positionX)
    }
}
