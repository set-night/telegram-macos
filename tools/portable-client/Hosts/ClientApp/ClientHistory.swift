import CLoomHost
import Foundation
import LoomCore
import Postbox
import SwiftSignalKit
import TelegramCore

struct ClientChatHeader {
    var title = ""
    var status = ""
    var typing = ""
    var writable = true
    var attachable = false
    var photosBanned = false
    var filesBanned = false
    var isSlow = false
    var muted = false
    var isAway = false
    var unread = 0
}

protocol ClientHistoryDelegate: AnyObject {
    func history(_ history: ClientHistory, header: ClientChatHeader)
    func history(_ history: ClientHistory, open peerId: PeerId)
    func history(_ history: ClientHistory, menu message: Message, album: [MessageId])
    func history(_ history: ClientHistory, press file: ClientItem)
    func history(_ history: ClientHistory, visit link: String)
    func history(_ history: ClientHistory, command text: String)
}

final class ClientHistory {
    private enum Goal { case bottom, unread, message(MessageId) }

    private static let page = 60

    let peerId: PeerId
    let screen: Screen
    let labels: ClientLabels
    private let account: Account
    private let engine: TelegramEngine
    private let cache = ClientRows()
    private let media: ClientMedia
    private let avatars: ClientAvatars
    private var clock = ""
    private var rings: [Double] = []
    private let view = MetaDisposable()
    private let disposables = DisposableSet()
    private weak var delegate: ClientHistoryDelegate?
    private var entries: [MessageHistoryEntry] = []
    private(set) var rows: [ClientRow] = []
    private var messages: [Int: MessageId] = [:]
    private var header = ClientChatHeader()
    private var width: CGFloat = 0
    private var read: MessageIndex?
    private var unread: MessageIndex?
    private var opened = false
    private var earlier: MessageIndex?
    private var later: MessageIndex?
    private var loading = true
    private let isQuiet: Bool
    var isLoading: Bool { loading }
    var count: Int { rows.count }
    private var goal: Goal? = .unread
    private var mark: (key: Int, start: Double)?
    private var typing: ClientTimer?

