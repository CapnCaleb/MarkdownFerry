import Foundation

/// Writes a review as markdown for a person or a coding agent to read.
///
/// Front matter names the review and the document version. Each item follows under a comment with its id:
/// quotes first, prose as a blockquote and code as a fence, then the note as a plain paragraph.
public enum ReviewMarkdown {
    public static func text(for review: Review) -> String {
        let blocks = [frontMatter(review)] + review.items.enumerated().map { index, item in
            self.item(item, number: index + 1, in: review)
        }
        return blocks.joined(separator: "\n\n") + "\n"
    }

    private static func frontMatter(_ review: Review) -> String {
        var lines = ["---", "review: \(review.id)", "document: \(quoted(review.documentName))"]
        if let macName = review.macName {
            lines.append("mac: \(quoted(macName))")
        }
        lines.append("version: \(review.contentHash.hex)")
        lines.append("created: \(review.createdAt.formatted(.iso8601))")
        lines.append("items: \(review.items.count)")
        lines.append("---")
        return lines.joined(separator: "\n")
    }

    private static func item(_ item: ReviewItem, number: Int, in review: Review) -> String {
        var marker = "item \(number): \(item.id.uuidString.lowercased())"
        // The reader can reload the document between two clips. Say so when a quote is from other bytes.
        if let version = item.contentHash, version != review.contentHash {
            marker += ", from version \(version.hex)"
        }
        var blocks = ["<!-- \(marker) -->"]
        blocks += item.quotes.map(quote)
        let note = item.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty {
            blocks.append(note)
        }
        return blocks.joined(separator: "\n\n")
    }

    private static func quote(_ quote: ReviewQuote) -> String {
        switch quote {
        case .prose(let text):
            return lines(of: text)
                .map { $0.isEmpty ? ">" : "> \($0)" }
                .joined(separator: "\n")
        case .code(let text, let language):
            let fence = fence(for: text)
            return "\(fence)\(tag(language))\n\(text)\n\(fence)"
        }
    }

    private static let shortestFence = 3

    /// One backtick longer than any run in the code, so the code cannot close it.
    private static func fence(for code: String) -> String {
        var longest = 0
        var run = 0
        for character in code {
            run = character == "`" ? run + 1 : 0
            longest = max(longest, run)
        }
        return String(repeating: "`", count: max(shortestFence, longest + 1))
    }

    /// The first word of the fence tag. A backtick is not allowed there.
    private static func tag(_ language: String?) -> String {
        let word = language?.split(whereSeparator: \.isWhitespace).first ?? ""
        return word.contains("`") ? "" : String(word)
    }

    private static func lines(of text: String) -> [Substring] {
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    }

    /// A YAML double-quoted string on one line.
    private static func quoted(_ text: String) -> String {
        var result = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"":
                result += "\\\""
            case "\\":
                result += "\\\\"
            default:
                let isBreak = CharacterSet.newlines.contains(scalar) || CharacterSet.controlCharacters.contains(scalar)
                result += isBreak ? " " : String(scalar)
            }
        }
        return result + "\""
    }
}

/// The name a review is saved or shared under: `<document> review <short id>.md`.
///
/// The document name comes from the other device, so nothing in it can reach outside the folder.
public enum ReviewFileName {
    public static let fileExtension = "md"
    /// Longest document part, in UTF-8 bytes. A file name on disk holds 255, and the rest is added after it.
    static let maximumDocumentBytes = 180
    private static let markdownExtensions = [".md", ".markdown"]

    public static func name(for review: Review) -> String {
        name(documentName: review.documentName, suffix: review.id.short)
    }

    /// The same name with the whole id, for the rare case where another review already has the short one.
    static func longName(for review: Review) -> String {
        name(documentName: review.documentName, suffix: review.id.description)
    }

    private static func name(documentName: String, suffix: String) -> String {
        "\(base(documentName)) review \(suffix).\(fileExtension)"
    }

    private static func base(_ documentName: String) -> String {
        let lowercased = documentName.lowercased()
        let ending = markdownExtensions.first(where: lowercased.hasSuffix)
        let stem = documentName.dropLast(ending?.count ?? 0)
        let forbidden = CharacterSet(charactersIn: "/:\\").union(.controlCharacters).union(.newlines)
        let safe = String(String.UnicodeScalarView(stem.unicodeScalars.map { forbidden.contains($0) ? "-" : $0 }))
        // A leading dot would hide the file.
        var fitted = String(safe.drop { $0 == "." || $0.isWhitespace })
        while fitted.utf8.count > maximumDocumentBytes {
            fitted.removeLast()
        }
        fitted = fitted.trimmingCharacters(in: .whitespaces)
        return fitted.isEmpty ? "Document" : fitted
    }
}
