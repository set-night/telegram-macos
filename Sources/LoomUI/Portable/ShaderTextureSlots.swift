import LoomCore
import LoomGeometry

final class LoomShaderTextureSlot<Texture: AnyObject, Layout> {
    let spec: LoomShaderTextureSpec
    private(set) var texture: Texture?
    private(set) var preparing = false
    private var signature: Int?
    private var requested: Int?
    private var revision = 0
    var atlas: LoomGlyphAtlases<Layout>.Held?

    init(_ spec: LoomShaderTextureSpec) { self.spec = spec }

    var awaitsFirstAtlas: Bool { texture == nil && !preparing && spec.isAtlas }

    var buildsAtOnce: Bool { texture == nil && spec.isShared }

    func needsTexture(for key: Int) -> Bool {
        requested = key
        return !preparing && signature != key
    }

    func adopt(_ shared: Texture, for key: Int) {
        revision += 1
        signature = key
        texture = shared
    }

    func begin() -> Int {
        preparing = true
        revision += 1
        return revision
    }

    func finish(_ made: Texture?, for key: Int, revision: Int) -> Bool {
        preparing = false
        guard self.revision == revision else { return false }
        signature = key
        texture = made
        return true
    }

    func isOutdated(by key: Int) -> Bool { requested != key }

    func clear() -> Bool {
        revision += 1
        signature = nil
        requested = nil
        guard texture != nil else { return false }
        texture = nil
        return true
    }
}

final class LoomGlyphAtlases<Layout> {
    struct Held {
        let key: Int
        let layout: Layout
        fileprivate let theme: Int
        fileprivate let scale: CGFloat
    }

    private let limit = 32
    private var layouts: [Int: Layout] = [:]
    private(set) var resolutions = 0

    func resolve(_ held: Held?, theme: Int, scale: CGFloat, key makeKey: () -> Int, make: () -> Layout?) -> Held? {
        if let held, held.theme == theme, held.scale == scale { return held }
        let key = makeKey()
        guard let layout = held.flatMap({ $0.key == key ? $0.layout : nil }) ?? layouts[key] ?? add(make(), key: key) else { return nil }
        resolutions += 1
        return Held(key: key, layout: layout, theme: theme, scale: scale)
    }

    private func add(_ layout: Layout?, key: Int) -> Layout? {
        guard let layout else { return nil }
        if layouts.count >= limit { layouts.removeAll() }
        layouts[key] = layout
        return layout
    }
}

final class LoomSharedTextures<Texture: AnyObject> {
    private struct Entry {
        weak var texture: Texture?
    }

    private let limit = 32
    private let kept = 4
    private var entries: [Int: Entry] = [:]
    private var recent: [Texture] = []

    func texture(for key: Int, keeps: Bool) -> Texture? {
        guard let texture = entries[key]?.texture else { return nil }
        if keeps { keep(texture) }
        return texture
    }

    func share(_ texture: Texture, key: Int, keeps: Bool) {
        if entries.count >= limit { entries = entries.filter { $0.value.texture != nil } }
        entries[key] = Entry(texture: texture)
        if keeps { keep(texture) }
    }

    private func keep(_ texture: Texture) {
        recent.removeAll { $0 === texture }
        recent.append(texture)
        if recent.count > kept { recent.removeFirst(recent.count - kept) }
    }
}

enum LoomShaderElementPolicy {
    static func admits(_ element: Element, consumer: Element?) -> Bool {
        guard permits(element, consumer: consumer) else { return false }
        var ancestor: Element? = element
        while let item = ancestor, !item.style.preventsCapture && !item.style.hidden && item !== consumer { ancestor = item.parent }
        return ancestor == nil
    }

    private static func permits(_ element: Element, consumer: Element?) -> Bool {
        if element === consumer || element.style.preventsCapture { return false }
        return element.children.allSatisfy { permits($0, consumer: consumer) }
    }

    static func pixels(_ size: CGSize, scale: CGFloat) -> (width: Int, height: Int)? {
        guard let width = Int(exactly: ceil(size.width * scale)), let height = Int(exactly: ceil(size.height * scale)) else { return nil }
        return (width, height)
    }
}
