public struct MediaId: Hashable, Codable { public let namespace: Int32, id: Int64; public init(namespace: Int32, id: Int64) { (self.namespace, self.id) = (namespace, id) } }
public struct PeerId: Hashable { public init() {} }
public struct MessageId: Hashable { public init() {} }
public protocol Media: AnyObject { var id: MediaId? { get } }
