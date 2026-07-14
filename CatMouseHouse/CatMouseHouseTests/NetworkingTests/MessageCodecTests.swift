import XCTest
@testable import CatMouseHouse

/// T014: encode → decode round-trips must preserve every message type.
final class MessageCodecTests: XCTestCase {

    private func roundTrip(_ message: Message) throws -> Message {
        try MessageCodec.decode(MessageCodec.encode(message))
    }

    func testPlayerInputRoundTrip() throws {
        let input = PlayerInput(sequence: 42, timestamp: 12.5,
                                moveDirection: Vector2(x: 0.6, y: -0.8),
                                facing: 1.57,
                                action: .sprint)
        guard case .input(let decoded) = try roundTrip(.input(input)) else {
            return XCTFail("wrong case")
        }
        XCTAssertEqual(decoded, input)
    }

    func testInteractActionPreservesTargetID() throws {
        let target = UUID()
        let input = PlayerInput(sequence: 1, timestamp: 0,
                                action: .interact(targetID: target))
        guard case .input(let decoded) = try roundTrip(.input(input)),
              case .interact(let id)? = decoded.action else {
            return XCTFail("wrong case")
        }
        XCTAssertEqual(id, target)
    }

    func testWorldSnapshotRoundTrip() throws {
        var sim = HostSimulation()
        _ = sim.assignAndStart()
        let snapshot = WorldSnapshot(tick: 7, simulation: sim)

        guard case .snapshot(let decoded) = try roundTrip(.snapshot(snapshot)) else {
            return XCTFail("wrong case")
        }
        XCTAssertEqual(decoded, snapshot)
    }

    func testMatchEventsRoundTrip() throws {
        let result = MatchResult(winner: .mouse, finalTidiness: 0.35,
                                 choresCompleted: 1, choresTotal: 3,
                                 cheeseEaten: 4, mouseCaughtCount: 2)
        let alert = Alert(kind: .choreRuined, position: Position(x: 1, z: 2),
                          floor: .upper, timestamp: 33)
        let events: [GameEvent] = [
            .matchStarted,
            .objectMessed(id: UUID()),
            .alert(alert),
            .matchEnded(result),
        ]
        guard case .event(let decoded) = try roundTrip(.event(MatchEventMessage(events: events))) else {
            return XCTFail("wrong case")
        }
        XCTAssertEqual(decoded.events, events)
    }

    func testLobbyMessagesRoundTrip() throws {
        let messages: [LobbyMessage] = [
            .joinRequest(playerName: "Jerry"),
            .joinAccepted,
            .factionSelected(.cat),
            .factionRejected(taken: .cat),
            .ready,
            .startMatch(seed: 99, catPlayer: "A", mousePlayer: "B"),
        ]
        for original in messages {
            guard case .lobby(let decoded) = try roundTrip(.lobby(original)) else {
                return XCTFail("wrong case for \(original)")
            }
            XCTAssertEqual(decoded, original)
        }
    }

    func testResyncRequestRoundTrip() throws {
        guard case .resyncRequest = try roundTrip(.resyncRequest) else {
            return XCTFail("wrong case")
        }
    }

    func testSnapshotOmitsNothingTheClientNeeds() throws {
        // Guard against accidentally dropping fields during refactors:
        // messy IDs and dropped cheese must survive the trip.
        var sim = HostSimulation()
        _ = sim.assignAndStart()
        var state = sim.state
        state.messableObjects[0].isMessy = true
        state.droppedCheese = [DroppedCheese(position: Position(x: 1, z: 1),
                                             floor: .ground, amount: 40,
                                             remainingLifetime: 30)]
        sim.forceState(state)

        let snapshot = WorldSnapshot(tick: 1, simulation: sim)
        guard case .snapshot(let decoded) = try roundTrip(.snapshot(snapshot)) else {
            return XCTFail("wrong case")
        }
        XCTAssertEqual(decoded.messyObjectIDs.count, 1)
        XCTAssertEqual(decoded.droppedCheese.count, 1)
    }
}
