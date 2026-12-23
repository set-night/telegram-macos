import Foundation
import InAppSettings
import PlatformServices
import Postbox
import SwiftSignalKit
import TelegramContext
import TelegramCore

public final class InputSources {
    private let _inputSource = Promise<[String]>(["en"])
    private let input: @Sendable () -> PlatformInput
    private let observation: PlatformObservation

    public convenience init() {
        self.init(center: .default) { Platform.current.input }
    }

    init(center: NotificationCenter, input: @escaping @Sendable () -> PlatformInput) {
        self.input = input
        let token = center.addObserver(forName: input().keyboardSelectionDidChange, object: nil, queue: nil) { [weak _inputSource] _ in
            _inputSource?.set(.single(input().keyboardLanguages.uniqueElements))
        }
        observation = PlatformBlockObservation { center.removeObserver(token) }
    }

    public var value: Signal<[String], NoError> {
        _inputSource.set(deferred { [input] in .single([input().keyboardLocale]) } |> runOn(.mainQueue()))
        return _inputSource.get() |> distinctUntilChanged
    }

    public func searchEmoji(postbox _: Postbox, engine: TelegramEngine, sharedContext: any SharedAccountContextProtocol, query: String, completeMatch: Bool, checkPrediction: Bool) -> Signal<[String], NoError> {
        combineLatest(value, baseAppSettings(accountManager: sharedContext.accountManager)) |> mapToSignal { sources, settings in
            guard settings.predictEmoji || !checkPrediction else { return .single([]) }
            let query = normalizedEmojiKeywordQuery(query)
            let emojis = query.emojis
            if !emojis.isEmpty, emojis.joined() == query.filter({ !$0.isWhitespace }) {
                return .single(emojis.uniqueElements)
            }
            return searchEmojiKeywordMatches(query: query, languageCodes: sources, completeMatch: completeMatch) { language, query, completeMatch in
                engine.stickers.searchEmojiKeywords(inputLanguageCode: language, query: query, completeMatch: completeMatch) |> map {
                    $0.map { EmojiKeywordSearchEntry(keyword: $0.keyword, emoticons: $0.emoticons) }
                }
            } |> map { $0.isEmpty ? emojis : $0 }
        }
    }
}
