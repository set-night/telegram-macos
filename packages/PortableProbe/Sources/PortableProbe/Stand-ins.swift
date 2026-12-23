import AppKit
import PlatformServices

public struct ColorPalette { public var background = PlatformColor(red: 1, green: 1, blue: 1) }
public struct ProbePresentation { public var colors = ColorPalette() }
public let presentation = ProbePresentation()
public final class PlatformWindow {}
public final class ContextMenuItem {}
public enum NoError {}
public struct Signal<T, E> { static func single(_ value: T) -> Signal<T, E> { Signal<T, E>() } }
public struct HostedRowResizeAnchor {}
open class HostedRowView {}
open class LoomView {}
public enum TableScrollState { case none(liveUpdate: Bool) }
extension String { static func spokenLabel(_ value: String) -> String { value } }

struct MessageId { let id: Int32 }
struct Message { let id: MessageId; let stableVersion: UInt32 }
protocol ChatHistoryMessageRow: HostedRowItem { var messages: [Message] { get } }
final class ChatCompactAttachmentItem: HostedRowItem {
    enum Kind { case voice, file }
    let kind = Kind.voice
}

public enum KeyHandlerResult { case rejected, invoked, invokeNext }
public enum HandlerPriority: Int, Comparable {
    case low, gesture, high, modal, supreme
    public static func < (lhs: HandlerPriority, rhs: HandlerPriority) -> Bool { lhs.rawValue < rhs.rawValue }
}
final class Weak<T: AnyObject> {
    weak var value: T?
    init(_ value: T) { self.value = value }
}

extension CGImage { var backingSize: CGSize { CGSize(width: width, height: height) } }
extension CGSize { func aspectFitted(_ size: CGSize) -> CGSize { size } }
enum EmptyPhoto { case icon((PlatformColor, PlatformColor), icon: CGImage, iconSize: CGSize, cornerRadius: CGFloat?) }
var renderedPhotos = 0
func solidImage(side: Int) -> CGImage? {
    CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
}
func renderEmptyPhoto(_ size: CGSize, type: EmptyPhoto, bubble: Bool, scale: CGFloat) -> CGImage? {
    renderedPhotos += 1
    return solidImage(side: Int(size.width * scale))
}
