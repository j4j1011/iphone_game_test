import Foundation

/// Axis-aligned box on the horizontal plane. Used for walls, trigger zones
/// and walkable bounds. Pure data — SceneKit turns these into geometry,
/// the host simulation uses them for movement clamping.
public struct AABB: Codable, Equatable, Sendable {
    public var minX: Double
    public var minZ: Double
    public var maxX: Double
    public var maxZ: Double

    public init(minX: Double, minZ: Double, maxX: Double, maxZ: Double) {
        self.minX = minX
        self.minZ = minZ
        self.maxX = maxX
        self.maxZ = maxZ
    }

    public func contains(_ p: Position) -> Bool {
        p.x >= minX && p.x <= maxX && p.z >= minZ && p.z <= maxZ
    }

    public var center: Position {
        Position(x: (minX + maxX) / 2, y: 0, z: (minZ + maxZ) / 2)
    }
}

/// The whole play space as data: two-floor house + fenced yard + street.
/// Single source of truth shared by GameCore (rules/collision) and the
/// Scene layer (geometry) — replaces a binary .scn as the map definition,
/// which also makes the layout unit-testable (SC-009 depends on room
/// partitioning, FR-033a).
public struct WorldLayout: Codable, Equatable, Sendable {

    /// Walkable outer bounds per floor.
    public var floorBounds: [FloorIndex: AABB]
    /// Interior walls per floor (movement is pushed out of these).
    public var walls: [FloorIndex: [AABB]]
    /// Standing in a stair zone carries you to the linked floor (cats and
    /// mice both — stairs are the cat's ONLY vertical route, FR-019a).
    public var stairZones: [StairZone]
    /// Front door: where the cat throws the mouse out (FR-028) and where
    /// the banished mouse re-enters (US5).
    public var frontDoorZone: AABB
    /// Where a banished mouse lands on the street (FR-029).
    public var banishSpawn: Position

    public var catSpawn: Position
    public var mouseSpawn: Position

    /// Candidate points where cheese may (re)spawn (FR-015k needs choice).
    public var cheeseSpawnPoints: [SpawnPoint]
    /// Initial clutter placement.
    public var messableObjects: [MessableObject]

    public struct StairZone: Codable, Equatable, Sendable {
        public var zone: AABB
        public var fromFloor: FloorIndex
        public var toFloor: FloorIndex
        public var exitPosition: Position

        public init(zone: AABB, fromFloor: FloorIndex, toFloor: FloorIndex, exitPosition: Position) {
            self.zone = zone
            self.fromFloor = fromFloor
            self.toFloor = toFloor
            self.exitPosition = exitPosition
        }
    }

    public struct SpawnPoint: Codable, Equatable, Sendable {
        public var position: Position
        public var floor: FloorIndex

        public init(position: Position, floor: FloorIndex) {
            self.position = position
            self.floor = floor
        }
    }

    public func initialCheese(count: Int) -> [Cheese] {
        cheeseSpawnPoints.prefix(count).map {
            Cheese(position: $0.position, floor: $0.floor, value: 0) // value filled by sim from config
        }
    }

    /// Push a proposed position out of walls and clamp to floor bounds.
    /// Simple axis-separated resolution — enough for room-scale movement.
    public func resolveMovement(from current: Position, to proposed: Position,
                                on floor: FloorIndex) -> Position {
        var result = proposed
        if let bounds = floorBounds[floor] {
            result.x = min(max(result.x, bounds.minX), bounds.maxX)
            result.z = min(max(result.z, bounds.minZ), bounds.maxZ)
        }
        for wall in walls[floor] ?? [] where wall.contains(result) {
            // Try keeping one axis of the move; fall back to standing still.
            let xOnly = Position(x: result.x, y: current.y, z: current.z)
            let zOnly = Position(x: current.x, y: current.y, z: result.z)
            if !wall.contains(xOnly) {
                result = xOnly
            } else if !wall.contains(zOnly) {
                result = zOnly
            } else {
                result = current
            }
        }
        return result
    }
}

