import LoomCompiler
@testable import LoomCore
import LoomGeometry
@testable import LoomUI
import XCTest

final class RaisedContentTests: XCTestCase {
    private final class Plate: LoomRaisedLayer {
        let origin: CGPoint
        private(set) var superlayer: Plate?

        init(_ x: CGFloat = 0, _ y: CGFloat = 0, in superlayer: Plate? = nil) {
            origin = CGPoint(x: x, y: y)
            self.superlayer = superlayer
        }

        private var place: CGPoint {
            let above = superlayer?.place ?? .zero
            return CGPoint(x: above.x + origin.x, y: above.y + origin.y)
        }

        func move(to layer: Plate?) { superlayer = layer }

        func convert(_ rect: CGRect, to layer: Plate?) -> CGRect {
            let other = layer?.place ?? .zero
            return rect.offsetBy(dx: place.x - other.x, dy: place.y - other.y)
        }
    }

    private final class Measurer: TextMeasurer {
        func measureText(_ element: Element, maxWidth: CGFloat) -> CGSize { CGSize(width: 40, height: 16) }
        func imageSize(_ element: Element) -> CGSize { CGSize(width: 20, height: 20) }
    }

    private final class Page {
        let session: LoomLayoutSession
        var content = LoomRaisedContent<Plate>()
        var marks = LoomOverMediaMarks()
        var hosts: LoomRaisedHosts<Plate>!
        let root = Plate(), top = Plate(), bottom = Plate()
        var documents: [String: Plate] = [:]
        var asked: [String] = []

        init(_ source: String) throws {
            session = LoomLayoutSession(document: try LoomCompiler.compile(source), measurer: Measurer())
            layout()
            hosts = LoomRaisedHosts(content: { [unowned self] in documents[$0.style.id] })
            hosts.above = { [unowned self] in asked.append("above"); return top }
            hosts.below = { [unowned self] in asked.append("below"); return bottom }
            hosts.inScroll = { [unowned self] in asked.append("in " + $0.style.id); return Plate() }
            hosts.overMedia = { [unowned self] in asked.append("over " + $0.style.id); return Plate() }
        }

        func layout() { _ = session.layout(in: CGSize(width: 400, height: 400)) }

        func set(_ name: String, _ value: Bool) {
            session.runtime.set(name, .bool(value))
            layout()
        }

        func element(_ id: String) throws -> Element {
            let root: Element = try XCTUnwrap(session.runtime.root)
            var found: Element? = root.style.id == id ? root : nil
            root.forEachDescendant { if found == nil, $0.style.id == id { found = $0 } }
            return try XCTUnwrap(found, id)
        }

        @discardableResult
        func pass(_ id: String, in host: Plate? = nil) throws -> String {
            let element = try element(id)
            let target: LoomRaisedTarget<Plate>, anchor: LoomRaisedAnchor<Plate>, step: String
            switch content.route(element, in: host ?? root, target: { content.target(of: element, marks: marks, hosts: hosts) }) {
            case .ordinary: return "ordinary"
            case .leaves:
                content.remove(ObjectIdentifier(element))
                return "leaves"
            case let .stays(current, place): (target, anchor, step) = (place, current, "stays")
            case let .enters(place, from: previous):
                anchor = LoomRaisedAnchor(element, layer: Plate(), target: place)
                content.add(anchor, for: element)
                (target, step) = (place, previous == nil ? "enters" : "moves")
            }
            anchor.layer.move(to: target.host)
            anchor.follow(target, source: root, offset: .zero, fade: 0)
            element.rendered = true
            return "\(step) \(target.plane)"
        }

        func anchor(_ id: String) throws -> LoomRaisedAnchor<Plate>? {
            let key = ObjectIdentifier(try element(id))
            return content.above[key] ?? content.below[key] ?? content.overMedia[key]
        }
    }

