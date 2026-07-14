import SceneKit
import UIKit

/// Builds the 3D world from GameCore's WorldLayout — the layout data is the
/// single source of truth, so rules-layer collision and rendered walls can
/// never drift apart. (Replaces a hand-authored .scn; artists can later swap
/// visuals per node without touching the layout.)
final class HouseScene {

    let scene = SCNScene()
    let layout: WorldLayout

    private(set) var objectNodes: [UUID: SCNNode] = [:]
    private(set) var cheeseNodes: [UUID: SCNNode] = [:]
    private var droppedCheeseNodes: [UUID: SCNNode] = [:]

    private let wallHeight: CGFloat = 2.6
    /// Vertical offset applied to everything on the upper floor.
    static let upperFloorY: Float = 3.0

    init(layout: WorldLayout = .standardHouse()) {
        self.layout = layout
        buildLighting()
        buildFloors()
        buildWalls()
        buildStairMarkers()
        buildFrontDoorMarker()
        buildMessableObjects()
    }

    // MARK: - Static geometry

    private func buildLighting() {
        // Normal, bright lighting — hiding comes from geometry, not darkness
        // (FR-033: no artificial fog/darkness).
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 400
        scene.rootNode.addChildNode(ambient)

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 800
        sun.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 5, 0)
        scene.rootNode.addChildNode(sun)
    }

    private func buildFloors() {
        for (floor, bounds) in layout.floorBounds {
            let width = CGFloat(bounds.maxX - bounds.minX)
            let depth = CGFloat(bounds.maxZ - bounds.minZ)
            // Floor slabs are solid geometry: the upper slab is what blocks
            // line of sight between storeys (US6 scenario 4).
            let slab = SCNBox(width: width, height: 0.2, length: depth, chamferRadius: 0)
            slab.firstMaterial?.diffuse.contents = floorColor(for: floor)
            let node = SCNNode(geometry: slab)
            let center = bounds.center
            node.position = SCNVector3(Float(center.x), yOffset(for: floor) - 0.1, Float(center.z))
            node.name = "floor-\(floor.rawValue)"
            scene.rootNode.addChildNode(node)
        }
    }

    private func buildWalls() {
        for (floor, walls) in layout.walls {
            for (index, wall) in walls.enumerated() {
                let width = CGFloat(max(wall.maxX - wall.minX, 0.1))
                let depth = CGFloat(max(wall.maxZ - wall.minZ, 0.1))
                let box = SCNBox(width: width, height: wallHeight, length: depth, chamferRadius: 0)
                box.firstMaterial?.diffuse.contents = UIColor(white: 0.92, alpha: 1)
                let node = SCNNode(geometry: box)
                let center = wall.center
                node.position = SCNVector3(Float(center.x),
                                           yOffset(for: floor) + Float(wallHeight / 2),
                                           Float(center.z))
                node.name = "wall-\(floor.rawValue)-\(index)"
                // Category used by VisibilitySystem ray tests and the
                // camera's anti-clip checks.
                node.categoryBitMask = SceneCategory.occluder
                scene.rootNode.addChildNode(node)
            }
        }
        buildPerimeterWalls()
    }

    private func buildPerimeterWalls() {
        for floor in [FloorIndex.ground, .upper] {
            guard let bounds = layout.floorBounds[floor] else { continue }
            let segments: [AABB] = [
                AABB(minX: bounds.minX, minZ: bounds.minZ - 0.2, maxX: bounds.maxX, maxZ: bounds.minZ),
                AABB(minX: bounds.minX, minZ: bounds.maxZ, maxX: bounds.maxX, maxZ: bounds.maxZ + 0.2),
                AABB(minX: bounds.minX - 0.2, minZ: bounds.minZ, maxX: bounds.minX, maxZ: bounds.maxZ),
                AABB(minX: bounds.maxX, minZ: bounds.minZ, maxX: bounds.maxX + 0.2, maxZ: bounds.maxZ),
            ]
            for (index, seg) in segments.enumerated() {
                // Leave a gap for the front door on the ground floor south wall.
                if floor == .ground, index == 0 { continue }
                let box = SCNBox(width: CGFloat(seg.maxX - seg.minX), height: wallHeight,
                                 length: CGFloat(max(seg.maxZ - seg.minZ, 0.2)), chamferRadius: 0)
                box.firstMaterial?.diffuse.contents = UIColor(white: 0.85, alpha: 1)
                let node = SCNNode(geometry: box)
                let center = seg.center
                node.position = SCNVector3(Float(center.x),
                                           yOffset(for: floor) + Float(wallHeight / 2),
                                           Float(center.z))
                node.categoryBitMask = SceneCategory.occluder
                scene.rootNode.addChildNode(node)
            }
        }
    }

    private func buildStairMarkers() {
        for stair in layout.stairZones where stair.fromFloor == .ground {
            let zone = stair.zone
            let box = SCNBox(width: CGFloat(zone.maxX - zone.minX), height: 0.05,
                             length: CGFloat(zone.maxZ - zone.minZ), chamferRadius: 0)
            box.firstMaterial?.diffuse.contents = UIColor.systemBrown
            let node = SCNNode(geometry: box)
            let center = zone.center
            node.position = SCNVector3(Float(center.x), 0.05, Float(center.z))
            node.name = "stairs"
            scene.rootNode.addChildNode(node)
        }
    }

    private func buildFrontDoorMarker() {
        let zone = layout.frontDoorZone
        let box = SCNBox(width: CGFloat(zone.maxX - zone.minX), height: 0.02,
                         length: CGFloat(zone.maxZ - zone.minZ), chamferRadius: 0)
        box.firstMaterial?.diffuse.contents = UIColor.systemGreen.withAlphaComponent(0.5)
        let node = SCNNode(geometry: box)
        let center = zone.center
        node.position = SCNVector3(Float(center.x), 0.02, Float(center.z))
        node.name = "front-door"
        scene.rootNode.addChildNode(node)
    }

    // MARK: - Dynamic objects (T031)

    private func buildMessableObjects() {
        for object in layout.messableObjects {
            let node = MessableObjectNode.make(kind: object.kind)
            node.position = SCNVector3(Float(object.position.x),
                                       yOffset(for: object.floor),
                                       Float(object.position.z))
            node.name = "object-\(object.id.uuidString)"
            objectNodes[object.id] = node
            scene.rootNode.addChildNode(node)
        }
    }

    /// Apply a snapshot: tip over messy objects, restore tidy ones,
    /// sync cheese pickups and dropped piles.
    func apply(messyIDs: Set<UUID>, cheese: [Cheese], dropped: [DroppedCheese]) {
        for (id, node) in objectNodes {
            MessableObjectNode.setMessy(messyIDs.contains(id), on: node)
        }
        syncCheese(cheese)
        syncDropped(dropped)
    }

    private func syncCheese(_ cheese: [Cheese]) {
        let liveIDs = Set(cheese.map(\.id))
        for (id, node) in cheeseNodes where !liveIDs.contains(id) {
            node.removeFromParentNode()
            cheeseNodes[id] = nil
        }
        for item in cheese where cheeseNodes[item.id] == nil {
            let node = MessableObjectNode.makeCheese()
            node.position = SCNVector3(Float(item.position.x),
                                       yOffset(for: item.floor) + 0.15,
                                       Float(item.position.z))
            cheeseNodes[item.id] = node
            scene.rootNode.addChildNode(node)
        }
    }

    private func syncDropped(_ piles: [DroppedCheese]) {
        let liveIDs = Set(piles.map(\.id))
        for (id, node) in droppedCheeseNodes where !liveIDs.contains(id) {
            node.removeFromParentNode()
            droppedCheeseNodes[id] = nil
        }
        for pile in piles where droppedCheeseNodes[pile.id] == nil {
            let node = MessableObjectNode.makeDroppedPile()
            node.position = SCNVector3(Float(pile.position.x),
                                       yOffset(for: pile.floor) + 0.1,
                                       Float(pile.position.z))
            droppedCheeseNodes[pile.id] = node
            scene.rootNode.addChildNode(node)
        }
    }

    // MARK: - Helpers

    func yOffset(for floor: FloorIndex) -> Float {
        switch floor {
        case .ground, .street: return 0
        case .upper: return Self.upperFloorY
        }
    }

    private func floorColor(for floor: FloorIndex) -> UIColor {
        switch floor {
        case .ground: return UIColor(red: 0.76, green: 0.64, blue: 0.5, alpha: 1)
        case .upper: return UIColor(red: 0.68, green: 0.58, blue: 0.48, alpha: 1)
        case .street: return UIColor(white: 0.5, alpha: 1)
        }
    }
}

