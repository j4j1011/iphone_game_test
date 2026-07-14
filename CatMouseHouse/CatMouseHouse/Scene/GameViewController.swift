import UIKit
import SceneKit
import MultipeerConnectivity

/// T034: the wiring hub. GameCore ↔ Networking ↔ Scene.
///
/// Host device: render loop → dispatch local input → tick HostSimulation →
/// broadcast. Client device: render loop → send input + predict → apply
/// snapshots. Both devices render from the same GameCore types.
final class GameViewController: UIViewController {

    private let session: PeerSession
    private let localFaction: Faction
    private let isHost: Bool
    private let config = BalanceConfig()
    private let layout = WorldLayout.standardHouse()

    // Scene
    private var scnView: SCNView { view as! SCNView }
    private var houseScene: HouseScene!
    private var catNode: CharacterNode!
    private var mouseNode: CharacterNode!
    private var cameraController: CameraController!

    // Sync (exactly one of these is non-nil)
    private var hostSync: HostSync?
    private var clientSync: ClientSync?
    private var dispatcher: InputDispatcher!

    // UI
    private var touchLayer: TouchInputLayer!
    private var actionButtons: ActionButtons!
    private var hud: MatchHUD!
    private var hints: ContextualHints!

    private var lastFrameTime: TimeInterval = 0
    private var matchEnded = false

