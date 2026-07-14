import Foundation

/// Furniture/clutter the mouse can mess up and the cat can restore
/// (FR-014, FR-020). Weight feeds the tidiness formula (FR-008).
public struct MessableObject: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var kind: Kind
    public var position: Position
    public var floor: FloorIndex
    public var isMessy: Bool
    public var tidinessWeight: Double

    public enum Kind: String, Codable, CaseIterable, Sendable {
        case vase
        case bookStack
        case trashBin
        case pillow
        case plant
        case dishes
        case lamp
    }

    public init(id: UUID = UUID(), kind: Kind, position: Position,
                floor: FloorIndex, isMessy: Bool = false, tidinessWeight: Double = 1.0) {
        self.id = id
        self.kind = kind
        self.position = position
        self.floor = floor
        self.isMessy = isMessy
        self.tidinessWeight = tidinessWeight
    }
}
