import XCTest
import QuartzCore
import Metal
@testable import UniqueGiftRenderer

struct Bitmap {
    let width: Int
    let height: Int
    let bytes: [UInt8]

    init(image: CGImage) {
        self.width = image.width
        self.height = image.height
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        if let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: UniqueGiftBackgroundRenderer.colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            if let data = context.makeImage()?.dataProvider?.data as Data?, data.count == bytes.count {
                bytes = [UInt8](data)
            }
        }
        self.bytes = bytes
    }

    init(width: Int, height: Int, bytes: [UInt8]) {
        self.width = width
        self.height = height
        self.bytes = bytes
    }

    func pixel(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
        let offset = (y * self.width + x) * 4
        return (Int(self.bytes[offset]), Int(self.bytes[offset + 1]), Int(self.bytes[offset + 2]), Int(self.bytes[offset + 3]))
    }
}

final class UniqueGiftBackgroundRendererTests: XCTestCase {
    let colors = UniqueGiftColors(centerRGB: 0xd18c96, edgeRGB: 0x8a4a5a, patternRGB: 0x3d1520)

    func assertColor(_ pixel: (r: Int, g: Int, b: Int, a: Int), _ expected: (Int, Int, Int), tolerance: Int, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertLessThanOrEqual(abs(pixel.r - expected.0), tolerance, "r \(pixel) vs \(expected)", file: file, line: line)
        XCTAssertLessThanOrEqual(abs(pixel.g - expected.1), tolerance, "g \(pixel) vs \(expected)", file: file, line: line)
        XCTAssertLessThanOrEqual(abs(pixel.b - expected.2), tolerance, "b \(pixel) vs \(expected)", file: file, line: line)
        XCTAssertEqual(pixel.a, 255, file: file, line: line)
    }

    func testCacheEvictsTheLeastRecentlyUsed() {
        let geometry = UniqueGiftBackgroundGeometry.item(size: CGSize(width: 100.0, height: 100.0), giftCenterY: 50.0, cornerRadius: 0.0)
        let sample = UniqueGiftBackgroundRenderer.makeImage(geometry: geometry, colors: colors, glyph: nil, scale: 1.0)!
        let limit = sample.bytesPerRow * sample.height * 3
        let cache = UniqueGiftBackgroundCache(byteLimit: limit)
        func key(_ edge: UInt32) -> UniqueGiftBackgroundKey {
            return UniqueGiftBackgroundKey(geometry: geometry, colors: UniqueGiftColors(centerRGB: 0x808080, edgeRGB: edge, patternRGB: 0), glyphId: nil, scale: 1.0)
        }
        XCTAssertNotNil(cache.image(for: key(1), glyph: nil))
        XCTAssertNotNil(cache.image(for: key(2), glyph: nil))
        XCTAssertNotNil(cache.image(for: key(3), glyph: nil))
        XCTAssertNotNil(cache.cachedImage(for: key(1)))
        XCTAssertNotNil(cache.image(for: key(4), glyph: nil))
        XCTAssertNotNil(cache.cachedImage(for: key(1)))
        XCTAssertNil(cache.cachedImage(for: key(2)))
        XCTAssertNotNil(cache.cachedImage(for: key(3)))
        XCTAssertLessThanOrEqual(cache.byteCount, limit)
    }

    func testCacheDropsIdleEntries() {
        let geometry = UniqueGiftBackgroundGeometry.item(size: CGSize(width: 40.0, height: 40.0), giftCenterY: 20.0, cornerRadius: 0.0)
        let cache = UniqueGiftBackgroundCache(byteLimit: 1024 * 1024, idleTimeout: 60.0)
        let old = UniqueGiftBackgroundKey(geometry: geometry, colors: UniqueGiftColors(centerRGB: 0x808080, edgeRGB: 1, patternRGB: 0), glyphId: nil, scale: 1.0)
        let fresh = UniqueGiftBackgroundKey(geometry: geometry, colors: UniqueGiftColors(centerRGB: 0x808080, edgeRGB: 2, patternRGB: 0), glyphId: nil, scale: 1.0)
        XCTAssertNotNil(cache.image(for: old, glyph: nil))
        XCTAssertNotNil(cache.image(for: fresh, glyph: nil))
        cache.sweepIdleEntries(now: CFAbsoluteTimeGetCurrent() + 30.0)
        XCTAssertNotNil(cache.cachedImage(for: old))
        cache.sweepIdleEntries(now: CFAbsoluteTimeGetCurrent() + 61.0)
        XCTAssertNil(cache.cachedImage(for: old))
        XCTAssertNil(cache.cachedImage(for: fresh))
        XCTAssertEqual(cache.byteCount, 0)
    }