    init(session: PeerSession, localFaction: Faction, isHost: Bool) {
        self.session = session
        self.localFaction = localFaction
        self.isHost = isHost
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func loadView() {
        view = SCNView()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildScene()
        buildSync()
        buildUI()
        session.delegate = self

        // FR-031: coming back from background → resync from the authority.
        NotificationCenter.default.addObserver(
            self, selector: #selector(appWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification, object: nil)

        scnView.delegate = self
        scnView.isPlaying = true
        scnView.preferredFramesPerSecond = 60

        if isHost {
            hostSync?.start()
        }
    }

    private func buildScene() {
        houseScene = HouseScene(layout: layout)
        scnView.scene = houseScene.scene
        catNode = CharacterNode(faction: .cat)
        mouseNode = CharacterNode(faction: .mouse)
        houseScene.scene.rootNode.addChildNode(catNode.node)
        houseScene.scene.rootNode.addChildNode(mouseNode.node)
        cameraController = CameraController(scene: houseScene.scene)
        scnView.pointOfView = cameraController.cameraNode
    }

    private func buildSync() {
        if isHost {
            let simulation = HostSimulation(config: config, layout: layout)
            let sync = HostSync(simulation: simulation, session: session,
                                localFaction: localFaction)
            sync.onEvents = { [weak self] events in self?.handle(events: events) }
            hostSync = sync
            dispatcher = InputDispatcher(route: .host(sync))
        } else {
            let sync = ClientSync(session: session, localFaction: localFaction,
                                  layout: layout, config: config)
            clientSync = sync
            dispatcher = InputDispatcher(route: .client(sync))
        }
    }

    private func buildUI() {
        touchLayer = TouchInputLayer(frame: view.bounds)
        touchLayer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(touchLayer)

        actionButtons = ActionButtons(faction: localFaction)
        actionButtons.frame = view.bounds
        actionButtons.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        actionButtons.onIntent = { [weak self] intent in
            self?.dispatcher.queue(intent: intent)
            if intent == .sprint { self?.checkSprintHint() }
        }
        view.addSubview(actionButtons)

        hud = MatchHUD(faction: localFaction, config: config)
        hud.frame = view.bounds
        hud.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(hud)

        hints = ContextualHints(hostView: view)
    }

    // MARK: - Per-frame loop

    private func frameTick(at time: TimeInterval) {
        guard !matchEnded else { return }
        let delta = lastFrameTime == 0 ? 1.0 / 60.0 : min(time - lastFrameTime, 0.1)
        lastFrameTime = time

        dispatcher.currentInteractTarget = nearestInteractable()?.id
        dispatcher.dispatch(moveDirection: touchLayer.moveDirection,
                            facing: touchLayer.facing, now: time)

        if let hostSync {
            hostSync.tick(delta: delta)
            render(from: hostSync.simulation.state)
        } else if let clientSync {
            clientSync.predict(delta: delta, moveDirection: touchLayer.moveDirection,
                               facing: touchLayer.facing)
            clientSync.frameAdvance(delta: delta)
            renderClient(clientSync)
        }
    }

    // MARK: - Rendering from state

    private func render(from state: MatchState) {
        catNode.apply(transform: state.catTransform,
                      yOffset: houseScene.yOffset(for: state.catTransform.floor))
        mouseNode.apply(transform: state.mouseTransform,
                        yOffset: houseScene.yOffset(for: state.mouseTransform.floor))
        houseScene.apply(messyIDs: Set(state.messableObjects.filter(\.isMessy).map(\.id)),
                         cheese: state.cheeseOnMap,
                         dropped: state.droppedCheese)
        updateSharedUI(remainingTime: state.remainingTime, tidiness: state.tidiness,
                       reserve: state.cheeseReserve.amount,
                       mouseOutside: state.mouseState == .banished,
                       localTransform: localFaction == .cat ? state.catTransform : state.mouseTransform)
    }

    private func renderClient(_ sync: ClientSync) {
        let local = sync.predictedLocalTransform
        let localNode = localFaction == .cat ? catNode! : mouseNode!
        localNode.apply(transform: local, yOffset: houseScene.yOffset(for: local.floor))

        if let remote = sync.interpolatedRemoteTransform() {
            let remoteNode = localFaction == .cat ? mouseNode! : catNode!
            remoteNode.apply(transform: remote, yOffset: houseScene.yOffset(for: remote.floor))
        }

        if let snapshot = sync.latestSnapshot {
            houseScene.apply(messyIDs: Set(snapshot.messyObjectIDs),
                             cheese: snapshot.cheeseOnMap,
                             dropped: snapshot.droppedCheese)
            updateSharedUI(remainingTime: snapshot.remainingTime,
                           tidiness: snapshot.tidiness,
                           reserve: snapshot.cheeseReserve,
                           mouseOutside: snapshot.mouseState == .banished,
                           localTransform: local)
        }
    }

    private func updateSharedUI(remainingTime: TimeInterval, tidiness: Double,
                                reserve: Double, mouseOutside: Bool,
                                localTransform: Transform) {
        DispatchQueue.main.async {
            self.hud.update(remainingTime: remainingTime, tidiness: tidiness,
                            cheeseReserve: reserve, mouseOutside: mouseOutside)
            self.actionButtons.setInteractLabel(self.interactLabel())
            if self.localFaction == .mouse {
                let sprints = Int(reserve / self.config.sprintCost)
                self.actionButtons.setSprintAvailable(sprints > 0, count: sprints)
            }
            let node = self.localFaction == .cat ? self.catNode.node : self.mouseNode.node
            self.cameraController.update(targetPosition: node.position,
                                         facing: Float(localTransform.facing))
        }
    }

    // MARK: - Interact targeting

    private struct Interactable {
        let id: UUID
        let label: String
    }

    /// Nearest thing the local player could act on, for the big button.
    /// The host revalidates anyway — this is UI sugar, not authority.
    private func nearestInteractable() -> Interactable? {
        let (transform, objects, cheese, dropped) = currentWorld()
        var best: (Interactable, Double)?

        func consider(id: UUID, position: Position, floor: FloorIndex, label: String) {
            guard floor == transform.floor else { return }
            let distance = transform.position.horizontalDistance(to: position)
            guard distance <= config.interactionRange else { return }
            if best == nil || distance < best!.1 {
                best = (Interactable(id: id, label: label), distance)
            }
        }

        for object in objects {
            let actionable = (localFaction == .mouse && !object.isMessy)
                || (localFaction == .cat && object.isMessy)
            guard actionable else { continue }
            consider(id: object.id, position: object.position, floor: object.floor,
                     label: localFaction == .mouse ? "搗亂" : "復原")
        }
        if localFaction == .mouse {
            for item in cheese {
                consider(id: item.id, position: item.position, floor: item.floor, label: "吃起司")
            }
            for pile in dropped {
                consider(id: pile.id, position: pile.position, floor: pile.floor, label: "撿回起司")
            }
        }
        return best?.0
    }

    private func interactLabel() -> String? { nearestInteractable()?.label }

    private func currentWorld() -> (Transform, [MessableObject], [Cheese], [DroppedCheese]) {
        if let hostSync {
            let state = hostSync.simulation.state
            let transform = localFaction == .cat ? state.catTransform : state.mouseTransform
            return (transform, state.messableObjects, state.cheeseOnMap, state.droppedCheese)
        }
        if let clientSync, let snapshot = clientSync.latestSnapshot {
            let messyIDs = Set(snapshot.messyObjectIDs)
            let objects = layout.messableObjects.map { object -> MessableObject in
                var object = object
                object.isMessy = messyIDs.contains(object.id)
                return object
            }
            return (clientSync.predictedLocalTransform, objects,
                    snapshot.cheeseOnMap, snapshot.droppedCheese)
        }
        return (Transform(), [], [], [])
    }

    // MARK: - Events & lifecycle

    private func handle(events: [GameEvent]) {
        for event in events {
            switch event {
            case .matchEnded(let result):
                showResult(result)
            case .cheeseEaten where localFaction == .mouse:
                hints.showOnce(.firstCheese)
            case .mouseCaught where localFaction == .mouse:
                hints.showOnce(.firstCaught)
            case .alert where localFaction == .cat:
                hints.showOnce(.firstAlert)
            default:
                break
            }
        }
    }

    private func checkSprintHint() {
        let reserve: Double
        if let hostSync { reserve = hostSync.simulation.state.cheeseReserve.amount }
        else { reserve = clientSync?.latestSnapshot?.cheeseReserve ?? 0 }
        if reserve < config.sprintCost { hints.showOnce(.firstEmptyReserve) }
    }

    private func showResult(_ result: MatchResult) {
        matchEnded = true
        DispatchQueue.main.async {
            let resultVC = ResultViewController(result: result,
                                                localFaction: self.localFaction) { [weak self] in
                self?.session.disconnect()
                self?.dismiss(animated: true)
            }
            resultVC.modalPresentationStyle = .fullScreen
            self.present(resultVC, animated: true)
        }
    }

    @objc private func appWillEnterForeground() {
        // FR-031: resync from authority after backgrounding.
        clientSync?.requestResync()
        lastFrameTime = 0
    }
}

// MARK: - Render loop

extension GameViewController: SCNSceneRendererDelegate {
    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        frameTick(at: time)
    }
}

// MARK: - In-match networking

extension GameViewController: PeerSessionDelegate {
    func peerSession(_ session: PeerSession, received message: Message, from peerID: MCPeerID) {
        switch message {
        case .input(let input):
            hostSync?.applyRemoteInput(input)
        case .snapshot(let snapshot):
            clientSync?.receive(snapshot: snapshot)
        case .event(let eventMessage):
            handle(events: eventMessage.events)
        case .resyncRequest:
            hostSync?.handleResyncRequest()
        case .lobby:
            break
        }
    }

    func peerSession(_ session: PeerSession, peerDisconnected peerID: MCPeerID) {
        // Phase 9 (T079) adds the grace period; for the MVP a drop ends the
        // match cleanly and honestly (FR-030: not a normal win).
        guard !matchEnded else { return }
        if let hostSync {
            hostSync.endByDisconnect()
        } else {
            let result = MatchResult(winner: localFaction.opponent, finalTidiness: 0,
                                     choresCompleted: 0, choresTotal: 0,
                                     cheeseEaten: 0, mouseCaughtCount: 0,
                                     endedByDisconnect: true)
            showResult(result)
        }
    }

    func peerSession(_ session: PeerSession, foundNearbyMatch peerID: MCPeerID) {}
    func peerSession(_ session: PeerSession, lostNearbyMatch peerID: MCPeerID) {}
    func peerSession(_ session: PeerSession, peerConnected peerID: MCPeerID) {}
    func peerSession(_ session: PeerSession, connectionQualityDegraded degraded: Bool) {
        DispatchQueue.main.async { self.hud.setConnectionWarning(visible: degraded) }
    }
}
