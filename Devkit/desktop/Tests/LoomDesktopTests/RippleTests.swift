@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class RippleTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100), inside = CGPoint(x: 90, y: 50)
    private var alphas: [Double] = []

    private func open(_ modifiers: String, _ source: String? = nil) throws -> Screen {
        let screen = try Screen(document: LoomCompiler.compile(source ?? """
        state off = false
        ZStack(alignment: .topLeading) {
            ZStack { Image("face").frame(width: 100, height: 40) }.frame(width: 100, height: 40).background(.background).cornerRadius(12)
                .margin(leading: 60, top: 30)\(modifiers)
        }
        """), title: "", size: size, state: [:])
        screen.clock.uptime = { 0 }
        screen.emitted = { _, _ in true }
        screen.draw { _, canvas, _ in
            self.alphas.append(canvas.alpha)
            return true
        }
        paint(screen, 0)
        return screen
    }

    private func paint(_ screen: Screen, _ time: Double) {
        alphas = []
        screen.frame(size, scale: 1, time: time)
    }

    private func press(_ screen: Screen) { screen.down(inside, button: 0, clicks: 1, modifiers: 0) }
    private func release(_ screen: Screen) { screen.up(inside, button: 0, clicks: 1, modifiers: 0) }

    private func waves(_ screen: Screen) throws -> [Ripples.Wave] {
        screen.ripples.current(try XCTUnwrap(screen.hit(inside) { $0.style.onTap != nil }?.element))
    }

    func testAPressGrowsACircleToTheFarthestCorner() throws {
        let screen = try open(".ripple(.accent).onTap {}")
        press(screen)
        let wave = try XCTUnwrap(waves(screen).first)
        XCTAssertEqual(wave.center, CGPoint(x: 30, y: 20))
        XCTAssertEqual(wave.radius(at: 0), 0)
        XCTAssertEqual(wave.radius(at: 0.65), hypot(70, 20), accuracy: 0.001)
        let half = wave.radius(at: 0.325) / wave.reach
        XCTAssertEqual(half, LoomTimingCurve(.bezier(0.22, 1, 0.36, 1)).value(at: 0.5), accuracy: 0.0001)
        XCTAssertGreaterThan(half, 0.9)
        XCTAssertTrue(wave.isMoving(at: 0.6))
        XCTAssertFalse(wave.isMoving(at: 0.65))
        paint(screen, 5)
        XCTAssertEqual(try waves(screen).first?.opacity(at: 5), 1)
    }

    func testAReleaseFadesWhileTheCircleGrows() throws {
        let screen = try open(".ripple(.accent).onTap {}")
        press(screen)
        paint(screen, 0.1)
        release(screen)
        paint(screen, 0.2)
        let wave = try XCTUnwrap(waves(screen).first)
        XCTAssertEqual(wave.opacity(at: 0.2), 0.5, accuracy: 0.001)
        XCTAssertGreaterThan(wave.radius(at: 0.2), wave.radius(at: 0.1))
        press(screen)
        XCTAssertEqual(try waves(screen).count, 2)
        paint(screen, 0.31)
        XCTAssertEqual(try waves(screen).count, 1)
    }

    func testLeavingTheViewOrLosingThePressEndsIt() throws {
        let ends: [(Screen) -> Void] = [
            { $0.move(CGPoint(x: 5, y: 5), held: true) }, { $0.move(self.inside, held: false) }, { $0.exit() }, { $0.settlePress() },
            { $0.show(["off": .bool(true)]) },
        ]
        for end in ends {
            let screen = try open(".ripple(.accent).disabled(off).onTap {}")
            press(screen)
            screen.move(CGPoint(x: 91, y: 50), held: true)
            XCTAssertNotNil(screen.ripples.target)
            end(screen)
            paint(screen, 0)
            XCTAssertNil(screen.ripples.target)
            screen.move(inside, held: true)
            XCTAssertNil(screen.ripples.target)
            paint(screen, 0.3)
            XCTAssertTrue(try screen.ripples.current(XCTUnwrap(screen.hit(inside) { $0.style.ripple != nil }?.element)).isEmpty)
        }
    }

    func testAViewWithARippleDoesNotDim() throws {
        for (modifiers, alpha) in [("", 0.6), (".ripple(.accent)", 1), (".ripple(\"#00000000\")", 1)] {
            let screen = try open(modifiers + ".onTap {}")
            press(screen)
            paint(screen, 0)
            paint(screen, 0.1)
            XCTAssertEqual(try XCTUnwrap(alphas.first), alpha, accuracy: 0.001, modifiers)
        }
    }

    func testOtherViewsDoNotRipple() throws {
        for modifiers in [".onTap {}", ".ripple(.accent).disabled().onTap {}"] {
            let screen = try open(modifiers)
            press(screen)
            XCTAssertNil(screen.ripples.target)
        }
    }

    func testTheCircleIsCutToTheRoundedCorners() {
        func area(_ points: [CGPoint]) -> Double {
            points.indices.reduce(0) { sum, i in
                let a = points[i], b = points[(i + 1) % points.count]
                return sum + Double(a.x * b.y - b.x * a.y) / 2
            }
        }
        let rect = CGRect(x: 10, y: 20, width: 100, height: 40), corners = 100 * 40 - (4 - Double.pi) * 144
        let outline = ConvexShape.rectangle(rect, Radii(12))
        XCTAssertEqual(area(outline), corners, accuracy: 4)
        func cut(_ x: Double, _ y: Double, _ radius: Double) -> [CGPoint] { ConvexShape.intersection(ConvexShape.circle(CGPoint(x: x, y: y), radius), outline) }
        XCTAssertEqual(area(cut(60, 40, 10)), Double.pi * 100, accuracy: 4)
        XCTAssertEqual(area(cut(60, 40, 200)), corners, accuracy: 4)
        XCTAssertEqual(area(cut(110, 40, 8)), Double.pi * 32, accuracy: 4)
        XCTAssertTrue(cut(200, 200, 50).isEmpty)
        for p in cut(10, 20, 30) {
            XCTAssertTrue(rect.insetBy(dx: -0.01, dy: -0.01).contains(p))
            if p.x < 22, p.y < 32 { XCTAssertLessThanOrEqual(hypot(p.x - 22, p.y - 32), 12.01) }
        }
    }

    func testTheRippleIsDrawnAndGoesAway() throws {
        func shot(_ ripple: String, input: [String] = [], wait: String = "1", _ steps: (Screen) -> Void = { _ in }) throws -> Data {
            let screen = try open(ripple + ".onTap {}")
            steps(screen)
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png"), ahead = Desktop.ahead
            defer {
                try? FileManager.default.removeItem(at: file)
                Desktop.ahead = ahead
            }
            XCTAssertTrue(try Desktop.run(screen, Options(["ripple.loom"] + input + ["--wait", wait, "--shot", file.path])))
            return try Data(contentsOf: file)
        }
        let rest = try shot(".ripple(.accent)") { _ in }
        XCTAssertNotEqual(rest, try shot(".ripple(.accent)", press))
        XCTAssertEqual(rest, try shot(".ripple(\"#00000000\")", press))
        XCTAssertEqual(rest, try shot(".ripple(.accent)") {
            self.press($0)
            self.release($0)
        })
        let shape = ".mask(path: \"M0 0 L80 0 L0 40 Z\").ripple(.accent)", down = ["--mouse-down", "90,50"], still = try shot(shape)
        XCTAssertEqual(still, try shot(shape, input: down, wait: "0.05"))
        XCTAssertNotEqual(still, try shot(shape, input: down))
    }
}
