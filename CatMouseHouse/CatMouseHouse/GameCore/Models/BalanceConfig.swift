import Foundation

/// Every tunable number in the game lives here (data-model.md 平衡參數表).
/// Change values freely, but `validateInvariants()` must keep passing —
/// run GameCoreTests after every tweak.
public struct BalanceConfig: Codable, Equatable, Sendable {

    // MARK: Match (FR-007, FR-010, SC-002)

    /// 主人外出時間。SC-002: 5–10 minutes.
    public var matchDuration: TimeInterval = 420
    /// Cat wins iff tidiness >= threshold AND all chores done (FR-010).
    public var tidinessThreshold: Double = 0.7

    // MARK: Speeds (FR-018, FR-015b, FR-015d — invariant I1)

    /// Cat outruns the mouse in a straight line (FR-018).
    public var catSpeed: Double = 4.0
    /// Mouse speed with zero cheese.
    public var mouseBaseSpeed: Double = 2.6
    /// Extra speed at full cheese reserve. base+bonus MUST stay below catSpeed.
    public var mouseSpeedBonus: Double = 1.0
    /// Sprint outruns the cat, briefly (FR-015d).
    public var sprintSpeed: Double = 5.5
    public var sprintDuration: TimeInterval = 1.2

    // MARK: Cheese reserve (single resource pool, FR-015e)

    public var cheeseReserveMax: Double = 100
    /// Reserve gained per cheese eaten.
    public var cheeseValue: Double = 20
    /// Reserve burned per sprint (also lowers passive speed — I2).
    public var sprintCost: Double = 25
    /// Cheese respawns elsewhere after this delay (FR-015j).
    public var cheeseRespawnDelay: TimeInterval = 20
    /// Cheese on the map at any moment stays constant (FR-015j).
    public var cheeseCountOnMap: Int = 5
    /// Respawn points closer than this to the cat are skipped (T056 edge case).
    public var cheeseRespawnCatExclusionRadius: Double = 4.0
    /// Dropped reserve stays long enough for a comeback run (FR-027b).
    public var droppedCheeseLifetime: TimeInterval = 45

    // MARK: Interactions

    /// Max distance for interact requests; host rejects beyond it.
    public var interactionRange: Double = 1.5
    /// Time for the mouse to mess up one object (FR-014).
    public var messDuration: TimeInterval = 0.8
    /// Time for the cat to restore one object (FR-020).
    public var tidyDuration: TimeInterval = 2.0
    /// Time of sustained interaction to finish a chore (FR-022).
    public var choreDuration: TimeInterval = 6.0

    // MARK: Traps & banishment (US3/US5)

    public var maxActiveTraps: Int = 3
    public var trapEscapeDuration: TimeInterval = 4.0
    public var invulnerabilityDuration: TimeInterval = 2.5
    /// Target run-home time. SC-006: 8–15% of matchDuration.
    public var banishReturnTime: TimeInterval = 40

    // MARK: System

    public var reconnectGracePeriod: TimeInterval = 30

    public init() {}
}
