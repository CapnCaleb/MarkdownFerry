import Foundation
import UniformTypeIdentifiers

/// Which files this Mac will vend, and how a row names them.
///
/// `.md`, `.markdown`, `.txt`, and `.text` are accepted by name. Anything else has to be
/// markdown or plain text. Source code is plain text to the system, and it is not vended.
nonisolated enum VendedFileRules {
    static let markdownExtension = "md"
    static let longMarkdownExtension = "markdown"
    static let textExtension = "txt"
    static let longTextExtension = "text"

    static let extensions: Set<String> = [
        markdownExtension,
        longMarkdownExtension,
        textExtension,
        longTextExtension,
    ]

    /// Finder drops arrive as file URLs. The file is checked after the URL is in hand.
    static let dropTypes: [UTType] = [.fileURL]

    /// The import panel. A chosen file is still checked before it is vended.
    static let importTypes: [UTType] = [.markdown, .plainText]

    static func accepts(_ url: URL) -> Bool {
        let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType
        return accepts(fileExtension: url.pathExtension, contentType: type)
    }

    static func accepts(fileExtension: String, contentType: UTType?) -> Bool {
        if extensions.contains(fileExtension.lowercased()) {
            return true
        }
        guard let contentType else { return false }
        if contentType.conforms(to: .markdown) {
            return true
        }
        return contentType.conforms(to: .plainText) && !contentType.conforms(to: .sourceCode)
    }

    static func displayName(for url: URL) -> String {
        url.lastPathComponent
    }

    /// Parent folder. A folder inside the home directory is written with `~`.
    static func locationHint(for url: URL) -> String {
        let parent = resolvedPath(url.deletingLastPathComponent())
        let home = resolvedPath(FileManager.default.homeDirectoryForCurrentUser)
        if parent == home {
            return "~"
        }
        let prefix = home + "/"
        if parent.hasPrefix(prefix) {
            return "~/" + parent.dropFirst(prefix.count)
        }
        return parent
    }

    /// Path used to notice that the same file was added twice.
    static func identity(of url: URL) -> String {
        resolvedPath(url)
    }

    private static func resolvedPath(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }
}