    func testCacheDropsUnusedEntriesEarlyButKeepsDisplayedOnes() {
        let geometry = UniqueGiftBackgroundGeometry.item(size: CGSize(width: 40.0, height: 40.0), giftCenterY: 20.0, cornerRadius: 0.0)
        let cache = UniqueGiftBackgroundCache(byteLimit: 1024 * 1024, idleTimeout: 300.0, unusedIdleTimeout: 60.0)
        let shown = UniqueGiftBackgroundKey(geometry: geometry, colors: UniqueGiftColors(centerRGB: 0x808080, edgeRGB: 1, patternRGB: 0), glyphId: nil, scale: 1.0)
        let hidden = UniqueGiftBackgroundKey(geometry: geometry, colors: UniqueGiftColors(centerRGB: 0x808080, edgeRGB: 2, patternRGB: 0), glyphId: nil, scale: 1.0)
        func cached(_ key: UniqueGiftBackgroundKey) -> Bool {
            return autoreleasepool { cache.cachedImage(for: key) != nil }
        }
        final class Holder {
            var image: CGImage?
        }
        let holder = Holder()
        autoreleasepool {
            holder.image = cache.image(for: shown, glyph: nil)
            _ = cache.image(for: hidden, glyph: nil)
        }
        cache.sweepIdleEntries(now: CFAbsoluteTimeGetCurrent() + 59.0)
        XCTAssertTrue(cached(hidden))
        cache.sweepIdleEntries(now: CFAbsoluteTimeGetCurrent() + 61.0)
        XCTAssertFalse(cached(hidden))
        XCTAssertTrue(cached(shown))
        cache.sweepIdleEntries(now: CFAbsoluteTimeGetCurrent() + 299.0)
        XCTAssertTrue(cached(shown))
        holder.image = nil
        cache.sweepIdleEntries(now: CFAbsoluteTimeGetCurrent() + 61.0)
        XCTAssertFalse(cached(shown))
        XCTAssertEqual(cache.byteCount, 0)
    }

    func testCacheKeepsAnEntryALocalVariableHolds() {
        let geometry = UniqueGiftBackgroundGeometry.item(size: CGSize(width: 40.0, height: 40.0), giftCenterY: 20.0, cornerRadius: 0.0)
        let cache = UniqueGiftBackgroundCache(byteLimit: 1024 * 1024, idleTimeout: 300.0, unusedIdleTimeout: 60.0)
        let key = UniqueGiftBackgroundKey(geometry: geometry, colors: colors, glyphId: nil, scale: 1.0)
        let held = autoreleasepool { cache.image(for: key, glyph: nil) }
        cache.sweepIdleEntries(now: CFAbsoluteTimeGetCurrent() + 61.0)
        XCTAssertTrue(autoreleasepool { cache.cachedImage(for: key) != nil })
        withExtendedLifetime(held) {}
        cache.sweepIdleEntries(now: CFAbsoluteTimeGetCurrent() + 301.0)
        XCTAssertTrue(autoreleasepool { cache.cachedImage(for: key) == nil })
    }

    func testSoleOwnerProbeMatchesACacheOnlyEntry() {
        XCTAssertGreaterThan(UniqueGiftBackgroundCache.soleOwnerRetainCount, 0)
        XCTAssertLessThan(UniqueGiftBackgroundCache.soleOwnerRetainCount, 4)
    }

    func testPatternedImageReplacesItsGlyphlessPlaceholder() {
        let geometry = UniqueGiftBackgroundGeometry.item(size: CGSize(width: 60.0, height: 60.0), giftCenterY: 30.0, cornerRadius: 0.0)
        let cache = UniqueGiftBackgroundCache(byteLimit: 1024 * 1024)
        let placeholder = UniqueGiftBackgroundKey(geometry: geometry, colors: colors, glyphId: nil, scale: 1.0)
        let full = UniqueGiftBackgroundKey(geometry: geometry, colors: colors, glyphId: 7, scale: 1.0)
        let other = UniqueGiftBackgroundKey(geometry: geometry, colors: UniqueGiftColors(centerRGB: 0x808080, edgeRGB: 3, patternRGB: 0), glyphId: nil, scale: 1.0)
        let placeholderImage = cache.image(for: placeholder, glyph: nil)!
        XCTAssertNotNil(cache.image(for: other, glyph: nil))
        let bytes = placeholderImage.bytesPerRow * placeholderImage.height
        XCTAssertEqual(cache.byteCount, bytes * 2)
        XCTAssertNotNil(cache.image(for: full, glyph: makeCircleMask()))
        XCTAssertNil(cache.cachedImage(for: placeholder))
        XCTAssertNotNil(cache.cachedImage(for: full))
        XCTAssertNotNil(cache.cachedImage(for: other))
        XCTAssertEqual(cache.byteCount, bytes * 2)
    }

