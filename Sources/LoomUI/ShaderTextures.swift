import LoomCore
import LoomGeometry

final class LoomShaderTextures {
    private typealias Slot = LoomShaderTextureSlot<LoomShaderTexture, LoomGlyphAtlasLayout>

    let specs: [LoomShaderTextureSpec]
    private let slots: [Slot]
    weak var renderer: Renderer?
    weak var state: LoomShaderTextureConsumer?
    private static let worker = DispatchQueue(label: "loom.shader.textures", qos: .userInitiated)
    private static let atlases = LoomGlyphAtlases<LoomGlyphAtlasLayout>()
    private static let shared = LoomSharedTextures<LoomShaderTexture>()
    static var atlasResolutions: Int { atlases.resolutions }
    private var scheduled = false
    private var cancelFrames: (() -> Void)?

    let capturesElements: Bool
    private(set) static var elementCaptures = 0
    private(set) static var composedCaptures = 0

    init(_ specs: [LoomShaderTextureSpec], renderer: Renderer, state: LoomShaderTextureConsumer) {
        self.specs = specs
        slots = specs.map(Slot.init)
        capturesElements = specs.contains(where: \.isElement)
        if capturesElements { LoomShaderTextures.elementCaptures += 1 }
        self.renderer = renderer
        self.state = state
    }

    deinit {
        cancelFrames?()
        if capturesElements { LoomShaderTextures.elementCaptures -= 1 }
    }

    var bindings: [LoomShaderTexture?] { slots.map(\.texture) }

