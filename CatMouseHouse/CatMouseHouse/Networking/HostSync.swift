import Foundation

/// Host side of the sync loop (T027). The render loop calls `tick(delta:)`;
/// this advances the authoritative simulation, applies both players' inputs
/// (the host player's locally, the client's from the wire), broadcasts
/// snapshots at ~20Hz on the unreliable channel and events reliably.
public final class HostSync {

    public private(set) var simulation: HostSimulation
    private let session: PeerSession
    /// Which faction the HOST player controls (host ≠ cat necessarily).
    public let localFaction: Faction

    private var snapshotTick: UInt32 = 0
    private var snapshotAccumulator: TimeInterval = 0
    /// 20Hz snapshot cadence (contract: 20–30Hz).
    private let snapshotInterval: TimeInterval = 1.0 / 20.0

    /// Non-snapshot state consumers (HUD, scene) on the host device.
    public var onEvents: (([GameEvent]) -> Void)?

    public init(simulation: HostSimulation, session: PeerSession, localFaction: Faction) {
        self.simulation = simulation
        self.session = session
        self.localFaction = localFaction
    }

    public func start() {
        let events = simulation.start()
        broadcast(events: events)
    }

    /// Local (host player) input path — zero network hops.
    public func applyLocalInput(_ input: PlayerInput) {
        _ = simulation.apply(input: input, from: localFaction)
    }

    /// Remote (client player) input path, called from PeerSession delegate.
    public func applyRemoteInput(_ input: PlayerInput) {
        _ = simulation.apply(input: input, from: localFaction.opponent)
    }

    /// FR-031: client returned from background; give it a fresh snapshot now.
    public func handleResyncRequest() {
        session.send(.snapshot(WorldSnapshot(tick: snapshotTick, simulation: simulation)))
    }

    /// FR-030: opponent disconnect timed out.
    public func endByDisconnect() {
        let events = simulation.endByDisconnect()
        broadcast(events: events)
    }

    public func tick(delta: TimeInterval) {
        var events = simulation.advance(by: delta)
        events += simulation.drainPendingEvents()
        broadcast(events: events)

        snapshotAccumulator += delta
        if snapshotAccumulator >= snapshotInterval {
            snapshotAccumulator = 0
            snapshotTick &+= 1
            session.send(.snapshot(WorldSnapshot(tick: snapshotTick, simulation: simulation)))
        }
    }

    private func broadcast(events: [GameEvent]) {
        guard !events.isEmpty else { return }
        session.send(.event(MatchEventMessage(events: events)))
        onEvents?(events)
    }
}
