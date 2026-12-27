/// The name a viewer sends in hello, trimmed to a short label.
///
/// The Mac shows this instead of the device id. A blank name means the Mac keeps the id.
/// The cap is in extended grapheme clusters so a long name cannot fill a frame by itself.
public enum FerryDeviceName {
    /// Longest name hello carries.
    public static let maximumCharacterCount = 64

    /// Trims `name`, collapses line breaks, and caps it at ``maximumCharacterCount``.
    ///
    /// An empty result means there is no name to show.
    public static func fitting(_ name: String) -> String {
        let collapsed = name.split(whereSeparator: \.isNewline).joined(separator: " ")
        let trimmed = collapsed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        guard trimmed.count > maximumCharacterCount else { return trimmed }
        return String(trimmed.prefix(maximumCharacterCount))
    }
}
