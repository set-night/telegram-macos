#if DEBUG
import XCTest
@testable import LoomTools

final class DevInspectorProtocolTests: XCTestCase {
    private let token = "0123abcd"

    private func parse(_ text: String, inputAllowed: Bool = false) -> Result<DevInspectorRequest, DevInspectorError> {
        DevInspectorRequest.parse(Data(text.utf8), token: token, inputAllowed: inputAllowed)
    }

    private func error(_ text: String, inputAllowed: Bool = false) -> DevInspectorError? {
        if case let .failure(error) = parse(text, inputAllowed: inputAllowed) { return error }
        return nil
    }

    private func object(_ data: Data) throws -> [String: Any] {
        XCTAssertEqual(data.last, 0x0A)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testRequestIsCheckedInOrder() {
        for text in ["", "ping", "[1]", "\"ping\"", #"{"token":"0123abcd","cmd":"ping""#] { XCTAssertEqual(error(text), .malformed, text) }
        for sent in ["", #""token":7,"#, #""token":"","#, #""token":"0123abce","#, #""token":"1123abcd","#, #""token":"0123abcd0","#, #""token":"0123ab","#] {
            XCTAssertEqual(error("{\(sent)\"cmd\":\"nonsense\"}"), .unauthorized, "a wrong token learns nothing about commands: \(sent)")
        }
        XCTAssertEqual(error(#"{"token":"0123abcd"}"#), .malformed)
        XCTAssertEqual(error(#"{"token":"0123abcd","cmd":3}"#), .malformed)
        XCTAssertEqual(error(#"{"token":"0123abcd","cmd":"nonsense"}"#), .unknownCommand("nonsense"))
        XCTAssertNil(error(#"{"token":"0123abcd","cmd":"ping"}"# + "\n"))
    }

    func testAnEmptyTokenNeverMatches() {
        XCTAssertFalse(DevInspectorToken.matches("", ""))
        XCTAssertTrue(DevInspectorToken.matches("é", "é"))
        XCTAssertFalse(DevInspectorToken.matches("e", "é"))
        let made = DevInspectorToken.generate()
        XCTAssertEqual(made.count, 64)
        XCTAssertTrue(made.allSatisfy { "0123456789abcdef".contains($0) })
        XCTAssertNotEqual(made, DevInspectorToken.generate())
    }

    func testOnlyInputCommandsNeedPermission() {
        let input: Set<DevInspectorCommand> = [.click, .key, .type, .scroll, .fling]
        for command in DevInspectorCommand.allCases {
            let text = "{\"token\":\"0123abcd\",\"cmd\":\"\(command.rawValue)\"}"
            XCTAssertEqual(error(text), input.contains(command) ? .inputDisabled : nil, command.rawValue)
            XCTAssertNil(error(text, inputAllowed: true), command.rawValue)
        }
    }

    func testArgumentsAreReadFromNumbersAndText() throws {
        let text = #"{"token":"0123abcd","cmd":"wait","n":3,"d":2.5,"s":"7","half":"0.5","empty":"","yes":true,"one":"1","no":false,"at":[10,-2.5],"bad":[1],"words":["a","b"]}"#
        let request = try parse(text).get()
        XCTAssertEqual(request.command, .wait)
        XCTAssertNil(request.args["token"])
        XCTAssertNil(request.args["cmd"])
        XCTAssertEqual(request.args.count, 11)
        XCTAssertEqual(request.string("n"), "3")
        XCTAssertEqual(request.string("s"), "7")
        XCTAssertNil(request.string("empty"))
        XCTAssertNil(request.string("missing"))
        XCTAssertEqual(request.int("n"), 3)
        XCTAssertEqual(request.int("d"), 2)
        XCTAssertEqual(request.int("s"), 7)
        XCTAssertNil(request.int("half"))
        XCTAssertEqual(request.double("d"), 2.5)
        XCTAssertEqual(request.double("half"), 0.5)
        XCTAssertNil(request.double("at"))
        XCTAssertTrue(request.bool("yes"))
        XCTAssertTrue(request.bool("one"))
        XCTAssertFalse(request.bool("no"))
        XCTAssertFalse(request.bool("s"))
        XCTAssertFalse(request.bool("missing"))
        XCTAssertEqual(request.point("at"), CGPoint(x: 10, y: -2.5))
        XCTAssertNil(request.point("bad"))
        XCTAssertNil(request.point("words"))
    }

    func testResponsesAreOneLineEach() throws {
        let ok = try object(DevInspectorResponse.ok(["title": "a\nb", "ok": false]))
        XCTAssertEqual(ok["ok"] as? Bool, true)
        XCTAssertEqual(ok["title"] as? String, "a\nb")
        XCTAssertEqual(DevInspectorResponse.ok(["title": "a\nb"]).filter { $0 == 0x0A }.count, 1)
        let failure = try object(DevInspectorResponse.failure(.notFound("Window 3")))
        XCTAssertEqual(failure["ok"] as? Bool, false)
        XCTAssertEqual(failure["error"] as? String, "not_found")
        XCTAssertEqual(failure["message"] as? String, "Window 3 not found.")
    }

    func testAnswerRunsTheHandlerOnlyForValidRequests() throws {
        var handled: [DevInspectorCommand] = [], replies: [Data] = []
        func answer(_ text: String, inputAllowed: Bool = false) {
            DevInspectorExchange.answer(Data(text.utf8), token: token, inputAllowed: inputAllowed, handler: { request, reply in
                handled.append(request.command)
                reply(DevInspectorResponse.ok(["cmd": request.command.rawValue]))
            }, reply: { replies.append($0) })
        }
        answer(#"{"token":"wrong","cmd":"ping"}"#)
        answer(#"{"token":"0123abcd","cmd":"click"}"#)
        XCTAssertEqual(handled, [])
        XCTAssertEqual(replies, [DevInspectorResponse.failure(.unauthorized), DevInspectorResponse.failure(.inputDisabled)])
        answer(#"{"token":"0123abcd","cmd":"click"}"#, inputAllowed: true)
        answer(#"{"token":"0123abcd","cmd":"tree"}"#)
        XCTAssertEqual(handled, [.click, .tree])
        XCTAssertEqual(try object(replies[3])["cmd"] as? String, "tree")
        XCTAssertEqual(replies.count, 4)
    }
}

final class DevInspectorExchangeTests: XCTestCase {
    private func receive(_ parts: [[UInt8]], end: Int = 0) -> (data: Data, reads: Int) {
        var parts = parts[...], reads = 0
        let data = DevInspectorExchange.receive { buffer in
            reads += 1
            XCTAssertEqual(buffer.count, DevInspectorExchange.bufferSize)
            guard let part = parts.popFirst() else { return end }
            buffer.replaceSubrange(0..<part.count, with: part)
            return part.count
        }
        return (data, reads)
    }

    func testAddressHoldsLengthFamilyAndPath() throws {
        let address = try XCTUnwrap(DevInspectorExchange.address("/tmp/é"))
        XCTAssertEqual(address.count, 106)
        XCTAssertEqual(Array(address.prefix(10)), [9, 1] + Array("/tmp/é".utf8) + [0])
        XCTAssertTrue(address.dropFirst(9).allSatisfy { $0 == 0 })
        XCTAssertEqual(DevInspectorExchange.address(String(repeating: "a", count: 103))?.suffix(2), Data([97, 0]), "the path ends with a zero")
        for path in ["", "/tmp/a\0b", String(repeating: "a", count: 104), String(repeating: "é", count: 52)] { XCTAssertNil(DevInspectorExchange.address(path)) }
    }

    func testInfoNamesTheSocketAndItsToken() throws {
        let info = try DevInspectorExchange.info(socket: "/tmp/s", token: "ab", process: 42)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: info) as? [String: Any])
        XCTAssertEqual(object.keys.sorted(), ["pid", "socket", "token", "version"])
        XCTAssertEqual(object["socket"] as? String, "/tmp/s")
        XCTAssertEqual(object["token"] as? String, "ab")
        XCTAssertEqual(object["pid"] as? Int, 42)
        XCTAssertEqual(object["version"] as? Int, 1)
    }

    func testARequestEndsWithItsLine() {
        let line = receive([Array("{\"a\"".utf8), Array(":1}\n".utf8), Array("more".utf8)])
        XCTAssertEqual(String(decoding: line.data, as: UTF8.self), "{\"a\":1}\n")
        XCTAssertEqual(line.reads, 2)
        XCTAssertEqual(receive([Array("a\nb".utf8), Array("c\n".utf8)]).data, Data("a\nbc\n".utf8), "only a line feed at the end of a read ends it")
        for end in [0, -1] {
            let cut = receive([Array("half".utf8)], end: end)
            XCTAssertEqual(cut.data, Data("half".utf8))
            XCTAssertEqual(cut.reads, 2)
        }
        XCTAssertEqual(receive([]).data, Data())
    }

    func testARequestWithoutEndStopsAtTheLimit() {
        let part = [UInt8](repeating: 97, count: DevInspectorExchange.bufferSize)
        let long = receive(Array(repeating: part, count: 100))
        XCTAssertEqual(long.reads, 65)
        XCTAssertEqual(long.data.count, DevInspectorRequest.maxSize + part.count)
        guard case .failure(.malformed) = DevInspectorRequest.parse(long.data, token: "a", inputAllowed: true) else { return XCTFail("too long to parse") }
    }

    func testResponsesAreSentCompletely() {
        let data = Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        var random = SystemRandomNumberGenerator()
        for _ in 0..<20 {
            var sent = Data(), interrupted = false, retries = 0
            let done = DevInspectorExchange.send(data, write: { chunk in
                XCTAssertLessThanOrEqual(chunk.count, DevInspectorExchange.chunkSize)
                interrupted = Int.random(in: 0..<4, using: &random) == 0
                if interrupted { return -1 }
                let count = Int.random(in: 1...chunk.count, using: &random)
                sent.append(contentsOf: chunk[..<count])
                return count
            }, interrupted: {
                retries += 1
                return interrupted
            })
            XCTAssertTrue(done)
            XCTAssertEqual(sent, data)
            XCTAssertLessThan(retries, 10_000)
        }
        XCTAssertTrue(DevInspectorExchange.send(Data(), write: { _ in -1 }, interrupted: { false }))
    }

    func testSendingStopsWhenTheOtherSideIsGone() {
        for result in [0, -1] {
            var writes = 0
            XCTAssertFalse(DevInspectorExchange.send(Data(count: 100_000), write: { chunk in
                writes += 1
                return writes == 1 ? chunk.count : result
            }, interrupted: { result == 0 }))
            XCTAssertEqual(writes, 2)
        }
    }
}
#endif
