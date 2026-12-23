#if DEBUG
import Foundation

enum DevInspectorExchange {
    static let pathCapacity = 104
    static let bufferSize = 16 * 1024
    static let chunkSize = 64 * 1024

    static func address(_ path: String) -> Data? {
        let bytes = path.utf8
        guard !bytes.isEmpty, bytes.count < pathCapacity, !bytes.contains(0) else { return nil }
        var address = Data([UInt8(2 + bytes.count), 1])
        address.append(contentsOf: bytes)
        address.count = 2 + pathCapacity
        return address
    }

    static func info(socket: String, token: String, process: Int) throws -> Data {
        let body: [String: Any] = ["socket": socket, "token": token, "pid": process, "version": 1]
        return try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
    }

    static func receive(_ read: (inout [UInt8]) -> Int) -> Data {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: bufferSize)
        while data.count <= DevInspectorRequest.maxSize {
            let count = read(&buffer)
            if count <= 0 { break }
            data.append(contentsOf: buffer[..<count])
            if buffer[count - 1] == 0x0A { break }
        }
        return data
    }

    static func answer(_ data: Data, token: String, inputAllowed: Bool, handler: (DevInspectorRequest, @escaping (Data) -> Void) -> Void, reply: @escaping (Data) -> Void) {
        switch DevInspectorRequest.parse(data, token: token, inputAllowed: inputAllowed) {
        case let .failure(error): reply(DevInspectorResponse.failure(error))
        case let .success(request): handler(request, reply)
        }
    }

    static func send(_ data: Data, write: ([UInt8]) -> Int, interrupted: () -> Bool) -> Bool {
        var remaining = data
        while !remaining.isEmpty {
            let sent = write(Array(remaining.prefix(chunkSize)))
            if sent < 0 && interrupted() { continue }
            guard sent > 0 else { return false }
            remaining = remaining.dropFirst(sent)
        }
        return true
    }
}
#endif
