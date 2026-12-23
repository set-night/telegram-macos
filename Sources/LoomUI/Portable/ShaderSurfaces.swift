import Foundation

protocol LoomShaderSurface {
    associatedtype Space: AnyObject

    var width: Int { get }
    var height: Int { get }
    var bytes: Int { get }
    var isInUse: Bool { get }
}

final class LoomSurfacePool<Surface: LoomShaderSurface> {
    let byteLimit: Int
    let lifetime: Double
    private let now: () -> Double
    private let after: (Double, @escaping () -> Void) -> Void
    private var idle: [(surface: Surface, space: Surface.Space, since: Double)] = []
    private var bytes = 0
    private var draining = false
    private(set) var reuses = 0
    var count: Int { idle.count }

    init(byteLimit: Int = 8 << 20, lifetime: Double = 1, now: @escaping () -> Double, after: @escaping (Double, @escaping () -> Void) -> Void) {
        self.byteLimit = byteLimit
        self.lifetime = lifetime
        self.now = now
        self.after = after
    }

    func take(width: Int, height: Int, space: Surface.Space) -> Surface? {
        guard let i = idle.firstIndex(where: { $0.surface.width == width && $0.surface.height == height && $0.space === space && !$0.surface.isInUse }) else { return nil }
        let surface = idle.remove(at: i).surface
        bytes -= surface.bytes
        reuses += 1
        return surface
    }

    func put(_ surfaces: [Surface], space: Surface.Space) {
        guard !surfaces.isEmpty else { return }
        let since = now()
        for surface in surfaces where surface.bytes <= byteLimit {
            idle.append((surface, space, since))
            bytes += surface.bytes
        }
        while bytes > byteLimit, !idle.isEmpty { bytes -= idle.removeFirst().surface.bytes }
        scheduleDrain()
    }

    func removeAll() {
        idle.removeAll()
        bytes = 0
    }

    private func scheduleDrain() {
        guard !draining, !idle.isEmpty else { return }
        draining = true
        after(lifetime) { [weak self] in
            guard let self else { return }
            self.draining = false
            let cutoff = self.now() - self.lifetime
            self.idle.removeAll { $0.since <= cutoff }
            self.bytes = self.idle.reduce(0) { $0 + $1.surface.bytes }
            self.scheduleDrain()
        }
    }
}

class LoomSurfaceRing<Surface: LoomShaderSurface> {
    static var limit: Int { 3 }

    private let pool: LoomSurfacePool<Surface>
    private let make: (Int, Int, Surface.Space) -> Surface?
    private(set) final var surfaces: [Surface] = []
    private var shown: Int?
    private var width = 0
    private var height = 0
    private var space: Surface.Space?

    init(pool: LoomSurfacePool<Surface>, make: @escaping (Int, Int, Surface.Space) -> Surface?) {
        self.pool = pool
        self.make = make
    }

    static func roomy(_ pixels: Int) -> Int {
        (pixels + max(32, pixels / 4) + 15) / 16 * 16
    }

    final func next(width: Int, height: Int, space: Surface.Space, resizable: Bool = false) -> (index: Int, frame: Surface)? {
        let fits = resizable && width <= self.width && height <= self.height && self.width * self.height <= 2 * Self.roomy(width) * Self.roomy(height)
        if !fits && (width != self.width || height != self.height) || space !== self.space {
            let resized = resizable && self.width > 0 && space === self.space
            removeAll()
            self.width = resized ? Self.roomy(width) : width
            self.height = resized ? Self.roomy(height) : height
            self.space = space
        }
        if let free = surfaces.indices.first(where: { $0 != shown && !surfaces[$0].isInUse }) { return (free, surfaces[free]) }
        guard surfaces.count < Self.limit, let made = pool.take(width: self.width, height: self.height, space: space) ?? make(self.width, self.height, space) else { return nil }
        surfaces.append(made)
        return (surfaces.count - 1, made)
    }

    final func show(_ index: Int) { shown = index }

    final func removeAll() {
        if let space { pool.put(surfaces, space: space) }
        surfaces.removeAll()
        shown = nil
    }
}

final class LoomStillImages<Image> {
    private struct Entry {
        let image: Image
        var users: Int
    }

    let idleLimit: Int
    private let cost: (Image) -> Int
    private var entries: [Int: Entry] = [:]
    private var idle: [Int] = []
    private(set) var idleBytes = 0
    private(set) var renders = 0
    var count: Int { entries.count }

    init(idleLimit: Int = 8 << 20, cost: @escaping (Image) -> Int) {
        self.idleLimit = idleLimit
        self.cost = cost
    }

    func acquire(_ key: Int) -> Image? {
        guard var entry = entries[key] else { return nil }
        if entry.users == 0, let i = idle.firstIndex(of: key) {
            idle.remove(at: i)
            idleBytes -= cost(entry.image)
        }
        entry.users += 1
        entries[key] = entry
        return entry.image
    }

    func insert(_ key: Int, _ image: Image) -> Image {
        if let existing = acquire(key) { return existing }
        renders += 1
        entries[key] = Entry(image: image, users: 1)
        return image
    }

    func release(_ key: Int) {
        guard var entry = entries[key], entry.users > 0 else { return }
        entry.users -= 1
        entries[key] = entry
        guard entry.users == 0 else { return }
        idle.append(key)
        idleBytes += cost(entry.image)
        while idleBytes > idleLimit, !idle.isEmpty {
            if let gone = entries.removeValue(forKey: idle.removeFirst()) { idleBytes -= cost(gone.image) }
        }
    }

    func drain() {
        for key in idle { entries[key] = nil }
        idle.removeAll()
        idleBytes = 0
    }
}
