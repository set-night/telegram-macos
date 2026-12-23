import AppKit
import InstantPageBase
import InstantPageUI
import PlatformMac
import XCTest

final class PictureTests: XCTestCase {
    private func bytes(_ image: CGImage) throws -> [UInt8] { [UInt8](try XCTUnwrap(image.dataProvider?.data) as Data) }

    private func check(dark: Bool) throws {
        MacPlatform.install()
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let mock = try Data(contentsOf: root.appendingPathComponent("mock.json")), theme = dark ? "Night" : "Day"
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PICTURE_DIR"] ?? NSTemporaryDirectory())
        let old = try InstantPageBase.PictureReader.pictures(mock: mock, dark: dark), new = try InstantPageUI.PictureReader.pictures(mock: mock, dark: dark)
        XCTAssertEqual(old.map { $0.name }, new.map { $0.name })
        for (variant, pictures) in [("old", old), ("new", new)] {
            for picture in pictures {
                let png = try XCTUnwrap(NSBitmapImageRep(cgImage: picture.image).representation(using: .png, properties: [:]))
                try png.write(to: folder.appendingPathComponent("\(theme)-\(picture.name)-\(variant).png"))
            }
        }
        for (before, after) in zip(old, new) {
            let left = try bytes(before.image), right = try bytes(after.image)
            XCTAssertEqual(left.count, right.count)
            let different = zip(left, right).reduce(0) { $0 + ($1.0 == $1.1 ? 0 : 1) }
            print("PICTURE \(theme) \(before.name): \(different) of \(left.count) bytes differ")
            XCTAssertLessThan(Double(different), Double(left.count) * 0.001, before.name)
            XCTAssertGreaterThan(Set(left).count, 16, "The picture is empty")
        }
    }

    func testDayLooksTheSame() throws { try check(dark: false) }
    func testNightLooksTheSame() throws { try check(dark: true) }
}
