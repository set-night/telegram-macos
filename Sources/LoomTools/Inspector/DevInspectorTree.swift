#if DEBUG
@_spi(LoomTools) import LoomUI
import LoomCore

public enum DevInspectorTree {
    private static let hosts = DevInspectorRows<LoomHost>(children: \.childHosts, isHidden: \.isHidden)

    public static func windowRect(_ rect: CGRect, in host: LoomHost) -> CGRect {
        guard let view = host.appKitView else { return rect }
        return DevInspectorFrame.fromTop(view.convert(rect, to: nil), height: view.window?.contentView?.bounds.height)
    }

    public static func frameArray(_ rect: CGRect) -> [Double] { DevInspectorFrame.numbers(rect) }

    public static func loom(_ view: LoomView, screen: String?, depth: Int, limit: Int, element: String? = nil, question: String? = nil, tokens: Int = 8000) -> [String: Any] {
        let named = DevInspectorElements.named(view.elements(where: { !$0.style.id.isEmpty }, limit: max(limit, 1) * 4))
        let items = view.agentTree(limit: limit, details: true, element: element, question: question, tokens: tokens)
        var out: [String: Any] = [
            "title": view.runtime.document.title,
            "frame": frameArray(windowRect(view.bounds, in: view)),
            "elements": DevInspectorElements.rows(items, depth: depth, named: named, active: view.activeElement, frame: { windowRect($0, in: view) }, isVisible: view.automationVisible),
        ]
        if let screen { out["screen"] = screen }
        return out
    }

    public static func element(_ id: String, in view: LoomView) -> CGRect? {
        guard let element = view.elements(where: { $0.style.id == id }, limit: 1).first else { return nil }
        return view.absoluteFrame(element)
    }

    public static func loomViews(in root: LoomHost) -> [LoomView] { hosts.shown(in: root) { $0 as? LoomView } }

    public static func legacy(_ root: LoomHost, depth: Int, limit: Int) -> [[String: Any]] {
        hosts.rows(from: root, depth: depth, limit: limit) { host in
            DevInspectorFacts(name: NSStringFromClass(type(of: host)), identifier: identifier(host), text: host.plainFieldText,
                              alpha: host.appKitView?.alphaValue ?? 1, frame: windowRect(host.bounds, in: host), isDocument: host is LoomView)
        }
    }

    public static func view(axid: String, in root: LoomHost) -> LoomHost? { hosts.first(in: root) { identifier($0) == axid } }

    private static func identifier(_ host: LoomHost) -> String { host.appKitView?.accessibilityIdentifier() ?? "" }
}
#endif
