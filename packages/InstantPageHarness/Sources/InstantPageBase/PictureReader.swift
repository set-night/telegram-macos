import AppKit
import InAppSettings
import InputDataUI
import LoomAppKit
import LoomCore
import LoomUI
import Postbox
import SwiftSignalKit
import TelegramContext
import TelegramCore
import WebKit

private final class PictureContext: AccountContextProtocol { let account = Account(), engine = TelegramEngine() }

public enum PictureReader {
    private static let size = CGSize(width: 360, height: 700)

    private static func value(_ any: Any) -> Value {
        if any is NSNull { return .null }
        if let number = any as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return .bool(number.boolValue) }
            return CFNumberIsFloatType(number as CFNumber) ? .double(number.doubleValue) : .int(number.intValue)
        }
        if let text = any as? String { return .string(text) }
        if let list = any as? [Any] { return .list(list.map(value)) }
        return .record(LoomRecord((any as? [String: Any] ?? [:]).mapValues(value)))
    }

    private static func document(_ id: String) throws -> Document {
        guard let url = Bundle.module.url(forResource: id, withExtension: "loomb", subdirectory: "Loom") else { throw CocoaError(.fileNoSuchFile) }
        return try Document(data: Data(contentsOf: url), limits: .bundled)
    }

    private static func settle(_ seconds: TimeInterval, _ screens: [LoomScreenController], until done: () -> Bool = { false }) {
        let end = Date().addingTimeInterval(seconds)
        while !done(), Date() < end {
            for screen in screens { screen.loomView?.updateNow() }
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
    }

    private static func webView(in view: NSView) -> WKWebView? {
        (view as? WKWebView) ?? view.subviews.lazy.compactMap { webView(in: $0) }.first
    }

    private static func page(_ context: PictureContext, _ number: Int64, _ doc: [String: Any], dark: Bool) throws -> InstantPageStack.Page {
        let id = MediaId(namespace: 0, id: number)
        let content = InstantPage(blocks: [], media: [:], isComplete: true, rtl: false, url: "", views: nil)
        let webPage = TelegramMediaWebpage(webpageId: id, content: .Loaded(.init(url: "https://example.com/\(number)", title: "Page \(number)", websiteName: "Example", instantPage: content)))
        let article = InstantPageArticle(context: context, url: "https://example.com/\(number)", webPage: webPage)
        article.session.binding = ("k\(number)", {}, .single(.defaultSettings), { _ in .single(nil) }, { _ in .complete() })
        _ = article.subscribe("articles.document", widths: .null) { _ in }
        let state: [String: Value] = ["doc": value(doc), "visible": true, "width": .int(Int(size.width)), "height": .int(Int(size.height))]
        let controller = LoomScreenController(document: try document("instantPage.article"), state: state, dark: dark)
        controller.media = article.session.mediaFactory
        article.attach(controller)
        return InstantPageStack.Page(webPageId: id, values: article.values, controller: controller, article: article)
    }

    private static func picture(_ page: InstantPageStack.Page, background: CGColor) throws -> CGImage {
        guard let view = page.controller.loomView else { throw CocoaError(.featureUnsupported) }
        view.updateNow()
        guard let article = view.renderedImage(of: view.bounds, scale: 2),
              let context = CGContext(data: nil, width: article.width, height: article.height, bitsPerComponent: 8, bytesPerRow: article.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw CocoaError(.featureUnsupported) }
        let whole = CGRect(x: 0, y: 0, width: article.width, height: article.height)
        context.setFillColor(background)
        context.fill(whole)
        context.draw(article, in: whole)
        if let web = webView(in: view) {
            var shot: CGImage?, done = false
            web.takeSnapshot(with: nil) { image, _ in
                shot = image?.cgImage(forProposedRect: nil, context: nil, hints: nil)
                done = true
            }
            settle(15, [], until: { done })
            guard let shot else { throw CocoaError(.featureUnsupported, userInfo: [NSLocalizedDescriptionKey: "The web block gave no snapshot"]) }
            let frame = web.convert(web.bounds, to: view), top = view.isFlipped ? view.bounds.height - frame.maxY : frame.minY
            context.draw(shot, in: CGRect(x: frame.minX * 2, y: top * 2, width: frame.width * 2, height: frame.height * 2))
            print("PICTURE web block \(frame)")
        }
        guard let image = context.makeImage() else { throw CocoaError(.featureUnsupported) }
        return image
    }

    public static func pictures(mock: Data, dark: Bool) throws -> [(name: String, image: CGImage)] {
        _ = NSApplication.shared
        guard let scenarios = (try JSONSerialization.jsonObject(with: mock) as? [String: Any])?["scenarios"] as? [String: [String: Any]] else { throw CocoaError(.coderInvalidValue) }
        func doc(_ name: String) -> [String: Any] { (scenarios[name]?["state"] as? [String: Any])?["doc"] as? [String: Any] ?? [:] }
        let first = doc(dark ? "night" : "text"), media = doc("media")
        let ink = dark ? "#b0b0b0" : "#000000", paper = dark ? "#131313" : "#f3f4f5"
        InstantPageSource.embeds = ["e0": InstantPageHostedEmbed(url: nil, html: """
            <body style="margin:0;background:\(paper);color:\(ink);font:17px -apple-system"><div style="padding:14px">Embedded page</div>
            <script>TelegramWebviewProxy.postEvent('resize_frame', '{"height": 96}')</script></body>
            """, enableScrolling: false)]
        let block: [String: Any] = ["id": "block_web", "kind": "media", "block": "media", "upper": "", "after": "paragraph", "index": 0, "size": NSNull(), "count": 49, "path": [Any](), "caption": [["text": "A web block"]],
                                    "credit": [Any](), "cover": false, "embed": ["key": "e0", "stretch": false] as [String: Any], "tile": ["key": "e0", "kind": "web"]]
        var second = first
        second["blocks"] = ([block] as [Any]) + (media["blocks"] as? [Any] ?? [])
        second["lists"] = media["lists"]
        let context = PictureContext(), root = try page(context, 1, first, dark: dark)
        let stack = InstantPageStack(root: root)
        let reader = LoomScreenController(document: try document("instantPage.instantView"), state: ["windowed": false, "width": .int(Int(size.width)), "height": .int(Int(size.height))], dark: dark)
        reader.media = stack.media
        reader.loadViewIfNeeded(NSRect(origin: .zero, size: size))
        stack.pageSizeProvider = { size }
        stack.attach(reader)
        let window = NSWindow(contentRect: NSRect(x: 40, y: 40, width: size.width, height: size.height), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close(); stack.stop() }
        window.contentView?.addSubview(reader.view)
        window.orderFrontRegardless()
        stack.viewWillAppear(false)
        stack.viewDidAppear()
        settle(0.3, [reader, root.controller])
        let background = CGColor(gray: dark ? 0 : 1, alpha: 1)
        var result: [(name: String, image: CGImage)] = []
        result.append(("1-first", try picture(root, background: background)))
        let next = try page(context, 2, second, dark: dark)
        stack.push(next)
        settle(8, [reader, next.controller], until: { next.controller.loomView?.runtime.value(of: "embedHeights") == .record(["e0": 96.0]) && stack.current === next })
        settle(0.8, [reader, next.controller])
        print("PICTURE stack \(stack.stack.map(\.webPageId.id)) heights \(String(describing: next.controller.loomView?.runtime.value(of: "embedHeights")))")
        guard stack.current === next, next.controller.view.isDescendant(of: reader.view) else { throw CocoaError(.featureUnsupported, userInfo: [NSLocalizedDescriptionKey: "The second page is not shown"]) }
        result.append(("2-second-with-web-block", try picture(next, background: background)))
        stack.back()
        settle(1, [reader, root.controller])
        guard stack.current === root, root.controller.view.isDescendant(of: reader.view) else { throw CocoaError(.featureUnsupported, userInfo: [NSLocalizedDescriptionKey: "Back did not return to the first page"]) }
        result.append(("3-back", try picture(root, background: background)))
        return result
    }
}