    init(_ app: ClientApp, account: Account, peerId: PeerId, media: ClientMedia, avatars: ClientAvatars, delegate: ClientHistoryDelegate) throws {
        (self.media, self.avatars, isQuiet) = (media, avatars, app.isWalking)
        self.account = account
        self.peerId = peerId
        self.delegate = delegate
        engine = TelegramEngine(account: account)
        labels = ClientLabels(app.strings, account: account.peerId)
        let cache = cache
        screen = try app.screen("chat.history.list.drawn", background: "#cfdfe9|#0e1621", libraries: { libraries in
            libraries.implement("app.rowData") { cache.value($0.first?.asInt ?? 0) }
        })
        media.changed = { [weak self] in
            self?.layout()
            self?.advance()
        }
        media.advanced = { [weak self] in self?.advance() }
        screen.draw { [weak screen] name, canvas, rect in media.draw(name, canvas, rect, on: screen) || avatars.draw(name, canvas, rect, on: screen) }
        screen.resized = { [weak self] size in
            guard let self, abs(size.width - self.width) > 0.5 else { return }
            self.width = size.width
            self.layout()
        }
        screen.settled = { [weak self] in self?.settle() ?? false }
        screen.tapped = { [weak self] in self?.tap($0) }
        screen.emitted = { [weak self] name, arguments in
            guard arguments.count > 1, let key = arguments[0].asInt ?? arguments[0].asString.flatMap({ Int($0) }) else { return false }
            if name.hasPrefix("chatAudio") {
                if let item = self?.message(key).flatMap(media.item) { self?.control(item, name == "chatAudio" ? nil : arguments) }
                return true
            }
            guard name == "drawnRow" else { return false }
            guard let self, arguments[1].asString == "menu", let (message, album) = self.pressed(key) else { return true }
            self.delegate?.history(self, menu: message, album: album)
            return true
        }
        screen.opened = { [weak self] in self?.visit($0) }
        let labels = labels
        disposables.add((account.postbox.peerView(id: peerId) |> deliverOnMainQueue).start(next: { [weak self] view in
            self?.header.title = labels.title(peerViewMainPeer(view))
            self?.header.status = labels.status(view)
            self?.header.writable = peerViewMainPeer(view).map { canSendMessagesToPeer(EnginePeer($0)) } ?? false
            self?.header.attachable = peerId.namespace != Namespaces.Peer.SecretChat
            self?.header.photosBanned = Self.isBanned(peerViewMainPeer(view), .banSendPhotos)
            self?.header.filesBanned = Self.isBanned(peerViewMainPeer(view), .banSendFiles)
            self?.header.isSlow = (peerViewMainPeer(view) as? TelegramChannel)?.isRestrictedBySlowmode ?? false
            self?.header.muted = (view.notificationSettings as? TelegramPeerNotificationSettings)?.isMuted ?? false
            self?.present()
            let flags = (view.cachedData as? CachedUserData)?.flags ?? []
            self?.protect(flags.contains(.copyProtectionEnabled) || flags.contains(.myCopyProtectionEnabled))
        }))
        let postbox = account.postbox
        disposables.add((account.peerInputActivities(peerId: PeerActivitySpace(peerId: peerId, category: .global))
            |> mapToSignal { active in
                postbox.transaction { transaction in (transaction.getPeer(peerId), active.map { (transaction.getPeer($0.0), $0.1) }) }
            }
            |> deliverOnMainQueue).start(next: { [weak self] peer, active in
                self?.header.typing = labels.activity(active, group: labels.isGroup(peer))
                self?.present()
            }))
        disposables.add((engine.data.subscribe(TelegramEngine.EngineData.Item.Messages.PeerUnreadCount(id: peerId)) |> deliverOnMainQueue).start(next: { [weak self] count in
            self?.header.unread = count
            self?.present()
        }))
        disposables.add(engine.peers.fetchAndUpdateCachedPeerData(peerId: peerId).start())
        load(account.viewTracker.aroundMessageOfInterestHistoryViewForLocation(.peer(peerId: peerId, threadId: nil), count: Self.page))
    }

    deinit {
        view.dispose()
        disposables.dispose()
    }

    func message(_ id: MessageId) -> Message? { entries.first { $0.message.id == id }?.message }

    private func message(_ key: Int) -> Message? { messages[key].flatMap(message) }

    private func pressed(_ key: Int) -> (Message, [MessageId])? {
        let place = row(at: screen.pressedAt), part = place.flatMap { place in place.row.key == key ? place.row.parts.first { $0.frame.contains(place.local) } : nil }
        guard let message = part.map({ self.message($0.message) }) ?? self.message(key) else { return nil }
        return (message, part == nil ? rows.first { $0.key == key }?.messages ?? [message.id] : [message.id])
    }

    private func protect(_ active: Bool) {
        guard media.protected.contains(peerId) != active else { return }
        if active { media.protected.insert(peerId) } else { media.protected.remove(peerId) }
        layout()
        advance()
    }

    private static func isBanned(_ peer: Peer?, _ right: TelegramChatBannedRightsFlags) -> Bool {
        (peer as? TelegramChannel).map { $0.hasBannedPermission(right) != nil } ?? (peer as? TelegramGroup)?.hasBannedPermission(right) ?? false
    }

    private func present() { delegate?.history(self, header: header) }

    private func load(_ signal: Signal<(MessageHistoryView, ViewUpdateType, InitialMessageHistoryData?), NoError>) {
        loading = true
        view.set((signal |> deliverOnMainQueue).start(next: { [weak self] in self?.apply($0.0) }))
    }

    private func load(around index: MessageHistoryAnchorIndex) {
        load(account.viewTracker.aroundMessageHistoryViewForLocation(.peer(peerId: peerId, threadId: nil), index: index, anchorIndex: index, count: Self.page * 2, fixedCombinedReadStates: nil))
    }

