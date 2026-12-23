import Postbox
import TelegramCore
import XCTest
@testable import TelegramMediaImages

final class MediaPredicatesTests: XCTestCase {
    private func file(_ attributes: [TelegramMediaFileAttribute]) -> TelegramMediaFile {
        return TelegramMediaFile(fileId: MediaId(namespace: 0, id: 1), partialReference: nil, resource: LocalFileMediaResource(fileId: 1), previewRepresentations: [], videoThumbnails: [], immediateThumbnailData: nil, mimeType: "application/octet-stream", size: 10, attributes: attributes, alternativeRepresentations: [])
    }

    func testMusicFileIsFoundAfterOtherAttributes() {
        XCTAssertTrue(file([.FileName(fileName: "a.mp3"), .Audio(isVoice: false, duration: 5, title: nil, performer: nil, waveform: nil)]).isMusicFile)
        XCTAssertFalse(file([.FileName(fileName: "a.ogg"), .Audio(isVoice: true, duration: 5, title: nil, performer: nil, waveform: nil)]).isMusicFile)
        XCTAssertFalse(file([.FileName(fileName: "a.bin")]).isMusicFile)
    }

    func testVideoGridNeedsTheThumbnailUntilTheFrameIsComplete() {
        let frame = Data([1, 2])
        XCTAssertTrue(prefetchNeedsThumbnail(.init(Data([3]), nil, true)))
        XCTAssertTrue(prefetchNeedsThumbnail(.init(Data([3]), frame, false)))
        XCTAssertFalse(prefetchNeedsThumbnail(.init(Data([3]), frame, true)))
    }

    func testMediaRequestsBoundTheSizeAndOnlyKeyCompleteImages() throws {
        for size: CGFloat in [0.5, 8192.5, .nan, .infinity] {
            XCTAssertNil(mediaImageOptions(maxPixelSize: size, identity: nil, complete: true, transform: false))
        }
        let partial = try XCTUnwrap(mediaImageOptions(maxPixelSize: 120.9, identity: "frame", complete: false, transform: false))
        XCTAssertEqual(partial.maxPixelSize, 120)
        XCTAssertTrue(partial.incremental)
        XCTAssertNil(partial.sourceIdentity)
        XCTAssertEqual(mediaImageOptions(maxPixelSize: 120.9, identity: "frame", complete: true, transform: false)?.sourceIdentity, "frame")
    }

    func testSilentVideoIsFoundAfterOtherAttributes() {
        XCTAssertTrue(file([.FileName(fileName: "a.mp4"), .Video(duration: 5, size: PixelDimensions(width: 100, height: 100), flags: [.isSilent], preloadSize: nil, coverTime: nil, videoCodec: nil)]).hasNoSound)
        XCTAssertFalse(file([.FileName(fileName: "a.mp4"), .Video(duration: 5, size: PixelDimensions(width: 100, height: 100), flags: [], preloadSize: nil, coverTime: nil, videoCodec: nil)]).hasNoSound)
    }
}
