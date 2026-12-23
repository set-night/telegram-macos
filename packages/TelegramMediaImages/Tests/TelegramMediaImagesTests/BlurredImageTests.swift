import XCTest
import CoreGraphics
import PlatformServices
@testable import TelegramMediaImages

final class BlurredImageTests: XCTestCase {
    private func makeImage(width: Int, height: Int, bitmapInfo: UInt32) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmapInfo)!
        for index in 0 ..< 12 {
            let value = Double(index) / 12
            context.setFillColor(CGColor(red: value, green: 1 - value, blue: 0.5, alpha: 0.4 + 0.6 * value))
            context.fillEllipse(in: CGRect(x: value * Double(width) - 4, y: (1 - value) * Double(height) - 3, width: 6 + value * 20, height: 5 + value * 14))
        }
        return context.makeImage()!
    }

    private func decodedPixels(_ image: CGImage?) -> [UInt8]? {
        guard let image else {
            return nil
        }
        let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setBlendMode(.copy)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return (context.makeImage()?.dataProvider?.data as Data?).map { [UInt8]($0) }
    }

    func testPortableBlurMatchesAcceleratedBlur() {
        for bitmapInfo in [CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue, CGImageAlphaInfo.noneSkipLast.rawValue] {
            for (width, height) in [(1, 1), (7, 3), (40, 29)] {
                for radius in [CGFloat(3), 8, 70] {
                    let image = makeImage(width: width, height: height, bitmapInfo: bitmapInfo)
                    let boxSize = Int(radius) % 2 == 0 ? Int(radius) + 1 : Int(radius)
                    let portable = portableBoxBlurredImage(image, colorSpace: image.colorSpace!, boxSize: boxSize, iterations: 3)
                    XCTAssertNotNil(portable)
                    XCTAssertEqual(decodedPixels(portable), decodedPixels(blurredImage(image, radius: radius)), "\(width)x\(height) r\(radius)")
                }
            }
        }
    }

    func testBoxBlurPassAveragesWithEdgeExtension() {
        let row: [UInt8] = [0, 0, 0, 0, 30, 30, 30, 30, 90, 90, 90, 90]
        let blurred = boxBlurPass(row, width: 3, height: 1, rowBytes: 12, boxSize: 3)
        XCTAssertEqual(Array(blurred[0 ..< 4]), [10, 10, 10, 10])
        XCTAssertEqual(Array(blurred[4 ..< 8]), [40, 40, 40, 40])
        XCTAssertEqual(Array(blurred[8 ..< 12]), [70, 70, 70, 70])
    }

    func testImagesWithoutFourBytePixelsAreRejected() {
        let context = CGContext(data: nil, width: 6, height: 4, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        context.setFillColor(gray: 0.5, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 3, height: 4))
        let image = context.makeImage()!
        XCTAssertNil(blurredImage(image, radius: 3))
        XCTAssertNil(portableBoxBlurredImage(image, colorSpace: image.colorSpace!, boxSize: 3, iterations: 1))
    }

    func testAvatarAndPreviewWritersRequireCompleteImages() throws {
        let image = makeImage(width: 8, height: 8, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        let avatars = avatarJPEGs(image, sizes: [CGSize.zero, CGSize(width: 16, height: 16)])
        XCTAssertEqual(avatars.keys.sorted(), [1])
        let jpeg = try XCTUnwrap(avatars[1])
        XCTAssertTrue(jpeg.starts(with: [0xff, 0xd8]))
        XCTAssertTrue(jpeg.suffix(2).elementsEqual([0xff, 0xd9]))
        XCTAssertNil(Platform.current.imageData(image, type: "invalid.image-type", quality: nil, maxPixelSize: nil))
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(image.saveToFile(file.path))
        XCTAssertTrue(try Data(contentsOf: file).starts(with: [137, 80, 78, 71, 13, 10, 26, 10]))
        XCTAssertFalse(image.saveToFile(file.appendingPathComponent("child.png").path))
    }

    func testZeroRadiusReturnsTheSourceImage() {
        let image = makeImage(width: 5, height: 5, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        XCTAssertTrue(blurredImage(image, radius: 0) === image)
    }
}
