import Foundation

extension RadialProgressModel {
    func frames(from time: Double, reduceMotion: Bool) -> [RadialFrame] {
        let ends = [flowTrack?.end, ring.progressTrack?.end, ring.alphaTrack?.end, morphTrack?.end, swapTrack?.end, horizon].compactMap { $0 }.filter { $0 > time }
        var model = self
        model.advance(to: time)
        var out = [RadialFrame(model, at: time, reduceMotion: reduceMotion)]
        for end in Set(ends).sorted() {
            model.advance(to: end)
            out.append(RadialFrame(model, at: end, reduceMotion: reduceMotion))
        }
        return out
    }

    func frame(at time: Double, reduceMotion: Bool) -> RadialFrame {
        var model = self
        model.advance(to: time)
        return RadialFrame(model, at: time, reduceMotion: reduceMotion)
    }
}

struct RadialRotation: Equatable {
    static let turn = Double(2 * CGFloat.pi / RadialProgressModel.rotationSpeed)

    let begin: Double
    let from: CGFloat
    let length: Double

    var isEndless: Bool { !length.isFinite }

    init?(_ frames: [RadialFrame]) {
        guard let index = frames.lastIndex(where: \.rotating) else { return nil }
        let frame = frames[index]
        begin = frame.rotationBegin
        from = frame.rotationFrom
        length = index == frames.count - 1 ? .infinity : frames[index + 1].time - begin
    }
}

struct RadialPlayback {
    enum Update: Equatable { case tick, draw(ticks: Bool) }

    let horizon: Double

    func update(at time: Double, animated: Bool, relayout: Bool, drawn: Bool) -> Update {
        horizon > time && !relayout && animated && drawn ? .tick : .draw(ticks: horizon > time)
    }

    func ends(at time: Double) -> Bool { time >= horizon }
    func shown(at time: Double) -> Double { min(time, horizon) }
}

extension RadialRingKey {
    enum Mask: Equatable { case show, remove, keep }

    var layered: (key: RadialRingKey, opacity: CGFloat) {
        alpha > 0 && alpha < 1 ? (RadialRingKey(alpha: 1, progress: progress), alpha) : (self, 1)
    }

    func mask(resting: Bool, shown: Bool) -> Mask {
        if resting, alpha <= 0 { return .remove }
        return alpha > 0 || shown ? .show : .keep
    }
}
