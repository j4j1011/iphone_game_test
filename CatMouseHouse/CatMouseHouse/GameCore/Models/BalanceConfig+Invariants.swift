import Foundation

public enum BalanceViolation: Error, Equatable, CustomStringConvertible {
    /// I1: mouseBaseSpeed + mouseSpeedBonus < catSpeed < sprintSpeed
    case speedHierarchyBroken(passiveMax: Double, cat: Double, sprint: Double)
    case banishTimeOutOfRange(ratio: Double)
    case nonPositiveParameter(name: String)

    public var description: String {
        switch self {
        case let .speedHierarchyBroken(passive, cat, sprint):
            return "I1 broken: need passiveMax(\(passive)) < cat(\(cat)) < sprint(\(sprint))"
        case let .banishTimeOutOfRange(ratio):
            return "SC-006: banishReturnTime is \(Int(ratio * 100))% of match; must be 8–15%"
        case let .nonPositiveParameter(name):
            return "\(name) must be > 0"
        }
    }
}

extension BalanceConfig {
    /// The speed inequality encodes FR-015b, FR-018 and FR-015d at once —
    /// it is the backbone of the whole balance (contracts/game-rules.md I1).
    /// Called from tests and asserted at app start.
    public func validateInvariants() -> [BalanceViolation] {
        var violations: [BalanceViolation] = []

        let passiveMax = mouseBaseSpeed + mouseSpeedBonus
        if !(passiveMax < catSpeed && catSpeed < sprintSpeed) {
            violations.append(.speedHierarchyBroken(
                passiveMax: passiveMax, cat: catSpeed, sprint: sprintSpeed))
        }

        let ratio = banishReturnTime / matchDuration
        if !(0.08...0.15).contains(ratio) {
            violations.append(.banishTimeOutOfRange(ratio: ratio))
        }

        let positives: [(String, Double)] = [
            ("matchDuration", matchDuration),
            ("catSpeed", catSpeed),
            ("mouseBaseSpeed", mouseBaseSpeed),
            ("sprintCost", sprintCost),
            ("cheeseValue", cheeseValue),
            ("interactionRange", interactionRange),
            ("cheeseReserveMax", cheeseReserveMax),
        ]
        for (name, value) in positives where value <= 0 {
            violations.append(.nonPositiveParameter(name: name))
        }
        return violations
    }
}
