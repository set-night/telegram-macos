import AppKit
import LoomAppKit
import LoomCore
import LoomTelegram
import LoomUI
public protocol LoomUIContextProviding: AnyObject { var loomImages: LoomImageSource? { get } }
public struct LoomScreenConfiguration { public var media: LoomNativeControlFactory?, layers: LoomHostedLayerFactory?, images: LoomImageSource?; public init() {} }
public protocol LoomScreenLibrary: AnyObject { func bind(_ screen: inout LoomScreenConfiguration); func attach(_ screen: LoomScreenController) }
open class LoomScreenController: LoomScreenHost {
    public private(set) var loomView: LoomView?
    public var onPublish: ((Value) -> Void)?, onStateUpdate: (() -> Void)?, onScroll: ((CGFloat, CGFloat) -> Void)?, titleText: String?
    public var media: LoomNativeControlFactory?
    private let document: Document, state: [String: Value], dark: Bool
    public init(document: Document, state: [String: Value] = [:], dark: Bool = false) { (self.document, self.state, self.dark) = (document, state, dark); super.init(frame: .zero) }
    open override func viewDidLoad() {
        super.viewDidLoad()
        let libraries = LoomTelegramLibraries.registry()
        libraries.implementAction("ui.publish") { [weak self] arguments, _ in arguments.first.map { self?.onPublish?($0) } }
        var context = LoomUIContext(theme: dark ? .dark : .light, localize: { $0 })
        context.libraries = libraries
        let view = LoomView(document: document, context: context, initialState: state, frame: self.view.bounds, media: media, trust: .app, startsSources: false, rendersInitially: false)
        loomView = view
        view.onUpdate = { [weak self] _ in self?.onStateUpdate?() }
        view.autoresizingMask = [.width, .height]
        self.view.addSubview(view)
        readyOnce()
    }
    public func set(_ name: String, _ value: Value) { loomView?.runtime.set(name, value) }
    @discardableResult public func handle(_ name: String, _ arguments: [Value] = []) -> Bool { loomView?.handle(name, arguments) ?? false }
}
