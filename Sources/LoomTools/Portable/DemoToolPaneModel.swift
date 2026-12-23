import Foundation

struct DemoToolControl: Equatable {
    enum Kind: Equatable {
        case button
        case toggle(Bool)
        case menu([String], selected: Int)
        case field(String)
    }

    let kind: Kind
    let title: String
}

final class DemoToolPaneModel {
    private(set) var help = ""
    private(set) var text = ""
    private(set) var controls: [(tag: Int, control: DemoToolControl)] = []
    private var actions: [Int: (Int) -> Void] = [:]
    private var lastTag = 0

    func prepare(help: String) {
        self.help = help
        controls.removeAll()
        actions.removeAll()
    }

    func add(_ kind: DemoToolControl.Kind, _ title: String, action: ((Int) -> Void)? = nil) -> Int {
        lastTag += 1
        controls.append((lastTag, DemoToolControl(kind: kind, title: title)))
        actions[lastTag] = action
        return lastTag
    }

    func send(_ tag: Int, selected: Int = 0) { actions[tag]?(selected) }

    func show(_ text: String) -> Bool {
        guard self.text != text else { return false }
        self.text = text
        return true
    }
}
