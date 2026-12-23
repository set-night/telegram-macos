import Foundation
import Postbox
import SwiftSignalKit
import TelegramCore

struct ClientDraft: Equatable {
    var text = ""
    var reply: MessageId?

    init(text: String = "", reply: MessageId? = nil) { (self.text, self.reply) = (text, reply) }

    init(_ state: StoredPeerChatInterfaceState?) {
        let input = state.flatMap { _internal_decodeStoredChatInterfaceState(state: $0) }?.synchronizeableInputState
        (text, reply) = (input?.text ?? "", input?.replySubject?.messageId)
    }
}

final class ClientDrafts {
    private let account: Account
    private let engine: TelegramEngine
    private let view = MetaDisposable()
    private var known: [PeerId: ClientDraft] = [:]
    private var writing: [PeerId: Int] = [:]
    private var seen = 0

    init(_ account: Account, engine: TelegramEngine) { (self.account, self.engine) = (account, engine) }

    deinit { view.dispose() }

    var isWriting: Bool { !writing.isEmpty }

    func watch(_ peerId: PeerId, _ changed: @escaping (ClientDraft, ClientDraft, Message?) -> Void) {
        let key = PostboxViewKey.chatInterfaceState(peerId: peerId), postbox = account.postbox
        seen += 1
        view.set((postbox.combinedView(keys: [key]) |> deliverOnMainQueue).start(next: { [weak self] views in
            guard let self else { return }
            let draft = ClientDraft((views.views[key] as? ChatInterfaceStateView)?.value)
            self.seen += 1
            guard let reply = draft.reply else { return self.accept(peerId, draft, nil, changed) }
            let turn = self.seen
            _ = (postbox.transaction { $0.getMessage(reply) } |> deliverOnMainQueue).start(next: { [weak self] in
                if self?.seen == turn { self?.accept(peerId, draft, $0, changed) }
            })
        }))
    }

    private func accept(_ peerId: PeerId, _ draft: ClientDraft, _ reply: Message?, _ changed: (ClientDraft, ClientDraft, Message?) -> Void) {
        let old = known[peerId] ?? ClientDraft()
        guard writing[peerId] == nil, old != draft else { return }
        known[peerId] = draft
        changed(old, draft, reply)
    }

    func write(_ peerId: PeerId, _ draft: ClientDraft) {
        guard known[peerId] ?? ClientDraft() != draft else { return }
        known[peerId] = draft
        writing[peerId, default: 0] += 1
        let input = draft == ClientDraft() ? nil : SynchronizeableChatInputState(
            replySubject: draft.reply.map { EngineMessageReplySubject(messageId: $0, quote: nil, innerSubject: nil) }, text: draft.text, entities: [], timestamp: Int32(Date().timeIntervalSince1970),
            textSelection: nil, messageEffectId: nil, suggestedPost: nil)
        let peers = engine.peers
        let stored = peers.getOpaqueChatInterfaceState(peerId: peerId, threadId: nil) |> mapToSignal { old in
            peers.setOpaqueChatInterfaceState(peerId: peerId, threadId: nil, state: OpaqueChatInterfaceState(
                opaqueData: old?.opaqueData, historyScrollMessageIndex: old?.historyScrollMessageIndex, mediaDraftState: old?.mediaDraftState, synchronizeableInputState: input))
        }
        _ = (stored |> deliverOnMainQueue).start(completed: { [weak self] in
            guard let self, let count = self.writing[peerId] else { return }
            self.writing[peerId] = count > 1 ? count - 1 : nil
        })
    }
}
