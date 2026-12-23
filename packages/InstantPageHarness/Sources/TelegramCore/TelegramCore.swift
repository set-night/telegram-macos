import Foundation
import Postbox
import SwiftSignalKit
public final class TelegramMediaResource { public init() {} }
public final class TelegramMediaFile: Media { public let id: MediaId?, fileId: MediaId, resource = TelegramMediaResource(), duration: Double? = 1; public init(_ id: Int64) { fileId = MediaId(namespace: 0, id: id); self.id = fileId } }
public final class InstantPage: Equatable {
    public let blocks: [Int], isComplete: Bool
    public init(blocks: [Int], media: [MediaId: Media], isComplete: Bool, rtl: Bool, url: String, views: Int32?) { (self.blocks, self.isComplete) = (blocks, isComplete) }
    public func _parse() -> InstantPage { self }
    public static func == (a: InstantPage, b: InstantPage) -> Bool { a === b }
}
public struct TelegramMediaWebpageLoadedContent: Equatable {
    public let url: String, title: String?, websiteName: String?, instantPage: InstantPage?
    public init(url: String, title: String?, websiteName: String?, instantPage: InstantPage?) { (self.url, self.title, self.websiteName, self.instantPage) = (url, title, websiteName, instantPage) }
}
public enum TelegramMediaWebpageContent: Equatable { case Pending(Int32, String?), Loaded(TelegramMediaWebpageLoadedContent) }
public final class TelegramMediaWebpage: Media, Equatable {
    public let webpageId: MediaId, content: TelegramMediaWebpageContent
    public var id: MediaId? { webpageId }
    public init(webpageId: MediaId, content: TelegramMediaWebpageContent) { (self.webpageId, self.content) = (webpageId, content) }
    public static func == (a: TelegramMediaWebpage, b: TelegramMediaWebpage) -> Bool { a.webpageId == b.webpageId && a.content == b.content }
}
public struct EngineMediaResource {
    public struct ResourceData { public let isComplete: Bool, storagePath: String }
    public init(_ resource: TelegramMediaResource) {}
}
public final class TelegramEngine {
    public final class Resources { public func data(resource: EngineMediaResource) -> Signal<EngineMediaResource.ResourceData, NoError> { .never() } }
    public let resources = Resources()
    public init() {}
}
public final class Account { public init() {} }
