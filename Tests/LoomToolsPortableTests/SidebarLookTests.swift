@testable import LoomTools
import XCTest

final class SidebarLookTests: XCTestCase {
    func testASelectionHidesTheHoverBehindARow() {
        XCTAssertNil(SidebarRowBackground(selected: false, hovered: false))
        XCTAssertEqual(SidebarRowBackground(selected: false, hovered: true), .hover)
        XCTAssertEqual(SidebarRowBackground(selected: true, hovered: false), .selection)
        XCTAssertEqual(SidebarRowBackground(selected: true, hovered: true), .selection)
    }

    func testThePillNeedsRoomInsideTheRow() {
        XCTAssertEqual(SidebarRowBackground.pill(in: CGRect(x: 0, y: 2, width: 240, height: 30)), CGRect(x: 8, y: 3.5, width: 224, height: 27))
        XCTAssertNil(SidebarRowBackground.pill(in: CGRect(x: 0, y: 0, width: 20, height: 30)))
        XCTAssertNotNil(SidebarRowBackground.pill(in: CGRect(x: 0, y: 0, width: 20.5, height: 7.5)))
        XCTAssertNil(SidebarRowBackground.pill(in: CGRect(x: 0, y: 0, width: 240, height: 7)))
        XCTAssertNil(SidebarRowBackground.pill(in: .zero))
    }

    func testThePointerIsOverARowOnlyInsideTheList() {
        XCTAssertNil(SidebarRowBackground.hovered(-1))
        XCTAssertEqual(SidebarRowBackground.hovered(0), 0)
        XCTAssertEqual(SidebarRowBackground.hovered(7), 7)
    }

    func testTheSecondLineShowsForASelectionAndTheDetailForAHover() {
        func shown(_ subtitle: String, _ selected: Bool, _ hovered: Bool) -> [Bool] {
            let look = SidebarItemLook(subtitle: subtitle, selected: selected, hovered: hovered)
            return [look.showsSubtitle, look.showsDetail]
        }
        XCTAssertEqual(shown("Demo", false, false), [false, false])
        XCTAssertEqual(shown("Demo", false, true), [false, true])
        XCTAssertEqual(shown("Demo", true, false), [true, false])
        XCTAssertEqual(shown("Demo", true, true), [true, false])
        for selected in [false, true] { XCTAssertEqual(shown("", selected, true), [false, false]) }
        XCTAssertNil(SidebarItemLook.toolTip(""))
        XCTAssertEqual(SidebarItemLook.toolTip("Demo"), "Demo")
    }

    func testASelectedItemTakesTheSelectionColours() {
        let plain = SidebarItemLook(subtitle: "Demo", selected: false, hovered: true), chosen = SidebarItemLook(subtitle: "Demo", selected: true, hovered: true)
        XCTAssertEqual([plain.title, plain.subtitle, plain.detail, plain.icon], [.text, .secondary, .muted, .accent])
        XCTAssertEqual([chosen.title, chosen.subtitle, chosen.detail, chosen.icon], [.selectionText, .fadedSelectionText, .fadedSelectionText, .selectionText])
        XCTAssertEqual([plain.isStrong, chosen.isStrong], [false, true])
    }

    func testASectionHeaderNamesItsRowsAndItsState() {
        let first = SidebarSectionLook(title: "Straße", count: 12, collapsed: false, isFirst: true)
        XCTAssertEqual([first.title, first.count, first.symbol], ["STRASSE", "12", "chevron.down"])
        XCTAssertEqual(first.offset, 1)
        let next = SidebarSectionLook(title: "Demos", count: 0, collapsed: true, isFirst: false)
        XCTAssertEqual([next.title, next.count, next.symbol], ["DEMOS", "0", "chevron.right"])
        XCTAssertEqual(next.offset, 4)
    }
}
