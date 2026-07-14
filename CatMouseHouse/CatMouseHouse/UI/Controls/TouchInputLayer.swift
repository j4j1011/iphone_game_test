import UIKit

/// Virtual joystick + facing control (T017a, FR-032).
///
/// Left half of the screen: floating joystick — it appears where the thumb
/// lands, so both one- and two-handed grips work. Moving the stick also
/// steers facing (facing matters: it drives the camera and, later, line-of-
/// sight gameplay). Landscape, thumb-reachable, no keyboard equivalents.
final class TouchInputLayer: UIView {

    /// Normalized move direction (length ≤ 1) in screen space:
    /// x → strafe/right, y → forward.
    private(set) var moveDirection: Vector2 = .zero
    /// Yaw the character should face, radians.
    private(set) var facing: Double = 0

    private let basePad = UIView()
    private let stickKnob = UIView()
    private var joystickTouch: UITouch?
    private var joystickOrigin: CGPoint = .zero
    private let joystickRadius: CGFloat = 55

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear

        for (view, size, alpha) in [(basePad, joystickRadius * 2, 0.25),
                                    (stickKnob, joystickRadius * 0.9, 0.5)] {
            view.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            view.layer.cornerRadius = size / 2
            view.backgroundColor = UIColor.white.withAlphaComponent(alpha)
            view.isHidden = true
            view.isUserInteractionEnabled = false
            addSubview(view)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: - Touch handling

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches where joystickTouch == nil {
            let point = touch.location(in: self)
            // Left 55% of the screen owns movement; the right side belongs
            // to ActionButtons layered above this view.
            guard point.x < bounds.width * 0.55 else { continue }
            joystickTouch = touch
            joystickOrigin = point
            basePad.center = point
            stickKnob.center = point
            basePad.isHidden = false
            stickKnob.isHidden = false
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = joystickTouch, touches.contains(touch) else { return }
        let point = touch.location(in: self)
        var dx = point.x - joystickOrigin.x
        var dy = point.y - joystickOrigin.y
        let distance = sqrt(dx * dx + dy * dy)
        if distance > joystickRadius {
            dx = dx / distance * joystickRadius
            dy = dy / distance * joystickRadius
        }
        stickKnob.center = CGPoint(x: joystickOrigin.x + dx, y: joystickOrigin.y + dy)

        // Screen up = forward (negative screen y → positive forward).
        moveDirection = Vector2(x: Double(dx / joystickRadius),
                                y: Double(-dy / joystickRadius))
        if moveDirection.length > 0.15 {
            // Character faces where it walks.
            facing = atan2(moveDirection.x, moveDirection.y)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        endJoystick(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        endJoystick(touches)
    }

    private func endJoystick(_ touches: Set<UITouch>) {
        guard let touch = joystickTouch, touches.contains(touch) else { return }
        joystickTouch = nil
        moveDirection = .zero
        basePad.isHidden = true
        stickKnob.isHidden = true
    }
}
