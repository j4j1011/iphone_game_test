import XCTest
@testable import CatMouseHouse

final class TidinessTests: XCTestCase {

    private func objects(messy: [Double], clean: [Double]) -> [MessableObject] {
        messy.map { MessableObject(kind: .vase, position: Position(), floor: .ground,
                                   isMessy: true, tidinessWeight: $0) }
        + clean.map { MessableObject(kind: .vase, position: Position(), floor: .ground,
                                     isMessy: false, tidinessWeight: $0) }
    }

    func testAllCleanIsPerfectTidiness() {
        XCTAssertEqual(TidinessCalculator.tidiness(objects: objects(messy: [], clean: [1, 1, 2])), 1.0)
    }

    func testAllMessyIsZeroTidiness() {
        XCTAssertEqual(TidinessCalculator.tidiness(objects: objects(messy: [1, 1, 2], clean: [])), 0.0)
    }

    func testMessingLowersAndTidyingRaises() {
        let halfMessy = TidinessCalculator.tidiness(objects: objects(messy: [2], clean: [2]))
        XCTAssertEqual(halfMessy, 0.5, accuracy: 0.0001)

        let restored = TidinessCalculator.tidiness(objects: objects(messy: [], clean: [2, 2]))
        XCTAssertGreaterThan(restored, halfMessy, "貓復原後整潔度必須回升")
    }

    func testWeightsMatter() {
        // A heavy object (weight 3) messy vs a light one (weight 1) messy.
        let heavyMessy = TidinessCalculator.tidiness(objects: objects(messy: [3], clean: [1]))
        let lightMessy = TidinessCalculator.tidiness(objects: objects(messy: [1], clean: [3]))
        XCTAssertLessThan(heavyMessy, lightMessy)
    }

    func testRuinedChoresCountAsMess() {
        let withRuined = TidinessCalculator.tidiness(
            objects: objects(messy: [], clean: [2]),
            ruinedChoreWeight: 2, totalChoreWeight: 2)
        XCTAssertEqual(withRuined, 0.5, accuracy: 0.0001)
    }

    func testAlwaysClampedToUnitRange() {
        let value = TidinessCalculator.tidiness(objects: objects(messy: [5], clean: []),
                                                ruinedChoreWeight: 10, totalChoreWeight: 1)
        XCTAssertTrue((0.0...1.0).contains(value))
    }

    func testEmptyWorldIsTidy() {
        XCTAssertEqual(TidinessCalculator.tidiness(objects: []), 1.0)
    }
}
