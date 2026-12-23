import Postbox
public struct IVReadState: Codable, Equatable { public let blockId: Int32, blockOffset: Int32; public init(blockId: Int32, blockOffset: Int32) { (self.blockId, self.blockOffset) = (blockId, blockOffset) } }
public struct InstantViewAppearance: Equatable {
    public let fontSerif: Bool, state: [MediaId: IVReadState]
    public static var defaultSettings: InstantViewAppearance { .init(fontSerif: false, state: [:]) }
    public init(fontSerif: Bool, state: [MediaId: IVReadState]) { (self.fontSerif, self.state) = (fontSerif, state) }
}
