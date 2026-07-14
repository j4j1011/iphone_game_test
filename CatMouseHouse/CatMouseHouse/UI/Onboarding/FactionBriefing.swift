import UIKit

/// T033a: pre-match faction card. One screen, one job — make sure the player
/// can state their own win condition before the clock starts (SC-004).
final class FactionBriefingViewController: UIViewController {

    private let faction: Faction
    private let onContinue: () -> Void

    init(faction: Faction, onContinue: @escaping () -> Void) {
        self.faction = faction
        self.onContinue = onContinue
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = faction == .cat ? .systemIndigo : .systemBrown

        let emoji = UILabel()
        emoji.text = faction == .cat ? "🐱" : "🐭"
        emoji.font = .systemFont(ofSize: 80)
        emoji.textAlignment = .center

        let title = UILabel()
        title.font = .boldSystemFont(ofSize: 30)
        title.textColor = .white
        title.textAlignment = .center

        let body = UILabel()
        body.font = .systemFont(ofSize: 17)
        body.textColor = .white
        body.numberOfLines = 0
        body.textAlignment = .center

        switch faction {
        case .cat:
            title.text = "你是貓"
            body.text = """
            主人出門了。在他回家之前，把家整理乾淨！

            🏆 勝利條件：時間到時，整潔度達標。
            🐭 老鼠會搗亂——把倒下的東西扶正。
            🏃 你跑得比老鼠快，追上碰到就能抓住牠。
            """
        case .mouse:
            title.text = "你是老鼠"
            body.text = """
            主人出門了。趁貓忙不過來，把家弄得一團亂！

            🏆 勝利條件：時間到時，房子仍是亂的。
            🧀 吃起司會變快，還能換「衝刺」甩開貓。
            ⚠️ 貓比你快——靠鑽洞、躲家具、聲東擊西。
            """
        }

        let button = UIButton(type: .system)
        button.setTitle("開始！", for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .boldSystemFont(ofSize: 24)
        button.addTarget(self, action: #selector(startTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [emoji, title, body, button])
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 40),
            stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -40),
        ])
    }

    @objc private func startTapped() {
        dismiss(animated: false, completion: onContinue)
    }
}
