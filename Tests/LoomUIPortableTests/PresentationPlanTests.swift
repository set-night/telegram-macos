import Foundation
import LoomCompiler
import XCTest
@testable import LoomCore
@testable import LoomUI

final class PresentationPlanTests: XCTestCase {
    private final class Host {}

    private final class Route {
        weak var element: Element?
        weak var host: Host?

        init(_ element: Element, _ host: Host) {
            self.element = element
            self.host = host
        }
    }

    private func runtime(_ source: String) throws -> LoomRuntime {
        let runtime = LoomRuntime(document: try LoomCompiler.compile(source), trust: .app)
        _ = runtime.flush()
        return runtime
    }

    private func find(_ id: String, in runtime: LoomRuntime) throws -> Element {
        var found = runtime.root.style.id == id ? runtime.root : nil
        runtime.root.forEachDescendant { if $0.style.id == id { found = $0 } }
        return try XCTUnwrap(found)
    }

    private func routes(_ hosts: [(element: Element, host: Host)], _ previous: [ObjectIdentifier: Route]) -> (routes: [ObjectIdentifier: Route], changed: [Route]) {
        LoomPresentationPlan.routes(hosts, previous: previous, shown: { ($0.element, $0.host) }, make: Route.init)
    }

    func testARouteIsKeptUntilItsElementOrHostChanges() throws {
        let runtime = try runtime("VStack { Rect().id(\"a\"); Rect().id(\"b\") }")
        let a = try find("a", in: runtime), b = try find("b", in: runtime), one = Host(), two = Host()
        let first = routes([(a, one)], [:])
        XCTAssertEqual(first.changed.count, 1)
        let same = routes([(a, one)], first.routes)
        XCTAssertTrue(same.changed.isEmpty)
        XCTAssertTrue(same.routes[ObjectIdentifier(a)] === first.routes[ObjectIdentifier(a)])

        let moved = routes([(a, two), (b, one)], same.routes)
        XCTAssertEqual(moved.changed.count, 3)
        XCTAssertTrue(moved.changed[0] === first.routes[ObjectIdentifier(a)])
        XCTAssertTrue(moved.routes[ObjectIdentifier(a)]?.host === two)
        XCTAssertTrue(moved.routes[ObjectIdentifier(b)]?.host === one)

        let closed = routes([(a, two)], moved.routes)
        XCTAssertEqual(closed.changed.count, 1)
        XCTAssertTrue(closed.changed.first?.element === b)
        XCTAssertEqual(closed.routes.count, 1)
    }

    func testARouteWhoseElementIsGoneNeedsNoRender() throws {
        let host = Host()
        let previous: [ObjectIdentifier: Route]
        do {
            let runtime = try runtime("VStack { Rect().id(\"a\") }"), element = try find("a", in: runtime)
            previous = [ObjectIdentifier(element): Route(element, host)]
        }
        XCTAssertNil(previous.values.first?.element)
        XCTAssertTrue(routes([], previous).changed.isEmpty)
    }

    func testAChangedElementIsRenderedWithItsContentAndEverythingAroundIt() throws {
        let runtime = try runtime("VStack { VStack { VStack { Rect().id(\"leaf\") }.id(\"box\"); Rect().id(\"beside\") }.id(\"outer\") }")
        runtime.root.forEachDescendant { $0.touched = false }
        runtime.root.touched = false
        LoomPresentationPlan.markForRender(try find("box", in: runtime))
        XCTAssertTrue(runtime.root.touched)
        for (id, touched) in [("leaf", true), ("box", true), ("outer", true), ("beside", false)] { XCTAssertEqual(try find(id, in: runtime).touched, touched, id) }
    }

    func testAHostFollowsItsElementWithTheCurveOfTheUpdate() {
        let from = CGRect(x: 0, y: 0, width: 10, height: 10), to = CGRect(x: 5, y: 0, width: 10, height: 10)
        let curve = LoomCurve(kind: .timing("linear"), duration: 2, delay: 0)
        XCTAssertEqual(LoomPresentationPlan.move(from: from, to: from, animation: 1, curve: curve), LoomPresentationPlan.Move.none)
        XCTAssertEqual(LoomPresentationPlan.move(from: from, to: to, animation: 0, curve: curve), .jump)
        XCTAssertEqual(LoomPresentationPlan.move(from: from, to: to, animation: 1, curve: curve), .animate(curve))
        XCTAssertEqual(LoomPresentationPlan.move(from: from, to: to, animation: 0.3, curve: nil), .animate(LoomCurve(kind: .timing("easeOut"), duration: 0.3, delay: 0)))
    }

    func testAPointHitsOnlyForegroundPartsInTheirOwnSpace() throws {
        let runtime = try runtime("""
        VStack {
            VStack { if true { Rect().aboveNatives().id("top") } }.id("scrolled")
            VStack { Rect().aboveNatives().id("hidden") }.hidden(true).id("gone")
            VStack { Rect().aboveNatives().id("through") }.hitThrough().id("ghost")
            VStack { Rect().aboveNatives().id("cut") }.clip().id("window")
            Rect().id("plain")
        }
        """)
        for id in ["scrolled", "gone", "ghost", "window", "plain"] { try find(id, in: runtime).frame = CGRect(x: 100, y: 50, width: 40, height: 20) }
        var asked: [String] = []
        func hit(_ id: String, _ point: CGPoint) throws -> Bool {
            asked = []
            return LoomPresentationPlan.foregroundHit(try find(id, in: runtime), point) { element, p in
                asked.append("\(element.style.id) \(Double(p.x)) \(Double(p.y))")
                return p.x < 200
            }
        }
        XCTAssertTrue(try hit("scrolled", CGPoint(x: 110, y: 55)))
        XCTAssertEqual(asked, ["top 10.0 5.0"])
        XCTAssertTrue(try hit("scrolled", CGPoint(x: 190, y: 55)))
        XCTAssertFalse(try hit("scrolled", CGPoint(x: 350, y: 55)))
        for id in ["gone", "ghost", "plain"] {
            XCTAssertFalse(try hit(id, CGPoint(x: 110, y: 55)), id)
            XCTAssertEqual(asked, [], id)
        }
        XCTAssertTrue(try hit("window", CGPoint(x: 110, y: 55)))
        XCTAssertFalse(try hit("window", CGPoint(x: 190, y: 55)))
        XCTAssertEqual(asked, [])
    }

    func testAPointInAScrollViewMovesWithItsContent() throws {
        let runtime = try runtime("ScrollView { Rect().aboveNatives().id(\"row\") }.id(\"scroll\")"), scroll = try find("scroll", in: runtime)
        scroll.frame = CGRect(x: 10, y: 10, width: 100, height: 100)
        scroll.scrollOffset = CGPoint(x: 3, y: 200)
        var asked: CGPoint?
        XCTAssertTrue(LoomPresentationPlan.foregroundHit(scroll, CGPoint(x: 20, y: 30)) { _, p in
            asked = p
            return true
        })
        XCTAssertEqual(asked, CGPoint(x: 13, y: 220))
    }
}
