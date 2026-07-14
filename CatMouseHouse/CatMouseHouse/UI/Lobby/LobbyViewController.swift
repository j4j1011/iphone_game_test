import UIKit
import MultipeerConnectivity

/// Pairing screen (T029/T030).
/// FR-006a: nearby matches appear automatically — no room codes, no accounts.
/// Host taps 建立房間; joiners see it listed within seconds. After
/// connection both pick factions (host arbitrates clashes, FR-003), both
/// ready-up, host starts (FR-002). SC-001: whole flow under 30 seconds.
final class LobbyViewController: UIViewController {

    private let session = PeerSession()
    private var nearbyHosts: [MCPeerID] = []
    private var connectedPeer: MCPeerID?

    private var myFaction: Faction?
    private var opponentFaction: Faction?
    private var myReady = false
    private var opponentReady = false

    private let hostButton = UIButton(type: .system)
    private let tableView = UITableView()
    private let statusLabel = UILabel()
    private let emptyHintLabel = UILabel()
    private let catButton = UIButton(type: .system)
    private let mouseButton = UIButton(type: .system)
    private let readyButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = "貓抓老鼠"
        session.delegate = self
        buildUI()
        // Everyone browses by default; tapping 建立房間 switches to hosting.
        session.startBrowsing()
        refreshEmptyHint()
    }

    // MARK: - UI skeleton

    private func buildUI() {
        hostButton.setTitle("建立房間（讓附近的朋友加入）", for: .normal)
        hostButton.titleLabel?.font = .boldSystemFont(ofSize: 18)
        hostButton.addTarget(self, action: #selector(hostTapped), for: .touchUpInside)

        statusLabel.font = .systemFont(ofSize: 15)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.text = "附近的對局會自動出現在下方"

        // FR-006b: explicit guidance instead of a silent empty list.
        emptyHintLabel.font = .systemFont(ofSize: 13)
        emptyHintLabel.textColor = .secondaryLabel
        emptyHintLabel.textAlignment = .center
        emptyHintLabel.numberOfLines = 0
        emptyHintLabel.text = "找不到對局？\n請確認：對方也開啟了遊戲並按了「建立房間」、\n兩台手機在同一個 Wi-Fi（或都開啟藍牙）、\n且已允許「區域網路」權限。"

        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "host")

        catButton.setTitle("我當貓 🐱", for: .normal)
        mouseButton.setTitle("我當老鼠 🐭", for: .normal)
        readyButton.setTitle("準備完成", for: .normal)
        for button in [catButton, mouseButton, readyButton] {
            button.titleLabel?.font = .boldSystemFont(ofSize: 17)
            button.isHidden = true
        }
        catButton.addTarget(self, action: #selector(pickCat), for: .touchUpInside)
        mouseButton.addTarget(self, action: #selector(pickMouse), for: .touchUpInside)
        readyButton.addTarget(self, action: #selector(readyTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [
            hostButton, statusLabel, tableView, emptyHintLabel,
            catButton, mouseButton, readyButton,
        ])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            tableView.heightAnchor.constraint(greaterThanOrEqualToConstant: 160),
        ])
    }

    private func refreshEmptyHint() {
        emptyHintLabel.isHidden = !nearbyHosts.isEmpty || connectedPeer != nil
    }

    // MARK: - Actions

    @objc private func hostTapped() {
        session.stopDiscovery()
        session.startHosting()
        hostButton.isEnabled = false
        statusLabel.text = "房間已建立，等待附近的玩家加入…"
    }

    @objc private func pickCat() { requestFaction(.cat) }
    @objc private func pickMouse() { requestFaction(.mouse) }

    private func requestFaction(_ faction: Faction) {
        // FR-003: no duplicates. Host arbitrates; the client optimistically
        // requests and may get a factionRejected back.
        if session.role == .host, opponentFaction == faction {
            statusLabel.text = "對方已選了\(faction.displayName)，請選另一邊"
            return
        }
        myFaction = faction
        session.send(.lobby(.factionSelected(faction)))
        statusLabel.text = "你選擇了\(faction.displayName)，等待對方…"
        updateFactionButtons()
    }

    @objc private func readyTapped() {
        guard myFaction != nil else {
            statusLabel.text = "請先選擇陣營"
            return
        }
        myReady = true
        readyButton.isEnabled = false
        session.send(.lobby(.ready))
        startIfBothReady()
    }

    /// FR-002: host starts only when both sides are ready and factions are
    /// distinct.
    private func startIfBothReady() {
        guard session.role == .host, myReady, opponentReady,
              let mine = myFaction, let theirs = opponentFaction,
              mine != theirs, let peer = connectedPeer else { return }
        let catName = mine == .cat ? session.myPeerID.displayName : peer.displayName
        let mouseName = mine == .mouse ? session.myPeerID.displayName : peer.displayName
        session.send(.lobby(.startMatch(seed: UInt64.random(in: 0...UInt64.max),
                                        catPlayer: catName, mousePlayer: mouseName)))
        enterMatch()
    }

    private func enterMatch() {
        guard let faction = myFaction else { return }
        session.stopDiscovery()
        let game = GameViewController(session: session,
                                      localFaction: faction,
                                      isHost: session.role == .host)
        game.modalPresentationStyle = .fullScreen
        // T033a: faction briefing card shows before control is handed over.
        let briefing = FactionBriefingViewController(faction: faction) { [weak self] in
            self?.present(game, animated: false)
        }
        briefing.modalPresentationStyle = .fullScreen
        present(briefing, animated: true)
    }

    private func updateFactionButtons() {
        catButton.alpha = opponentFaction == .cat ? 0.35 : (myFaction == .cat ? 1.0 : 0.8)
        mouseButton.alpha = opponentFaction == .mouse ? 0.35 : (myFaction == .mouse ? 1.0 : 0.8)
    }
}