    func refresh() {
        guard !scheduled else { return }
        #if DEBUG || LOOM_TEST_CLOCK
        if state?.usesManualClock == true { prepare(); return }
        #endif
        if slots.contains(where: \.awaitsFirstAtlas) { prepare(); return }
        scheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.scheduled = false
            self.prepare()
        }
    }

    private func prepare() {
        guard let state, state.inputs === self, let renderer, renderer.trust == .app, let view = renderer.hostView as? LoomView,
              let device = LoomShaders.shared.device else { return }
        var moving = false
        for slot in slots {
            var signature = Hasher()
            let width: Int, height: Int
            var image: LoomPixelImage?
            var element: LoomShaderElementLayer?
            var layout: LoomGlyphAtlasLayout?
            switch slot.spec.source {
            case let .glyphs(spec):
                lazy var font = renderer.theme.font(spec.font)
                guard let atlas = Self.atlases.resolve(slot.atlas, theme: renderer.themeGeneration, scale: renderer.scale,
                                                       key: { LoomGlyphAtlasLayout.key(spec, font: font, scale: renderer.scale) },
                                                       make: { LoomGlyphAtlasLayout(spec, font: font, scale: renderer.scale) }) else { clear(slot); continue }
                slot.atlas = atlas
                layout = atlas.layout
                width = atlas.layout.pixelWidth
                height = atlas.layout.pixelHeight
                signature.combine(atlas.key)
            case let .noise(seed, w, h):
                width = w
                height = h
                signature.combine(seed)
            case let .values(numbers, w, h):
                width = w
                height = h
                signature.combine(numbers)
            case let .asset(name):
                guard let asset = renderer.theme.images?(name) else { clear(slot); continue }
                width = asset.width
                height = asset.height
                signature.combine(ObjectIdentifier(asset))
                image = asset
            case let .element(id):
                guard let source = view.element(id: id), var shown = LoomShaderElementLayer(source),
                      LoomShaderElementPolicy.admits(source, consumer: state.consumerElement),
                      let pixels = LoomShaderElementPolicy.pixels(shown.size, scale: renderer.scale) else { clear(slot); continue }
                width = pixels.width
                height = pixels.height
                if shown.sign(&signature, frame: view.frameClock?.frameTarget) { moving = true }
                element = shown
            }
            signature.combine(width)
            signature.combine(height)
            let key = signature.finalize()
            guard LoomShaderTextureSpec.valid(width, height) else { clear(slot); continue }
            guard slot.needsTexture(for: key) else { continue }
            let sharing = slot.spec.isShared ? slot.spec.sharedKey(key) : nil
            if let sharing, let shared = Self.shared.texture(for: sharing, keeps: slot.spec.mipmapped) {
                slot.adopt(shared, for: key)
                state.inputsChanged()
                continue
            }
            guard let reservation = LoomTextureReservation(width: width, height: height, mipmapped: slot.spec.mipmapped) else { clear(slot); continue }
            var copy: LoomLayerCopy?
            if let element {
                if element.needsCopy(mipmapped: slot.spec.mipmapped) {
                    guard let made = element.copy() else { clear(slot); continue }
                    copy = made
                    Self.composedCaptures += 1
                } else {
                    guard let capture = element.image(width: width, height: height, scale: renderer.scale) else { clear(slot); continue }
                    image = capture
                }
            }
            let revision = slot.begin()
            let frozen = image
            let spec = slot.spec
            let glyphLayout = layout
            let scale = renderer.scale
            let build: () -> LoomShaderTexture? = {
                guard let copy else { return LoomShaderTexture.make(spec, image: frozen, layout: glyphLayout, width: width, height: height, device: device, reservation: reservation) }
                defer { LoomElementCapture.releaseRenderer(on: Self.worker) }
                return LoomShaderTexture.make(spec, copy: copy, width: width, height: height, scale: scale, device: device, reservation: reservation)
            }
            let finish: (LoomShaderTexture?) -> Void = { [weak self, weak slot] result in
                guard let self, let slot, self.state?.inputs === self else { return }
                guard slot.finish(result, for: key, revision: revision) else { self.refresh(); return }
                if let sharing, let result { Self.shared.share(result, key: sharing, keeps: result.hasMipmaps) }
                self.state?.inputsChanged()
                if slot.isOutdated(by: key) { self.refresh() }
            }
            #if DEBUG || LOOM_TEST_CLOCK
            if state.usesManualClock { finish(copy == nil ? build() : Self.onWorker(build)); continue }
            #endif
            if slot.buildsAtOnce { finish(build()); continue }
            Self.worker.async {
                let result = autoreleasepool(invoking: build)
                DispatchQueue.main.async { finish(result) }
            }
        }
        if moving, cancelFrames == nil {
            cancelFrames = view.loomFrames(maxFps: 60) { [weak self] _ in self?.refresh() }
        } else if !moving, let cancelFrames {
            self.cancelFrames = nil
            cancelFrames()
        }
    }

    private func clear(_ slot: Slot) {
        if slot.clear() { state?.inputsChanged() }
    }

    #if DEBUG || LOOM_TEST_CLOCK
    private static func onWorker(_ build: @escaping () -> LoomShaderTexture?) -> LoomShaderTexture? {
        var result: LoomShaderTexture?
        let done = DispatchSemaphore(value: 0)
        worker.async {
            result = autoreleasepool(invoking: build)
            done.signal()
        }
        done.wait()
        return result
    }
    #endif
}

protocol LoomShaderTextureConsumer: AnyObject {
    var inputs: LoomShaderTextures? { get }
    var consumerElement: Element? { get }
    var usesManualClock: Bool { get }
    func inputsChanged()
}

extension LoomShaderState: LoomShaderTextureConsumer {
    var consumerElement: Element? { owner?.owner }

    var usesManualClock: Bool {
        #if DEBUG || LOOM_TEST_CLOCK
        return manualClock != nil
        #else
        return false
        #endif
    }
}

package final class LoomMaterialTextures: LoomShaderTextureConsumer {
    private(set) var inputs: LoomShaderTextures?
    private weak var element: Element?
    private weak var view: LoomView?
    private let changed: () -> Void
    package let value: Value

    package init?(_ value: Value, view: LoomView, element: Element?, changed: @escaping () -> Void) {
        guard view.renderer.trust == .app, let specs = LoomShaderTextureSpec.list(value) else { return nil }
        self.value = value
        self.view = view
        self.element = element
        self.changed = changed
        inputs = LoomShaderTextures(specs, renderer: view.renderer, state: self)
    }

    var consumerElement: Element? { element }

    var usesManualClock: Bool {
        #if DEBUG || LOOM_TEST_CLOCK
        return view?.frameClock?.manual == true
        #else
        return false
        #endif
    }

    func inputsChanged() { changed() }

    package func refresh() { inputs?.refresh() }
}