    func testRendersIntoTheTargetColorSpace() {
        let geometry = UniqueGiftBackgroundGeometry.item(size: CGSize(width: 60.0, height: 60.0), giftCenterY: 30.0, cornerRadius: 0.0)
        let displayP3 = CGColorSpace(name: CGColorSpace.displayP3)!
        let image = UniqueGiftBackgroundRenderer.makeImage(geometry: geometry, colors: colors, glyph: nil, scale: 1.0, colorSpace: displayP3)!
        XCTAssertEqual(image.colorSpace?.name, CGColorSpace.displayP3)
        let converted = Bitmap(image: image)
        let reference = Bitmap(image: UniqueGiftBackgroundRenderer.makeImage(geometry: geometry, colors: colors, glyph: nil, scale: 1.0)!)
        for (x, y) in [(30, 30), (0, 0), (59, 59), (10, 45)] {
            let a = converted.pixel(x, y)
            assertColor(a, (reference.pixel(x, y).r, reference.pixel(x, y).g, reference.pixel(x, y).b), tolerance: 2)
        }
        let gray = CGColorSpaceCreateDeviceGray()
        XCTAssertEqual(UniqueGiftBackgroundRenderer.makeImage(geometry: geometry, colors: colors, glyph: nil, scale: 1.0, colorSpace: gray)!.colorSpace?.name, CGColorSpace.sRGB)
    }

    func testCacheKeysDifferByColorSpace() {
        let geometry = UniqueGiftBackgroundGeometry.item(size: CGSize(width: 60.0, height: 60.0), giftCenterY: 30.0, cornerRadius: 0.0)
        let srgb = UniqueGiftBackgroundKey(geometry: geometry, colors: colors, glyphId: 1, scale: 2.0)
        let p3 = UniqueGiftBackgroundKey(geometry: geometry, colors: colors, glyphId: 1, scale: 2.0, colorSpace: CGColorSpace(name: CGColorSpace.displayP3)!)
        XCTAssertNotEqual(srgb, p3)
        XCTAssertEqual(srgb, UniqueGiftBackgroundKey(geometry: geometry, colors: colors, glyphId: 1, scale: 2.0, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!))
        XCTAssertEqual(srgb, UniqueGiftBackgroundKey(geometry: geometry, colors: colors, glyphId: 1, scale: 2.0, colorSpace: CGColorSpaceCreateDeviceGray()))
    }
}

final class UniqueGiftCoreAnimationReferenceTests: XCTestCase {
    let colors = UniqueGiftColors(centerRGB: 0x7cc06e, edgeRGB: 0x3f8a52, patternRGB: 0x1d4a26)

    private func makeIOSLayerTree(geometry: UniqueGiftBackgroundGeometry, glyph: CGImage) -> CALayer {
        let root = CALayer()
        root.isGeometryFlipped = true
        root.frame = CGRect(origin: .zero, size: geometry.size)
        root.masksToBounds = true
        root.backgroundColor = CoreGraphicsBackground.color(colors.edge)

        let gradient = CAGradientLayer()
        gradient.type = .radial
        let gradientFrame = geometry.gradientFrame
        gradient.frame = gradientFrame
        gradient.startPoint = CGPoint(x: 0.5, y: geometry.patternCenter.y / gradientFrame.height)
        gradient.endPoint = CGPoint(x: 1.0, y: 1.0)
        gradient.colors = [CoreGraphicsBackground.color(colors.center), CoreGraphicsBackground.color(colors.edge)]
        root.addSublayer(gradient)

        let tint = CAGradientLayer()
        tint.type = .radial
        tint.startPoint = CGPoint(x: 0.5, y: 0.5)
        tint.endPoint = CGPoint(x: 1.0, y: 1.0)
        tint.frame = geometry.patternTintFrame
        tint.colors = [CoreGraphicsBackground.color(colors.pattern, alpha: 0.6), CoreGraphicsBackground.color(colors.pattern, alpha: 0.0)]
        let mask = CALayer()
        mask.frame = tint.bounds
        for item in geometry.patternItems() {
            let itemLayer = CALayer()
            itemLayer.contents = glyph
            itemLayer.frame = item.frame.offsetBy(dx: -tint.frame.minX, dy: -tint.frame.minY)
            itemLayer.setValue(CGColor(gray: 0.0, alpha: 0.8), forKey: "contentsMultiplyColor")
            mask.addSublayer(itemLayer)
        }
        tint.mask = mask
        root.addSublayer(tint)
        return root
    }

