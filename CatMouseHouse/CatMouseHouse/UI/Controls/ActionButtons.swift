import UIKit

/// Context-sensitive action buttons (T017b), bottom-right, thumb-reachable.
///
/// One big INTERACT button whose label follows what's in range (做家務/搗亂/
/// 吃起司/掙脫…), plus faction buttons: cat gets 佈陷阱+丟出去, mouse gets
/// 衝刺. The host still validates everything — these only express intent.
final class ActionButtons: UIView {

    enum Intent {
        case interact
        case sprint
        case placeTrap
        case throwOut
        case struggle
    }

    var onIntent: ((Intent) -> Void)?

    private let interactButton = ActionButtons.makeButton(size: 84)
    private let factionButton = ActionButtons.makeButton(size: 60)
    private let secondaryButton = ActionButtons.makeButton(size: 60)
    private let faction: Faction

    init(faction: Faction) {
        self.faction = faction
        super.init(frame: .zero)

        interactButton.addTarget(self, action: #selector(interactTapped), for: .touchUpInside)
        factionButton.addTarget(self, action: #selector(factionTapped), for: .touchUpInside)
        secondaryButton.addTarget(self, action: #selector(secondaryTapped), for: .touchUpInside)

        switch faction {
        case .mouse:
            factionButton.setTitle("衝刺", for: .normal)
            secondaryButton.isHidden = true
        case .cat:
            factionButton.setTitle("陷阱", for: .normal)
            secondaryButton.setTitle("丟出", for: .normal)
        }
        setInteractLabel(nil)

        for button in [interactButton, factionButton, secondaryButton] {
            addSubview(button)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        interactButton.center = CGPoint(x: bounds.width - 80, y: bounds.height - 90)
        factionButton.center = CGPoint(x: bounds.width - 170, y: bounds.height - 60)
        secondaryButton.center = CGPoint(x: bounds.width - 60, y: bounds.height - 190)
    }

    /// Only the buttons receive touches; everything else falls through to
    /// the joystick layer below.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        for button in [interactButton, factionButton, secondaryButton]
        where !button.isHidden && button.frame.contains(point) {
            return button
        }
        return nil
    }

    /// Update the big button from what the host/prediction says is nearby.
    /// `nil` disables it.
    func setInteractLabel(_ label: String?) {
        interactButton.setTitle(label ?? "—", for: .normal)
        interactButton.isEnabled = label != nil
        interactButton.alpha = label != nil ? 1.0 : 0.4
    }

    /// FR-015f: mouse sprint availability, reflected on the button.
    func setSprintAvailable(_ available: Bool, count: Int) {
        guard faction == .mouse else { return }
        factionButton.setTitle(available ? "衝刺×\(count)" : "衝刺✕", for: .normal)
        factionButton.alpha = available ? 1.0 : 0.4
    }

    @objc private func interactTapped() { onIntent?(.interact) }

    @objc private func factionTapped() {
        onIntent?(faction == .mouse ? .sprint : .placeTrap)
    }

    @objc private func secondaryTapped() { onIntent?(.throwOut) }

    private static func makeButton(size: CGFloat) -> UIButton {
        let button = UIButton(type: .system)
        button.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        button.layer.cornerRadius = size / 2
        button.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .boldSystemFont(ofSize: 15)
        return button
    }
}
