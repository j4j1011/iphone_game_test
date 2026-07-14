import UIKit

/// In-match HUD (T032, T033b): countdown, tidiness, cheese reserve, and a
/// standing one-line goal so players always know what to do (SC-004).
///
/// FR-015h + FR-034a: the cat sees the mouse's reserve NUMBER (worth chasing
/// or not?) but nothing here may reveal the opponent's live POSITION — no
/// minimap blips, no floor indicator. InfoLeakTests guards this.
final class MatchHUD: UIView {

    private let timerLabel = MatchHUD.makeLabel(size: 28, weight: .bold)
    private let tidinessBar = UIProgressView(progressViewStyle: .bar)
    private let tidinessLabel = MatchHUD.makeLabel(size: 13, weight: .medium)
    private let reserveLabel = MatchHUD.makeLabel(size: 15, weight: .semibold)
    private let goalLabel = MatchHUD.makeLabel(size: 13, weight: .regular)
    private let connectionWarning = MatchHUD.makeLabel(size: 13, weight: .semibold)

    private let faction: Faction
    private let config: BalanceConfig

    init(faction: Faction, config: BalanceConfig) {
        self.faction = faction
        self.config = config
        super.init(frame: .zero)
        isUserInteractionEnabled = false

        tidinessBar.progressTintColor = .systemGreen
        tidinessBar.trackTintColor = UIColor.white.withAlphaComponent(0.3)

        connectionWarning.text = "⚠️ 連線不穩"
        connectionWarning.textColor = .systemOrange
        connectionWarning.isHidden = true

        // T033b: standing goal summary per faction (SC-004).
        goalLabel.text = faction == .cat
            ? "目標：主人回家前把家整理乾淨"
            : "目標：把家弄亂，別讓貓整理好"
        goalLabel.textColor = UIColor.white.withAlphaComponent(0.85)

        for view in [timerLabel, tidinessBar, tidinessLabel,
                     reserveLabel, goalLabel, connectionWarning] as [UIView] {
            addSubview(view)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset = safeAreaInsets
        timerLabel.frame = CGRect(x: 0, y: inset.top + 6, width: bounds.width, height: 32)
        tidinessBar.frame = CGRect(x: bounds.width / 2 - 90, y: inset.top + 42, width: 180, height: 6)
        tidinessLabel.frame = CGRect(x: 0, y: inset.top + 50, width: bounds.width, height: 18)
        reserveLabel.frame = CGRect(x: inset.left + 16, y: inset.top + 6, width: 220, height: 24)
        goalLabel.frame = CGRect(x: 0, y: inset.top + 70, width: bounds.width, height: 18)
        connectionWarning.frame = CGRect(x: 0, y: inset.top + 92, width: bounds.width, height: 18)
    }

    /// Feed from the latest snapshot. Deliberately takes VALUES, not the
    /// snapshot itself — the HUD can't leak a position it never receives.
    func update(remainingTime: TimeInterval, tidiness: Double,
                cheeseReserve: Double, mouseOutside: Bool) {
        let minutes = Int(remainingTime) / 60
        let seconds = Int(remainingTime) % 60
        timerLabel.text = String(format: "%d:%02d", minutes, seconds)
        timerLabel.textColor = remainingTime < 30 ? .systemRed : .white

        tidinessBar.setProgress(Float(tidiness), animated: true)
        let threshold = Int(config.tidinessThreshold * 100)
        tidinessLabel.text = "整潔度 \(Int(tidiness * 100))%（過關 \(threshold)%）"
        tidinessBar.progressTintColor = tidiness >= config.tidinessThreshold
            ? .systemGreen : .systemOrange

        // FR-015h: reserve is visible to both sides, as a number only.
        let sprints = Int(cheeseReserve / config.sprintCost)
        switch faction {
        case .mouse:
            reserveLabel.text = "🧀 \(Int(cheeseReserve))｜衝刺×\(sprints)"
        case .cat:
            // FR-029e is the one sanctioned exception: "outside" is a fact
            // about the match phase, not a live position.
            let mouseInfo = mouseOutside ? "🐭 在屋外" : "🐭 存量 \(Int(cheeseReserve))"
            reserveLabel.text = mouseInfo
        }
    }

    /// FR-005: never degrade silently.
    func setConnectionWarning(visible: Bool) {
        connectionWarning.isHidden = !visible
    }

    private static func makeLabel(size: CGFloat, weight: UIFont.Weight) -> UILabel {
        let label = UILabel()
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = .white
        label.textAlignment = .center
        label.layer.shadowColor = UIColor.black.cgColor
        label.layer.shadowOpacity = 0.6
        label.layer.shadowRadius = 2
        label.layer.shadowOffset = .zero
        return label
    }
}
