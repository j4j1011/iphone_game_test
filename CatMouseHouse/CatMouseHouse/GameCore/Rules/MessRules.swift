import Foundation

/// The game's two core verbs: mouse messes things up (FR-014), cat restores
/// them (FR-020). Host-side validation only — a client request is never
/// trusted: range and faction are checked here (T020a).
public enum MessRules {

    public enum Outcome: Equatable {
        case messed(objectID: UUID)
        case tidied(objectID: UUID)
        case rejected(InputResult.RejectionReason)
    }

    /// Resolve an interact request aimed at a messable object.
    public static func interact(objectID: UUID,
                                by faction: Faction,
                                actorTransform: Transform,
                                objects: inout [MessableObject],
                                config: BalanceConfig) -> Outcome {
        guard let index = objects.firstIndex(where: { $0.id == objectID }) else {
            return .rejected(.unknownTarget)
        }
        let object = objects[index]

        guard object.floor == actorTransform.floor,
              actorTransform.position.horizontalDistance(to: object.position)
                <= config.interactionRange else {
            return .rejected(.outOfRange)
        }

        switch faction {
        case .mouse:
            guard !object.isMessy else { return .rejected(.invalidState) }
            objects[index].isMessy = true
            return .messed(objectID: objectID)
        case .cat:
            guard object.isMessy else { return .rejected(.invalidState) }
            objects[index].isMessy = false
            return .tidied(objectID: objectID)
        }
    }
}
