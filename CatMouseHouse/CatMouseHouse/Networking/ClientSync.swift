import Foundation

/// Client side of the sync loop (T028, research.md R2).
///
/// Three latency-hiding pieces:
/// 1. Prediction — local inputs move the local character immediately.
/// 2. Reconciliation — on each snapshot, unacknowledged inputs are replayed
///    on top of the authoritative transform; divergence is smoothed, never
///    snapped (SC-003: no visible teleporting).
/// 3. Interpolation — the REMOTE character renders between the last two
///    snapshots instead of jumping to the newest one.
public final class ClientSync {

    private let session: PeerSession
    /// Which faction the CLIENT player controls.
    public let localFaction: Faction
    private let layout: WorldLayout
    private let config: BalanceConfig

    private var sequence: UInt32 = 0
    /// Ring of inputs not yet acknowledged by the host (for reconciliation).
    private var pendingInputs: [PlayerInput] = []

    /// Predicted transform for the LOCAL character.
    public private(set) var predictedLocalTransform: Transform
    /// Latest authoritative snapshot (drives HUD and world objects).
    public private(set) var latestSnapshot: WorldSnapshot?
    private var previousSnapshot: WorldSnapshot?
    private var timeSinceSnapshot: TimeInterval = 0

    /// Fraction of the prediction error corrected per snapshot — blended,
    /// never snapped (SC-003: no visible teleporting).
    private let reconcileBlendPerSnapshot = 0.35

    public init(session: PeerSession, localFaction: Faction,
                layout: WorldLayout = .standardHouse(),
                config: BalanceConfig = BalanceConfig()) {
        self.session = session
        self.localFaction = localFaction
        self.layout = layout
        self.config = config
        let spawn = localFaction == .cat ? layout.catSpawn : layout.mouseSpawn
        self.predictedLocalTransform = Transform(position: spawn, floor: .ground)
    }

    // MARK: - Sending inputs (30–60Hz, caller-driven)

    public func sendInput(moveDirection: Vector2, facing: Double,
                          action: PlayerAction? = nil, now: TimeInterval) {
        sequence &+= 1
        let input = PlayerInput(sequence: sequence, timestamp: now,
                                moveDirection: moveDirection, facing: facing,
                                action: action)
        pendingInputs.append(input)
        if pendingInputs.count > 120 { pendingInputs.removeFirst() }
        session.send(.input(input))
    }

    /// FR-031: back from background — ask the host for a full state.
    public func requestResync() {
        session.send(.resyncRequest)
    }

    // MARK: - Prediction

    /// Called every render frame: move the local character immediately.
    public func predict(delta: TimeInterval, moveDirection: Vector2, facing: Double) {
        predictedLocalTransform.facing = facing
        let direction = moveDirection.normalized
        guard direction.length > 0 else { return }

        let speed = localSpeed()
        let proposed = Position(
            x: predictedLocalTransform.position.x + direction.x * speed * delta,
            y: predictedLocalTransform.position.y,
            z: predictedLocalTransform.position.z + direction.y * speed * delta)
        predictedLocalTransform.position = layout.resolveMovement(
            from: predictedLocalTransform.position, to: proposed,
            on: predictedLocalTransform.floor)
    }

    private func localSpeed() -> Double {
        switch localFaction {
        case .cat:
            return config.catSpeed
        case .mouse:
            guard let snapshot = latestSnapshot else { return config.mouseBaseSpeed }
            if case .sprinting = snapshot.mouseState { return config.sprintSpeed }
            let ratio = snapshot.cheeseReserve / config.cheeseReserveMax
            return config.mouseBaseSpeed + ratio * config.mouseSpeedBonus
        }
    }

    // MARK: - Receiving snapshots

    public func receive(snapshot: WorldSnapshot) {
        previousSnapshot = latestSnapshot
        latestSnapshot = snapshot
        timeSinceSnapshot = 0
        reconcile(with: snapshot)
    }

    /// Replay unacknowledged inputs on top of the authoritative transform,
    /// then blend our prediction toward that result (research.md R2).
    private func reconcile(with snapshot: WorldSnapshot) {
        guard let acked = snapshot.lastProcessedInput[localFaction.rawValue] else { return }
        pendingInputs.removeAll { $0.sequence <= acked }

        var authoritative = localTransform(in: snapshot)
        var lastTimestamp: TimeInterval?
        for input in pendingInputs {
            let dt = lastTimestamp.map { input.timestamp - $0 } ?? 0
            lastTimestamp = input.timestamp
            guard dt > 0 else { continue }
            let dir = input.moveDirection.normalized
            let proposed = Position(
                x: authoritative.position.x + dir.x * localSpeed() * dt,
                y: authoritative.position.y,
                z: authoritative.position.z + dir.y * localSpeed() * dt)
            authoritative.position = layout.resolveMovement(
                from: authoritative.position, to: proposed, on: authoritative.floor)
        }

        // Floor changes (stairs) must apply instantly; positions blend.
        predictedLocalTransform.floor = authoritative.floor
        let error = predictedLocalTransform.position.horizontalDistance(to: authoritative.position)
        if error > 2.0 {
            // Way off (e.g. after resync) — accept authority outright.
            predictedLocalTransform = authoritative
        } else if error > 0.01 {
            let blend = reconcileBlendPerSnapshot
            predictedLocalTransform.position = Position(
                x: lerp(predictedLocalTransform.position.x, authoritative.position.x, blend),
                y: authoritative.position.y,
                z: lerp(predictedLocalTransform.position.z, authoritative.position.z, blend))
        }
    }

    // MARK: - Remote character interpolation

    /// Advance interpolation clock each frame.
    public func frameAdvance(delta: TimeInterval) {
        timeSinceSnapshot += delta
    }

    /// Where to RENDER the remote character this frame — between the two
    /// most recent snapshots, so it glides instead of teleporting.
    public func interpolatedRemoteTransform() -> Transform? {
        guard let latest = latestSnapshot else { return nil }
        let target = remoteTransform(in: latest)
        guard let previous = previousSnapshot else { return target }
        let from = remoteTransform(in: previous)
        guard from.floor == target.floor else { return target }

        let t = min(1.0, timeSinceSnapshot / (1.0 / 20.0))
        var result = target
        result.position = Position(
            x: lerp(from.position.x, target.position.x, t),
            y: lerp(from.position.y, target.position.y, t),
            z: lerp(from.position.z, target.position.z, t))
        return result
    }

    private func localTransform(in snapshot: WorldSnapshot) -> Transform {
        localFaction == .cat ? snapshot.catTransform : snapshot.mouseTransform
    }

    private func remoteTransform(in snapshot: WorldSnapshot) -> Transform {
        localFaction == .cat ? snapshot.mouseTransform : snapshot.catTransform
    }

    private func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }
}
