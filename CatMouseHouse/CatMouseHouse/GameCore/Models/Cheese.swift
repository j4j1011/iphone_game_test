import Foundation

/// A cheese pickup on the map. Eaten → removed → respawns elsewhere later
/// (FR-015j/k, handled by CheeseRespawn in US3).
public struct Cheese: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var position: Position
    public var floor: FloorIndex
    public var value: Double

    public init(id: UUID = UUID(), position: Position, floor: FloorIndex, value: Double) {
        self.id = id
        self.position = position
        self.floor = floor
        self.value = value
    }
}

/// The mouse's SINGLE resource pool (FR-015e). Passive speed and sprint
/// count are both derived from `amount` — never stored separately, so the
/// I2 invariant (sprinting slows you down) cannot be broken by accident.
public struct CheeseReserve: Codable, Equatable, Sendable {
    public private(set) var amount: Double
    public let maxAmount: Double

    private let baseSpeed: Double
    private let speedBonus: Double
    private let sprintCost: Double

    public init(config: BalanceConfig) {
        self.amount = 0
        self.maxAmount = config.cheeseReserveMax
        self.baseSpeed = config.mouseBaseSpeed
        self.speedBonus = config.mouseSpeedBonus
        self.sprintCost = config.sprintCost
    }

    /// FR-015b: capped so it never reaches catSpeed (guarded by invariant I1).
    public var passiveSpeed: Double {
        baseSpeed + (amount / maxAmount) * speedBonus
    }

    public var availableSprints: Int {
        Int((amount / sprintCost).rounded(.down))
    }

    public var canSprint: Bool { amount >= sprintCost }

    /// FR-015a: eat cheese, clamp at the cap.
    public mutating func eat(value: Double) {
        amount = min(maxAmount, amount + value)
    }

    /// FR-015e/i: returns false (and changes nothing) when the pool is short.
    public mutating func spendSprint() -> Bool {
        guard canSprint else { return false }
        amount -= sprintCost
        return true
    }

    /// FR-027a: caught → the whole pool drops on the floor. Returns the
    /// dropped amount; invariant I5 demands it equals the pre-catch amount.
    public mutating func dropAll() -> Double {
        let dropped = amount
        amount = 0
        return dropped
    }

    /// Picking dropped cheese back up (or test setup).
    public mutating func restore(amount value: Double) {
        amount = min(maxAmount, amount + value)
    }
}

/// The pile a caught mouse leaves behind (FR-027a–c). A contested landmark:
/// its position is visible to BOTH players. The cat cannot destroy or take
/// it — only guard it (T054 edge case).
public struct DroppedCheese: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var position: Position
    public var floor: FloorIndex
    public var amount: Double
    public var remainingLifetime: TimeInterval

    public init(id: UUID = UUID(), position: Position, floor: FloorIndex,
                amount: Double, remainingLifetime: TimeInterval) {
        self.id = id
        self.position = position
        self.floor = floor
        self.amount = amount
        self.remainingLifetime = remainingLifetime
    }
}
