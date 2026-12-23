@testable import LoomDesktop
import Foundation
extension Screen { func glide(_ p: CGPoint, dx: Double, dy: Double) -> Bool { _ = scroll(p, dx: dx, dy: dy, precise: true); return true } }