    func testAnElementIsRaisedOnceAndLeavesWithItsStyle() throws {
        let page = try Page("state up = true\nVStack { Rect().id(\"pill\").aboveNatives(up) }")
        XCTAssertEqual(try page.pass("pill"), "enters above")
        let anchor = try XCTUnwrap(page.anchor("pill"))
        XCTAssertTrue(anchor.layer.superlayer === page.top)
        XCTAssertFalse(anchor.inScroll)
        XCTAssertTrue(anchor.source === page.root)
        XCTAssertEqual(try page.pass("pill", in: anchor.layer), "ordinary", "its own content is drawn in place")
        XCTAssertEqual(try page.pass("pill"), "stays above")
        XCTAssertTrue(try page.anchor("pill") === anchor)
        XCTAssertEqual(page.asked, ["above"])
        page.set("up", false)
        XCTAssertEqual(try page.pass("pill"), "leaves")
        XCTAssertEqual(try page.pass("pill"), "ordinary")
        XCTAssertTrue(page.content.above.isEmpty)
    }

    func testAHostThatIsMissingLeavesTheElementInItsPlace() throws {
        let page = try Page("VStack { Rect().id(\"pill\").aboveNatives()\nRect().id(\"shade\").belowNatives() }")
        page.hosts.above = nil
        page.hosts.below = { nil }
        XCTAssertEqual(try page.pass("pill"), "ordinary")
        XCTAssertEqual(try page.pass("shade"), "ordinary")
    }

    func testAnElementInAScrollIsRaisedInItsDocument() throws {
        let page = try Page("ScrollView { VStack { Rect().id(\"pill\").aboveNatives() } }.id(\"feed\")")
        XCTAssertEqual(try page.pass("pill"), "ordinary", "the scroll does not scroll down")
        let document = Plate()
        page.documents["feed"] = document
        XCTAssertEqual(try page.pass("pill"), "enters above")
        let anchor = try XCTUnwrap(page.anchor("pill"))
        XCTAssertTrue(anchor.inScroll)
        XCTAssertTrue(anchor.space === document)
        XCTAssertEqual(try page.pass("pill"), "stays above")
        XCTAssertEqual(page.asked, ["in feed"])
        XCTAssertTrue(anchor.inScroll)
        XCTAssertTrue(anchor.space === document, "it still moves with the scroll")
        let first = anchor.layer.superlayer
        page.documents["feed"] = Plate()
        XCTAssertEqual(try page.pass("pill"), "stays above")
        XCTAssertEqual(page.asked, ["in feed", "in feed"])
        XCTAssertTrue(anchor.space === page.documents["feed"])
        XCTAssertFalse(anchor.layer.superlayer === first)
        page.hosts.inScroll = nil
        XCTAssertEqual(try page.pass("pill"), "leaves")
    }

    func testAnElementInAListIsRaisedOnlyWhereListsAllowIt() throws {
        let page = try Page("ScrollView { List { for n in [1] key n { Rect().id(\"pill\").aboveNatives() } } }.id(\"feed\")")
        page.documents["feed"] = Plate()
        XCTAssertEqual(try page.pass("pill"), "ordinary")
        page.hosts.raisesInLists = true
        XCTAssertEqual(try page.pass("pill"), "enters above")
    }

    func testAnAnchorOfAScrollIsNotReusedOnTheScreen() throws {
        let page = try Page("VStack { Rect().id(\"pill\").aboveNatives() }")
        let pill = try page.element("pill")
        let target = LoomRaisedTarget(plane: .above, host: page.top, space: Plate())
        let anchor = LoomRaisedAnchor(pill, layer: Plate(in: page.top), target: target)
        anchor.follow(target, source: page.root, offset: .zero, fade: 0)
        page.content.add(anchor, for: pill)
        XCTAssertEqual(try page.pass("pill"), "leaves")
        XCTAssertEqual(try page.pass("pill"), "enters above")
    }

