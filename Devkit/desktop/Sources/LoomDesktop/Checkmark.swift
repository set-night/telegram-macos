import Foundation
import LoomCore

final class Checkmark {
    var timeline = LoomCheckboxTimeline()
}

extension Painter {
    func checkmark(_ e: Element, _ c: Canvas, _ rect: CGRect, _ radii: Radii) {
        let s = e.style
        guard !s.checkmark.isEmpty, rect.width > 0, rect.height > 0 else { return }
        let mark = e.renderObject as? Checkmark ?? Checkmark()
        e.renderObject = mark
        mark.timeline.select(s.value != 0, at: time)
        let pose = mark.timeline.pose(at: time)
        if mark.timeline.isRunning(at: time) { again(1.0 / 60) }
        guard pose.opacity > 0 else { return }
        let pivot = LoomCheckboxMotionPlan.pivot(imageSize: images.size(s.checkmark) ?? rect.size, scale: CGFloat(images.bitmapScale))
        let x = Double(rect.midX + pivot.x), y = Double(rect.midY + pivot.y)
        var canvas = c
        canvas.alpha *= pose.opacity
        canvas.t = Affine.translation(-x, -y).then(.scale(pose.scale, pose.scale)).then(.translation(x, y)).then(c.t)
        draw(s.checkmark, canvas, rect, radii, mode: s.contentMode, current: palette.ink(e.effectiveForeground, "text"), tint: palette.ink(s.tint))
    }
}
