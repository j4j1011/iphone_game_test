import Foundation
import MultipeerConnectivity
#if canImport(UIKit)
import UIKit
#endif

public protocol PeerSessionDelegate: AnyObject {
    func peerSession(_ session: PeerSession, foundNearbyMatch peerID: MCPeerID)
    func peerSession(_ session: PeerSession, lostNearbyMatch peerID: MCPeerID)
    func peerSession(_ session: PeerSession, peerConnected peerID: MCPeerID)
    func peerSession(_ session: PeerSession, peerDisconnected peerID: MCPeerID)
    func peerSession(_ session: PeerSession, received message: Message, from peerID: MCPeerID)
    /// FR-005: surfaced so the UI can warn instead of silently desyncing.
    func peerSession(_ session: PeerSession, connectionQualityDegraded: Bool)
}

/// Wraps MultipeerConnectivity: advertising, browsing, and message transport.
/// FR-006: nearby direct connection, no accounts, no room codes — hosts
/// advertise, joiners see them automatically.
///
/// Requires Info.plist keys NSLocalNetworkUsageDescription + NSBonjourServices
/// (`_catmouse._tcp`/`_udp`); without them discovery fails silently (T004).
public final class PeerSession: NSObject {

    public static let serviceType = "catmouse"

    public enum Role { case host, client }

    public weak var delegate: PeerSessionDelegate?
    public let myPeerID: MCPeerID
    public private(set) var role: Role?

    private lazy var session: MCSession = {
        let session = MCSession(peer: myPeerID, securityIdentity: nil,
                                encryptionPreference: .required)
        session.delegate = self
        return session
    }()
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?

    public init(displayName: String = UIDeviceNameProvider.current()) {
        self.myPeerID = MCPeerID(displayName: displayName)
        super.init()
    }

    // MARK: - Lobby (FR-006a)

    /// Host: make this match appear in nearby players' lists automatically.
    public func startHosting() {
        role = .host
        let advertiser = MCNearbyServiceAdvertiser(
            peer: myPeerID, discoveryInfo: nil, serviceType: Self.serviceType)
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser
    }

    /// Client: discover nearby matches (no room code, FR-006a).
    public func startBrowsing() {
        role = .client
        let browser = MCNearbyServiceBrowser(peer: myPeerID, serviceType: Self.serviceType)
        browser.delegate = self
        browser.startBrowsingForPeers()
        self.browser = browser
    }

    public func join(host peerID: MCPeerID) {
        browser?.invitePeer(peerID, to: session, withContext: nil, timeout: 15)
    }

    public func stopDiscovery() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
    }

    public func disconnect() {
        stopDiscovery()
        session.disconnect()
        role = nil
    }

    // MARK: - Transport

    /// Reliability per message type is the contract's table:
    /// input/snapshot → unreliable, events/lobby → reliable.
    public func send(_ message: Message) {
        guard !session.connectedPeers.isEmpty else { return }
        let mode: MCSessionSendDataMode
        switch message {
        case .input, .snapshot: mode = .unreliable
        case .event, .lobby, .resyncRequest: mode = .reliable
        }
        do {
            let data = try MessageCodec.encode(message)
            try session.send(data, toPeers: session.connectedPeers, with: mode)
        } catch {
            // Unreliable-channel losses are expected; reliable failures mean
            // the session is going down and stateDidChange will fire.
        }
    }
}

// MARK: - MCSessionDelegate

extension PeerSession: MCSessionDelegate {
    public func session(_ session: MCSession, peer peerID: MCPeerID,
                        didChange state: MCSessionState) {
        DispatchQueue.main.async {
            switch state {
            case .connected:
                self.delegate?.peerSession(self, peerConnected: peerID)
            case .notConnected:
                self.delegate?.peerSession(self, peerDisconnected: peerID)
            case .connecting:
                break
            @unknown default:
                break
            }
        }
    }

    public func session(_ session: MCSession, didReceive data: Data,
                        fromPeer peerID: MCPeerID) {
        guard let message = try? MessageCodec.decode(data) else { return }
        DispatchQueue.main.async {
            self.delegate?.peerSession(self, received: message, from: peerID)
        }
    }

    // Streams and resources are unused in this protocol.
    public func session(_ session: MCSession, didReceive stream: InputStream,
                        withName streamName: String, fromPeer peerID: MCPeerID) {}
    public func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String,
                        fromPeer peerID: MCPeerID, with progress: Progress) {}
    public func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String,
                        fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

// MARK: - Advertiser / Browser delegates

extension PeerSession: MCNearbyServiceAdvertiserDelegate {
    public func advertiser(_ advertiser: MCNearbyServiceAdvertiser,
                           didReceiveInvitationFromPeer peerID: MCPeerID,
                           withContext context: Data?,
                           invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        // 1v1: accept the first joiner, refuse once someone is connected.
        let accept = session.connectedPeers.isEmpty
        invitationHandler(accept, accept ? session : nil)
    }
}

extension PeerSession: MCNearbyServiceBrowserDelegate {
    public func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID,
                        withDiscoveryInfo info: [String: String]?) {
        DispatchQueue.main.async {
            self.delegate?.peerSession(self, foundNearbyMatch: peerID)
        }
    }

    public func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            self.delegate?.peerSession(self, lostNearbyMatch: peerID)
        }
    }
}

/// Small indirection so PeerSession itself stays importable without UIKit
/// in unit tests on other platforms.
public enum UIDeviceNameProvider {
    public static var override: String?

    public static func current() -> String {
        if let override { return override }
        #if canImport(UIKit)
        return UIDevice.current.name
        #else
        return "Player"
        #endif
    }
}