    private func apply(_ view: MessageHistoryView) {
        loading = view.isLoading
        if view.isLoading, view.entries.isEmpty { return }
        (entries, earlier, later) = (view.entries, view.earlierId, view.laterId)
        let isFirst = !opened && !view.isLoading
        if isFirst {
            opened = true
            if let start = view.maxReadIndex, entries.contains(where: { $0.index > start && $0.message.effectivelyIncoming(account.peerId) }) { unread = start }
        }
        layout()
        advance()
        if isFirst { present() }
    }

    func send(_ text: String, _ entities: [MessageTextEntity] = [], reply: EngineMessageReplySubject?) {
        send([.message(text: text, attributes: entities.isEmpty ? [] : [TextEntitiesMessageAttribute(entities: entities)], inlineStickers: [:], mediaReference: nil, threadId: nil, replyToMessageId: reply, replyToStoryId: nil,
                       localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: [])])
    }

    func send(_ messages: [EnqueueMessage]) {
        type(false)
        unread = nil
        let _ = enqueueMessages(account: account, peerId: peerId, messages: messages).start()
        showLatest()
    }

    func showLatest() {
        goal = .bottom
        if later != nil || loading { load(around: .upperBound) }
        loom_host_redraw()
    }

    func forward(_ ids: [MessageId]) {
        let messages = ids.map { EnqueueMessage.forward(source: $0, threadId: nil, grouping: .auto, attributes: [], correlationId: nil) }
        let _ = enqueueMessages(account: account, peerId: peerId, messages: messages).start()
        showLatest()
    }

    func type(_ active: Bool) {
        guard peerId != account.peerId, active || typing != nil else { return }
        typing = active ? ClientTimer(4, repeats: false) { [weak self] in self?.type(false) } : nil
        account.updateLocalInputActivity(peerId: PeerActivitySpace(peerId: peerId, category: .global), activity: .typingText, isPresent: active)
    }

    func reveal(_ id: MessageId) {
        goal = .message(id)
        if message(id) != nil {
            loom_host_redraw()
        } else {
            load(account.viewTracker.aroundIdMessageHistoryViewForLocation(.peer(peerId: peerId, threadId: nil), count: Self.page, ignoreRelatedChats: false, messageId: id))
        }
    }

    var bubble: ClientBubble { ClientBubble(screen: screen, labels: labels, account: account.peerId, width: width, media: media, avatars: avatars) }

    private func control(_ item: ClientItem, _ scrub: [Value]?) {
        guard item.kind != .file else { return delegate?.history(self, press: item) ?? () }
        guard let scrub else { return media.toggle(item) }
        guard scrub.count > 2, scrub[2].isTruthy, let share = scrub[1].asDouble, let player = media.player, player.key == item.key, player.message == item.message else { return }
        player.seek(share)
    }

    private func advance() {
        let rings = rows.flatMap(\.uploads).map(media.uploads.share)
        if rings != self.rings { layout() }
        self.rings = rings
        var live: [ClientItem] = rows.flatMap(\.files)
        if let player = media.player, let item = message(player.message).flatMap(media.item) {
            if item.kind == .video {
                let clock = "\(player.state) \(labels.length(player.duration - player.position))"
                if clock != self.clock { layout() }
                self.clock = clock
            } else {
                live.append(item)
            }
        }
        let bubble = bubble
        screen.show(["live": .record(LoomRecord(Dictionary(live.map { ($0.row, bubble.live($0)) }) { $1 }))])
    }

