import Foundation

public enum MatchPhase: String, Codable, Sendable {
    case lobby
    case playing
    case finished
}

/// Mouse behaviour states (full transition rules arrive with US3's state machine;
/// the enum lives here because MatchState and snapshots reference it from day one).
public enum MouseState: Codable, Equatable, Sendable {
    case free
    case sprinting(remaining: TimeInterval)
    case trapped(escapeProgress: Double)
    case invulnerable(remaining: TimeInterval)
    case caught
    case banished

    /// FR-025/FR-025a: only .free and .trapped can be caught.
    public var isCatchable: Bool {
        switch self {
        case .free, .trapped: return true
        case .sprinting, .invulnerable, .caught, .banished: return false
        }
    }
}

public struct MatchResult: Codable, Equatable, Sendable {
    public var winner: Faction
    public var finalTidiness: Double
    public var choresCompleted: Int
    public var choresTotal: Int
    public var cheeseEaten: Int
    public var mouseCaughtCount: Int
    /// Set when the match ended abnormally (FR-030) — not a normal win.
    public var endedByDisconnect: Bool

    public init(winner: Faction, finalTidiness: Double, choresCompleted: Int,
                choresTotal: Int, cheeseEaten: Int, mouseCaughtCount: Int,
                endedByDisconnect: Bool = false) {
        self.winner = winner
        self.finalTidiness = finalTidiness
        self.choresCompleted = choresCompleted
        self.choresTotal = choresTotal
        self.cheeseEaten = cheeseEaten
        self.mouseCaughtCount = mouseCaughtCount
        self.endedByDisconnect = endedByDisconnect
    }
}

/// Authoritative aggregate root. Lives on the host; clients hold snapshots of it.
public struct MatchState: Codable, Equatable, Sendable {
    public var matchID: UUID
    public var phase: MatchPhase
    public var remainingTime: TimeInterval
    public var tidiness: Double

    public var catPlayer: PlayerID?
    public var mousePlayer: PlayerID?

    public var catTransform: Transform
    public var mouseTransform: Transform
    public var mouseState: MouseState

    public var cheeseReserve: CheeseReserve
    public var cheeseOnMap: [Cheese]
    public var droppedCheese: [DroppedCheese]
    public var messableObjects: [MessableObject]

    // Stats for the result screen (FR-012).
    public var cheeseEatenCount: Int
    public var mouseCaughtCount: Int

    public var result: MatchResult?

    public init(matchID: UUID = UUID(), config: BalanceConfig, layout: WorldLayout) {
        self.matchID = matchID
        self.phase = .lobby
        self.remainingTime = config.matchDuration
        self.tidiness = 1.0
        self.catTransform = Transform(position: layout.catSpawn, floor: .ground)
        self.mouseTransform = Transform(position: layout.mouseSpawn, floor: .ground)
        self.mouseState = .free
        self.cheeseReserve = CheeseReserve(config: config)
        self.cheeseOnMap = layout.initialCheese(count: config.cheeseCountOnMap)
        self.droppedCheese = []
        self.messableObjects = layout.messableObjects
        self.cheeseEatenCount = 0
        self.mouseCaughtCount = 0
    }
}