/// Bitmask categories shared by rendering-side systems.
enum SceneCategory {
    /// Geometry that blocks line of sight and the camera (walls, big furniture).
    static let occluder = 1 << 1
    static let character = 1 << 2
}

/// Placeholder primitive builders — swap for real models later without
/// touching any logic.
enum MessableObjectNode {

    static func make(kind: MessableObject.Kind) -> SCNNode {
        let geometry: SCNGeometry
        switch kind {
        case .vase: geometry = SCNCylinder(radius: 0.15, height: 0.4)
        case .bookStack: geometry = SCNBox(width: 0.3, height: 0.25, length: 0.22, chamferRadius: 0.01)
        case .trashBin: geometry = SCNCylinder(radius: 0.2, height: 0.5)
        case .pillow: geometry = SCNBox(width: 0.45, height: 0.12, length: 0.3, chamferRadius: 0.05)
        case .plant: geometry = SCNCone(topRadius: 0.02, bottomRadius: 0.2, height: 0.6)
        case .dishes: geometry = SCNCylinder(radius: 0.18, height: 0.08)
        case .lamp: geometry = SCNCapsule(capRadius: 0.1, height: 0.7)
        }
        geometry.firstMaterial?.diffuse.contents = UIColor.systemTeal
        let node = SCNNode(geometry: geometry)
        node.pivot = SCNMatrix4MakeTranslation(0, -Float(boundingHeight(of: geometry) / 2), 0)
        return node
    }

