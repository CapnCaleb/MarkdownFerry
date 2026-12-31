import CoreGraphics

/// Spacing shared by the viewer screens.
enum ViewerLayout {
    static let padding: CGFloat = 16
    /// Inset inside a code block, around the caption and the code.
    static let codeBlockInset: CGFloat = 8
    /// Height a diagram keeps until it is drawn and its own shape is known.
    static let diagramPlaceholderHeight: CGFloat = 120
    /// Room above a table for the button that opens it full screen.
    static let tableControlHeight: CGFloat = 32
    static let tableCellPadding = CGSize(width: 10, height: 8)
    static let tableRuleWidth: CGFloat = 0.5
    /// Widest a table column gets while other columns need the room, at the default text size. Longer text wraps.
    static let tableColumnMaximum: CGFloat = 240
    static let minimumTouchSize: CGFloat = 44
    static let rowSpacing: CGFloat = 8
    static let captionSpacing: CGFloat = 2
    static let quoteBarWidth: CGFloat = 3
    /// Lines of a quote the review list shows. The whole quote is kept and sent.
    static let quoteLineLimit = 6
    static let reloadInset: CGFloat = 8
    static let documentWidth: CGFloat = 480
    static let documentHeight: CGFloat = 640
    static let passcodeWidth: CGFloat = 220
    static let outlineIndent: CGFloat = 16
    static let outlineWidth: CGFloat = 320
    static let outlineHeight: CGFloat = 360
}
