import Foundation

// Contract: contracts/game-rules.md. Host-authoritative — apply() never
// trusts the client; every precondition is validated here.

/// One player's intent for a tick. Produced by the touch layer, carried by
/// Networking, consumed by the host simulation. Pure data, hence it lives
/// in GameCore rather than in the transport.
public struct PlayerInput: Codable, Equatable, Sendable {
    public var sequence: UInt32
    public var timestamp: TimeInterval
    public var moveDirection: Vector2
    public var facing: Double
    public var action: PlayerAction?

    public init(sequence: UInt32, timestamp: TimeInterval,
                moveDirection: Vector2 = .zero, facing: Double = 0,
                action: PlayerAction? = nil) {
        self.sequence = sequence
        self.timestamp = timestamp
        self.moveDirection = moveDirection
        self.facing = facing
        self.action = action
    }
}

public enum PlayerAction: Codable, Equatable, Sendable {
    /// Context-sensitive: mess/tidy an object, eat cheese, pick dropped cheese,
    /// enter a passage, work a chore — resolved by what the host finds in range.
    case interact(targetID: UUID)
    case sprint            // mouse only (FR-015d)
    case placeTrap         // cat only (FR-024)
    case throwOut          // cat only, at the front door (FR-028)
    case struggle          // mouse only, while trapped (FR-027)
}

public enum InputResult: Equatable, Sendable {
    case accepted
    case rejected(reason: RejectionReason)

    public enum RejectionReason: String, Codable, Sendable {
        case outOfRange            // beyond interactionRange
        case wrongFaction          // e.g. cat tried to sprint
        case insufficientReserve   // sprint with empty pool (FR-015i)
        case trapLimitReached      // FR-024
        case invalidState          // e.g. interact while caught
        case unknownTarget
    }
}

/// Events emitted by one tick; the host broadcasts them (reliable channel
/// for the ones matching contracts/network-messages.md MatchEvent).
public enum GameEvent: Codable, Equatable, Sendable {
    case matchStarted
    case objectMessed(id: UUID)
    case objectTidied(id: UUID)
    case cheeseEaten(id: UUID, newReserve: Double)
    case cheeseRespawned(cheese: Cheese)           // FR-015l: both players get a cue
    case droppedCheesePicked(id: UUID, newReserve: Double)
    case mouseCaught(position: Position, droppedAmount: Double)
    case mouseBanished(streetSpawn: Position)
    case mouseReturned
    case alert(Alert)                              // cat-only intel (FR-035/036)
    case matchEnded(MatchResult)
}

public protocol GameSimulation {
    var state: MatchState { get }

    /// Advance the authoritative simulation. Deterministic: same state, same
    /// delta, same stored inputs → same outcome (contracts/game-rules.md).
    mutating func advance(by delta: TimeInterval) -> [GameEvent]

    /// Register a player's latest input. Discrete actions are validated and
    /// applied immediately; movement is integrated on the next advance().
    mutating func apply(input: PlayerInput, from faction: Faction) -> InputResult
}
