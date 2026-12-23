import LoomCore
import LoomGeometry

enum LoomCaptureShield: Equatable {
    case off
    case attached
    case spare
    case pending
    case request(hidesUntilReady: Bool)

    init(protected: Bool, attached: @autoclosure () -> Bool, pending: @autoclosure () -> Bool, spare: @autoclosure () -> Bool,
         available: @autoclosure () -> Bool, onScreen: @autoclosure () -> Bool) {
        if !protected {
            self = .off
        } else if attached() {
            self = .attached
        } else if pending() {
            self = .pending
        } else if spare() {
            self = .spare
        } else if available() {
            self = .request(hidesUntilReady: !onScreen())
        } else {
            self = .off
        }
    }

    static func area(_ bounds: CGRect, moving shown: CGRect?) -> (frame: CGRect, content: CGRect) {
        let frame = shown.map(bounds.union) ?? bounds
        return (frame, content(bounds, in: frame))
    }

    static func content(_ bounds: CGRect, in frame: CGRect) -> CGRect {
        CGRect(x: bounds.minX - frame.minX, y: bounds.minY - frame.minY, width: bounds.width, height: bounds.height)
    }
}

final class LoomCaptureRequest {
    weak var element: Element?

    init(element: Element) { self.element = element }

    func receiver(current: LoomCaptureRequest?) -> Element? { current === self ? element : nil }
}