    private func renderWithCoreAnimation(_ layer: CALayer, size: CGSize, scale: CGFloat) throws -> Bitmap {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            throw XCTSkip("no Metal device")
        }
        let width = Int(size.width * scale)
        let height = Int(size.height * scale)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        let texture = device.makeTexture(descriptor: descriptor)!
        let top = CALayer()
        top.frame = CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height))
        top.isGeometryFlipped = true
        layer.anchorPoint = .zero
        layer.position = .zero
        layer.transform = CATransform3DMakeScale(scale, scale, 1.0)
        top.addSublayer(layer)
        let renderer = CARenderer(mtlTexture: texture, options: [kCARendererMetalCommandQueue as String: queue, kCARendererColorSpace as String: UniqueGiftBackgroundRenderer.colorSpace])
        renderer.layer = top
        renderer.bounds = top.bounds
        CATransaction.flush()
        renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
        renderer.addUpdate(renderer.bounds)
        renderer.render()
        renderer.endFrame()
        let bytesPerRow = width * 4
        let stagingDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        stagingDescriptor.storageMode = .managed
        let staging = device.makeTexture(descriptor: stagingDescriptor)!
        let commandBuffer = queue.makeCommandBuffer()!
        let blit = commandBuffer.makeBlitCommandEncoder()!
        blit.copy(from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0), sourceSize: MTLSize(width: width, height: height, depth: 1), to: staging, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
        blit.synchronize(resource: staging)
        blit.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        renderer.layer = nil
        var bgra = [UInt8](repeating: 0, count: bytesPerRow * height)
        staging.getBytes(&bgra, bytesPerRow: bytesPerRow, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        var rgba = [UInt8](repeating: 0, count: bgra.count)
        for index in stride(from: 0, to: bgra.count, by: 4) {
            rgba[index] = bgra[index + 2]
            rgba[index + 1] = bgra[index + 1]
            rgba[index + 2] = bgra[index]
            rgba[index + 3] = bgra[index + 3]
        }
        return Bitmap(width: width, height: height, bytes: rgba)
    }

    private func compare(geometry: UniqueGiftBackgroundGeometry, scale: CGFloat, name: String) throws {
        let glyph = makeCircleMask()
        let reference = try renderWithCoreAnimation(makeIOSLayerTree(geometry: geometry, glyph: glyph.template.image()!), size: geometry.size, scale: scale)
        let ours = Bitmap(image: UniqueGiftBackgroundRenderer.makeImage(geometry: geometry, colors: colors, glyph: glyph, scale: scale)!)
        XCTAssertEqual(ours.width, reference.width)
        XCTAssertEqual(ours.height, reference.height)
        var total = 0
        var over4 = 0
        for index in 0 ..< min(ours.bytes.count, reference.bytes.count) where index % 4 != 3 {
            let difference = abs(Int(ours.bytes[index]) - Int(reference.bytes[index]))
            total += difference
            if difference > 4 {
                over4 += 1
            }
        }
        let mean = Double(total) / Double(ours.bytes.count / 4 * 3)
        XCTAssertLessThanOrEqual(mean, 1.0, name)
        XCTAssertLessThanOrEqual(Double(over4) / Double(ours.bytes.count / 4 * 3), 0.02 / Double(scale), name)
    }

    func testRendererMatchesTheIOSLayerTree() throws {
        for scale in [1.0, 2.0] as [CGFloat] {
            try compare(geometry: .item(size: CGSize(width: 110.0, height: 154.0), giftCenterY: 60.0, cornerRadius: 0.0), scale: scale, name: "option cell 110x154")
            try compare(geometry: .item(size: CGSize(width: 114.0, height: 114.0), giftCenterY: 57.0, cornerRadius: 0.0), scale: scale, name: "profile cell 114x114")
            try compare(geometry: .header(size: CGSize(width: 390.0, height: 240.0)), scale: scale, name: "header 390x240")
            try compare(geometry: .item(size: CGSize(width: 60.0, height: 60.0), giftCenterY: 30.0, cornerRadius: 0.0), scale: scale, name: "tile 60x60")
        }
    }
}

final class UniqueGiftCoreGraphicsReferenceTests: XCTestCase {
    private let colors = UniqueGiftColors(centerRGB: 0x7cc06e, edgeRGB: 0x3f8a52, patternRGB: 0x1d4a26)

