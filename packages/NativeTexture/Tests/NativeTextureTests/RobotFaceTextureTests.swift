import XCTest
import Foundation
import CoreGraphics
import ImageIO

final class RobotFaceTextureTests: XCTestCase {
    static func faceTexture() -> Data {
        let w = 256, h = 128
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return Data() }
        func rgb(_ hex: UInt32) -> CGColor {
            let r = CGFloat((hex >> 16) & 255) / 255
            let g = CGFloat((hex >> 8) & 255) / 255
            let b = CGFloat(hex & 255) / 255
            return CGColor(colorSpace: space, components: [r, g, b, 1]) ?? CGColor(red: r, green: g, blue: b, alpha: 1)
        }
        func rect(_ u0: CGFloat, _ v0: CGFloat, _ u1: CGFloat, _ v1: CGFloat) -> CGRect {
            CGRect(x: u0 * CGFloat(w), y: (1 - v1) * CGFloat(h), width: (u1 - u0) * CGFloat(w), height: (v1 - v0) * CGFloat(h))
        }
        ctx.setFillColor(rgb(0xDDE4EE))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setFillColor(rgb(0xC5CEDB))
        ctx.fill(rect(0, 0.0, 1, 0.12))
        ctx.setFillColor(rgb(0xFF8A3D))
        ctx.fill(rect(0, 0.80, 1, 0.86))
        ctx.setFillColor(rgb(0x1A2333))
        ctx.addPath(CGPath(roundedRect: rect(0.35, 0.30, 0.65, 0.64), cornerWidth: 14, cornerHeight: 14, transform: nil))
        ctx.fillPath()
        ctx.setFillColor(rgb(0x4DE8FF))
        for cu in [0.445, 0.555] as [CGFloat] {
            ctx.addPath(CGPath(roundedRect: rect(cu - 0.028, 0.39, cu + 0.028, 0.50), cornerWidth: 4, cornerHeight: 4, transform: nil))
            ctx.fillPath()
        }
        ctx.setFillColor(rgb(0x2C9DB5))
        ctx.fill(rect(0.47, 0.555, 0.53, 0.575))
        guard let image = ctx.makeImage() else { return Data() }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out as CFMutableData, "public.png" as CFString, 1, nil) else { return Data() }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { return Data() }
        return out as Data
    }

    func testRobotFaceTexture() {
        let data = Self.faceTexture()
        XCTAssertFalse(data.isEmpty)
        print("ROBOT_PNG_BASE64=\(data.base64EncodedString())")
    }
}