// MARK: - Nearby list

extension LobbyViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        nearbyHosts.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "host", for: indexPath)
        cell.textLabel?.text = "🏠 \(nearbyHosts[indexPath.row].displayName) 的房子"
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        statusLabel.text = "加入中…"
        session.join(host: nearbyHosts[indexPath.row])
    }
}

// MARK: - PeerSessionDelegate

extension LobbyViewController: PeerSessionDelegate {
    func peerSession(_ session: PeerSession, foundNearbyMatch peerID: MCPeerID) {
        guard !nearbyHosts.contains(peerID) else { return }
        nearbyHosts.append(peerID)
        tableView.reloadData()
        refreshEmptyHint()
    }

    func peerSession(_ session: PeerSession, lostNearbyMatch peerID: MCPeerID) {
        nearbyHosts.removeAll { $0 == peerID }
        tableView.reloadData()
        refreshEmptyHint()
    }

    func peerSession(_ session: PeerSession, peerConnected peerID: MCPeerID) {
        connectedPeer = peerID
        statusLabel.text = "已連上 \(peerID.displayName)！請選擇陣營"
        for button in [catButton, mouseButton, readyButton] { button.isHidden = false }
        refreshEmptyHint()
    }

    func peerSession(_ session: PeerSession, peerDisconnected peerID: MCPeerID) {
        guard presentedViewController == nil else { return } // in-match handled there
        connectedPeer = nil
        myReady = false
        opponentReady = false
        statusLabel.text = "對方已離開，請重新配對"
        for button in [catButton, mouseButton, readyButton] { button.isHidden = true }
        readyButton.isEnabled = true
    }

    func peerSession(_ session: PeerSession, received message: Message, from peerID: MCPeerID) {
        guard case .lobby(let lobby) = message else { return }
        switch lobby {
        case .factionSelected(let faction):
            if session.role == .host, faction == myFaction {
                // FR-003: clash — host refuses.
                session.send(.lobby(.factionRejected(taken: faction)))
                return
            }
            opponentFaction = faction
            statusLabel.text = "對方選擇了\(faction.displayName)"
            updateFactionButtons()
        case .factionRejected(let taken):
            myFaction = nil
            statusLabel.text = "\(taken.displayName)已被選走，請選另一邊"
            updateFactionButtons()
        case .ready:
            opponentReady = true
            startIfBothReady()
        case .startMatch:
            enterMatch()
        case .joinRequest, .joinAccepted:
            break
        }
    }

    func peerSession(_ session: PeerSession, connectionQualityDegraded: Bool) {}
}

extension Faction {
    var displayName: String { self == .cat ? "貓" : "老鼠" }
}
