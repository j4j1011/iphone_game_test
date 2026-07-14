import Foundation

/// The single authority (research.md R3). Runs only on the host device.
/// Clients send inputs; this integrates movement, resolves interactions,
/// counts down the clock and produces events to broadcast.
public struct HostSimulation: GameSimulation {

    public private(set) var state: MatchState
    public let config: BalanceConfig
    public let layout: WorldLayout

    /// Latest movement intent per faction; integrated each advance().
    private var latestInputs: [Faction: PlayerInput] = [:]
    /// Highest processed input sequence per faction — echoed in snapshots
    /// so clients can reconcile their prediction.
    public private(set) var lastProcessedSequence: [Faction: UInt32] = [:]
    /// Time each character has spent inside a stair zone (stairs take time;
    /// they are the cat's only vertical route, FR-019a).
    private var stairDwell: [Faction: TimeInterval] = [:]
    private let stairTraverseTime: TimeInterval = 0.8

    public init(config: BalanceConfig = BalanceConfig(),
                layout: WorldLayout = .standardHouse()) {
        precondition(config.validateInvariants().isEmpty,
                     "BalanceConfig violates invariants: \(config.validateInvariants())")
        self.config = config
        self.layout = layout
        var initial = MatchState(config: config, layout: layout)
        // Cheese value comes from config, not the layout.
        initial.cheeseOnMap = initial.cheeseOnMap.map {
            Cheese(id: $0.id, position: $0.position, floor: $0.floor, value: config.cheeseValue)
        }
        self.state = initial
    }

    // MARK: - Lifecycle

    public mutating func assignFactions(cat: PlayerID, mouse: PlayerID) {
        state.catPlayer = cat
        state.mousePlayer = mouse
    }

    public mutating func start() -> [GameEvent] {
        guard state.phase == .lobby else { return [] }
        state.phase = .playing
        state.remainingTime = config.matchDuration
        return [.matchStarted]
    }

    /// FR-030: abnormal end — not a normal win for the opponent.
    public mutating func endByDisconnect() -> [GameEvent] {
        guard state.phase == .playing else { return [] }
        var result = Settlement.settle(state: state, config: config)
        result.endedByDisconnect = true
        state.result = result
        state.phase = .finished
        return [.matchEnded(result)]
    }

    // MARK: - GameSimulation

    public mutating func advance(by delta: TimeInterval) -> [GameEvent] {
        guard state.phase == .playing else { return [] }
        var events: [GameEvent] = []

        // Countdown (FR-007) → settlement (FR-010).
        state.remainingTime = max(0, state.remainingTime - delta)
        if state.remainingTime == 0 {
            let result = Settlement.settle(state: state, config: config)
            state.result = result
            state.phase = .finished
            events.append(.matchEnded(result))
            return events
        }

        integrateMovement(for: .cat, delta: delta)
        integrateMovement(for: .mouse, delta: delta)
        advanceStairs(for: .cat, delta: delta)
        advanceStairs(for: .mouse, delta: delta)

        // Timed mouse states run down here (sprint/invulnerability; US3
        // adds trap escape and banish logic on top of the same shape).
        switch state.mouseState {
        case .sprinting(let remaining):
            let left = remaining - delta
            state.mouseState = left > 0 ? .sprinting(remaining: left) : .free
        case .invulnerable(let remaining):
            let left = remaining - delta
            state.mouseState = left > 0 ? .invulnerable(remaining: left) : .free
        default:
            break
        }

        // Dropped piles expire (FR-027b).
        state.droppedCheese = state.droppedCheese.compactMap { pile in
            var pile = pile
            pile.remainingLifetime -= delta
            return pile.remainingLifetime > 0 ? pile : nil
        }

        return events
    }

    public mutating func apply(input: PlayerInput, from faction: Faction) -> InputResult {
        guard state.phase == .playing else { return .rejected(reason: .invalidState) }

        // Drop stale packets (unreliable channel can reorder).
        if let last = lastProcessedSequence[faction], input.sequence <= last {
            return .accepted // silently ignored; not an error
        }
        lastProcessedSequence[faction] = input.sequence
        latestInputs[faction] = input

        if faction == .cat {
            state.catTransform.facing = input.facing
        } else {
            state.mouseTransform.facing = input.facing
        }

        guard let action = input.action else { return .accepted }
        return performAction(action, by: faction)
    }

    // MARK: - Actions

    private mutating func performAction(_ action: PlayerAction, by faction: Faction) -> InputResult {
        switch action {
        case .interact(let targetID):
            return interact(with: targetID, by: faction)

        case .sprint:
            guard faction == .mouse else { return .rejected(reason: .wrongFaction) }
            guard case .free = state.mouseState else { return .rejected(reason: .invalidState) }
            // FR-015e/i: burn reserve or refuse — and burning it lowers
            // passive speed automatically (single pool, invariant I2).
            guard state.cheeseReserve.spendSprint() else {
                return .rejected(reason: .insufficientReserve)
            }
            state.mouseState = .sprinting(remaining: config.sprintDuration)
            return .accepted

        case .placeTrap, .throwOut, .struggle:
            // US3 (tasks T051–T059) wires these up.
            return .rejected(reason: .invalidState)
        }
    }