    func testContentGoesBelowOnlyOutsideScrollsAndOtherPlanes() throws {
        func pass(_ source: String) throws -> String { try Page(source).pass("shade") }
        let shade = "Rect().id(\"shade\").belowNatives()"
        let page = try Page("ZStack { VStack { \(shade) } }")
        XCTAssertEqual(try page.pass("shade"), "enters below")
        XCTAssertTrue(try page.anchor("shade")?.layer.superlayer === page.bottom)
        XCTAssertEqual(try page.pass("shade"), "stays below")
        XCTAssertEqual(page.asked, ["below"])
        XCTAssertEqual(try pass("ScrollView { VStack { \(shade) } }"), "ordinary")
        XCTAssertEqual(try pass("List { for n in [1] key n { \(shade) } }"), "ordinary")
        XCTAssertEqual(try pass("ZStack { VStack { \(shade) }.aboveNatives() }"), "ordinary")
        XCTAssertEqual(try pass("ZStack { VStack { \(shade) }.belowNatives() }"), "ordinary")
        XCTAssertEqual(try pass("VStack { Rect().id(\"shade\").belowNatives().aboveNatives() }"), "enters above")
    }

    private static let photo = "Media(\"photo\").frame(width: 200, height: 120).id(\"photo\")"
    private static let media = """
    state faded = false
    state low = false
    ScrollView { VStack { ZStack(alignment: .topLeading) {
        \(photo)
        Rect().frame(width: 40, height: 18).id("pill").belowNatives(low)
    }.opacity(faded ? 0.5 : 1) } }.id("feed")
    """

    func testContentOverMediaFollowsItsScrollUntilTheMediaFades() throws {
        let page = try Page(Self.media)
        page.documents["feed"] = Plate()
        XCTAssertEqual(try page.pass("pill"), "ordinary", "no mark")
        page.marks.markContent(over: try page.element("photo")) { true }
        XCTAssertEqual(try page.pass("pill"), "enters overMedia")
        let anchor = try XCTUnwrap(page.anchor("pill")), pill = ObjectIdentifier(try page.element("pill"))
        XCTAssertTrue(anchor.scroll === (try page.element("feed")))
        XCTAssertFalse(anchor.inScroll)
        XCTAssertEqual(try page.pass("pill"), "stays overMedia")
        XCTAssertEqual(page.asked, ["over feed"])
        page.set("low", true)
        XCTAssertEqual(try page.pass("pill"), "stays overMedia", "it cannot go below inside a scroll")
        page.set("faded", true)
        XCTAssertEqual(try page.pass("pill"), "leaves")
        XCTAssertEqual(page.marks[pill]?.suspended, true)
        page.set("faded", false)
        page.hosts.overMedia = nil
        XCTAssertEqual(try page.pass("pill"), "ordinary")
        XCTAssertEqual(page.marks[pill]?.suspended, false)
    }

    func testContentOverMediaChangesItsLayerWithItsScroll() throws {
        let page = try Page(Self.media)
        page.documents["feed"] = Plate()
        page.marks.markContent(over: try page.element("photo")) { true }
        let pill = try page.element("pill"), other = try page.element("photo")
        let old = LoomRaisedAnchor(pill, layer: Plate(in: page.top), target: LoomRaisedTarget(plane: .overMedia, host: page.top, scroll: other))
        page.content.add(old, for: pill)
        XCTAssertEqual(try page.pass("pill"), "moves overMedia")
        XCTAssertFalse(try page.anchor("pill") === old)
        page.documents = [:]
        XCTAssertEqual(try page.pass("pill"), "leaves")
    }

    func testAnElementIsInOnePlane() throws {
        let page = try Page("VStack { Rect().id(\"pill\") }")
        let pill = try page.element("pill"), id = ObjectIdentifier(pill)
        func planes() -> [Bool] { [page.content.above, page.content.below, page.content.overMedia].map { $0[id] != nil } }
        for (plane, expected) in [(LoomRaisedPlane.above, [true, false, false]), (.below, [false, true, false]), (.overMedia, [false, false, true]), (.above, [true, false, false])] {
            page.content.add(LoomRaisedAnchor(pill, layer: Plate(), target: LoomRaisedTarget(plane: plane, host: page.top)), for: pill)
            XCTAssertEqual(planes(), expected)
        }
        page.content.remove(id)
        XCTAssertEqual(planes(), [false, false, false])
    }

