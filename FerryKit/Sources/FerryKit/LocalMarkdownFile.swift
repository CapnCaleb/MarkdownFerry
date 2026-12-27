import Foundation
import UniformTypeIdentifiers

/// Markdown read from a file the user picked or that another app handed over.
///
/// The bytes live in this value. Nothing here is a bookmark or a path to open again.
public struct LocalMarkdownDocument: Equatable, Sendable {
    public let title: String
    public let markdown: String

    public init(title: String, markdown: String) {
        self.title = title
        self.markdown = markdown
    }
}

/// Why a local file could not be opened into memory.
public enum LocalMarkdownError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The file could not be read.
    case unreadable
    /// The file is not UTF-8 text.
    case notUTF8
    /// The file is not markdown or plain text.
    case unsupportedType
    /// A system inbox copy is still in the app container.
    case inboxCopyRemains

    public var description: String {
        switch self {
        case .unreadable:
            "The file could not be read."
        case .notUTF8:
            "The file is not UTF-8 text."
        case .unsupportedType:
            "MarkdownFerry opens markdown and plain text."
        case .inboxCopyRemains:
            "The file could not be removed from the app."
        }
    }
}

/// Reads one markdown file into memory and then lets go of the file.
///
/// Security-scoped access ends before this returns. No bookmark is created, and the
/// file is not copied. A URL inside `inboxDirectory` is a copy the system made, and
/// that copy is deleted once the bytes are in memory, including when the read fails.
public enum LocalMarkdownFile {
    /// Types the file picker offers. A chosen file is still checked by ``accepts(url:)``.
    public static let readableTypes: [UTType] = [.markdown, .plainText]

    /// `.md`, `.markdown`, `.txt`, and `.text` are accepted by name. Anything else has to
    /// be markdown or plain text. Source code is plain text to the system, and it is not opened.
    public static func accepts(fileExtension: String, contentType: UTType?) -> Bool {
        switch fileExtension.lowercased() {
        case "md", "markdown", "txt", "text":
            return true
        default:
            break
        }
        guard let contentType else { return false }
        if contentType.conforms(to: .markdown) {
            return true
        }
        return contentType.conforms(to: .plainText) && !contentType.conforms(to: .sourceCode)
    }

    public static func accepts(_ url: URL) -> Bool {
        let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType
        return accepts(fileExtension: url.pathExtension, contentType: type)
    }

    /// `url` is an inbox copy when it is a file inside `inboxDirectory`, not the directory itself
    /// and not a sibling whose name only begins with the same letters.
    public static func isInboxCopy(_ url: URL, inboxDirectory: URL) -> Bool {
        let file = url.standardizedFileURL.pathComponents
        let inbox = inboxDirectory.standardizedFileURL.pathComponents
        guard file.count > inbox.count else { return false }
        return Array(file.prefix(inbox.count)) == inbox
    }

    public static func read(_ url: URL, inboxDirectory: URL) throws(LocalMarkdownError) -> LocalMarkdownDocument {
        let inboxCopy = isInboxCopy(url, inboxDirectory: inboxDirectory)
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }

        let document: LocalMarkdownDocument
        do {
            document = try contents(of: url)
        } catch let error {
            if inboxCopy {
                try removeInboxCopy(at: url)
            }
            throw error
        }
        if inboxCopy {
            try removeInboxCopy(at: url)
        }
        return document
    }

    private static func contents(of url: URL) throws(LocalMarkdownError) -> LocalMarkdownDocument {
        guard accepts(url) else { throw .unsupportedType }
        let data: Data
        do {
            data = try Data(contentsOf: url, options: [.uncached])
        } catch {
            throw .unreadable
        }
        guard let markdown = String(data: data, encoding: .utf8) else {
            throw .notUTF8
        }
        let name = url.lastPathComponent
        return LocalMarkdownDocument(title: name.isEmpty ? "Document" : name, markdown: markdown)
    }

    private static func removeInboxCopy(at url: URL) throws(LocalMarkdownError) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            throw .inboxCopyRemains
        }
    }
}
