import LoomCore; import LoomUI; import Foundation; import PlatformServices; import Colors; import ColorPalette; import Strings; import IdentifiedEquatable
public enum Wallpaper: Hashable { case none, builtin, color(UInt32), emoticon(String) }
public enum PhotoCacheKeyEntry: Hashable, ValueEquatable {
    case background(Wallpaper, ColorPalette, NSSize)
    public func hash(into hasher: inout Hasher) {
        switch self {
        case let .background(wallpaper, palette, size):
            switch wallpaper {
            case .none, .builtin, .emoticon: hasher.combine(palette.name); hasher.combine(palette.colorSignature)
            default: break
            }
            hasher.combine(palette.isDark)
            hasher.combine(Int(max(size.width, size.height).rounded()))
            hasher.combine(wallpaper)
        }
    }
    public func isValueEqual(to rhs: PhotoCacheKeyEntry) -> Bool {
        switch (self, rhs) {
        case let (.background(wallpaper, colors, size), .background(otherWallpaper, otherColors, otherSize)):
            guard wallpaper == otherWallpaper, colors.isDark == otherColors.isDark,
                  Int(max(size.width, size.height).rounded()) == Int(max(otherSize.width, otherSize.height).rounded()) else {
                return false
            }
            switch wallpaper {
            case .none, .builtin, .emoticon:
                return colors == otherColors
            default:
                return true
            }
        }
    }
}
private final class WallpaperCachedRecord {
    let mode: TableBackgroundMode
    let cost: Int

    init(mode: TableBackgroundMode) {
        self.mode = mode
        let image: LoomImage
        switch mode {
        case let .background(value, _, _, _), let .tiled(value): image = value
        default:
            cost = 0
            return
        }
        guard let bitmap = image.cgImage else {
            cost = 0
            return
        }
        let bytes = bitmap.bytesPerRow.multipliedReportingOverflow(by: bitmap.height)
        cost = bytes.overflow ? Int.max : bytes.partialValue
    }
}

private final class WeakWallpaperCachedRecord {
    let restoreMode: () -> TableBackgroundMode?

    init?(mode: TableBackgroundMode) {
        switch mode {
        case let .background(image, intensity, colors, rotation):
            let image = LoomImage.Weak(image)
            restoreMode = {
                image.image.map { .background(image: $0, intensity: intensity, colors: colors, rotation: rotation) }
            }
        case let .tiled(image):
            let image = LoomImage.Weak(image)
            restoreMode = { image.image.map { .tiled(image: $0) } }
        default:
            return nil
        }
    }
}

private final class WallpaperCacheKey: NSObject {
    let entry: PhotoCacheKeyEntry

    init(_ entry: PhotoCacheKeyEntry) {
        self.entry = entry
    }

    override var hash: Int {
        switch entry {
        case let .background(.builtin, palette, size):
            return Int(truncatingIfNeeded: palette.colorSignature) ^ Int(max(size.width, size.height).rounded())
        case let .background(.none, palette, size):
            return ~Int(truncatingIfNeeded: palette.colorSignature) ^ Int(max(size.width, size.height).rounded())
        default:
            return entry.hashValue
        }
    }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? WallpaperCacheKey else {
            return false
        }
        return entry == other.entry
    }
}

private final class WallpaperCache {
    private let values = NSCache<WallpaperCacheKey, WallpaperCachedRecord>()
    private let weakValues = NSCache<WallpaperCacheKey, WeakWallpaperCachedRecord>()
    private let lock = NSLock()
    
    init(_ memoryLimit: Int, byteLimit: Int = 64 * 1024 * 1024) {
        values.countLimit = memoryLimit
        values.totalCostLimit = byteLimit
        weakValues.countLimit = memoryLimit
    }
    
    fileprivate func cacheImage(_ mode: TableBackgroundMode, for key:PhotoCacheKeyEntry) {
        let weakRecord = WeakWallpaperCachedRecord(mode: mode)
        let record: WallpaperCachedRecord?
        if case .background(.builtin, _, _) = key, weakRecord != nil {
            record = nil
        } else {
            record = WallpaperCachedRecord(mode: mode)
        }
        let cacheKey = WallpaperCacheKey(key)
        self.lock.lock()
        defer { self.lock.unlock() }
        if let weakRecord {
            self.weakValues.setObject(weakRecord, forKey: cacheKey)
        } else {
            self.weakValues.removeObject(forKey: cacheKey)
        }
        guard let record, record.cost <= self.values.totalCostLimit else {
            self.values.removeObject(forKey: cacheKey)
            return
        }
        self.values.setObject(record, forKey: cacheKey, cost: record.cost)
    }
    
    func cachedImage(for key:PhotoCacheKeyEntry) -> TableBackgroundMode? {
        let cacheKey = WallpaperCacheKey(key)
        self.lock.lock()
        defer { self.lock.unlock() }
        if case .background(.builtin, _, _) = key {
            return self.weakValues.object(forKey: cacheKey)?.restoreMode() ?? self.values.object(forKey: cacheKey)?.mode
        }
        let mode = values.object(forKey: cacheKey)?.mode ?? weakValues.object(forKey: cacheKey)?.restoreMode()
        if mode == nil {
            weakValues.removeObject(forKey: cacheKey)
        }
        return mode
    }
    
    func clearAll() {
        self.lock.lock()
        defer { self.lock.unlock() }
        self.values.removeAllObjects()
        self.weakValues.removeAllObjects()
    }
}

private let wallpaperCache = WallpaperCache(20)
public func clearWallpapers() { wallpaperCache.clearAll() }
public func cacheBackground(_ result: Wallpaper, palette: ColorPalette, size: NSSize, background: TableBackgroundMode, scaleFactor: CGFloat = System.backingScale) -> Void {
    let entry:PhotoCacheKeyEntry = .background(result, palette, NSSize(width: size.width * scaleFactor, height: size.height * scaleFactor))
    wallpaperCache.cacheImage(background, for: entry)
}
public func cachedBackground(_ wallpaper: Wallpaper, palette: ColorPalette, size: NSSize, scaleFactor: CGFloat = System.backingScale) -> TableBackgroundMode? {
    return wallpaperCache.cachedImage(for: .background(wallpaper, palette, NSSize(width: size.width * scaleFactor, height: size.height * scaleFactor)))
}

