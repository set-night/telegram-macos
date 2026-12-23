import Foundation
import LoomCompiler
import LoomCore
import LoomGeometry
@testable import LoomUI
import XCTest

private struct Random: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func chance(_ p: Double) -> Bool { Double.random(in: 0..<1, using: &self) < p }
    mutating func pick<T>(_ a: [T]) -> T { a.randomElement(using: &self)! }
}

private final class Measurer: TextMeasurer {
    func measureText(_ element: Element, maxWidth: CGFloat) -> CGSize { .zero }
    func imageSize(_ element: Element) -> CGSize { .zero }
}

final class SurfaceSideTests: XCTestCase {
    private func record(_ random: inout Random, _ fields: [(String, [String])], _ p: Double) -> String {
        var out: [String] = []
        for (name, values) in fields where random.chance(p) { out.append("\(name): \(random.pick(values))") }
        return out.joined(separator: ", ")
    }

    private let numbers = ["0", "1", "-1", "0.5", "3", "40", "1000", "\"nan\"", "\"inf\"", "\"wide\"", "-90", "7.25"]

    private func particles(_ random: inout Random) -> String {
        let names = ["birthRate", "lifetime", "lifetimeRange", "velocity", "velocityRange", "direction", "emissionRange", "spin", "spinRange", "scale", "scaleRange", "scaleSpeed", "alphaSpeed", "alphaRange", "colorRange", "xAcceleration", "yAcceleration", "size"]
        var fields = names.map { name in (name, numbers.filter { v in name != "size" || !["\"nan\"", "\"inf\"", "1000"].contains(v) }) }
        fields += [("image", ["\"\"", "\"star\"", "\"tone\""]), ("color", ["\"red\"", "\"#00ff0080\"", "\"accent\"", "null", "3"])]
        var all = fields + ["x", "y", "width", "height"].map { ($0, numbers) }
        all += [("playing", ["true", "false"]), ("style", ["\"spoiler\"", "\"spoiler\"", "\"plain\""]), ("stationary", ["true", "false"]), ("revealed", ["true", "false"]),
                ("shape", ["\"circle\"", "\"line\""]), ("mode", ["\"outline\""]), ("renderMode", ["\"additive\""]), ("duration", ["0", "0.001", "0.3", "2", "5000", "-2", "\"inf\""]),
                ("engine", ["\"spritekit\"", "\"ca\""]), ("colors", ["[]", "[\"red\"]", "[\"red\", \"blue\"]", "[\"a\", \"b\", \"c\", \"d\", \"e\"]", "range(65)", "3"]),
                ("times", ["[0]", "[0.5, 0.2]", "[0, 0.9, 0.3, 2, \"x\"]", "[0.1, 0.1, 0.1, 0.1, 0.1]"])]
        var text = record(&random, all, 0.3)
        if random.chance(0.3) {
            let cells = (0..<Int.random(in: 0...3, using: &random)).map { _ in
                let body = record(&random, fields.map { ("\"\($0.0)\"", $0.1) }, 0.3)
                return "[" + (body.isEmpty ? ":" : body) + "]"
            }
            text += (text.isEmpty ? "" : ", ") + "cells: [\(cells.joined(separator: ", "))]"
        }
        return text.isEmpty ? "birthRate: 2" : text
    }

