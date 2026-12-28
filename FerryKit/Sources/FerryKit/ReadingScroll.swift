import CoreGraphics

/// The content offset that puts a place just below the top inset.
///
/// `contentY` is a point in the content's coordinate space. Zero is the start of the
/// content and does not include the insets. Nil is the top of the document.
/// The offset is clamped to the scrollable range: the top inset on the way up, and
/// the bottom inset on the way down. A short document stays at the top.
public func readingContentOffsetY(
    contentY: CGFloat?,
    contentHeight: CGFloat,
    viewportHeight: CGFloat,
    topInset: CGFloat,
    bottomInset: CGFloat
) -> CGFloat {
    let minimum = -topInset
    let maximum = max(minimum, contentHeight - viewportHeight + bottomInset)
    let target = (contentY ?? 0) - topInset
    return min(max(target, minimum), maximum)
}
