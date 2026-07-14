import Foundation

/// Location-bearing intel sent to the CAT only (FR-035/036).
///
/// Invariant I6 (FR-037): the ONLY two sources are a triggered trap and a
/// ruined chore. Mouse movement, eating cheese, or messing ordinary objects
/// MUST NOT produce an Alert — quiet sneaking is the mouse's stealth, and
/// sabotage is what gives it away.
public struct Alert: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case trapTriggered
        case choreRuined
    }

    public var kind: Kind
    public var position: Position
    public var floor: FloorIndex
    public var timestamp: TimeInterval

    public init(kind: Kind, position: Position, floor: FloorIndex, timestamp: TimeInterval) {
        self.kind = kind
        self.position = position
        self.floor = floor
        self.timestamp = timestamp
    }
}
