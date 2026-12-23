import Foundation
import LoomCore
import LoomGeometry

enum LoomElementMask: Equatable {
    case none
    case paintedElsewhere
    case sweep(LoomPendingSweep)
    case shimmer
    case path(String, LoomRecord)
    case picture(LoomSlicedMask?)
    case circle
    case capsule

    init(_ mask: Value, width: CGFloat, pixels: CGSize?, hidesPicture: @autoclosure () -> Bool) {
        var name = "", fields: LoomRecord?
        switch mask {
        case .string("content"), LoomRasterSpace.group, LoomRasterSpace.thumb:
            self = .paintedElsewhere
            return
        case let .string(value): name = value
        case let .record(record):
            name = record["value"]?.text ?? ""
            fields = record
        default: break
        }
        if let sweep = LoomPendingSweep(mask, width: width) {
            self = .sweep(sweep)
        } else if LoomMovingMask.isShimmer(mask) {
            self = .shimmer
        } else if let fields, let data = fields["path"]?.asString {
            self = .path(data, fields)
        } else if let pixels {
            self = hidesPicture() ? .none : .picture(fields.flatMap { LoomSlicedMask($0, pixels: pixels) })
        } else {
            self = name == "circle" ? .circle : name == "capsule" ? .capsule : .none
        }
    }

    static func plate(in size: CGSize, circle: Bool) -> (rect: CGRect, radius: CGFloat) {
        let whole = CGRect(origin: .zero, size: size)
        let rect = circle ? whole.insetBy(dx: max(0, (size.width - size.height) / 2), dy: max(0, (size.height - size.width) / 2)) : whole
        return (rect, min(rect.width, rect.height) / 2)
    }
}

struct LoomSlicedMask: Equatable {
    let scale: CGFloat
    let center: CGRect
    let flipsOwner: Bool

    init?(_ record: LoomRecord, pixels: CGSize) {
        guard let mode = record["slice"]?.asString else { return nil }
        let scale: CGFloat
        switch record["assetScale"] {
        case let .int(value)?: scale = CGFloat(value)
        case let .double(value)?: scale = CGFloat(value)
        default: return nil
        }
        let parts = mode.split(maxSplits: 1, whereSeparator: \.isWhitespace)
        guard parts.count == 2, parts[0] == "slice" else { return nil }
        let fields = parts[1].split(whereSeparator: { $0.isWhitespace || $0 == "," })
        guard fields.count == 4 else { return nil }
        let caps = fields.compactMap { Double($0) }.map { CGFloat($0) }
        guard caps.count == 4, caps.allSatisfy({ $0 >= 0 }) else { return nil }
        let size = CGSize(width: pixels.width / scale, height: pixels.height / scale)
        guard size.width.isFinite, size.width > 0, size.height.isFinite, size.height > 0 else { return nil }
        let across = caps[1] + caps[3], down = caps[0] + caps[2]
        guard across == 0 || across + 1 <= size.width, down == 0 || down + 1 <= size.height else { return nil }
        let center = LoomImageTransform.contentsCenter(NSEdgeInsets(top: caps[0], left: caps[1], bottom: caps[2], right: caps[3]), imageSize: size)
        guard center.width > 0, center.height > 0 else { return nil }
        self.scale = scale
        self.center = center
        flipsOwner = record["flipOwner"] == .bool(true)
    }
}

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

struct LoomSpareMasks<Mask> {
    let limit: Int
    private var masks: [Mask] = []

    init(limit: Int) { self.limit = limit }

    var isEmpty: Bool { masks.isEmpty }

    mutating func take() -> Mask? { masks.popLast() }

    @discardableResult
    mutating func keep(_ mask: Mask) -> Bool {
        guard masks.count < limit else { return false }
        masks.append(mask)
        return true
    }
}
