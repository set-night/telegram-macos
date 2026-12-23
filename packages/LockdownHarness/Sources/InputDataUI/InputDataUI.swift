import AppKit
import LoomAppKit
import LoomCore
import LoomUI
import TelegramTheme
public struct InputDataUIHooks { public static var shared = InputDataUIHooks(); public func loomEnvironment(_ theme: ThemeStand) -> LoomUIEnvironment? { nil } }
public final class LoomUIEnvironment {}
public protocol LoomScreenLibrary: AnyObject { func bind(_ screen: inout LoomScreenConfiguration); func attach(_ screen: LoomScreenController); func finish(_ result: Value); func close() }
public struct LoomScreenConfiguration { public var state: [String: Value] = [:], media: LoomNativeControlFactory?, layers: LoomHostedLayerFactory?; public init() {} }
public enum ModalAnimationCloseBehaviour { case common, noneDelayed(duration: Double) }
public final class Modal { public let containerView = NSView() }
public final class LoomScreenModal { public var modal: Modal?, onAppear: ((Bool) -> Void)?; public func closeDirectly(animationType: ModalAnimationCloseBehaviour) {} }
public final class LoomScreenController { public weak var loomView: LoomView?, hostModal: LoomScreenModal? }
public enum LoomScreens {
    public enum Style { case alert }
    public static func modal(_ id: String, environment: LoomUIEnvironment, state: [String: Value], native: [String: Any]) -> LoomScreenModal? { nil }
    public static func present(_ modal: LoomScreenModal, for window: Window, style: Style) {}
}
