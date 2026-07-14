import Foundation

// Wire format for contracts/network-messages.md. JSON keeps debugging easy;
// payloads are tiny (1v1, ~30Hz). Swap for a binary coder later if profiling
// says so — the envelope shape is the contract, not the encoding.

/// Everything that travels between the two devices.
public enum Message: Codable {
    case lobby(LobbyMessage)
    case input(PlayerInput)              // client → host, .unreliable
    case snapshot(WorldSnapshot)         // host → client, .unreliable
    case event(MatchEventMessage)        // host → client, .reliable
    /// FR-031: client back from background asks for a full resync.
    case resyncRequest
}

public enum LobbyMessage: Codable, Equatable {
    case joinRequest(playerName: String)
    case joinAccepted
    /// FR-003: factions must not clash; host arbitrates.
    case factionSelected(Faction)
    case factionRejected(taken: Faction)
    case ready
    case startMatch(seed: UInt64, catPlayer: String, mousePlayer: String)
}

/// Authoritative state broadcast (host → client, 20–30Hz).
///
/// NOTE (decided 2026-07-14): this DOES carry both transforms. Occlusion is
/// enforced at the presentation layer (VisibilitySystem hides the node), not
/// by filtering the wire — accepted wallhack trade-off for same-room play.
/// Revisit if remote play is ever added. See contracts/network-messages.md.
public struct WorldSnapshot: Codable, Equatable {
    public var tick: UInt32
    public var lastProcessedInput: [String: UInt32] // Faction.rawValue → sequence
    public var remainingTime: TimeInterval
    public var tidiness: Double
    public var catTransform: Transform
    public var mouseTransform: Transform
    public var mouseState: MouseState
    public var cheeseReserve: Double
    public var cheeseOnMap: [Cheese]
    public var droppedCheese: [DroppedCheese]
    public var messyObjectIDs: [UUID]

    public init(tick: UInt32, simulation: HostSimulation) {
        self.tick = tick
        self.lastProcessedInput = Dictionary(
            uniqueKeysWithValues: simulation.lastProcessedSequence.map { ($0.key.rawValue, $0.value) })
        let state = simulation.state
        self.remainingTime = state.remainingTime
        self.tidiness = state.tidiness
        self.catTransform = state.catTransform
        self.mouseTransform = state.mouseTransform
        self.mouseState = state.mouseState
        self.cheeseReserve = state.cheeseReserve.amount
        self.cheeseOnMap = state.cheeseOnMap
        self.droppedCheese = state.droppedCheese
        self.messyObjectIDs = state.messableObjects.filter(\.isMessy).map(\.id)
    }
}

/// Reliable-channel wrapper for critical events.
public struct MatchEventMessage: Codable {
    public var events: [GameEvent]

    public init(events: [GameEvent]) { self.events = events }
}

public enum MessageCodec {
    private static let encoder = JSONEncoder()
    private static let decoder = JSONDecoder()

    public static func encode(_ message: Message) throws -> Data {
        try encoder.encode(message)
    }

    public static func decode(_ data: Data) throws -> Message {
        try decoder.decode(Message.self, from: data)
    }
}