    private func element(_ random: inout Random) -> Element? {
        let kind = random.pick(["Rect()", "Rect()", "Particles(\(particles(&random)))", "Particles(\"fire.sks\")", "Particles(\"tone\", \(particles(&random)))", "Scene3D {}", "Image(\"photo\")"])
        var source = kind + ".frame(width: \(random.pick(["20", "100", "33.5"])), height: \(random.pick(["10", "50"])))"
        if random.chance(0.4), !kind.hasPrefix("Particles") { source += ".particles(\(particles(&random)))" }
        if random.chance(0.7) {
            let fields = [("material", ["\"window\"", "\"light\"", "\"dark\"", "\"popover\"", "\"menu\"", "\"glass\"", "\"titlebar\"", "\"hudWindow\"", "\"ultraDark\""]), ("appearance", ["\"dark\"", "\"light\"", "\"x\""]),
                          ("followsWindow", ["true", "true", "false"]), ("blending", ["\"behindWindow\"", "\"x\""]), ("tint", ["\"red\"", "\"clear\"", "null"]), ("edge", ["\"material\"", "\"layer\"", "\"template\""]),
                          ("blur", numbers), ("value", numbers), ("saturation", numbers), ("brightness", numbers)]
            var text = record(&random, Array(fields[1...]), 0.35)
            if random.chance(0.75) { text = "material: \(random.pick(fields[0].1))" + (text.isEmpty ? "" : ", " + text) }
            source += ".backdrop(\(text.isEmpty ? "blur: 4" : text))"
        }
        if random.chance(0.4) { source += ".cornerRadius(\(random.pick(["0", "8", "200"])))" }
        if random.chance(0.4) { source += ".blend(\"\(random.pick(["plusL", "multiply", "sourceOut", "colorBurn", "none", "screenBlendMode"]))\")" }
        if random.chance(0.3) { source += ".sampling(\"\(random.pick(["nearest", "trilinear", "linear"]))\")" }
        if random.chance(0.3) { source += ".speed(\(random.pick(["0", "2", "-1", "400", "0.5"])))" }
        if random.chance(0.3) { source += ".timeOffset(\(random.pick(["0", "2", "-1"])))" }
        if random.chance(0.3) { source += ".beginTime(\(random.pick(["0", "2", "-1", "9999"])))" }
        if random.chance(0.3) { source += ".scrub(\(random.pick(["0", "0.25", "7", "-3"])))" }
        if random.chance(0.3) { source += ".keyframes(opacity: [0, 1], duration: \(random.pick(["1", "3"])))" }
        if random.chance(0.3) { source += ".transform(perspective: \(random.pick(["0", "300", "-4"])))" }
        if random.chance(0.3) { source += ".mask(image: \"\(random.pick(["tone", "star"]))\")" }
        if random.chance(0.2) { source += ".replicate(count: \(random.pick(["3", "99999"])), x: 4, rotation: 10, scale: 0.5)" }
        guard let document = try? LoomCompiler.compile("ZStack { \(source).id(\"fx\") }") else { failed.append(source); return nil }
        let session = LoomLayoutSession(document: document, measurer: Measurer(), trust: .app)
        _ = session.layout(in: CGSize(width: 300, height: 300))
        var match: Element?
        session.runtime.root.forEachDescendant { if $0.style.id == "fx" { match = $0 } }
        kept.append(session)
        return match
    }

    private var kept: [LoomLayoutSession] = []
    private var failed: [String] = []