    private func raise(_ page: Page, _ id: String, _ plane: LoomRaisedPlane = .above, host: Plate? = nil, space: Plate? = nil, scroll: Element? = nil,
                       layer: Plate? = nil) throws -> LoomRaisedAnchor<Plate> {
        let element = try page.element(id), host = host ?? page.top
        let target = LoomRaisedTarget(plane: plane, host: host, space: space, scroll: scroll)
        let anchor = LoomRaisedAnchor(element, layer: layer ?? Plate(in: host), target: target)
        anchor.follow(target, source: page.root, offset: .zero, fade: 0)
        element.rendered = true
        page.content.add(anchor, for: element)
        return anchor
    }

    private static let three = "VStack { Rect().id(\"a\")\nRect().id(\"b\")\nRect().id(\"c\") }"

    func testOnlyContentThatIsShownAndHasAPlaceStays() throws {
        let page = try Page(Self.three)
        let a = try raise(page, "a"), b = try raise(page, "b"), c = try raise(page, "c", .below)
        var placed: [LoomRaisedAnchor<Plate>] = []
        func lost(_ plane: LoomRaisedPlane, except: LoomRaisedAnchor<Plate>? = nil) -> [ObjectIdentifier] {
            placed = []
            return page.content.lost(plane) { placed.append($0); return $0 !== except }.map(\.id)
        }
        XCTAssertEqual(lost(.above), [])
        XCTAssertEqual(placed.count, 2)
        XCTAssertEqual(lost(.above, except: b), [ObjectIdentifier(try page.element("b"))])
        XCTAssertEqual(lost(.below, except: c), [ObjectIdentifier(try page.element("c"))])
        XCTAssertEqual(lost(.overMedia), [])
        try page.element("a").rendered = false
        XCTAssertEqual(lost(.above), [ObjectIdentifier(try page.element("a"))])
        XCTAssertFalse(placed.contains { $0 === a })
        b.element = nil
        XCTAssertEqual(lost(.above).count, 2)
        XCTAssertEqual(placed.count, 0)
    }

    func testAPointHitsOnlyThePaintedPartOfContentInThatLayer() throws {
        let page = try Page(Self.three), other = Plate(), feed = try page.element("c")
        let a = try raise(page, "a"), b = try raise(page, "b", .overMedia, scroll: feed)
        for anchor in [a, b] {
            anchor.origin = CGPoint(x: 100, y: 50)
            anchor.clip = CGRect(x: 100, y: 50, width: 40, height: 20)
        }
        var painted: [CGPoint] = []
        func hit(_ x: CGFloat, _ y: CGFloat, in top: Plate) -> Bool {
            painted = []
            return page.content.isHit(CGPoint(x: x, y: y), in: top) { painted.append($1); return $1.x < 30 }
        }
        XCTAssertTrue(hit(110, 55, in: page.top))
        XCTAssertEqual(painted, [CGPoint(x: 10, y: 5)])
        XCTAssertFalse(hit(135, 55, in: page.top), "not painted there")
        XCTAssertFalse(hit(150, 55, in: page.top), "outside the clip")
        XCTAssertEqual(painted, [])
        XCTAssertFalse(hit(110, 55, in: other))
        XCTAssertTrue(page.content.isHit(CGPoint(x: 110, y: 55), over: feed) { _, _ in true })
        XCTAssertFalse(page.content.isHit(CGPoint(x: 110, y: 55), over: try page.element("a")) { _, _ in true })
        try page.element("a").rendered = false
        XCTAssertFalse(hit(110, 55, in: page.top))
    }

