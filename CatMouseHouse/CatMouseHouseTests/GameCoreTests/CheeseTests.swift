import XCTest
@testable import CatMouseHouse

/// Invariants I2 (single pool) and I3 (cheese is not a victory path).
final class CheeseTests: XCTestCase {

    private let config = BalanceConfig()

    // MARK: I2 — one pool drives both passive speed and sprints

    func testFullReserveStillSlowerThanCat() {
        var reserve = CheeseReserve(config: config)
        reserve.restore(amount: config.cheeseReserveMax)
        XCTAssertLessThan(reserve.passiveSpeed, config.catSpeed,
            "FR-015b: 存量拉滿的老鼠仍必須慢於貓")
    }

    func testEatingRaisesPassiveSpeed() {
        var reserve = CheeseReserve(config: config)
        let before = reserve.passiveSpeed
        reserve.eat(value: config.cheeseValue)
        XCTAssertGreaterThan(reserve.passiveSpeed, before)
    }

    func testSprintingLowersPassiveSpeed() {
        var reserve = CheeseReserve(config: config)
        reserve.restore(amount: config.cheeseReserveMax)
        let before = reserve.passiveSpeed
        XCTAssertTrue(reserve.spendSprint())
        XCTAssertLessThan(reserve.passiveSpeed, before,
            "I2: 衝刺扣存量 → 被動速度必然下降（同一個資源池）")
    }

    func testSprintRefusedWhenPoolTooSmall() {
        var reserve = CheeseReserve(config: config)
        reserve.restore(amount: config.sprintCost - 0.01)
        XCTAssertFalse(reserve.spendSprint(), "FR-015i: 存量不足時衝刺必須被拒絕")
        XCTAssertEqual(reserve.availableSprints, 0)
    }

    func testReserveClampsAtMax() {
        var reserve = CheeseReserve(config: config)
        for _ in 0..<100 { reserve.eat(value: config.cheeseValue) }
        XCTAssertEqual(reserve.amount, config.cheeseReserveMax)
    }

    // MARK: I5 — caught → the pool drops, conserved

    func testDropAllConservesAmount() {
        var reserve = CheeseReserve(config: config)
        reserve.restore(amount: 60)
        let dropped = reserve.dropAll()
        XCTAssertEqual(dropped, 60, "I5: 掉落量必須等於歸零前的量，不得憑空消失")
        XCTAssertEqual(reserve.amount, 0)
    }

    // MARK: I3 — eating every cheese ends nothing

    func testEatingAllCheeseDoesNotEndTheMatch() {
        var sim = HostSimulation(config: config)
        _ = sim.assignAndStart()

        // Teleport-eat every cheese by feeding valid interactions.
        var sequence: UInt32 = 1
        while let cheese = sim.state.cheeseOnMap.first {
            sim.forceMouseTransform(Transform(position: cheese.position, floor: cheese.floor))
            let result = sim.apply(
                input: PlayerInput(sequence: sequence, timestamp: 0,
                                   action: .interact(targetID: cheese.id)),
                from: .mouse)
            XCTAssertEqual(result, .accepted)
            sequence += 1
        }

        XCTAssertTrue(sim.state.cheeseOnMap.isEmpty)
        XCTAssertEqual(sim.state.phase, .playing,
            "I3/FR-011: 吃完全部起司不得觸發任何形式的勝利或對局結束")
        XCTAssertNil(sim.state.result)
    }

    // MARK: Rule-level range checks

    func testEatRejectedOutOfRange() {
        let cheese = Cheese(position: Position(x: 0, z: 0), floor: .ground, value: 20)
        var onMap = [cheese]
        var reserve = CheeseReserve(config: config)
        let farAway = Transform(position: Position(x: 10, z: 10), floor: .ground)

        let outcome = CheeseRules.eat(cheeseID: cheese.id, by: .mouse,
                                      actorTransform: farAway,
                                      cheeseOnMap: &onMap, reserve: &reserve,
                                      config: config)
        XCTAssertEqual(outcome, .rejected(.outOfRange))
        XCTAssertEqual(onMap.count, 1, "被拒絕的請求不得改動世界狀態")
    }

    func testCatCannotEatCheese() {
        let cheese = Cheese(position: Position(), floor: .ground, value: 20)
        var onMap = [cheese]
        var reserve = CheeseReserve(config: config)
        let outcome = CheeseRules.eat(cheeseID: cheese.id, by: .cat,
                                      actorTransform: Transform(),
                                      cheeseOnMap: &onMap, reserve: &reserve,
                                      config: config)
        XCTAssertEqual(outcome, .rejected(.wrongFaction))
    }

    func testCatCannotPickDroppedCheese() {
        let pile = DroppedCheese(position: Position(), floor: .ground,
                                 amount: 40, remainingLifetime: 45)
        var piles = [pile]
        var reserve = CheeseReserve(config: config)
        let outcome = CheeseRules.pickDropped(droppedID: pile.id, by: .cat,
                                              actorTransform: Transform(),
                                              droppedCheese: &piles, reserve: &reserve,
                                              config: config)
        XCTAssertEqual(outcome, .rejected(.wrongFaction),
            "T054 edge case: 貓不可撿走掉落的起司，只能守著")
        XCTAssertEqual(piles.count, 1)
    }
}

// MARK: - Test helpers

extension HostSimulation {
    /// Assign dummy players and start; test convenience.
    mutating func assignAndStart() -> [GameEvent] {
        assignFactions(cat: PlayerID("cat-test"), mouse: PlayerID("mouse-test"))
        return start()
    }

    /// Tests may reposition the mouse directly; production code never does.
    mutating func forceMouseTransform(_ transform: Transform) {
        var s = state
        s.mouseTransform = transform
        forceState(s)
    }
}