    private func layout() {
        guard width > 0 else { return }
        let bubbles = bubble
        var made: [ClientRow] = [], day = -1, marked = unread == nil
        messages = [:]
        for run in runs() {
            let entry = entries[run.lowerBound], message = entry.message, date = Date(timeIntervalSince1970: Double(message.timestamp))
            let start = Int(Calendar.current.startOfDay(for: date).timeIntervalSince1970) / 3600
            if start != day {
                day = start
                made.append(bubbles.service(labels.heading(message.timestamp), key: 5_000_000_000 + start, kind: "date"))
            }
            if !marked, let unread, entries[run].last.map({ $0.index > unread }) == true, message.effectivelyIncoming(account.peerId) {
                marked = true
                made.append(bubbles.unread(key: Self.unreadKey))
            }
            for entry in entries[run] { messages[Int(entry.message.stableId)] = entry.message.id }
            if let text = labels.service(message) {
                var row = bubbles.service(text, key: Int(message.stableId), kind: "action")
                row.messages = [message.id]
                made.append(row)
            } else {
                var row = bubbles.row(Array(entries[run]), previous: run.lowerBound > 0 ? entries[run.lowerBound - 1].message : nil, next: run.upperBound < entries.count ? entries[run.upperBound].message : nil)
                while row.messages.count > 1, messages[row.key] != nil { row.key += 1 << 32 }
                messages[row.key] = row.captioned
                made.append(row)
            }
        }
        rows = made
        media.downloads.trim(made.flatMap(\.files).compactMap { $0.original?.resource })
        let shown = made.map { cache.row($0.key, $0.data, height: $0.height) }
        cache.trim(Set(made.map(\.key)))
        screen.show(["rows": .list(shown)])
    }

    private func runs() -> [Range<Int>] {
        var runs: [Range<Int>] = [], shape: Bool?
        for (index, entry) in entries.enumerated() {
            let item = entry.message.groupInfo == nil ? nil : media.item(entry.message), card = item.flatMap { $0.isFloating ? nil : $0.isCard }
            if let last = runs.last, let card, card == shape, entries[last.lowerBound].message.groupInfo == entry.message.groupInfo {
                runs[runs.count - 1] = last.lowerBound ..< index + 1
            } else {
                runs.append(index ..< index + 1)
            }
            shape = card
        }
        return runs
    }

    private static let unreadKey = 4_999_999_999
    private static let away: CGFloat = 60
    private static let shining = 1.0

    private lazy var list = screen.scroller

    private func top(_ list: Element) -> CGFloat { max(0, list.frame.height - rows.reduce(0) { $0 + $1.height.rounded(.up) }) - list.scrollOffset.y }

    func climb() -> Bool {
        guard earlier != nil, let list else { return false }
        list.scrollOffset.y = 0
        list.sticksToBottom = false
        loom_host_redraw()
        return true
    }

    private func settle() -> Bool {
        guard let list, !rows.isEmpty, list.contentSize.height > 0 else {
            place(away: false)
            return false
        }
        let moved = pursue(list)
        look(list)
        shine()
        place(away: later != nil || list.maxScrollOffset - list.scrollOffset.y > Self.away)
        return moved
    }

    private func place(away: Bool) {
        guard away != header.isAway else { return }
        header.isAway = away
        present()
    }

    private func pursue(_ list: Element) -> Bool {
        guard let goal, !loading || rows.count > 1 else { return false }
        func place(_ key: Int, _ share: CGFloat) -> Bool {
            guard let index = rows.firstIndex(where: { $0.key == key }) else { return false }
            let above = rows[..<index].reduce(0) { $0 + $1.height.rounded(.up) }
            let target = min(max(0, above - (list.frame.height - rows[index].height) * share), list.maxScrollOffset)
            list.scrollOffset.y = target
            list.sticksToBottom = target >= list.maxScrollOffset - 0.5
            return true
        }
        switch goal {
        case .bottom:
            guard later == nil else { return false }
            self.goal = nil
            list.scrollOffset.y = list.maxScrollOffset
            list.sticksToBottom = true
            return true
        case .unread:
            guard !loading else { return false }
            self.goal = nil
            return place(Self.unreadKey, 0.15)
        case let .message(id):
            guard let key = rows.first(where: { $0.messages.contains(id) })?.key else {
                if !loading { self.goal = nil }
                return false
            }
            self.goal = nil
            mark = (key, ProcessInfo.processInfo.systemUptime)
            return place(key, 0.5)
        }
    }

