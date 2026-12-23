import Foundation
import LoomCore

struct ToggleDrag {
    weak var element: Element?
    var motion: LoomSwitchDrag

    static func unit(_ size: CGSize) -> CGFloat { max(0, min(size.width / 44, size.height / 24)) }
}
