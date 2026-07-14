import Foundation

/// Eating cheese and picking up dropped piles. Sprint spending lives on
/// CheeseReserve itself; the speed derivation (FR-015a/b) is also there so
/// the single-pool invariant (I2) is structural, not procedural.
public enum CheeseRules {

    public enum Outcome: Equatable {
        case eaten(cheeseID: UUID, newReserve: Double)
        case picked(droppedID: UUID, newReserve: Double)
        case rejected(InputResult.RejectionReason)
    }

    /// Mouse eats a cheese on the map (FR-015, FR-015a).
    public static func eat(cheeseID: UUID,
                           by faction: Faction,
                           actorTransform: Transform,
                           cheeseOnMap: inout [Cheese],
                           reserve: inout CheeseReserve,
                           config: BalanceConfig) -> Outcome {
        guard faction == .mouse else { return .rejected(.wrongFaction) }
        guard let index = cheeseOnMap.firstIndex(where: { $0.id == cheeseID }) else {
            return .rejected(.unknownTarget)
        }
        let cheese = cheeseOnMap[index]
        guard cheese.floor == actorTransform.floor,
              actorTransform.position.horizontalDistance(to: cheese.position)
                <= config.interactionRange else {
            return .rejected(.outOfRange)
        }
        cheeseOnMap.remove(at: index)
        reserve.eat(value: config.cheeseValue)
        return .eaten(cheeseID: cheeseID, newReserve: reserve.amount)
    }

    /// Mouse reclaims a dropped pile (FR-027b). Cat cannot (T054 edge case).
    public static func pickDropped(droppedID: UUID,
                                   by faction: Faction,
                                   actorTransform: Transform,
                                   droppedCheese: inout [DroppedCheese],
                                   reserve: inout CheeseReserve,
                                   config: BalanceConfig) -> Outcome {
        guard faction == .mouse else { return .rejected(.wrongFaction) }
        guard let index = droppedCheese.firstIndex(where: { $0.id == droppedID }) else {
            return .rejected(.unknownTarget)
        }
        let pile = droppedCheese[index]
        guard pile.floor == actorTransform.floor,
              actorTransform.position.horizontalDistance(to: pile.position)
                <= config.interactionRange else {
            return .rejected(.outOfRange)
        }
        droppedCheese.remove(at: index)
        reserve.restore(amount: pile.amount)
        return .picked(droppedID: droppedID, newReserve: reserve.amount)
    }
}
