import AppKit
import CoreText
import IOSurface
import PlatformServices
import Vision
import XCTest
@testable import DocumentServer
@testable import DocumentXPC

@available(macOS 14.0, *)
final class R04SubjectVisionTests: XCTestCase {
    func testBlankImageConsumesRealRequestAndReturnsNoSubject() throws {
        let displayP3 = try XCTUnwrap(CGColorSpace(name: CGColorSpace.displayP3))
        let image = try makeTestImage(width: 600, height: 400, space: displayP3, bgra: false) { context in
            context.setFillColor(CGColor(gray: 0.5, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 600, height: 400))
        }
        let received = expectation(description: "headless document reply")
        let service = ObservedService(DocumentService.headless(.documentRecognition)) { message, reply in
            defer { received.fulfill() }
            do {
                let request = try XCTUnwrap(DocumentRequest(message, as: DocumentOperation.liftSubject.id))
                XCTAssertEqual(request.copyData(), Data([1]) + Data((CGColorSpace.displayP3 as String).utf8))
                XCTAssertEqual(request.surface?.width, image.width)
                XCTAssertEqual(request.surface?.height, image.height)
                let result = try reply.get()
                XCTAssertTrue(result.data.isEmpty)
                XCTAssertTrue(result.attachments.isEmpty)
            } catch {
                XCTFail("The service failed to handle an empty scene: \(error)")
            }
        }
        let client = DocumentClient(recognition: { service }) { DocumentService.headless() }
        let actual: DocumentLiftedSubject? = awaitCallback("blank subject reply", timeout: 60) { done in
            client.liftSubject(image: image, point: nil, completion: done)
        }
        wait(for: [received], timeout: 1)
        XCTAssertNil(actual)
    }

    func testDeviceRGBAndDisplayP3RoundTrip() throws {
        let srgb = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let displayP3 = try XCTUnwrap(CGColorSpace(name: CGColorSpace.displayP3))
        let fixtures = [
            ("device RGB / BGRA", CGColorSpaceCreateDeviceRGB(), true, Data([0])),
            ("Display P3 / RGBA", displayP3, false, Data([1]) + Data((CGColorSpace.displayP3 as String).utf8)),
        ]
        let font = try XCTUnwrap(NSFont(name: "Apple Color Emoji", size: 300))
        let subjects: [(String, CGFloat)] = [("🐶", 350), ("🍎", 1050)]
        for (name, space, bgra, wireColor) in fixtures {
            let image = try makeTestImage(width: 1400, height: 800, space: space, bgra: bgra) { context in
                context.setFillColor(CGColor(srgbRed: 0.93, green: 0.93, blue: 0.9, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: 1400, height: 800))
                for (emoji, centerX) in subjects {
                    let line = CTLineCreateWithAttributedString(NSAttributedString(string: emoji, attributes: [.font: font]))
                    context.textPosition = .zero
                    let bounds = CTLineGetImageBounds(line, context)
                    context.textPosition = CGPoint(x: centerX - bounds.midX, y: 400 - bounds.midY)
                    CTLineDraw(line, context)
                }
            }
            XCTAssertTrue(CFEqual(try XCTUnwrap(image.colorSpace), space), name)
            let point = CGPoint(x: 0.75, y: 0.5)
            let result = DocumentSubjectLifting.lift(image: image, point: point).flatMap { $0 }
            if result == nil {
                let diagnostic = VNGenerateForegroundInstanceMaskRequest()
                let handler = VNImageRequestHandler(cgImage: image, options: [:])
                do {
                    try handler.perform([diagnostic])
                    print("R04 \(name): Vision instances \(diagnostic.results?.first?.allInstances.count ?? 0)")
                } catch {
                    print("R04 \(name): Vision diagnostic \(error)")
                }
            }
            let direct = try XCTUnwrap(result,
                                       "\(name): native Vision produced no subject")
            let expectedImage = try XCTUnwrap(DocumentLimits.image(direct.surface, colorSpace: srgb))
            let expectedPixels = try normalizeRGBA(expectedImage, space: srgb)
            XCTAssertGreaterThan(direct.subject.rect.minX, 0.5, name)
            XCTAssertTrue(stride(from: 3, to: expectedPixels.count, by: 4).contains { expectedPixels[$0] > 8 }, name)

            let received = expectation(description: "\(name): real helper reply")
            let service = ObservedService(DocumentService.headless(.documentRecognition)) { message, reply in
                defer { received.fulfill() }
                do {
                    let request = try XCTUnwrap(DocumentRequest(message, as: DocumentOperation.liftSubject.id))
                    XCTAssertEqual(request.copyData(), wireColor, name)
                    XCTAssertNotNil(request.surface, name)
                    let (metadata, surface) = try XCTUnwrap(DocumentReply.picture(try reply.get()))
                    let subject = try XCTUnwrap(DocumentWire.decode(DocumentSubject.self, data: metadata))
                    XCTAssertEqual(subject.rect, direct.subject.rect, name)
                    XCTAssertEqual(surface.pixelFormat, 0x52474241, name)
                    XCTAssertEqual(surface.width, expectedImage.width, name)
                    XCTAssertEqual(surface.height, expectedImage.height, name)
                } catch {
                    XCTFail("\(name): helper failed to return a native subject: \(error)")
                }
            }
            let documents = DocumentService.headless()
            let client = DocumentClient(recognition: { service }) { documents }
            let actual: DocumentLiftedSubject? = awaitCallback(name, timeout: 60) { done in
                client.liftSubject(image: image, point: point, completion: done)
            }
            wait(for: [received], timeout: 1)
            let lifted = try XCTUnwrap(actual, name)
            XCTAssertEqual(lifted.rect, direct.subject.rect, name)
            XCTAssertEqual(lifted.image.width, expectedImage.width, name)
            XCTAssertEqual(lifted.image.height, expectedImage.height, name)
            XCTAssertTrue(CFEqual(try XCTUnwrap(lifted.image.colorSpace), srgb), name)
            XCTAssertEqual(try normalizeRGBA(lifted.image, space: srgb), expectedPixels, name)
            print("R04 \(name): \(lifted.image.width)x\(lifted.image.height), \(expectedPixels.count) RGBA bytes match Vision")
        }
    }
}

private final class ObservedService: IsolatedService {
    typealias Reply = Result<IsolatedMessage, IsolatedServiceError>
    private let service: IsolatedService
    private let inspect: (IsolatedMessage, Reply) -> Void

    init(_ service: IsolatedService, inspect: @escaping (IsolatedMessage, Reply) -> Void) {
        self.service = service
        self.inspect = inspect
    }

    var frameSurface: IsolatedFrameSurface.Type? { service.frameSurface }

    func submit(_ operation: IsolatedOperationID, message: IsolatedMessage, timeout: TimeInterval, priority: IsolatedRequestPriority,
                progress: ((Double) -> Void)?, completion: @escaping (Reply) -> Void) -> IsolatedRequestHandle {
        service.submit(operation, message: message, timeout: timeout, priority: priority, progress: progress) { [inspect] reply in
            if operation == DocumentOperation.liftSubject.id {
                inspect(message, reply)
            }
            completion(reply)
        }
    }

    func lease(onLoss: @escaping () -> Void) -> IsolatedLease { service.lease(onLoss: onLoss) }
    func endIfIdle() { service.endIfIdle() }
    func post(_ message: IsolatedMessage) { service.post(message) }
    func receive(_ handler: @escaping (IsolatedMessage) -> Bool) { service.receive(handler) }
    func holdPriority(_ held: Bool) { service.holdPriority(held) }
}
