import DocumentMessages
import DocumentRecords
import XCTest

final class DocumentSubjectWireTests: XCTestCase {
    private let reply = Data(#"{"width":10,"height":20,"rect":[[0.125,0.25],[0.5,0.5]]}"#.utf8)

    private func surface(width: Int = 10, height: Int = 20, pixelBytes: Int = 4, row: Int = 64, allocation: Int = 1280, planes: Int = 0, format: UInt32 = 0x52474241) -> DocumentSurfaceLayout {
        DocumentSurfaceLayout(width: width, height: height, pixelBytes: pixelBytes, bytesPerRow: row, allocationSize: allocation, planeCount: planes, pixelFormat: format)
    }

    func testColorSpacesKeepLegacyTagsAndPayloads() throws {
        let device = Data([0])
        let name = "kCGColorSpaceDisplayP3"
        let named = Data([1]) + Data(name.utf8)
        let profile = Data([0x00, 0xff, 0x80])
        let icc = Data([2]) + profile

        XCTAssertEqual(DocumentSubjectColorSpace.deviceRGB.wire, device)
        XCTAssertEqual(DocumentSubjectColorSpace.named(name).wire, named)
        XCTAssertEqual(DocumentSubjectColorSpace.icc(profile).wire, icc)
        for bytes in [device, named, icc] {
            let color = try XCTUnwrap(DocumentSubjectColorSpace(wire: (Data([0xff]) + bytes).dropFirst()))
            XCTAssertEqual(color.wire, bytes)
        }
    }

    func testColorSpacesRejectMalformedAndOversizedWire() throws {
        let limit = DocumentLimits.maximumColorSpaceBytes
        let profile = Data(repeating: 0xff, count: limit - 1)
        let boundary = try XCTUnwrap(DocumentSubjectColorSpace.icc(profile).wire)
        XCTAssertEqual(boundary.count, limit)
        XCTAssertEqual(DocumentSubjectColorSpace(wire: boundary)?.wire, boundary)
        for bytes in [Data(), Data([0, 0]), Data([1]), Data([1, 0xff]), Data([2]), Data([3]), boundary + Data([0])] {
            XCTAssertNil(DocumentSubjectColorSpace(wire: bytes))
        }
        XCTAssertNil(DocumentSubjectColorSpace.named("").wire)
        XCTAssertNil(DocumentSubjectColorSpace.named(String(repeating: "é", count: limit / 2)).wire)
        XCTAssertNil(DocumentSubjectColorSpace.icc(Data()).wire)
        XCTAssertNil(DocumentSubjectColorSpace.icc(profile + Data([0])).wire)
    }

    func testSubjectReplyAcceptsLegacyJSONAndAlignedRGBA() throws {
        let result = try XCTUnwrap(DocumentSubjectReplyWire.accepts(reply, layout: surface(), maximumRowBytes: 64))
        XCTAssertEqual(result.width, 10)
        XCTAssertEqual(result.height, 20)
        XCTAssertEqual(result.rect, CGRect(x: 0.125, y: 0.25, width: 0.5, height: 0.5))
        XCTAssertNotNil(DocumentSubjectReplyWire.accepts(reply, layout: surface(row: 40, allocation: 800), maximumRowBytes: 64))
    }

    func testSubjectReplyRejectsInvalidMetadataAndSurfaces() throws {
        XCTAssertNil(DocumentSubjectReplyWire.accepts(reply.dropLast(), layout: surface(), maximumRowBytes: 64))
        let invalid = DocumentSubject(width: 10, height: 20, rect: .zero)
        let bytes = try XCTUnwrap(DocumentRecordWire.encode(invalid))
        XCTAssertNil(DocumentSubjectReplyWire.accepts(bytes, layout: surface(), maximumRowBytes: 64))
        XCTAssertNil(DocumentSubjectReplyWire.accepts(reply, layout: surface(), maximumRowBytes: 63))
        for layout in [
            surface(width: 9), surface(height: 19), surface(pixelBytes: 8), surface(row: 39),
            surface(row: Int.max, allocation: Int.max), surface(allocation: 1279),
            surface(allocation: DocumentLimits.maximumPixelBytes + 1), surface(planes: 1),
            surface(format: 0x42475241)
        ] {
            XCTAssertNil(DocumentSubjectReplyWire.accepts(reply, layout: layout, maximumRowBytes: .max))
        }
    }

    func testImagePreviewReplyStillUsesItsOwnWire() throws {
        let preview = DocumentImagePreview(data: Data(repeating: 7, count: 10 * 20 * 4), width: 10, height: 20, size: CGSize(width: 5, height: 10))
        let bytes = try XCTUnwrap(DocumentImageWire.encode(preview))
        let result = try XCTUnwrap(DocumentImageWire.decodePreview(bytes))
        XCTAssertEqual(result.data, preview.data)
        XCTAssertEqual(result.size, preview.size)
        XCTAssertNil(DocumentSubjectReplyWire.accepts(bytes, layout: surface(), maximumRowBytes: 64))
        XCTAssertNil(DocumentImageWire.decodePreview(reply))
    }
}
