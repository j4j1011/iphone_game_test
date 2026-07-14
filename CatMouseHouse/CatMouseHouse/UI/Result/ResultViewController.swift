import UIKit

/// End-of-match screen (T033, FR-012). Both devices render the same
/// MatchResult they received on the reliable channel — identical verdicts
/// by construction.
final class ResultViewController: UIViewController {

    private let result: MatchResult
    private let localFaction: Faction
    private let onDismiss: () -> Void

    init(result: MatchResult, localFaction: Faction, onDismiss: @escaping () -> Void) {
        self.result = result
        self.localFaction = localFaction
        self.onDismiss = onDismiss
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let didWin = result.winner == localFaction
        view.backgroundColor = didWin ? .systemGreen : .systemGray

        let verdict = UILabel()
        verdict.font = .boldSystemFont(ofSize: 40)
        verdict.textColor = .white
        verdict.textAlignment = .center
        if result.endedByDisconnect {
            verdict.text = "對局中斷"
        } else {
            verdict.text = didWin ? "🎉 你贏了！" : "😿 你輸了"
        }

        let winnerLine = UILabel()
        winnerLine.font = .systemFont(ofSize: 18)
        winnerLine.textColor = .white
        winnerLine.textAlignment = .center
        winnerLine.text = result.endedByDisconnect
            ? "有玩家斷線，本局不列入正常勝負"
            : "\(result.winner.displayName)方獲勝"

        let stats = UILabel()
        stats.font = .monospacedDigitSystemFont(ofSize: 16, weight: .regular)
        stats.textColor = .white
        stats.numberOfLines = 0
        stats.textAlignment = .center
        stats.text = """
        最終整潔度　\(Int(result.finalTidiness * 100))%
        家務完成　　\(result.choresCompleted)/\(result.choresTotal)
        吃掉起司　　\(result.cheeseEaten) 塊
        老鼠被抓　　\(result.mouseCaughtCount) 次
        """

        let button = UIButton(type: .system)
        button.setTitle("回到大廳", for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .boldSystemFont(ofSize: 20)
        button.addTarget(self, action: #selector(dismissTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [verdict, winnerLine, stats, button])
        stack.axis = .vertical
        stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }

    @objc private func dismissTapped() {
        dismiss(animated: true, completion: onDismiss)
    }
}