    private func shine() {
        guard let mark else { return }
        let share = (ProcessInfo.processInfo.systemUptime - mark.start) / Self.shining
        if share >= 1 { self.mark = nil }
        screen.show(["ix": share >= 1 ? [:] : .record(LoomRecord([String(mark.key): ["dx": 0, "dd": 0, "mh": .string("palette.focusAnimationColor@\(Self.glow(share))")]]))])
    }

    static func glow(_ share: Double) -> Double {
        let part = 1 - abs(2 * min(max(share, 0), 1) - 1)
        return (part * (1.4 - 0.4 * part) * 0.32 * 1000).rounded() / 1000
    }

    private func look(_ list: Element) {
        var y = top(list), last: MessageId?
        for row in rows {
            y += row.height.rounded(.up)
            if y > list.frame.height + 8 { break }
            last = row.messages.last ?? last
        }
        if let last, let index = entries.last(where: { $0.message.id == last })?.index { markRead(index) }
        guard !loading else { return }
        if earlier != nil, list.scrollOffset.y < 600, let first = entries.first?.index {
            loading = true
            DispatchQueue.main.async { [weak self] in self?.page(from: first) }
        } else if later != nil, list.maxScrollOffset - list.scrollOffset.y < 600, let last = entries.last?.index {
            loading = true
            DispatchQueue.main.async { [weak self] in self?.page(from: last) }
        }
    }

    private func page(from index: MessageIndex) {
        if case .bottom? = goal { return }
        load(around: .message(index))
    }

    private func markRead(_ index: MessageIndex) {
        guard !isQuiet, let last = entries.last(where: { $0.index <= index && $0.message.effectivelyIncoming(account.peerId) })?.index, read.map({ $0 < last }) ?? true else { return }
        read = last
        let _ = engine.messages.applyMaxReadIndexInteractively(index: last).start()
    }

    private func row(at point: CGPoint) -> (row: ClientRow, local: CGPoint)? {
        guard let list else { return nil }
        var y = top(list)
        for row in rows {
            let height = row.height.rounded(.up)
            if point.y >= y, point.y < y + height { return (row, CGPoint(x: point.x, y: point.y - y)) }
            y += height
        }
        return nil
    }

    private func tap(_ point: CGPoint) {
        guard let (row, local) = row(at: point), let region = row.regions.first(where: { $0.frame.contains(local) }) else { return }
        switch region.action {
        case let .message(id): id.peerId == peerId ? reveal(id) : delegate?.history(self, open: id.peerId)
        case let .peer(id): delegate?.history(self, open: id)
        case let .play(item): media.toggle(item)
        case let .press(item): delegate?.history(self, press: item)
        }
    }

    private func visit(_ link: String) {
        if link.hasPrefix(ClientLink.command) {
            delegate?.history(self, command: String(link.dropFirst(ClientLink.command.count)))
        } else {
            delegate?.history(self, visit: link)
        }
    }
}

extension Screen {
    var scroller: Element? {
        var found: Element?
        root.forEachDescendant { if found == nil, $0.kind == .scroll { found = $0 } }
        return found
    }
}

final class ClientRows {
    private var rows: [Int: (value: Value, revision: Int)] = [:]

    func value(_ key: Int) -> Value { rows[key]?.value ?? .null }

    func row(_ key: Int, _ value: Value, height: CGFloat) -> Value {
        let old = rows[key]
        let revision = old.map { $0.value == value ? $0.revision : $0.revision + 1 } ?? 0
        rows[key] = (value, revision)
        return ["k": .int(key), "r": .int(revision), "h": .int(Int(height.rounded(.up)))]
    }

    func trim(_ keys: Set<Int>) { rows = rows.filter { keys.contains($0.key) } }
}