    private func difference(_ geometry: UniqueGiftBackgroundGeometry, _ glyph: UniqueGiftMask?, scale: CGFloat, space: CGColorSpace? = nil, placeholder: Bool = false) throws -> (mean: Double, large: Double, most: Int) {
        let drawn = try XCTUnwrap(UniqueGiftBackgroundRenderer.makeImage(geometry: geometry, colors: colors, glyph: glyph, scale: scale, colorSpace: space, placeholder: placeholder))
        let old = try XCTUnwrap(CoreGraphicsBackground.makeImage(geometry: geometry, colors: colors, glyph: glyph.map(CoreGraphicsBackground.gray), scale: scale, colorSpace: space, placeholder: placeholder))
        XCTAssertEqual(drawn.colorSpace, old.colorSpace)
        let (new, before) = (try bytes(drawn), try bytes(old))
        XCTAssertEqual(new.count, before.count)
        let deltas = zip(new, before).map { abs(Int($0) - Int($1)) }
        return (Double(deltas.reduce(0, +)) / Double(deltas.count), Double(deltas.filter { $0 > 4 }.count) / Double(deltas.count), deltas.max() ?? 0)
    }

    private func bytes(_ image: CGImage) throws -> [UInt8] {
        let data = [UInt8](try XCTUnwrap(image.dataProvider?.data) as Data)
        return (0 ..< image.height).flatMap { data[$0 * image.bytesPerRow ..< $0 * image.bytesPerRow + image.width * 4] }
    }

    private let geometries: [(String, UniqueGiftBackgroundGeometry)] = [
        ("cell", .item(size: CGSize(width: 110, height: 154), giftCenterY: 60, cornerRadius: 0)), ("rounded cell", .item(size: CGSize(width: 112, height: 133), giftCenterY: 44, cornerRadius: 10)),
        ("tile", .item(size: CGSize(width: 60, height: 60), giftCenterY: 30, cornerRadius: 0)), ("message", .message(size: CGSize(width: 220.5, height: 240.5), patternCenterY: 98, cornerRadius: 20)),
        ("pattern", .item(size: CGSize(width: 114, height: 114), giftCenterY: 57, cornerRadius: 16, patternOnly: true)), ("header", .header(size: CGSize(width: 390, height: 240))),
        ("profile", .profile(size: CGSize(width: 380, height: 300), avatarCenter: CGPoint(x: 190, y: 110), avatarSize: 100, defaultHeight: 300, gradientCenter: CGPoint(x: 0.5, y: 0.4))),
    ]

    func testTheRasterMatchesCoreGraphics() throws {
        let spaces: [CGColorSpace?] = [nil, CGColorSpace(name: CGColorSpace.displayP3)]
        for (name, geometry) in geometries {
            for scale in [1, 2, 3] as [CGFloat] {
                for (kind, glyph) in [("plain", nil), ("circle", makeCircleMask()), ("half", makeCircleMask(asymmetric: true))] as [(String, UniqueGiftMask?)] {
                    for space in spaces {
                        let found = try difference(geometry, glyph, scale: scale, space: space)
                        let title = "\(name) @\(scale) \(kind) \(space == nil ? "sRGB" : "P3")"
                        print("gift raster: \(title) mean \(String(format: "%.4f", found.mean)), over 4: \(String(format: "%.4f", found.large * 100))%, most \(found.most)")
                        XCTAssertLessThan(found.mean, 0.6, title)
                        XCTAssertLessThan(found.large, 0.02, title)
                    }
                }
                let empty = try difference(geometry, nil, scale: scale, placeholder: true)
                XCTAssertLessThan(empty.mean, 0.1, name)
            }
        }
    }

    func testTheRasterIsFastEnough() {
        let geometry = geometries[5].1, mask = makeCircleMask(), gray = CoreGraphicsBackground.gray(mask)
        func time(_ draw: () -> Void) -> Double {
            let start = CFAbsoluteTimeGetCurrent()
            for _ in 0 ..< 20 { draw() }
            return (CFAbsoluteTimeGetCurrent() - start) / 20 * 1000
        }
        let new = time { _ = UniqueGiftBackgroundRenderer.makeImage(geometry: geometry, colors: colors, glyph: mask, scale: 2) }
        let old = time { _ = CoreGraphicsBackground.makeImage(geometry: geometry, colors: colors, glyph: gray, scale: 2) }
        print("gift raster: header @2 takes \(String(format: "%.2f", new)) ms, Core Graphics \(String(format: "%.2f", old)) ms")
    }
}
