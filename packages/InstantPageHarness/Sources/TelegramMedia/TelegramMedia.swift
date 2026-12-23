import AVFoundation
import AppKit
import Postbox
import RangeSet
import SwiftSignalKit
import TelegramContext
import TelegramCore
public struct AVGifData: Equatable {
    public let path: String
    public static func dataFrom(_ path: String?) -> AVGifData? { path.map { AVGifData(path: $0) } }
}
public final class GIFPlayerSurface {
    private let sampleLayer = AVSampleBufferDisplayLayer()
    public var layer: AVSampleBufferDisplayLayer { sampleLayer }
    public init() {}
    public func allowImmediateRetry() {}
    public func set(data: AVGifData?) {}
}
public enum APState { case waiting, stoped, fetching, playing(Double, Double, Double), paused(Double, Double, Double) }
public struct APStatus { public var generationTimestamp = 0.0, timestamp = 0.0, baseRate = 1.0, seekId = 0 }
public final class APSingleWrapper { public init(resource: TelegramMediaResource, name: String?, performer: String?, duration: Double?, id: AnyHashable, file: TelegramMediaFile? = nil) {} }
public struct APEntry { public func isEqual(to wrapper: APSingleWrapper) -> Bool { true } }
public final class APSongItem { public let entry = APEntry(), duration: Double? = 1, state = APState.waiting, status = APStatus() }
public struct APPlaybackState { public enum Status { case playing, paused }; public var status = Status.paused }
public protocol APDelegate: AnyObject {
    func songDidChanged(song: APSongItem, for controller: APController, animated: Bool)
    func songDidChangedState(song: APSongItem, for controller: APController, animated: Bool)
    func songDidStopPlaying(song: APSongItem, for controller: APController, animated: Bool)
    func playerDidChangedTimebase(song: APSongItem, for controller: APController, animated: Bool)
    func audioDidCompleteQueue(for controller: APController, animated: Bool)
}
final class Weak<T: AnyObject> { private weak var _value: T?; var value: T? { _value }; init(_ value: T) { _value = value } }
public class APController: NSResponder {
    private var listeners: [Weak<AnyObject>] = []
    public var listenerCount: Int { listeners.filter { $0.value != nil }.count }
    public var bufferingStatus: Signal<(RangeSet<Int64>, Int64)?, NoError> { .never() }
    public let currentSong: APSongItem? = APSongItem(), state = APPlaybackState()
    public func playOrPause() -> Bool { true }
    public func set(trackProgress: Float) -> Bool { true }
    public func start() {}
    public func cleanup() {}
    public func finishQueue() { for listener in listeners { guard let delegate = listener.value as? APDelegate else { continue }; delegate.audioDidCompleteQueue(for: self, animated: true) } }
    public func add(listener: APDelegate) {
        listeners.removeAll { $0.value == nil }
        if !listeners.contains(where: { $0.value === listener }) { listeners.append(Weak(listener)) }
    }
    public func remove(listener: APDelegate) { listeners.removeAll { $0.value == nil || $0.value === listener } }
}
public final class APSingleResourceController: APController {
    public init(context: any AccountContextProtocol, wrapper: APSingleWrapper, streamable: Bool, instantView: Bool) { super.init() }
    required init?(coder: NSCoder) { nil }
}
