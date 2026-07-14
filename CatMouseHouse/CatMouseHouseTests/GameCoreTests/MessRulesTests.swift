import XCTest
@testable import CatMouseHouse

/// T020b: the game's two core verbs, validated host-side.
final class MessRulesTests: XCTestCase {

    private let config = BalanceConfig()

    private func makeObject(messy: Bool, at position: Position = Position()) -> MessableObject {
        MessableObject(kind: .vase, position: position, floor: .ground, isMessy: messy)
    }

    func testMouseMessesCleanObjectInRange() {
        var objects = [makeObject(messy: false)]
        let outcome = MessRules.interact(objectID: objects[0].id, by: .mouse,
                                         actorTransform: Transform(),
                                         objects: &objects, config: config)
        XCTAssertEqual(outcome, .messed(objectID: objects[0].id))
        XCTAssertTrue(objects[0].isMessy)
    }

    func testCatTidiesMessyObjectInRange() {
        var objects = [makeObject(messy: true)]
        let outcome = MessRules.interact(objectID: objects[0].id, by: .cat,
                                         actorTransform: Transform(),
                                         objects: &objects, config: config)
        XCTAssertEqual(outcome, .tidied(objectID: objects[0].id))
        XCTAssertFalse(objects[0].isMessy)
    }

    func testRequestBeyondInteractionRangeIsRejected() {
        var objects = [makeObject(messy: false, at: Position(x: 0, z: 0))]
        let farAway = Transform(position: Position(x: config.interactionRange + 1, z: 0),
                                floor: .ground)
        let outcome = MessRules.interact(objectID: objects[0].id, by: .mouse,
                                         actorTransform: farAway,
                                         objects: &objects, config: config)
        XCTAssertEqual(outcome, .rejected(.outOfRange),
            "host 不信任 client：超距請求必須被拒")
        XCTAssertFalse(objects[0].isMessy)
    }

    func testDifferentFloorIsOutOfRange() {
        var objects = [makeObject(messy: false)]
        let upstairs = Transform(position: Position(), floor: .upper)
        let outcome = MessRules.interact(objectID: objects[0].id, by: .mouse,
                                         actorTransform: upstairs,
                                         objects: &objects, config: config)
        XCTAssertEqual(outcome, .rejected(.outOfRange))
    }

    func testMouseCannotMessAlreadyMessyObject() {
        var objects = [makeObject(messy: true)]
        let outcome = MessRules.interact(objectID: objects[0].id, by: .mouse,
                                         actorTransform: Transform(),
                                         objects: &objects, config: config)
        XCTAssertEqual(outcome, .rejected(.invalidState))
    }

    func testCatCannotTidyCleanObject() {
        var objects = [makeObject(messy: false)]
        let outcome = MessRules.interact(objectID: objects[0].id, by: .cat,
                                         actorTransform: Transform(),
                                         objects: &objects, config: config)
        XCTAssertEqual(outcome, .rejected(.invalidState))
    }

    func testUnknownTargetIsRejected() {
        var objects = [makeObject(messy: false)]
        let outcome = MessRules.interact(objectID: UUID(), by: .mouse,
                                         actorTransform: Transform(),
                                         objects: &objects, config: config)
        XCTAssertEqual(outcome, .rejected(.unknownTarget))
    }

    func testMessingViaSimulationLowersTidinessAndEmitsEvent() {
        var sim = HostSimulation(config: config)
        _ = sim.assignAndStart()

        let target = sim.state.messableObjects[0]
        sim.forceMouseTransform(Transform(position: target.position, floor: target.floor))

        let before = sim.state.tidiness
        let result = sim.apply(
            input: PlayerInput(sequence: 1, timestamp: 0,
                               action: .interact(targetID: target.id)),
            from: .mouse)

        XCTAssertEqual(result, .accepted)
        XCTAssertLessThan(sim.state.tidiness, before, "搗亂必須使整潔度下降")
        XCTAssertTrue(sim.drainPendingEvents().contains(.objectMessed(id: target.id)))
    }
}
