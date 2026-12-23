import Foundation

protocol DemoToolMenu: AnyObject {
    var indexOfSelectedItem: Int { get }
    var titleOfSelectedItem: String? { get }
}

protocol DemoToolField: AnyObject {
    var stringValue: String { get set }
}

protocol DemoToolPanel: AnyObject {
    var handlers: [ObjectIdentifier: () -> Void] { get set }
    var shownText: String { get }

    func show(help: String)
    func show(text: String)
    func removeControls()
    func placeButton(_ title: String, checked: Bool?) -> AnyObject
    func placeMenu(_ titles: [String], selected: Int, description: String) -> DemoToolMenu
    func placeField(_ hint: String, value: String) -> DemoToolField
}

extension DemoToolPanel {
    var text: String {
        get { shownText }
        set {
            guard shownText != newValue else { return }
            show(text: newValue)
        }
    }

    func prepare(help: String) {
        removeControls()
        handlers.removeAll()
        show(help: help)
        text = ""
    }

    func addButton(_ title: String, checked: Bool? = nil, action: @escaping () -> Void) {
        handlers[ObjectIdentifier(placeButton(title, checked: checked))] = action
    }

    @discardableResult
    func addMenu(_ titles: [String], selected: Int = 0, description: String, action: ((Int) -> Void)? = nil) -> DemoToolMenu {
        let menu = placeMenu(titles, selected: selected, description: description)
        if let action { handlers[ObjectIdentifier(menu)] = { [weak menu] in if let menu { action(menu.indexOfSelectedItem) } } }
        return menu
    }

    func addField(_ hint: String, value: String = "") -> DemoToolField { placeField(hint, value: value) }

    func press(_ control: AnyObject) {
        let handler = handlers[ObjectIdentifier(control)]
        handler?()
    }
}
