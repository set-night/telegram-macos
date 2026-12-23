@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class ReplicateTests: XCTestCase {
    private let size = CGSize(width: 100, height: 100)

    private func places(_ fields: [String: Value], of point: CGPoint) throws -> [(x: Double, y: Double, opacity: Double, delay: Double)] {
        var places: [(x: Double, y: Double, opacity: Double, delay: Double)] = []
        try XCTUnwrap(Replicas(.record(LoomRecord(fields)))).forEach(in: size, on: Canvas()) { canvas, delay in
            let p = canvas.t.apply(Double(point.x), Double(point.y))
            places.append((p.x, p.y, canvas.alpha, delay))
        }
        return places
    }

    func testCopiesTurnAroundTheMiddleOfTheView() throws {
        let places = try places(["count": .int(4), "rotation": .double(90), "delay": .double(0.5), "opacity": .double(-0.25)], of: CGPoint(x: 50, y: 10))
        let expected = [(50.0, 10.0), (90, 50), (50, 90), (10, 50)]
        XCTAssertEqual(places.count, 4)
        for (place, point) in zip(places, expected) {
            XCTAssertEqual(place.x, point.0, accuracy: 1e-9)
            XCTAssertEqual(place.y, point.1, accuracy: 1e-9)
        }
        XCTAssertEqual(places.map(\.opacity), [1, 0.75, 0.5, 0.25])
        XCTAssertEqual(places.map(\.delay), [0, 0.5, 1, 1.5])
    }

    func testEveryCopyStartsFromThePreviousOne() throws {
        let places = try places(["count": .int(3), "x": .double(20), "scale": .double(0.5)], of: CGPoint(x: 70, y: 50))
        XCTAssertEqual(places.map(\.x), [70, 80, 85])
        XCTAssertEqual(try self.places(["count": .int(9), "opacity": .double(-0.5)], of: .zero).count, 2)
    }

    func testACopyTurnsBeforeItMoves() throws {
        let places = try places(["count": .int(2), "x": .double(20), "y": .double(10), "rotation": .double(90)], of: CGPoint(x: 70, y: 50))
        XCTAssertEqual(places[1].x, 70, accuracy: 1e-9)
        XCTAssertEqual(places[1].y, 80, accuracy: 1e-9)
    }

    func testAScreenLimitsItsCopies() throws {
        let stage = try Stage("ZStack { Image(\"dot\").frame(width: 10, height: 10) }.replicate(count: 10, x: 1)")
        var drawn = 0
        stage.painter.art = { _, _, _ in
            drawn += 1
            return true
        }
        stage.draw(0)
        XCTAssertEqual(drawn, 10)
        stage.painter.mostCopies = 4
        stage.draw(1)
        XCTAssertEqual(drawn, 14)
    }

    func testOnlyCopiesOnScreenAskForFrames() throws {
        func wake(_ copies: String, at x: Int) throws -> Double? {
            let dot = "Rect().fill(\"#ff0000\").frame(width: 10, height: 10).keyframes(x: [0, 10], duration: 1, repeat: true)"
            return try Stage("ZStack { \(dot) }.frame(width: 20, height: 20).replicate(\(copies)).offset(x: \(x))").draw(0.5)
        }
        XCTAssertNotNil(try wake("count: 2, x: 5", at: 0))
        XCTAssertNil(try wake("count: 2, x: 5", at: 300))
        XCTAssertNotNil(try wake("count: 2, x: 300", at: -300))
    }

    func testAGradientSeenThroughAPartKeepsItsColors() throws {
        let black = Ink(0, 0, 0), white = Ink(1, 1, 1)
        let whole = CGRect(x: 0, y: 0, width: 50, height: 100)
        for turn in [0.0, .pi / 2] {
            let shading = try XCTUnwrap(Shading(Gradient(stops: [(0, black), (1, white)], angle: 180), whole, on: .rotation(turn)))
            let part = Affine.rotation(turn).area(CGRect(x: 10, y: 25, width: 20, height: 50))
            let seen = try XCTUnwrap(shading.gradient(over: part, alpha: 0.5))
            XCTAssertEqual(seen.stops[0].at, -0.5, accuracy: 1e-9)
            XCTAssertEqual(seen.stops[1].at, 1.5, accuracy: 1e-9)
            XCTAssertEqual(seen.stops.map(\.ink.a), [0.5, 0.5])
            XCTAssertEqual(seen.angle, 180 + turn * 180 / .pi, accuracy: 1e-9)
        }
    }

    private func shot(_ body: String, wait: Double = 0.1) throws -> Data {
        let screen = try Screen(document: LoomCompiler.compile("ZStack(alignment: .topLeading) { \(body) }.frame(width: 100, height: 100)"), title: "", size: size, state: [:])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(try Desktop.run(screen, Options(["copies.loom", "--wait", String(wait), "--shot", file.path])))
        return try Data(contentsOf: file)
    }

    private func dot(_ x: Int) -> String { "Rect().fill(\"#ff0000\").frame(width: 10, height: 10).margin(leading: \(x), top: 20)" }

    func testMovedCopiesLookLikeSeparateViews() throws {
        let copies = try shot("ZStack(alignment: .topLeading) { \(dot(10)) }.frame(width: 100, height: 100).replicate(count: 3, x: 20)")
        XCTAssertEqual(copies, try shot([10, 30, 50].map(dot).joined(separator: "; ")))
        XCTAssertNotEqual(copies, try shot(dot(10)))
    }

    func testTheBackgroundOfAReplicatedViewIsDrawnOnce() throws {
        func plate(_ copies: String) -> String { "ZStack(alignment: .topLeading) { }.frame(width: 100, height: 100).background(\"#0000ff40\")\(copies)" }
        XCTAssertEqual(try shot(plate(".replicate(count: 5, opacity: -0.1)")), try shot(plate("")))
    }

    private final class Stage {
        let painter: Painter
        private let session: LoomLayoutSession

        init(_ body: String, state: String = "") throws {
            let images = try Images(icons: nil, media: nil), type = Typesetter(palette: try Palette(file: nil, name: "Day"), images: images)
            let document = try LoomCompiler.compile("\(state)\nZStack(alignment: .topLeading) { \(body) }.frame(width: 100, height: 100)")
            painter = Painter(type: type, images: images, document: document)
            session = LoomLayoutSession(document: document, measurer: type, visibleRowsOnly: true)
            draw(0)
        }

        @discardableResult
        func draw(_ time: Double, _ changes: [String: Value] = [:]) -> Double? {
            for (name, value) in changes { session.runtime.set(name, value) }
            let size = CGSize(width: 100, height: 100), root = session.layout(in: size)
            painter.time = time
            return painter.paint(root, size: size, background: .clear)
        }

        func masked() throws -> (mask: Element, canvas: Canvas, area: Area)? {
            func find(_ e: Element) -> Element? { e.style.mask.asString == "content" ? e : e.children.lazy.compactMap(find).first }
            return painter.maskedFill(try XCTUnwrap(find(session.runtime.root)), on: Canvas())
        }

        func look(lag: Double) throws -> Shown {
            func find(_ e: Element) -> Element? { e.style.keyframes != nil || e.kind == .rect ? e : e.children.lazy.compactMap(find).first }
            painter.lag = lag
            defer { painter.lag = 0 }
            return painter.shown(try XCTUnwrap(find(session.runtime.root))).look
        }
    }

    func testADelayMakesTheCopiesLag() throws {
        let stage = try Stage("ZStack { ZStack { Image(\"dot\").frame(width: 10, height: 10) }.frame(width: 40, height: 40).replicate(count: 2, delay: 0.1) }.frame(width: 100, height: 100).replicate(count: 2, delay: 0.5)")
        var lags: [Double] = []
        stage.painter.art = { [unowned painter = stage.painter] _, _, _ in
            lags.append(painter.lag)
            return true
        }
        stage.draw(0)
        XCTAssertEqual(lags, [0, 0.1, 0.5, 0.6])
        XCTAssertEqual(stage.painter.lag, 0)
    }

    func testADelayMakesTheKeyframesOfTheCopiesLag() throws {
        let stage = try Stage("ZStack(alignment: .topLeading) { Image(\"dot\").frame(width: 10, height: 10).keyframes(x: [0, 40], duration: 1, curve: \"linear\") }.frame(width: 100, height: 100).replicate(count: 3, delay: 0.25)")
        var places: [Double] = []
        stage.painter.art = { _, canvas, _ in
            places.append(canvas.t.tx)
            return true
        }
        func draw(_ time: Double) -> [Double] {
            places = []
            stage.draw(time)
            return places
        }
        for (time, expected) in [(0.1, [4, 0, 0]), (0.5, [20, 10, 0]), (0.75, [30, 20, 10])] as [(Double, [Double])] {
            for (place, x) in zip(draw(time), expected) { XCTAssertEqual(place, x, accuracy: 1e-9, "\(time)") }
            XCTAssertEqual(places.count, 3)
        }
    }

    func testADelayMakesTheStrokeOfTheCopiesLag() throws {
        let stage = try Stage(##"ZStack(alignment: .topLeading) { Path("M0 0 H10").border("#ff0000", 2).frame(width: 10, height: 10).keyframes(strokeStart: [0, 1], duration: 1, curve: "linear") }.frame(width: 100, height: 100).replicate(count: 2, delay: 0.25)"##)
        stage.draw(0.75)
        for (lag, start) in [(0.0, 0.75), (0.25, 0.5)] { XCTAssertEqual(try XCTUnwrap(stage.look(lag: lag).pathStroke).start, start, accuracy: 1e-9) }
    }

    func testADelayMakesTheColorsOfTheCopiesLag() throws {
        func stage(_ style: String) throws -> Stage {
            try Stage("ZStack(alignment: .topLeading) { Rect()\(style).frame(width: 10, height: 10) }.frame(width: 100, height: 100).replicate(count: 2, delay: 0.25)")
        }
        let filled = try stage(##".fill("#ffffff").keyframes(background: ["#000000", "#ff0000"], duration: 1, curve: "linear")"##)
        let graded = try stage(##".gradient(colors: ["#ffffff", "#ffffff"]).keyframes(gradientColors: [["#000000", "#000000"], ["#ff0000", "#0000ff"]], gradientStops: [[0, 0], [0, 1]], duration: 1, curve: "linear")"##)
        filled.draw(0.75)
        graded.draw(0.75)
        for (lag, part) in [(0.0, 0.75), (0.25, 0.5)] {
            XCTAssertEqual(try XCTUnwrap(filled.look(lag: lag).fill.ink).r, part, accuracy: 0.001)
            let look = try graded.look(lag: lag), inks = try XCTUnwrap(look.gradientColors)
            XCTAssertEqual(inks[0].r, part, accuracy: 0.001)
            XCTAssertEqual(inks[1].b, part, accuracy: 0.001)
            XCTAssertEqual(try XCTUnwrap(look.gradientStops)[1], part, accuracy: 0.001)
        }
        XCTAssertNotNil(filled.draw(1.1))
        XCTAssertNil(filled.draw(1.3))
    }

    func testStoppedKeyframesSettleInEveryCopyInTurn() throws {
        let stage = try Stage("ZStack(alignment: .topLeading) { Rect().keyframes(x: on ? [] : [0, 100], duration: 2, curve: \"linear\", settle: 0.5).frame(width: 10, height: 10) }.frame(width: 100, height: 100).replicate(count: 2, delay: 0.25)", state: "state on = false")
        stage.draw(0.5)
        stage.draw(1, ["on": .bool(true)])
        for (time, first, second) in [(1.0, 50.0, 37.5), (1.1, 40, 42.5), (1.35, 15, 40), (1.6, 0, 15)] {
            XCTAssertNotNil(stage.draw(time), "\(time)")
            XCTAssertEqual(try stage.look(lag: 0).turn.x, first, accuracy: 0.001, "\(time)")
            XCTAssertEqual(try stage.look(lag: 0.25).turn.x, second, accuracy: 0.001, "\(time)")
        }
        XCTAssertNil(stage.draw(1.8))
        XCTAssertEqual(try stage.look(lag: 0.25).turn.x, 0)
    }

    private func recolored(_ style: String) throws -> Stage {
        try Stage("ZStack(alignment: .topLeading) { Rect()\(style).animation(duration: 1, curve: \"linear\").frame(width: 10, height: 10) }.frame(width: 100, height: 100).replicate(count: 2, delay: 0.25)", state: "state on = false")
    }

    func testColorKeyframesAndAnimationsOfACopyLagOnce() throws {
        let stage = try recolored(##".fill("#ffffff").opacity(on ? 1 : 0.5).offset(x: on ? 40 : 0).keyframes(background: ["#000000", "#ff0000"], duration: 4, curve: "linear")"##)
        stage.draw(2, ["on": .bool(true)])
        stage.draw(2.5)
        for (lag, red, opacity, x) in [(0.0, 0.625, 0.75, 20.0), (0.25, 0.5625, 0.625, 10.0)] {
            let look = try stage.look(lag: lag)
            XCTAssertEqual(try XCTUnwrap(look.fill.ink).r, red, accuracy: 0.001)
            XCTAssertEqual(look.opacity, opacity, accuracy: 1e-9)
            XCTAssertEqual(look.turn.x, x, accuracy: 1e-9)
        }
    }

    func testColorKeyframesOfACopyHideTheAnimationOfItsColorUntilTheyEnd() throws {
        let stage = try recolored(##".fill(on ? "#00ff00" : "#ffffff").keyframes(background: ["#000000", "#ff0000"], duration: 2, curve: "linear")"##)
        stage.draw(1.5, ["on": .bool(true)])
        let frames: [(time: Double, first: (r: Double, g: Double), second: (r: Double, g: Double))] = [
            (1.75, (0.875, 0), (0.75, 0)),
            (2.125, (0.375, 1), (0.9375, 0)),
            (2.375, (0.125, 1), (0.375, 1)),
        ]
        for frame in frames {
            XCTAssertNotNil(stage.draw(frame.time))
            for (lag, expected) in [(0.0, frame.first), (0.25, frame.second)] {
                let ink = try XCTUnwrap(stage.look(lag: lag).fill.ink)
                XCTAssertEqual(ink.r, expected.r, accuracy: 0.001, "\(frame.time) \(lag)")
                XCTAssertEqual(ink.g, expected.g, accuracy: 0.001, "\(frame.time) \(lag)")
            }
        }
        XCTAssertNotNil(stage.draw(2.6))
        XCTAssertNil(stage.draw(2.8))
    }

    private func plate(_ x: Int) -> String { "Rect().fill(\"#ffffff\").frame(width: 30, height: 20).margin(leading: \(x), top: 10)" }

    private func ink(_ fill: String, _ shapes: String) -> String { "Rect()\(fill).frame(width: 100, height: 100).mask { ZStack(alignment: .topLeading) { \(shapes) }.frame(width: 100, height: 100) }" }

    func testATranslucentFillIsNotLaidTwiceWhereShapesOverlap() throws {
        let faint = ".fill(\"#0000ff1a\")", solid = ".fill(\"#0000ff\")", apart = plate(10) + "; " + plate(50), crossed = plate(10) + "; " + plate(30)
        XCTAssertNil(try Stage(ink(faint, crossed)).masked())
        XCTAssertNotNil(try Stage(ink(faint, apart)).masked())
        XCTAssertNotNil(try Stage(ink(solid, crossed)).masked())
        XCTAssertEqual(try shot(ink(faint, crossed)), try shot("Rect()\(faint).frame(width: 100, height: 100)"))
        XCTAssertNil(try Stage(ink(faint, "ZStack(alignment: .topLeading) { \(plate(10)) }.frame(width: 100, height: 100).replicate(count: 3, x: 5)")).masked())
        XCTAssertNil(try Stage(ink(faint, "Rect().fill(\"#ffffff\").border(\"#ffffff\", 4).frame(width: 30, height: 20)")).masked())
    }

    func testAMaskFollowsTheAnimationOfItsFill() throws {
        let stage = try Stage(ink(".fill(\"#0000ff\").opacity(on ? 1 : 0).offset(x: on ? 40 : 0).animation(duration: 1, curve: \"linear\")", plate(10)), state: "state on = false")
        XCTAssertNil(stage.draw(1))
        XCTAssertEqual(try stage.masked()?.canvas.alpha, 0)
        XCTAssertNotNil(stage.draw(2, ["on": .bool(true)]))
        XCTAssertNotNil(stage.draw(2.25))
        let moving = try XCTUnwrap(stage.masked())
        XCTAssertEqual(moving.canvas.alpha, 0.25, accuracy: 1e-9)
        XCTAssertEqual(moving.area.left, 10, accuracy: 1e-9)
        XCTAssertNil(stage.draw(3))
        XCTAssertEqual(try stage.masked()?.canvas.alpha, 1)
        XCTAssertEqual(try stage.masked()?.area.left, 40)
    }

    func testAMaskShowsTheColorKeyframesOfItsFill() throws {
        let colors = ##".fill("#ffffff").keyframes(background: ["#ff0000", "#0000ff"], duration: 1, curve: "linear")"##
        let gradient = ##".gradient(colors: ["#ffffff", "#ffffff"]).keyframes(gradientColors: [["#ff0000", "#ff0000"], ["#0000ff", "#0000ff"]], duration: 1, curve: "linear")"##
        for style in [colors, gradient] {
            let stage = try Stage(ink(style, plate(10)))
            func seen() throws -> Ink {
                let masked = try XCTUnwrap(stage.masked(), style)
                return try XCTUnwrap(masked.canvas.shading?.gradient(over: masked.area, alpha: 1)?.stops.first?.ink, style)
            }
            XCTAssertNotNil(stage.draw(0.25), style)
            let early = try seen()
            XCTAssertEqual(early.r, 0.75, accuracy: 0.001, style)
            XCTAssertEqual(early.g, 0, accuracy: 0.001, style)
            XCTAssertEqual(early.b, 0.25, accuracy: 0.001, style)
            XCTAssertNil(stage.draw(1.1), style)
            XCTAssertEqual(try seen(), Ink(1, 1, 1), style)
        }
    }

    func testAFillWithMoreThanAColorIsNotMasked() throws {
        for style in [".border(\"#ff0000\", 2)", ".cornerRadius(8)", ".shadow(6)", ".rotation(20)", ".blend(\"multiply\")", ".blend(\"destinationOut\")"] {
            XCTAssertNil(try Stage(ink(".fill(\"#0000ff\")\(style)", plate(10))).masked(), style)
        }
        XCTAssertNil(try Stage(ink(".gradient(type: \"conic\", colors: [\"#ff0000\", \"#0000ff\"])", plate(10))).masked())
        let faint = "[\"#ff0000\", \"#00ff0080\", \"#0000ff\"]"
        XCTAssertNil(try Stage(ink(".gradient(colors: \(faint))", plate(10))).masked())
        XCTAssertNotNil(try Stage(ink(".gradient(colors: [\"#ff0000\", \"#00ff00\", \"#0000ff\"])", plate(10))).masked())
    }

    func testAMaskShowsTheFillOnlyInsideItsShapes() throws {
        func fill(_ mask: String) -> String { "Rect().gradient(colors: [\"#ff0000\", \"#0000ff\"], angle: 90).frame(width: 100, height: 100)\(mask)" }
        let ring = "Path(\"M50 10 L90 50 L50 90 L10 50 Z\").contentMode(\"original\").border(\"#FFFFFF\", 4).frame(width: 100, height: 100)"
        let masked = try shot(fill(".mask { \(ring) }"))
        XCTAssertNotEqual(masked, try shot(fill("")))
        XCTAssertNotEqual(masked, try shot(""))
        XCTAssertEqual(try shot(fill(".mask { ZStack { }.frame(width: 100, height: 100) }")), try shot(""))
    }

    func testCopiesInsideAMaskAreCutOutOfOneFill() throws {
        func loading(_ copies: String) -> String {
            """
            Rect().gradient(colors: ["#34C76F", "#3DA1FD"], angle: 90).frame(width: 100, height: 100)
                .mask {
                    ZStack(alignment: .topLeading) {
                        Path("M50 10 L56 10").contentMode("original").border("#FFFFFF", 3).lineCap("round").frame(width: 100, height: 100)
                    }.frame(width: 100, height: 100)\(copies)
                }
            """
        }
        XCTAssertNotEqual(try shot(loading(".replicate(count: 12, rotation: 30, delay: 0.025)")), try shot(loading("")))
    }
}
