import Foundation

/// T017c: turns raw touch state into contract PlayerInputs, at a fixed
/// cadence, and routes them to the right side of the wire — the host player
/// feeds HostSync directly (zero hops), the client player feeds ClientSync.
final class InputDispatcher {

    enum Route {
        case host(HostSync)
        case client(ClientSync)
    }

    private let route: Route
    private var sequence: UInt32 = 0
    /// Discrete action queued by a button tap, attached to the next input.
    private var queuedAction: PlayerAction?
    /// What the interact button should currently target (nearest in range).
    var currentInteractTarget: UUID?

    init(route: Route) {
        self.route = route
    }

    func queue(intent: ActionButtons.Intent) {
        switch intent {
        case .interact:
            guard let target = currentInteractTarget else { return }
            queuedAction = .interact(targetID: target)
        case .sprint: queuedAction = .sprint
        case .placeTrap: queuedAction = .placeTrap
        case .throwOut: queuedAction = .throwOut
        case .struggle: queuedAction = .struggle
        }
    }

    /// Called every frame from the render loop (~60Hz — within the
    /// contract's 30–60Hz input cadence).
    func dispatch(moveDirection: Vector2, facing: Double, now: TimeInterval) {
        let action = queuedAction
        queuedAction = nil

        switch route {
        case .host(let hostSync):
            sequence &+= 1
            hostSync.applyLocalInput(PlayerInput(
                sequence: sequence, timestamp: now,
                moveDirection: moveDirection, facing: facing, action: action))
        case .client(let clientSync):
            clientSync.sendInput(moveDirection: moveDirection, facing: facing,
                                 action: action, now: now)
        }
    }
}