    private mutating func interact(with targetID: UUID, by faction: Faction) -> InputResult {
        let transform = faction == .cat ? state.catTransform : state.mouseTransform

        // Messable object?
        if state.messableObjects.contains(where: { $0.id == targetID }) {
            let outcome = MessRules.interact(objectID: targetID, by: faction,
                                             actorTransform: transform,
                                             objects: &state.messableObjects,
                                             config: config)
            switch outcome {
            case .messed, .tidied:
                recomputeTidiness()
                pendingEvents.append(outcome.asEvent!)
                return .accepted
            case .rejected(let reason):
                return .rejected(reason: reason)
            }
        }

        // Cheese on the map?
        if state.cheeseOnMap.contains(where: { $0.id == targetID }) {
            let outcome = CheeseRules.eat(cheeseID: targetID, by: faction,
                                          actorTransform: transform,
                                          cheeseOnMap: &state.cheeseOnMap,
                                          reserve: &state.cheeseReserve,
                                          config: config)
            switch outcome {
            case .eaten(let id, let newReserve):
                state.cheeseEatenCount += 1
                pendingEvents.append(.cheeseEaten(id: id, newReserve: newReserve))
                return .accepted
            case .picked:
                return .accepted
            case .rejected(let reason):
                return .rejected(reason: reason)
            }
        }

        // Dropped pile?
        if state.droppedCheese.contains(where: { $0.id == targetID }) {
            let outcome = CheeseRules.pickDropped(droppedID: targetID, by: faction,
                                                  actorTransform: transform,
                                                  droppedCheese: &state.droppedCheese,
                                                  reserve: &state.cheeseReserve,
                                                  config: config)
            switch outcome {
            case .picked(let id, let newReserve):
                pendingEvents.append(.droppedCheesePicked(id: id, newReserve: newReserve))
                return .accepted
            case .eaten:
                return .accepted
            case .rejected(let reason):
                return .rejected(reason: reason)
            }
        }

        return .rejected(reason: .unknownTarget)
    }

    /// Events produced by discrete actions between ticks; drained by the
    /// host loop together with advance()'s return value.
    public private(set) var pendingEvents: [GameEvent] = []

    public mutating func drainPendingEvents() -> [GameEvent] {
        let drained = pendingEvents
        pendingEvents = []
        return drained
    }

    // MARK: - Movement

    private mutating func integrateMovement(for faction: Faction, delta: TimeInterval) {
        guard let input = latestInputs[faction] else { return }
        let direction = input.moveDirection.normalized
        guard direction.length > 0 else { return }

        var transform = faction == .cat ? state.catTransform : state.mouseTransform

        // Movement states: caught/trapped mice do not move.
        if faction == .mouse {
            switch state.mouseState {
            case .caught, .trapped: return
            default: break
            }
        }

        let speed = currentSpeed(for: faction)
        let proposed = Position(
            x: transform.position.x + direction.x * speed * delta,
            y: transform.position.y,
            z: transform.position.z + direction.y * speed * delta
        )
        transform.position = layout.resolveMovement(
            from: transform.position, to: proposed, on: transform.floor)

        if faction == .cat {
            state.catTransform = transform
        } else {
            state.mouseTransform = transform
        }
    }

    /// I1 in action: cat is flat-fast; mouse speed derives from the pool,
    /// except while sprinting (FR-015d).
    private func currentSpeed(for faction: Faction) -> Double {
        switch faction {
        case .cat:
            return config.catSpeed
        case .mouse:
            if case .sprinting = state.mouseState { return config.sprintSpeed }
            return state.cheeseReserve.passiveSpeed
        }
    }

    private mutating func advanceStairs(for faction: Faction, delta: TimeInterval) {
        let transform = faction == .cat ? state.catTransform : state.mouseTransform
        let zone = layout.stairZones.first {
            $0.fromFloor == transform.floor && $0.zone.contains(transform.position)
        }
        guard let stair = zone else {
            stairDwell[faction] = 0
            return
        }
        let dwell = (stairDwell[faction] ?? 0) + delta
        if dwell >= stairTraverseTime {
            stairDwell[faction] = 0
            var moved = transform
            moved.floor = stair.toFloor
            moved.position = stair.exitPosition
            if faction == .cat {
                state.catTransform = moved
            } else {
                state.mouseTransform = moved
            }
        } else {
            stairDwell[faction] = dwell
        }
    }

    private mutating func recomputeTidiness() {
        state.tidiness = TidinessCalculator.tidiness(objects: state.messableObjects)
    }

    /// Test seam (@testable only): replace the state wholesale. Production
    /// code mutates state exclusively through advance()/apply().
    internal mutating func forceState(_ newState: MatchState) {
        state = newState
    }
}

private extension MessRules.Outcome {
    var asEvent: GameEvent? {
        switch self {
        case .messed(let id): return .objectMessed(id: id)
        case .tidied(let id): return .objectTidied(id: id)
        case .rejected: return nil
        }
    }
}