    func testAFrameInRaisedContentIsGivenWhereTheElementWouldBe() throws {
        let page = try Page(Self.three), rect = CGRect(x: 1, y: 2, width: 10, height: 5)
        let a = try raise(page, "a"), b = try raise(page, "b", .below)
        a.origin = CGPoint(x: 100, y: 50)
        b.origin = CGPoint(x: 7, y: 9)
        let label = Plate(5, 6, in: Plate(20, 30, in: a.layer))
        XCTAssertEqual(page.content.frame(rect, of: label, in: page.root), CGRect(x: 126, y: 88, width: 10, height: 5))
        XCTAssertEqual(page.content.frame(rect, of: a.layer, in: page.root), CGRect(x: 101, y: 52, width: 10, height: 5))
        XCTAssertEqual(page.content.frame(rect, of: Plate(in: b.layer), in: page.root), CGRect(x: 8, y: 11, width: 10, height: 5))
        XCTAssertNil(page.content.frame(rect, of: Plate(in: page.root), in: page.root))
        XCTAssertNil(page.content.frame(rect, of: label, in: a.layer), "the root of the search ends it")
        XCTAssertNil(page.content.frameOverMedia(rect, of: label, in: page.root) { _ in page.root })
    }

    func testAFrameInAScrollMovesWithTheDocument() throws {
        let page = try Page(Self.three), rect = CGRect(x: 1, y: 2, width: 10, height: 5), feed = try page.element("c")
        var document: Plate? = Plate(0, -300, in: Plate(40, 0, in: page.root))
        let a = try raise(page, "a", space: document), b = try raise(page, "b", .overMedia, scroll: feed)
        a.origin = CGPoint(x: 10, y: 400)
        b.origin = CGPoint(x: 20, y: 500)
        XCTAssertEqual(page.content.frame(rect, of: Plate(3, 0, in: a.layer), in: page.root), CGRect(x: 54, y: 102, width: 10, height: 5))
        XCTAssertNil(page.content.frame(rect, of: b.layer, in: page.root))
        XCTAssertEqual(page.content.frameOverMedia(rect, of: b.layer, in: page.root) { $0 === feed ? document : nil }, CGRect(x: 61, y: 202, width: 10, height: 5))
        XCTAssertNil(page.content.frameOverMedia(rect, of: b.layer, in: page.root) { _ in nil })
        document = nil
        XCTAssertNil(page.content.frame(rect, of: a.layer, in: page.root), "the document is gone")
    }

    func testAFrameOverMediaIsFoundThroughContentRaisedInsideIt() throws {
        let page = try Page(Self.three), rect = CGRect(x: 1, y: 2, width: 10, height: 5)
        let b = try raise(page, "b", .overMedia, scroll: try page.element("c"))
        let a = try raise(page, "a", host: b.layer)
        a.origin = CGPoint(x: 9, y: 9)
        b.origin = CGPoint(x: 20, y: 500)
        XCTAssertEqual(page.content.frameOverMedia(rect, of: Plate(3, 4, in: a.layer), in: page.root) { _ in page.root }, CGRect(x: 24, y: 506, width: 10, height: 5))
    }

    func testANativeViewFindsTheRaisedContentAroundIt() throws {
        let page = try Page("VStack { VStack { VStack { VStack { Rect().id(\"field\") }.id(\"inner\").aboveNatives() }.id(\"middle\") }.id(\"outer\").aboveNatives() }")
        let field = try page.element("field")
        XCTAssertNil(page.content.anchor(above: field))
        let outer = try raise(page, "outer")
        _ = try raise(page, "middle")
        XCTAssertTrue(page.content.anchor(above: field) === outer)
        let inner = try raise(page, "inner")
        XCTAssertTrue(page.content.anchor(above: field) === inner)
        XCTAssertTrue(page.content.anchor(above: try page.element("inner")) === inner)
        XCTAssertTrue(page.content.anchor(above: try page.element("middle")) === outer)
    }

    func testARaisedViewIsNeededWhileContentIsInIt() throws {
        let page = try Page(Self.three), other = Plate(), feed = try page.element("c")
        XCTAssertFalse(page.content.fills(page.top))
        XCTAssertFalse(page.content.covers(feed))
        _ = try raise(page, "a")
        _ = try raise(page, "b", .overMedia, host: other, scroll: feed)
        XCTAssertTrue(page.content.fills(page.top))
        XCTAssertFalse(page.content.fills(other))
        XCTAssertTrue(page.content.covers(feed))
        XCTAssertFalse(page.content.covers(try page.element("a")))
    }
}
