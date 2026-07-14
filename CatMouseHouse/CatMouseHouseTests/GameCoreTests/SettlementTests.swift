import XCTest
@testable import CatMouseHouse

final class SettlementTests: XCTestCase {

    private let config = BalanceConfig()

    private func makeState(tidiness: Double) -> MatchState {
        var state = MatchState(config: config, layout: .standardHouse())
        state.tidiness = tidiness
        return state
    }

    func testCatWinsWhenTidyAndChoresDone() {
        let result = Settlement.settle(state: makeState(tidiness: 0.9), config: config,
                                       choresCompleted: 3, choresTotal: 3)
        XCTAssertEqual(result.winner, .cat)
    }

    func testMouseWinsWhenTidinessBelowThreshold() {
        let result = Settlement.settle(state: makeState(tidiness: config.tidinessThreshold - 0.01),
                                       config: config, choresCompleted: 3, choresTotal: 3)
        XCTAssertEqual(result.winner, .mouse)
    }

    func testMouseWinsWhenAnyChoreUnfinished_evenIfSpotless() {
        let result = Settlement.settle(state: makeState(tidiness: 1.0), config: config,
                                       choresCompleted: 2, choresTotal: 3)
        XCTAssertEqual(result.winner, .mouse,
            "FR-010: 貓勝需要整潔度達標 **且** 家務全數完成")
    }

    func testThresholdBoundaryIsInclusive() {
        let result = Settlement.settle(state: makeState(tidiness: config.tidinessThreshold),
                                       config: config)
        XCTAssertEqual(result.winner, .cat, "tidiness == threshold 應判貓勝（>=）")
    }

    func testNoChoresAssignedIsVacuouslyDone() {
        let result = Settlement.settle(state: makeState(tidiness: 0.9), config: config)
        XCTAssertEqual(result.winner, .cat)
    }

    func testResultCarriesStats() {
        var state = makeState(tidiness: 0.4)
        state.cheeseEatenCount = 7
        state.mouseCaughtCount = 2
        let result = Settlement.settle(state: state, config: config)
        XCTAssertEqual(result.cheeseEaten, 7)
        XCTAssertEqual(result.mouseCaughtCount, 2)
        XCTAssertEqual(result.finalTidiness, 0.4)
        XCTAssertFalse(result.endedByDisconnect)
    }

    func testCountdownReachingZeroSettlesExactlyOnce() {
        var sim = HostSimulation(config: config)
        _ = sim.assignAndStart()

        var endEvents: [GameEvent] = []
        // Run past the full match duration in 1s ticks.
        for _ in 0..<(Int(config.matchDuration) + 5) {
            endEvents += sim.advance(by: 1.0).filter {
                if case .matchEnded = $0 { return true }
                return false
            }
        }
        XCTAssertEqual(endEvents.count, 1, "結算只能觸發一次")
        XCTAssertEqual(sim.state.phase, .finished)
    }

    func testDisconnectEndIsNotANormalWin() {
        var sim = HostSimulation(config: config)
        _ = sim.assignAndStart()
        let events = sim.endByDisconnect()

        guard case .matchEnded(let result)? = events.first else {
            return XCTFail("expected matchEnded event")
        }
        XCTAssertTrue(result.endedByDisconnect,
            "FR-030: 斷線結束不得計為對手正常獲勝")
    }
}
