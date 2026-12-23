import AppKit
import XCTest
@testable import PlatformMac

final class MacImageEncodingTests: XCTestCase {
    func testTheInstalledCompressorIsAskedFirstAndImageIOEncodesTheRest() throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 8, height: 4, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try XCTUnwrap(context.makeImage()), services = MacPlatform.makePlatformServices()
        let installed = MacPlatform.compressJPEG
        defer { MacPlatform.compressJPEG = installed }
        var asked: [Int32] = []
        MacPlatform.compressJPEG = { source, quality in
            XCTAssertTrue(source === image)
            asked.append(quality)
            if quality == 75 { return Data([1, 2]) }
            return quality == 50 ? Data() : nil
        }
        XCTAssertEqual(services.jpegData(image, quality: 0.75), Data([1, 2]))
        let encoded = try XCTUnwrap(services.jpegData(image, quality: 0.2))
        XCTAssertEqual(Array(encoded.prefix(2)), [0xFF, 0xD8])
        let decoded = try XCTUnwrap(NSBitmapImageRep(data: encoded))
        XCTAssertEqual([decoded.pixelsWide, decoded.pixelsHigh], [8, 4])
        XCTAssertNil(services.jpegData(NSObject(), quality: 1))
        XCTAssertTrue(try XCTUnwrap(services.jpegData(image, quality: 0.5)).starts(with: [0xFF, 0xD8]))
        let scaled = try XCTUnwrap(services.imageData(image, type: "public.jpeg", quality: 0.1, maxPixelSize: 4))
        let preview = try XCTUnwrap(NSBitmapImageRep(data: scaled))
        XCTAssertEqual([preview.pixelsWide, preview.pixelsHigh], [4, 2])
        XCTAssertNil(services.imageData(NSObject(), type: "public.png", quality: nil, maxPixelSize: nil))
        XCTAssertEqual(asked, [75, 20, 50])
    }
}
