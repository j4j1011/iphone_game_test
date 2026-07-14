import Foundation

// GameCore is a pure-Swift rules layer: no SceneKit/UIKit/MultipeerConnectivity.

public enum Faction: String, Codable, CaseIterable, Sendable {
    case cat
    case mouse

    public var opponent: Faction { self == .cat ? .mouse : .cat }
}

/// 2D input direction on the horizontal plane (x: right, y: forward).
public struct Vector2: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double = 0, y: Double = 0) {
        self.x = x
        self.y = y
    }

    public var length: Double { (x * x + y * y).squareRoot() }

    public var normalized: Vector2 {
        let len = length
        guard len > 0.0001 else { return Vector2() }
        return Vector2(x: x / len, y: y / len)
    }

    public static let zero = Vector2()
}

/// World-space position. y is height; gameplay movement happens on x/z per floor.
public struct Position: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double

    public init(x: Double = 0, y: Double = 0, z: Double = 0) {
        self.x = x
        self.y = y
        self.z = z
    }

    public func horizontalDistance(to other: Position) -> Double {
        let dx = x - other.x
        let dz = z - other.z
        return (dx * dx + dz * dz).squareRoot()
    }
}

/// A character's placement: where it stands, which floor, and where it faces.
public struct Transform: Codable, Equatable, Sendable {
    public var position: Position
    public var floor: FloorIndex
    /// Yaw in radians. Facing matters: it drives the camera and line-of-sight.
    public var facing: Double

    public init(position: Position = Position(), floor: FloorIndex = .ground, facing: Double = 0) {
        self.position = position
        self.floor = floor
        self.facing = facing
    }
}

public enum FloorIndex: Int, Codable, CaseIterable, Sendable {
    case ground = 0
    case upper = 1
    /// The street block outside the fence. Mouse-only (FR-029d).
    case street = -1
}

/// Identifies a connected player. Networking maps MCPeerID onto this.
public struct PlayerID: Codable, Hashable, Sendable {
    public let rawValue: String

    public init(_ rawValue: String) { self.rawValue = rawValue }
}
