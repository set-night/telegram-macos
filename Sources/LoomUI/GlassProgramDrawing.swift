import LoomGeometry
import LoomCore

extension GlassProgramOutline {
    init?(_ path: CGPath, rect: CGRect, scale: Double) {
        guard #available(macOS 10.14, *) else { return nil }
        var steps: [MetalGlassPathSDF.Step] = []
        path.applyWithBlock { element in
            let e = element.pointee
            func p(_ i: Int) -> [Double] { [Double(e.points[i].x), Double(e.points[i].y)] }
            switch e.type {
            case .moveToPoint: steps.append(.move(p(0)))
            case .addLineToPoint: steps.append(.line(p(0)))
            case .addQuadCurveToPoint: steps.append(.quad(p(0), p(1)))
            case .addCurveToPoint: steps.append(.cubic(p(0), p(1), p(2)))
            case .closeSubpath: steps.append(.close)
            @unknown default: break
            }
        }
        let box = path.boundingBoxOfPath
        self.init(steps: steps, box: Self.list(box), rect: Self.list(rect)) { width, height in
            Self.coverage(path, rect: rect, scale: scale, width: width, height: height)
        }
    }

    static func list(_ r: CGRect) -> [Double] { [Double(r.minX), Double(r.minY), Double(r.width), Double(r.height)] }

    private static func coverage(_ path: CGPath, rect: CGRect, scale: Double, width: Int, height: Int) -> [UInt8]? {
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return nil }
        context.setShouldAntialias(true)
        context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        context.translateBy(x: -rect.minX, y: -rect.minY)
        context.addPath(path)
        context.setFillColor(gray: 1, alpha: 1)
        context.fillPath()
        return context.loomCoverage
    }
}

extension CGContext {
    var loomCoverage: [UInt8]? {
        guard bytesPerRow == width, let data = makeImage()?.dataProvider?.data as Data? else { return nil }
        return GlassProgramPixels.leading(width * height, of: data)
    }
}

@available(macOS 10.14, *)
extension LoomMetalGlassPipelines {
    func program(_ builder: GlassProgramBuilder, plan: LoomMetalGlassGroup.Plan, press: [GlassProgramPress], lensed: (() -> GlassProgramContent?)?) -> Bool {
        let scale = plan.scene.scale
        var shape = GlassProgramShape.analytic
        if let path = plan.sdfPath {
            guard let outline = GlassProgramOutline(path, rect: plan.sdfRect, scale: scale) else { return false }
            shape = .path(outline, dark: plan.sdfDark)
        } else if !plan.sdfGroup.isEmpty {
            let members = GlassProgramMember.all(plan.sdfGroup.map { ($0.rounded, GlassProgramOutline.list($0.rect)) }) { index in
                GlassProgramOutline(plan.sdfGroup[index].path, rect: plan.sdfGroup[index].rect, scale: scale)
            }
            guard let members else { return false }
            shape = .group(members, rect: GlassProgramOutline.list(plan.sdfRect), smoothness: plan.sdfSmoothness, clamp: plan.sdfClamp)
        }
        var content: GlassProgramContent?
        if let lensed {
            guard let made = lensed() else { return false }
            content = made
        }
        return builder.glass(GlassProgramGlass(plan: plan.core, shape: shape, content: content, press: press))
    }
}
