import XCTest
@testable import CatMouseHouse

/// Invariant I1 (contracts/game-rules.md): the one inequality that encodes
/// FR-015b, FR-018 and FR-015d together. Run this FIRST after any balance
/// tweak — everything else is tuning, this is the skeleton.
final class BalanceInvariantTests: XCTestCase {

    func testDefaultConfigSatisfiesAllInvariants() {
        XCTAssertEqual(BalanceConfig().validateInvariants(), [])
    }

    func testSpeedHierarchy_passiveMaxBelowCat_catBelowSprint() {
        let config = BalanceConfig()
        let passiveMax = config.mouseBaseSpeed + config.mouseSpeedBonus
        XCTAssertLessThan(passiveMax, config.catSpeed,
            "FR-015b/FR-018: 老鼠吃滿起司仍必須慢於貓")
        XCTAssertLessThan(config.catSpeed, config.sprintSpeed,
            "FR-015d: 衝刺必須快過貓，否則衝刺毫無意義")
    }

    func testBrokenSpeedHierarchyIsDetected() {
        var config = BalanceConfig()
        config.mouseSpeedBonus = config.catSpeed // passive max now >= catSpeed
        let violations = config.validateInvariants()
        XCTAssertTrue(violations.contains {
            if case .speedHierarchyBroken = $0 { return true }
            return false
        })
    }

    func testBanishReturnTimeWithinSC006Window() {
        let config = BalanceConfig()
        let ratio = config.banishReturnTime / config.matchDuration
        XCTAssertTrue((0.08...0.15).contains(ratio),
            "SC-006: 回家時間需為單局時長的 8–15%，目前為 \(ratio)")
    }

    func testMatchDurationWithinSC002Window() {
        let config = BalanceConfig()
        XCTAssertTrue((300...600).contains(config.matchDuration),
            "SC-002: 一局需落在 5–10 分鐘")
    }
}
