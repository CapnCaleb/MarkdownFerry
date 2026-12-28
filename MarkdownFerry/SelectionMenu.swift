import FerryKit
import UIKit

/// One item the reader adds to the text selection menu, such as Clip. It receives what is selected.
struct SelectionMenuAction: Identifiable {
    let title: String
    let systemImage: String
    let handler: ([ReviewQuote]) -> Void

    var id: String { title }
}

/// Builds the selection menu for the document and for a code block.
///
/// An empty selection keeps the system menu. A selection gets the reader's own actions first, then the
/// system's suggestions without Copy and Share. Look Up, Translate, and the rest stay.
enum SelectionMenu {
    static func menu(
        in textView: UITextView,
        quotes: [ReviewQuote],
        suggested: [UIMenuElement],
        actions: [SelectionMenuAction]
    ) -> UIMenu? {
        guard !quotes.isEmpty else { return nil }
        return UIMenu(children: elements(suggested: suggested, actions: actions, quotes: quotes) { [weak textView] in
            textView?.selectedTextRange = nil
        })
    }

    static func elements(
        suggested: [UIMenuElement],
        actions: [SelectionMenuAction],
        quotes: [ReviewQuote],
        afterAction: @escaping () -> Void = {}
    ) -> [UIMenuElement] {
        let kept = suggested.compactMap { withoutExport($0) }
        guard !quotes.isEmpty else { return kept }
        let added = actions.map { action in
            UIAction(title: action.title, image: UIImage(systemName: action.systemImage)) { _ in
                action.handler(quotes)
                afterAction()
            }
        }
        return added + kept
    }

    /// Whether a text view may run a standard edit command. Copy is off here too, so the keyboard shortcut is.
    static func allows(_ command: Selector) -> Bool {
        command != #selector(UIResponderStandardEditActions.copy(_:))
    }

    static func withoutExport(_ element: UIMenuElement) -> UIMenuElement? {
        if isShare(element) || isCopy(element) { return nil }
        guard let menu = element as? UIMenu else { return element }
        let children = menu.children.compactMap { withoutExport($0) }
        if children.count == menu.children.count { return menu }
        return menu.replacingChildren(children)
    }

    private static func isShare(_ element: UIMenuElement) -> Bool {
        if let menu = element as? UIMenu, menu.identifier == .share {
            return true
        }
        if let action = element as? UIAction, action.identifier.rawValue == UIMenu.Identifier.share.rawValue {
            return true
        }
        return false
    }

    private static func isCopy(_ element: UIMenuElement) -> Bool {
        guard let command = element as? UICommand else { return false }
        return !allows(command.action)
    }
}
