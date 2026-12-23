import Foundation
import LoomCore

extension Canvas {
    func waveform(_ s: ElementStyle, _ palette: Palette, _ rect: CGRect) {
        let unplayed = palette.ink(s.foreground, "accent"), outside = palette.ink(s.offTint) ?? unplayed, played = palette.ink(s.tint) ?? unplayed
        let trim = WaveformProgress.trim(min: s.minValue, max: s.maxValue), width = WaveformProgress.playedWidth(progress: CGFloat(s.progress ?? 0), trim: trim)
        let bars = WaveformBars.layout(s.peaks.asList ?? [], metrics: WaveformMetrics(s.bars), height: rect.height, width: rect.width, trim: trim)
        let c = moved(Double(rect.minX), Double(rect.minY), opacity: 1)
        for bar in bars { c.fill(bar.rect, Radii(Double(bar.radius)), bar.inside ? unplayed : outside) }
        let start = trim.lowerBound.isFinite ? trim.lowerBound : 0
        let heard = bars.filter { $0.inside && $0.rect.minX < start + width }
        guard width > 0, !heard.isEmpty else { return }
        c.clipping(CGRect(x: start, y: 0, width: width, height: rect.height), Radii()) { c in
            for bar in heard { c.fill(bar.rect, Radii(Double(bar.radius)), played) }
        }
    }
}
