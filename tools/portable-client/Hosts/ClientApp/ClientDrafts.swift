import Foundation
import Postbox
import SwiftSignalKit
import TelegramCore

struct ClientDraft: Equatable {
    var text = ""
    var entities: [MessageTextEntity] = []
    var reply: EngineMessageReplySubject?

    var isEmpty: Bool { reply == nil && text.allSatisfy(\.isWhitespace) }
}

extension ClientDraft {
    init(_ state: StoredPeerChatInterfaceState?) {
        guard let input = state.flatMap({ _internal_decodeStoredChatInterfaceState(state: $0) })?.synchronizeableInputState else {
            self.init()
            return
        }
        self.init(text: input.text, entities: input.entities, reply: input.replySubject)
    }
}

final class ClientDrafts {
    private let account: Account
    private let engine: TelegramEngine
    private let view = MetaDisposable()
    private var known: [PeerId: ClientDraft] = [:]
    private var writing: [PeerId: Int] = [:]
    private(set) static var pending = 0

    init(_ account: Account, engine: TelegramEngine) { (self.account, self.engine) = (account, engine) }

    deinit { view.dispose() }

    var isWriting: Bool { !writing.isEmpty }

    func watch(_ peerId: PeerId, _ changed: @escaping (ClientDraft, ClientDraft) -> Void) {
        let key = PostboxViewKey.chatInterfaceState(peerId: peerId)
        view.set((account.postbox.combinedView(keys: [key]) |> deliverOnMainQueue).start(next: { [weak self] views in
            guard let self, self.writing[peerId] == nil else { return }
            let old = self.known[peerId] ?? ClientDraft(), new = ClientDraft((views.views[key] as? ChatInterfaceStateView)?.value)
            guard old != new else { return }
            self.known[peerId] = new
            changed(old, new)
        }))
    }

    func write(_ peerId: PeerId, _ draft: ClientDraft) {
        let old = known[peerId] ?? ClientDraft()
        guard old != draft, !old.isEmpty || !draft.isEmpty else { return }
        known[peerId] = draft.isEmpty ? ClientDraft() : draft
        writing[peerId, default: 0] += 1
        Self.pending += 1
        let input = draft.isEmpty ? nil : SynchronizeableChatInputState(replySubject: draft.reply, text: draft.text, entities: draft.entities, timestamp: Int32(Date().timeIntervalSince1970),
                                                                        textSelection: nil, messageEffectId: nil, suggestedPost: nil)
        let peers = engine.peers
        let stored = peers.getOpaqueChatInterfaceState(peerId: peerId, threadId: nil) |> mapToSignal { old in
            peers.setOpaqueChatInterfaceState(peerId: peerId, threadId: nil, state: OpaqueChatInterfaceState(
                opaqueData: old?.opaqueData, historyScrollMessageIndex: old?.historyScrollMessageIndex, mediaDraftState: old?.mediaDraftState, synchronizeableInputState: input))
        }
        _ = (stored |> deliverOnMainQueue).start(completed: { [weak self] in
            Self.pending -= 1
            guard let self, let count = self.writing[peerId] else { return }
            self.writing[peerId] = count > 1 ? count - 1 : nil
        })
    }
}