    /// Messy = tipped over + red tint. Same node, different pose.
    static func setMessy(_ messy: Bool, on node: SCNNode) {
        let wasMessy = node.eulerAngles.z != 0
        guard messy != wasMessy else { return }
        let action = messy
            ? SCNAction.rotateTo(x: 0, y: 0, z: CGFloat.pi / 2.2, duration: 0.2)
            : SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 0.3)
        node.runAction(action)
        node.geometry?.firstMaterial?.diffuse.contents =
            messy ? UIColor.systemRed : UIColor.systemTeal
    }

    static func makeCheese() -> SCNNode {
        let wedge = SCNBox(width: 0.25, height: 0.15, length: 0.2, chamferRadius: 0.02)
        wedge.firstMaterial?.diffuse.contents = UIColor.systemYellow
        let node = SCNNode(geometry: wedge)
        node.runAction(.repeatForever(.rotateBy(x: 0, y: .pi, z: 0, duration: 2)))
        return node
    }

    static func makeDroppedPile() -> SCNNode {
        let pile = SCNSphere(radius: 0.22)
        pile.firstMaterial?.diffuse.contents = UIColor.systemOrange
        let node = SCNNode(geometry: pile)
        // FR-027c: the pile is a marked, contested landmark — pulse it.
        node.runAction(.repeatForever(.sequence([
            .scale(to: 1.2, duration: 0.5),
            .scale(to: 1.0, duration: 0.5),
        ])))
        return node
    }

    private static func boundingHeight(of geometry: SCNGeometry) -> CGFloat {
        let (min, max) = geometry.boundingBox
        return CGFloat(max.y - min.y)
    }
}