    func testSide() throws {
        var random = Random(state: 11)
        let elements = (0..<1500).compactMap { _ in element(&random) }
        var trace = "elements \(elements.count) failed \(failed.count) \(failed.prefix(3))\n"
        var kinds: [String: Int] = [:]
        for run in 0..<250 {
            var random = Random(state: UInt64(run))
            let view = LoomView(), renderer = view.renderer
            let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
            renderer.hostView = view
            renderer.trust = random.pick([.app, .app, .untrusted])
            renderer.effectBudget = random.chance(0.25) ? .plugin : nil
            Stand.reduced = random.chance(0.15)
            SpoilerDust.behaves = random.chance(0.7)
            Stand.uncapturable = Set((0..<60).filter { _ in random.chance(0.25) })
            LoomMaterialTemplates.missing = .init()
            LoomMaterialTemplates.cache = .init()
            LoomMaterialTemplates.fills = .init()
            var layers = (0..<4).map { _ in LoomLayer() }
            for step in 0..<40 {
                Stand.now += 0.25
                let l = random.pick(layers), e = random.pick(elements)
                let old = Stand.log.count
                let action = Int.random(in: 0..<16, using: &random)
                switch action {
                case 0: renderer.resetSurface(l)
                case 1: renderer.setWindowInactive(random.chance(0.5))
                case 2:
                    renderer.theme.isDark.toggle()
                    renderer.themeGeneration += 1
                case 3: view.userActions += 1
                case 4: renderer.dustFrozen.toggle()
                case 5:
                    window.isKeyWindow = random.chance(0.3)
                    window.isMainWindow = random.chance(0.5)
                    window.canBecomeKey = random.chance(0.8)
                    NSApplication.shared.isActive = random.chance(0.5)
                    view.window = random.chance(0.9) ? window : nil
                    view.syncWindowMaterials()
                case 6: LoomMaterialWarmup.warm(random.pick(["light", "window", "x"]), dark: random.chance(0.5), behindWindow: random.chance(0.3))
                case 7: layers[random.pick([0, 1, 2, 3])] = LoomLayer()
                default:
                    l.frame = e.frame
                    l.cornerRadius = e.style.cornerRadius
                    l.maskedCorners = random.pick([LoomCornerRadii.all, CACornerMask(rawValue: 3)])
                    l.contentsScale = random.pick([1, 2])
                    l.mask = random.chance(0.4) ? LoomPathLayer() : nil
                    l.animating = random.chance(0.5)
                    l.curve = random.chance(0.6) ? LoomCurve(kind: .timing("linear"), duration: 0.5, delay: 0) : nil
                    l.owner = e
                    if random.chance(0.2) { l.hosted = Hosted(layer: CALayer()) }
                    renderer.applySurface(l, e)
                    kinds["\(e.kind)", default: 0] += 1
                }
                trace += "== \(run).\(step) \(action) \(renderer.windowInactive) \(renderer.followingMaterials.count) \(renderer.particleEmitters.count)\n"
                trace += Stand.log[old...].joined(separator: "\n") + "\n" + l.dump()
                if let m = l.surface?.material { trace += "\(m.key.map { "\($0)" } ?? "-") \(m.followsWindow) \(String(describing: m.activeTint)) \(String(describing: m.inactiveTint)) \(m.scaledShapeMask)\n".replacingOccurrences(of: "SurfaceNew.", with: "").replacingOccurrences(of: "LoomUI.", with: "") }
                if let surface = l.surface { trace += "\(surface.isEmpty) \(surface.blend) \(surface.sampling) \(surface.beginTime) \(surface.hostChanged)\n" }
                if step % 8 == 0 {
                    l.shadowOpacity = random.pick([0, 0.5])
                    l.shadowColor = random.chance(0.8) ? LoomTheme.rgb(0x112233, 0.5) : nil
                    l.shadowOffset = CGSize(width: 1, height: -2)
                    l.masksToBounds = random.chance(0.5)
                    let parent = CALayer()
                    parent.frame = CGRect(x: 0, y: 0, width: random.pick([50, 9000]), height: 40)
                    parent.mask = CALayer()
                    parent.addSublayer(l)
                    struct Host: LoomLayerHost { var hasPendingUpdate: Bool { false }; func updateNow() {}; let size: CGSize; let scale: CGFloat; let layer: CALayer }
                    trace += "\(LoomLayerSnapshot.image(of: Host(size: parent.bounds.size, scale: 2, layer: parent))?.tag ?? "no picture")\n"
                    trace += "\(LoomLayerSnapshot.image(of: parent)?.tag ?? "no picture")\n"
                    l.removeFromSuperlayer()
                    l.shadowOpacity = 0
                    l.masksToBounds = false
                }
            }
        }
        trace += "\(kinds.sorted { $0.key < $1.key })\n"
        let folder = FileManager.default.temporaryDirectory, other = folder.appendingPathComponent("surface-old.txt")
        try trace.write(to: folder.appendingPathComponent("surface-new.txt"), atomically: true, encoding: .utf8)
        guard let before = try? String(contentsOf: other, encoding: .utf8) else { return print("SURFACE first side new: \(trace.utf8.count) bytes, \(trace.prefix(400))") }
        let a = before.split(separator: "\n"), b = trace.split(separator: "\n")
        for (i, pair) in zip(a, b).enumerated() where pair.0 != pair.1 {
            XCTFail("line \(i)\nerror: old \(pair.0.prefix(1500))\nerror: new \(pair.1.prefix(1500))")
            break
        }
        XCTAssertEqual(a.count, b.count)
        print("error: SURFACE compared \(a.count) lines, \(trace.utf8.count) bytes, \(b.last ?? "") \(b.first ?? "")")
    }
}
