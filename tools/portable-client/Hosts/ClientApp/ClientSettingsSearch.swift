import Foundation
import LoomCore
import Postbox
import SwiftSignalKit
import TelegramCore

final class ClientSettingsSearch {
    enum Route: Equatable {
        case page(String, [String: Value])
        case rule(String)
        case password, account, proxy, support, questions

        init?(_ value: Value, pages: Set<String>) {
            guard let route = value.fields else { return nil }
            func text(_ name: String) -> String { route[name]?.asString ?? "" }
            switch text("kind") {
            case "screen" where pages.contains(text("screen")): self = .page(text("screen"), ["focus": .string(text("focus"))])
            case "category" where pages.contains("settings.notificationcategory"):
                self = .page("settings.notificationcategory", ["category": .string(text("category")), "stories": .bool(text("category") == "stories"), "focus": .string(text("focus"))])
            case "selective": self = .rule(text("rule"))
            case "twoStep": self = .password
            case "addAccount": self = .account
            case "proxy": self = .proxy
            case "support": self = .support
            case "faq": self = .questions
            default: return nil
            }
        }
    }

    private struct Visit: Codable {}

    private static let missing: Set<String> = ["messagePreviews", "tone", "includeChannels", "unreadCountCategory", "allAccounts"]

    private static let visits = applicationSpecificOrderedItemListCollectionId(0)

    private let postbox: Postbox
    private let entries: [Value]
    private let routes: [String: Route]

    init(_ app: ClientApp, postbox: Postbox, pages: Set<String>) {
        self.postbox = postbox
        var entries: [Value] = [], routes: [String: Route] = [:]
        do {
            let catalog = try app.screen("settings.search.match", libraries: { _ in })
            catalog.send("catalog", [["canAddAccount": true, "proxyKinds": [], "languages": []]])
            for entry in catalog.value("entries").asList ?? [] {
                guard let id = entry.fields?["id"]?.asString, let route = Route(entry.fields?["route"] ?? .null, pages: pages) else { continue }
                if case let .page("settings.notifications", state) = route, let focus = state["focus"]?.asString, Self.missing.contains(focus) { continue }
                entries.append(entry)
                routes[id] = route
            }
        } catch {
            Log.warn("\(error)")
        }
        (self.entries, self.routes) = (entries, routes)
    }

    func catalog(_ mode: String) -> Signal<Value, NoError> {
        guard mode != "off" else { return .single(.null) }
        let items = Value.list(entries)
        guard mode == "recent" else { return .single(["items": items, "faq": [], "recentIds": .null]) }
        let key = PostboxViewKey.orderedItemList(id: Self.visits)
        return postbox.combinedView(keys: [key]) |> map { views in
            let visited = (views.views[key] as? OrderedItemListView)?.items ?? []
            return ["items": items, "faq": [], "recentIds": .list(visited.map { .string(String(Self.id($0.id))) })]
        }
    }

    func visit(_ id: String) -> Route? {
        guard let route = routes[id], let number = Int64(id) else { return nil }
        let _ = postbox.transaction { transaction in
            guard let contents = CodableEntry(Visit()) else { return }
            transaction.addOrMoveToFirstPositionOrderedItemListItem(collectionId: Self.visits, item: OrderedItemListEntry(id: Self.key(number), contents: contents), removeTailIfCountExceeds: 100)
        }.start()
        return route
    }

    func forget() { let _ = postbox.transaction { $0.replaceOrderedItemListItems(collectionId: Self.visits, items: []) }.start() }

    private static func key(_ id: Int64) -> MemoryBuffer { MemoryBuffer(data: Data((0 ..< 8).map { UInt8(truncatingIfNeeded: id >> ($0 * 8)) })) }

    private static func id(_ key: MemoryBuffer) -> Int64 { key.makeData().prefix(8).reversed().reduce(0) { $0 << 8 | Int64($1) } }

    static func words(_ text: String) -> [Value] {
        text.folding(options: .diacriticInsensitive, locale: nil).lowercased().split { !$0.isLetter && !$0.isNumber }.map { .list($0.utf16.map { .int(Int($0)) }) }
    }
}