extension WorldLayout {
    /// The default hand-authored map. House interior is 16×12 m per floor.
    /// Rooms are deliberately partitioned so line-of-sight is blocked —
    /// no open plan that lets the cat scan a whole floor (FR-033a).
    public static func standardHouse() -> WorldLayout {
        let ground = AABB(minX: -8, minZ: -6, maxX: 8, maxZ: 6)
        let upper = AABB(minX: -8, minZ: -6, maxX: 8, maxZ: 6)
        let street = AABB(minX: -30, minZ: -20, maxX: 30, maxZ: 20)

        // Ground floor: living room (west), kitchen (north-east),
        // laundry (south-east). Walls leave door gaps.
        let groundWalls = [
            AABB(minX: -0.2, minZ: -6, maxX: 0.2, maxZ: -1.5),   // hall wall, south part
            AABB(minX: -0.2, minZ: 0.5, maxX: 0.2, maxZ: 6),     // hall wall, north part
            AABB(minX: 0.2, minZ: -0.2, maxX: 5.5, maxZ: 0.2),   // kitchen/laundry divider
        ]
        // Upper floor: bedroom (west), study (east).
        let upperWalls = [
            AABB(minX: -0.2, minZ: -6, maxX: 0.2, maxZ: -1.0),
            AABB(minX: -0.2, minZ: 1.0, maxX: 0.2, maxZ: 6),
        ]

        let stairs = [
            StairZone(zone: AABB(minX: 6.5, minZ: 4.0, maxX: 8, maxZ: 6),
                      fromFloor: .ground, toFloor: .upper,
                      exitPosition: Position(x: 7, y: 0, z: 3.5)),
            StairZone(zone: AABB(minX: 6.5, minZ: 4.0, maxX: 8, maxZ: 6),
                      fromFloor: .upper, toFloor: .ground,
                      exitPosition: Position(x: 7, y: 0, z: 3.5)),
        ]

        let cheesePoints = [
            SpawnPoint(position: Position(x: -6, z: -4), floor: .ground),
            SpawnPoint(position: Position(x: 4, z: 4), floor: .ground),
            SpawnPoint(position: Position(x: 6, z: -4), floor: .ground),
            SpawnPoint(position: Position(x: -5, z: 3), floor: .upper),
            SpawnPoint(position: Position(x: 5, z: -3), floor: .upper),
            SpawnPoint(position: Position(x: -3, z: 5), floor: .ground),
            SpawnPoint(position: Position(x: 3, z: -5), floor: .upper),
            SpawnPoint(position: Position(x: -7, z: 1), floor: .ground),
        ]

        let objects: [MessableObject] = [
            .init(kind: .vase, position: Position(x: -5, z: -2), floor: .ground, tidinessWeight: 1.0),
            .init(kind: .bookStack, position: Position(x: -2, z: 4), floor: .ground, tidinessWeight: 1.0),
            .init(kind: .trashBin, position: Position(x: 3, z: 2), floor: .ground, tidinessWeight: 1.5),
            .init(kind: .dishes, position: Position(x: 5, z: 4.5), floor: .ground, tidinessWeight: 1.5),
            .init(kind: .plant, position: Position(x: 7, z: -1), floor: .ground, tidinessWeight: 1.0),
            .init(kind: .pillow, position: Position(x: -6, z: 2), floor: .upper, tidinessWeight: 1.0),
            .init(kind: .lamp, position: Position(x: -3, z: -4), floor: .upper, tidinessWeight: 1.0),
            .init(kind: .bookStack, position: Position(x: 4, z: 3), floor: .upper, tidinessWeight: 1.0),
            .init(kind: .vase, position: Position(x: 6, z: -5), floor: .upper, tidinessWeight: 1.0),
            .init(kind: .trashBin, position: Position(x: -7, z: 5), floor: .ground, tidinessWeight: 1.5),
        ]

        return WorldLayout(
            floorBounds: [.ground: ground, .upper: upper, .street: street],
            walls: [.ground: groundWalls, .upper: upperWalls, .street: []],
            stairZones: stairs,
            frontDoorZone: AABB(minX: -1.5, minZ: -6, maxX: 1.5, maxZ: -5.2),
            banishSpawn: Position(x: 25, y: 0, z: 15),
            catSpawn: Position(x: -4, y: 0, z: 0),
            mouseSpawn: Position(x: 6, y: 0, z: -4),
            cheeseSpawnPoints: cheesePoints,
            messableObjects: objects
        )
    }
}
