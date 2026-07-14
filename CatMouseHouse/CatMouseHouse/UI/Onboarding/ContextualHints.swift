import UIKit

/// T033c: first-time contextual hints. Complex rules are taught the first
/// time the player runs into them, not front-loaded — nobody remembers a
/// wall of text (SC-004 rationale in tasks.md).
final class ContextualHints {

    enum HintKey: String, CaseIterable {
        case firstCaught = "hint.firstCaught"           // 起司掉在原地了
        case firstEmptyReserve = "hint.firstEmpty"      // 衝刺需要起司
        case firstCheese = "hint.firstCheese"           // 吃起司會加速
        case firstAlert = "hint.firstAlert"             // 貓收到情報提示
    }

    private let defaults: UserDefaults
    private weak var hostView: UIView?

    init(hostView: UIView, defaults: UserDefaults = .standard) {
        self.hostView = hostView
        self.defaults = defaults
    }

    /// Show `key`'s hint once per install; later calls are no-ops.
    func showOnce(_ key: HintKey) {
        guard !defaults.bool(forKey: key.rawValue) else { return }
        defaults.set(true, forKey: key.rawValue)
        show(text: Self.text(for: key))
    }

    private static func text(for key: HintKey) -> String {
        switch key {
        case .firstCaught:
            return "你被抓住了！身上的起司全掉在原地——跑回家後可以冒險回去撿。"
        case .firstEmptyReserve:
            return "起司不夠，不能衝刺！去找新的起司補充。"
        case .firstCheese:
            return "吃了起司，你變快了！存量也能用來「衝刺」，短暫比貓還快。"
        case .firstAlert:
            return "有地方出事了！提示會告訴你地點——趕過去看看。"
        }
    }

    private func show(text: String) {
        guard let host = hostView else { return }
        let label = PaddedLabel()
        label.text = text
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.75)
        label.layer.cornerRadius = 12
        label.clipsToBounds = true
        label.numberOfLines = 0
        label.textAlignment = .center
        label.alpha = 0

        label.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: host.centerXAnchor),
            label.bottomAnchor.constraint(equalTo: host.safeAreaLayoutGuide.bottomAnchor,
                                          constant: -100),
            label.widthAnchor.constraint(lessThanOrEqualTo: host.widthAnchor, multiplier: 0.7),
        ])

        UIView.animate(withDuration: 0.25) { label.alpha = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) {
            UIView.animate(withDuration: 0.4, animations: { label.alpha = 0 }) { _ in
                label.removeFromSuperview()
            }
        }
    }
}

private final class PaddedLabel: UILabel {
    private let padding = UIEdgeInsets(top: 10, left: 16, bottom: 10, right: 16)

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: padding))
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + padding.left + padding.right,
                      height: size.height + padding.top + padding.bottom)
    }
}
