import Foundation

/// A language a fenced code block can highlight.
public enum CodeLanguage: String, CaseIterable, Hashable, Sendable {
    case swift
    case dart
    case kotlin
    case javascript
    case typescript
    case python
    case json
    case yaml
    case shell
    case html
    case css
    case ruby
    case go
    case rust
    case c
    case cpp
    case objc
    case java
    case markdown
    case diff

    public var title: String {
        switch self {
        case .swift:
            "Swift"
        case .dart:
            "Dart"
        case .kotlin:
            "Kotlin"
        case .javascript:
            "JavaScript"
        case .typescript:
            "TypeScript"
        case .python:
            "Python"
        case .json:
            "JSON"
        case .yaml:
            "YAML"
        case .shell:
            "Shell"
        case .html:
            "HTML"
        case .css:
            "CSS"
        case .ruby:
            "Ruby"
        case .go:
            "Go"
        case .rust:
            "Rust"
        case .c:
            "C"
        case .cpp:
            "C++"
        case .objc:
            "Objective-C"
        case .java:
            "Java"
        case .markdown:
            "Markdown"
        case .diff:
            "Diff"
        }
    }

    /// The language named by a fence tag. Matching is case-insensitive and accepts common aliases.
    /// Nil when the tag is missing or not one of the languages this highlighter knows.
    public static func recognized(from fence: String?) -> CodeLanguage? {
        guard let token = fenceToken(fence) else { return nil }
        return aliases[token.lowercased()]
    }

    /// A caption for the fence. A known language uses its title. Anything else keeps the tag.
    /// Nil when the fence has no tag.
    public static func caption(from fence: String?) -> String? {
        guard let token = fenceToken(fence) else { return nil }
        if let language = aliases[token.lowercased()] {
            return language.title
        }
        return token
    }

    /// Whether the fence tag names a mermaid diagram. It is not a language this scanner highlights.
    static func isMermaid(fence: String?) -> Bool {
        fenceToken(fence)?.lowercased() == "mermaid"
    }
}

/// What a span of source is. ``plain`` is an identifier or other unclassified text.
public enum CodeTokenKind: String, CaseIterable, Hashable, Sendable {
    case plain
    case keyword
    case type
    case string
    case number
    case comment
    case attribute
    case punctuation
    case diffAdded
    case diffRemoved
    case diffHunk
    case diffFile
}

/// One classified span, in UTF-16 offsets of the code block's source.
public struct CodeToken: Hashable, Sendable {
    public var kind: CodeTokenKind
    public var utf16Location: Int
    public var utf16Length: Int

    public init(kind: CodeTokenKind, utf16Location: Int, utf16Length: Int) {
        self.kind = kind
        self.utf16Location = utf16Location
        self.utf16Length = utf16Length
    }
}

/// The tokens for one code block. ``language`` is nil when the fence tag is missing or unknown, and then ``tokens`` is empty.
public struct CodeHighlight: Hashable, Sendable {
    public var language: CodeLanguage?
    public var tokens: [CodeToken]

    public init(language: CodeLanguage?, tokens: [CodeToken]) {
        self.language = language
        self.tokens = tokens
    }
}

/// A code block stored on the rendered document. Highlighting runs once, while the document is parsed.
public struct RenderedCodeBlock: Hashable, Sendable {
    public var source: String
    public var language: CodeLanguage?
    /// Nil for an indented block and for a fence with no tag.
    public var caption: String?
    public var tokens: [CodeToken]
    /// True for a `mermaid` fence. The viewer draws it, and shows the source when it cannot.
    public var isMermaid: Bool

    public init(
        source: String,
        language: CodeLanguage?,
        caption: String?,
        tokens: [CodeToken],
        isMermaid: Bool = false
    ) {
        self.source = source
        self.language = language
        self.caption = caption
        self.tokens = tokens
        self.isMermaid = isMermaid
    }

    /// What to write after the fence when this code is quoted. Nil when the block had no tag.
    public var fenceTag: String? {
        isMermaid ? "mermaid" : language?.rawValue ?? caption
    }
}

/// Attribute key for ``RenderedCodeBlock`` on the object-replacement character that stands in for the block.
public struct RenderedCodeBlockAttribute: AttributedStringKey, Sendable {
    public typealias Value = RenderedCodeBlock
    public static let name = "com.caleb.markdownferry.code-block"
    public static let inherited = false
}

/// Token colors for one reading theme. Each color is drawn on that theme's code background.
public struct CodeSyntaxPalette: Hashable, Sendable {
    public var plain: DocumentPaletteColor
    public var keyword: DocumentPaletteColor
    public var type: DocumentPaletteColor
    public var string: DocumentPaletteColor
    public var number: DocumentPaletteColor
    public var comment: DocumentPaletteColor
    public var attribute: DocumentPaletteColor
    public var punctuation: DocumentPaletteColor
    public var diffAdded: DocumentPaletteColor
    public var diffRemoved: DocumentPaletteColor
    public var diffHunk: DocumentPaletteColor
    public var diffFile: DocumentPaletteColor

    public init(
        plain: DocumentPaletteColor,
        keyword: DocumentPaletteColor,
        type: DocumentPaletteColor,
        string: DocumentPaletteColor,
        number: DocumentPaletteColor,
        comment: DocumentPaletteColor,
        attribute: DocumentPaletteColor,
        punctuation: DocumentPaletteColor,
        diffAdded: DocumentPaletteColor,
        diffRemoved: DocumentPaletteColor,
        diffHunk: DocumentPaletteColor,
        diffFile: DocumentPaletteColor
    ) {
        self.plain = plain
        self.keyword = keyword
        self.type = type
        self.string = string
        self.number = number
        self.comment = comment
        self.attribute = attribute
        self.punctuation = punctuation
        self.diffAdded = diffAdded
        self.diffRemoved = diffRemoved
        self.diffHunk = diffHunk
        self.diffFile = diffFile
    }

    public func color(for kind: CodeTokenKind) -> DocumentPaletteColor {
        switch kind {
        case .plain:
            plain
        case .keyword:
            keyword
        case .type:
            type
        case .string:
            string
        case .number:
            number
        case .comment:
            comment
        case .attribute:
            attribute
        case .punctuation:
            punctuation
        case .diffAdded:
            diffAdded
        case .diffRemoved:
            diffRemoved
        case .diffHunk:
            diffHunk
        case .diffFile:
            diffFile
        }
    }

    /// Every kind uses one color. A custom theme that does not name syntax colors stays readable.
    public static func monochrome(_ color: DocumentPaletteColor) -> CodeSyntaxPalette {
        CodeSyntaxPalette(
            plain: color,
            keyword: color,
            type: color,
            string: color,
            number: color,
            comment: color,
            attribute: color,
            punctuation: color,
            diffAdded: color,
            diffRemoved: color,
            diffHunk: color,
            diffFile: color
        )
    }
}

/// Classifies a code block in one pass. Unknown and missing tags are left unhighlighted.
public enum CodeHighlighter {
    public static func highlight(_ source: String, languageTag: String?) -> CodeHighlight {
        guard let language = CodeLanguage.recognized(from: languageTag) else {
            return CodeHighlight(language: nil, tokens: [])
        }
        let tokens: [CodeToken]
        if language == .diff {
            tokens = DiffScanner(source: source).run()
        } else {
            var scanner = SourceScanner(source: source, grammar: Grammar.make(language))
            tokens = scanner.run()
        }
        return CodeHighlight(language: language, tokens: tokens)
    }
}

private enum CodeLanguageTable {
    static let aliases: [String: CodeLanguage] = [
        "swift": .swift,
        "dart": .dart,
        "flutter": .dart,
        "kotlin": .kotlin,
        "kt": .kotlin,
        "kts": .kotlin,
        "javascript": .javascript,
        "js": .javascript,
        "jsx": .javascript,
        "node": .javascript,
        "typescript": .typescript,
        "ts": .typescript,
        "tsx": .typescript,
        "python": .python,
        "py": .python,
        "python3": .python,
        "json": .json,
        "jsonc": .json,
        "yaml": .yaml,
        "yml": .yaml,
        "shell": .shell,
        "sh": .shell,
        "bash": .shell,
        "zsh": .shell,
        "shellscript": .shell,
        "html": .html,
        "xml": .html,
        "xhtml": .html,
        "svg": .html,
        "css": .css,
        "ruby": .ruby,
        "rb": .ruby,
        "go": .go,
        "golang": .go,
        "rust": .rust,
        "rs": .rust,
        "c": .c,
        "h": .c,
        "cpp": .cpp,
        "c++": .cpp,
        "cc": .cpp,
        "cxx": .cpp,
        "hpp": .cpp,
        "hh": .cpp,
        "hxx": .cpp,
        "objc": .objc,
        "objective-c": .objc,
        "objectivec": .objc,
        "m": .objc,
        "mm": .objc,
        "java": .java,
        "markdown": .markdown,
        "md": .markdown,
        "diff": .diff,
        "patch": .diff,
    ]
}

private extension CodeLanguage {
    static func fenceToken(_ fence: String?) -> String? {
        guard let fence else { return nil }
        let trimmed = fence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let raw = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "," }).first.map(String.init) ?? trimmed
        var name = raw
        if name.hasPrefix("{"), name.hasSuffix("}"), name.count >= 2 {
            name = String(name.dropFirst().dropLast())
        }
        if name.hasPrefix(".") {
            name = String(name.dropFirst())
        }
        let lowered = name.lowercased()
        if lowered.hasPrefix("language-") {
            name = String(name.dropFirst("language-".count))
        }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    static var aliases: [String: CodeLanguage] { CodeLanguageTable.aliases }
}

private struct StringRules {
    var doubleQuote = true
    var singleQuote = false
    var triple = false
    var backtick = false
    var backtickEscapes = true
    var rawHash = false
    var characterLiteral = false
    var rustApostrophe = false
    var prefixes = false
}

private struct Grammar {
    var keywords: Set<String> = []
    var types: Set<String> = []
    var lineComment: String?
    var blockComment = false
    var strings = StringRules()
    var atAttributes = false
    var hashAttributes = false
    var preprocessor = false
    var capitalizedTypes = false
    var suffixTTypes = false
    var dollarIdentifiers = false
    var jsx = false
    var html = false
    var css = false
    var shellVariables = false
    var rubySymbols = false
    var rubyMethodSuffix = false
    var yamlKeys = false
    var markdown = false
    var dottedAttributes = false

    static func make(_ language: CodeLanguage) -> Grammar {
        switch language {
        case .swift:
            return family(
                keywords: Keyword.swift,
                types: Keyword.swiftTypes,
                line: "//",
                block: true,
                strings: StringRules(doubleQuote: true, triple: true, rawHash: true, characterLiteral: true),
                at: true,
                hash: true,
                capitalized: true
            )
        case .dart:
            return family(
                keywords: Keyword.dart,
                types: Keyword.dartTypes,
                line: "//",
                block: true,
                strings: StringRules(doubleQuote: true, singleQuote: true, triple: true),
                at: true,
                capitalized: true,
                dollar: true
            )
        case .kotlin:
            return family(
                keywords: Keyword.kotlin,
                types: Keyword.kotlinTypes,
                line: "//",
                block: true,
                strings: StringRules(doubleQuote: true, triple: true, characterLiteral: true),
                at: true,
                capitalized: true
            )
        case .javascript:
            return family(
                keywords: Keyword.javascript,
                types: [],
                line: "//",
                block: true,
                strings: StringRules(doubleQuote: true, singleQuote: true, backtick: true),
                capitalized: true,
                dollar: true,
                jsx: true
            )
        case .typescript:
            return family(
                keywords: Keyword.typescript,
                types: Keyword.typescriptTypes,
                line: "//",
                block: true,
                strings: StringRules(doubleQuote: true, singleQuote: true, backtick: true),
                capitalized: true,
                dollar: true,
                jsx: true
            )
        case .python:
            return family(
                keywords: Keyword.python,
                types: Keyword.pythonTypes,
                line: "#",
                block: false,
                strings: StringRules(doubleQuote: true, singleQuote: true, triple: true, prefixes: true),
                at: true,
                capitalized: true,
                dotted: true
            )
        case .json:
            return family(
                keywords: Keyword.json,
                types: [],
                line: nil,
                block: false,
                strings: StringRules(doubleQuote: true)
            )
        case .yaml:
            var grammar = family(
                keywords: Keyword.yaml,
                types: [],
                line: "#",
                block: false,
                strings: StringRules(doubleQuote: true, singleQuote: true)
            )
            grammar.yamlKeys = true
            return grammar
        case .shell:
            var grammar = family(
                keywords: Keyword.shell,
                types: [],
                line: "#",
                block: false,
                strings: StringRules(doubleQuote: true, singleQuote: true),
                dollar: true
            )
            grammar.shellVariables = true
            return grammar
        case .html:
            var grammar = family(
                keywords: [],
                types: [],
                line: nil,
                block: false,
                strings: StringRules(doubleQuote: true, singleQuote: true)
            )
            grammar.html = true
            return grammar
        case .css:
            var grammar = family(
                keywords: Keyword.css,
                types: [],
                line: nil,
                block: true,
                strings: StringRules(doubleQuote: true, singleQuote: true),
                at: true
            )
            grammar.css = true
            return grammar
        case .ruby:
            var grammar = family(
                keywords: Keyword.ruby,
                types: [],
                line: "#",
                block: false,
                strings: StringRules(doubleQuote: true, singleQuote: true),
                capitalized: true,
                dollar: true
            )
            grammar.rubySymbols = true
            grammar.rubyMethodSuffix = true
            return grammar
        case .go:
            return family(
                keywords: Keyword.go,
                types: Keyword.goTypes,
                line: "//",
                block: true,
                strings: StringRules(doubleQuote: true, backtick: true, backtickEscapes: false, characterLiteral: true),
                capitalized: true
            )
        case .rust:
            return family(
                keywords: Keyword.rust,
                types: Keyword.rustTypes,
                line: "//",
                block: true,
                strings: StringRules(doubleQuote: true, rawHash: true, characterLiteral: true, rustApostrophe: true),
                hash: true,
                capitalized: true
            )
        case .c:
            return family(
                keywords: Keyword.c,
                types: Keyword.cTypes,
                line: "//",
                block: true,
                strings: StringRules(doubleQuote: true, characterLiteral: true),
                hash: false,
                preprocessor: true,
                suffixT: true
            )
        case .cpp:
            return family(
                keywords: Keyword.cpp,
                types: Keyword.cppTypes,
                line: "//",
                block: true,
                strings: StringRules(doubleQuote: true, rawHash: true, characterLiteral: true),
                hash: false,
                preprocessor: true,
                capitalized: true,
                suffixT: true
            )
        case .objc:
            return family(
                keywords: Keyword.objc,
                types: Keyword.objcTypes,
                line: "//",
                block: true,
                strings: StringRules(doubleQuote: true, characterLiteral: true),
                at: true,
                preprocessor: true,
                capitalized: true,
                suffixT: true
            )
        case .java:
            return family(
                keywords: Keyword.java,
                types: Keyword.javaTypes,
                line: "//",
                block: true,
                strings: StringRules(doubleQuote: true, triple: true, characterLiteral: true),
                at: true,
                capitalized: true
            )
        case .markdown:
            var grammar = family(
                keywords: [],
                types: [],
                line: nil,
                block: false,
                strings: StringRules(doubleQuote: false)
            )
            grammar.markdown = true
            return grammar
        case .diff:
            return Grammar()
        }
    }

    private static func family(
        keywords: Set<String>,
        types: Set<String>,
        line: String?,
        block: Bool,
        strings: StringRules,
        at: Bool = false,
        hash: Bool = false,
        preprocessor: Bool = false,
        capitalized: Bool = false,
        suffixT: Bool = false,
        dollar: Bool = false,
        jsx: Bool = false,
        dotted: Bool = false
    ) -> Grammar {
        Grammar(
            keywords: keywords,
            types: types,
            lineComment: line,
            blockComment: block,
            strings: strings,
            atAttributes: at,
            hashAttributes: hash,
            preprocessor: preprocessor,
            capitalizedTypes: capitalized,
            suffixTTypes: suffixT,
            dollarIdentifiers: dollar,
            jsx: jsx,
            dottedAttributes: dotted
        )
    }
}

private struct TokenList {
    var tokens: [CodeToken] = []

    mutating func add(_ kind: CodeTokenKind, location: Int, length: Int) {
        guard length > 0 else { return }
        if let last = tokens.last, last.kind == kind, last.utf16Location + last.utf16Length == location {
            tokens[tokens.count - 1].utf16Length += length
        } else {
            tokens.append(CodeToken(kind: kind, utf16Location: location, utf16Length: length))
        }
    }
}

private struct SourceScanner {
    let source: String
    let grammar: Grammar
    var index: String.Index
    var utf16 = 0
    var tokens = TokenList()
    var onlyWhitespaceOnLine = true
    var braceDepth = 0

    init(source: String, grammar: Grammar) {
        self.source = source
        self.grammar = grammar
        index = source.startIndex
    }

    mutating func run() -> [CodeToken] {
        while index < source.endIndex {
            let before = index
            if scanNext() {
                if index == before {
                    emitOne()
                }
                continue
            }
            emitOne()
        }
        return tokens.tokens
    }

    mutating func scanNext() -> Bool {
        if grammar.markdown, scanMarkdownLineStart() { return true }
        if grammar.yamlKeys, scanYAMLListOrKey() { return true }
        if grammar.preprocessor, scanPreprocessor() { return true }
        if scanWhitespace() { return true }
        if scanComment() { return true }
        if scanString() { return true }
        if grammar.markdown, scanMarkdownLink() { return true }
        if grammar.markdown, scanBacktick() { return true }
        if grammar.shellVariables, scanShellVariable() { return true }
        if grammar.strings.rawHash, scanRawHashString() { return true }
        if grammar.hashAttributes, scanHashAttribute() { return true }
        if grammar.atAttributes, scanAtAttribute() { return true }
        if grammar.rubySymbols, scanRubySymbol() { return true }
        if grammar.css, scanCSSMark() { return true }
        if grammar.html || grammar.jsx, scanTag() { return true }
        if scanNumber() { return true }
        if scanWord() { return true }
        return false
    }

    mutating func scanWhitespace() -> Bool {
        guard index < source.endIndex, isWhitespace(source[index]) else { return false }
        let start = utf16
        while index < source.endIndex, isWhitespace(source[index]) {
            _ = consume()
        }
        tokens.add(.plain, location: start, length: utf16 - start)
        return true
    }

    mutating func scanComment() -> Bool {
        if let line = grammar.lineComment, starts(with: line) {
            if line == "#", grammar.hashAttributes || rawHashStart() != nil { return false }
            let start = utf16
            while index < source.endIndex {
                let character = consume()
                if character == "\n" || character == "\r" { break }
            }
            tokens.add(.comment, location: start, length: utf16 - start)
            return true
        }
        if grammar.blockComment, starts(with: "/*") {
            let start = utf16
            _ = consumePrefix("/*")
            while index < source.endIndex, !starts(with: "*/") {
                _ = consume()
            }
            _ = consumePrefix("*/")
            tokens.add(.comment, location: start, length: utf16 - start)
            return true
        }
        return false
    }

    mutating func scanString() -> Bool {
        if grammar.strings.prefixes, scanPrefixedString() { return true }
        if grammar.strings.triple, starts(with: "\"\"\"") || (grammar.strings.singleQuote && starts(with: "'''")) {
            let quote: Character = starts(with: "\"\"\"") ? "\"" : "'"
            return scanQuoted(delimiter: quote, count: 3, escapes: true)
        }
        if grammar.strings.rustApostrophe, scanRustApostrophe() { return true }
        if grammar.strings.characterLiteral, scanCharacterLiteral() { return true }
        if grammar.strings.doubleQuote, starts(with: "\"") {
            return scanQuoted(delimiter: "\"", count: 1, escapes: true)
        }
        if grammar.strings.singleQuote, starts(with: "'") {
            return scanQuoted(delimiter: "'", count: 1, escapes: true)
        }
        if grammar.strings.backtick, starts(with: "`") {
            return scanQuoted(delimiter: "`", count: 1, escapes: grammar.strings.backtickEscapes)
        }
        return false
    }

    mutating func scanPrefixedString() -> Bool {
        guard let prefix = stringPrefixLength(), prefix > 0 else { return false }
        let start = utf16
        for _ in 0..<prefix {
            _ = consume()
        }
        let opened: Bool
        if starts(with: "\"\"\"") || starts(with: "'''") {
            let quote: Character = starts(with: "\"") ? "\"" : "'"
            opened = scanQuoted(delimiter: quote, count: 3, escapes: true)
        } else if starts(with: "\"") {
            opened = scanQuoted(delimiter: "\"", count: 1, escapes: true)
        } else if starts(with: "'") {
            opened = scanQuoted(delimiter: "'", count: 1, escapes: true)
        } else {
            opened = false
        }
        guard opened else { return false }
        // The prefix and the quotes are one string. Coalesce by rewriting the tail.
        if let last = tokens.tokens.last, last.utf16Location > start {
            let end = last.utf16Location + last.utf16Length
            tokens.tokens.removeLast()
            tokens.add(.string, location: start, length: end - start)
        }
        return true
    }

    mutating func scanQuoted(delimiter: Character, count: Int, escapes: Bool) -> Bool {
        let marker = String(repeating: String(delimiter), count: count)
        guard starts(with: marker) else { return false }
        let start = utf16
        _ = consumePrefix(marker)
        while index < source.endIndex {
            if escapes, starts(with: "\\") {
                _ = consume()
                if index < source.endIndex { _ = consume() }
                continue
            }
            if starts(with: marker) {
                _ = consumePrefix(marker)
                break
            }
            _ = consume()
        }
        tokens.add(.string, location: start, length: utf16 - start)
        return true
    }

    mutating func scanCharacterLiteral() -> Bool {
        guard starts(with: "'"), !grammar.strings.singleQuote else { return false }
        let startIndex = index
        let start = utf16
        _ = consume()
        if starts(with: "\\"), index < source.endIndex {
            _ = consume()
            if index < source.endIndex { _ = consume() }
        } else if index < source.endIndex, source[index] != "'" {
            _ = consume()
        } else {
            index = startIndex
            utf16 = start
            return false
        }
        guard starts(with: "'") else {
            index = startIndex
            utf16 = start
            onlyWhitespaceOnLine = columnIsClear(upTo: startIndex)
            return false
        }
        _ = consume()
        tokens.add(.string, location: start, length: utf16 - start)
        return true
    }

    mutating func scanRustApostrophe() -> Bool {
        guard starts(with: "'") else { return false }
        if scanCharacterLiteral() { return true }
        let next = peek(offset: 1)
        guard let next, isIdentStart(next) else { return false }
        let start = utf16
        _ = consume()
        _ = consumeIdentifier()
        tokens.add(.attribute, location: start, length: utf16 - start)
        return true
    }

    mutating func scanRawHashString() -> Bool {
        guard let hashes = rawHashStart() else { return false }
        let start = utf16
        for _ in 0..<hashes { _ = consume() }
        _ = consume()
        let closing = "\"" + String(repeating: "#", count: hashes)
        while index < source.endIndex, !starts(with: closing) {
            _ = consume()
        }
        _ = consumePrefix(closing)
        tokens.add(.string, location: start, length: utf16 - start)
        return true
    }

    mutating func scanPreprocessor() -> Bool {
        guard onlyWhitespaceOnLine, starts(with: "#"), rawHashStart() == nil else { return false }
        let start = utf16
        _ = consume()
        _ = consumeIdentifier()
        tokens.add(.attribute, location: start, length: utf16 - start)
        return true
    }

    mutating func scanHashAttribute() -> Bool {
        guard starts(with: "#"), rawHashStart() == nil else { return false }
        let start = utf16
        _ = consume()
        if starts(with: "!") { _ = consume() }
        if starts(with: "[") {
            consumeBracketed(open: "[", close: "]")
        } else {
            _ = consumeIdentifier()
        }
        tokens.add(.attribute, location: start, length: utf16 - start)
        return true
    }

    mutating func scanAtAttribute() -> Bool {
        guard starts(with: "@") else { return false }
        let next = peek(offset: 1)
        guard let next, isIdentStart(next) else { return false }
        let start = utf16
        _ = consume()
        _ = consumeIdentifier()
        if grammar.dottedAttributes {
            while starts(with: "."), let after = peek(offset: 1), isIdentStart(after) {
                _ = consume()
                _ = consumeIdentifier()
            }
        }
        tokens.add(.attribute, location: start, length: utf16 - start)
        return true
    }

    mutating func scanRubySymbol() -> Bool {
        guard starts(with: ":"), !starts(with: "::") else { return false }
        let next = peek(offset: 1)
        guard let next, isIdentStart(next) else { return false }
        let start = utf16
        _ = consume()
        _ = consumeIdentifier()
        if grammar.rubyMethodSuffix { consumeRubySuffix() }
        tokens.add(.attribute, location: start, length: utf16 - start)
        return true
    }

    mutating func scanShellVariable() -> Bool {
        guard starts(with: "$") else { return false }
        let start = utf16
        _ = consume()
        if starts(with: "{") {
            consumeBracketed(open: "{", close: "}")
        } else if index < source.endIndex, isIdentStart(source[index]) || source[index].isNumber || source[index] == "#" {
            _ = consume()
            while index < source.endIndex, isIdentContinue(source[index]) {
                _ = consume()
            }
        }
        tokens.add(.attribute, location: start, length: utf16 - start)
        return true
    }

    mutating func scanCSSMark() -> Bool {
        if starts(with: "."), let next = peek(offset: 1), isIdentStart(next), braceDepth == 0 {
            let start = utf16
            _ = consume()
            _ = consumeIdentifier()
            tokens.add(.attribute, location: start, length: utf16 - start)
            return true
        }
        guard starts(with: "#") else { return false }
        if let length = hexColorDigits() {
            let start = utf16
            _ = consume()
            for _ in 0..<length { _ = consume() }
            tokens.add(.number, location: start, length: utf16 - start)
            return true
        }
        if braceDepth == 0, let next = peek(offset: 1), isIdentStart(next) {
            let start = utf16
            _ = consume()
            _ = consumeIdentifier()
            tokens.add(.attribute, location: start, length: utf16 - start)
            return true
        }
        return false
    }

    mutating func scanTag() -> Bool {
        guard starts(with: "<") else { return false }
        if starts(with: "<!--") {
            let start = utf16
            _ = consumePrefix("<!--")
            while index < source.endIndex, !starts(with: "-->") {
                _ = consume()
            }
            _ = consumePrefix("-->")
            tokens.add(.comment, location: start, length: utf16 - start)
            return true
        }
        guard looksLikeTag() else { return false }
        let start = utf16
        _ = consume()
        if starts(with: "/") { _ = consume() }
        tokens.add(.punctuation, location: start, length: utf16 - start)
        if index < source.endIndex, isIdentStart(source[index]) {
            let name = utf16
            _ = consumeIdentifier()
            tokens.add(.keyword, location: name, length: utf16 - name)
        }
        while index < source.endIndex {
            if starts(with: "/>") || starts(with: ">") {
                let mark = utf16
                if starts(with: "/>") {
                    _ = consumePrefix("/>")
                } else {
                    _ = consume()
                }
                tokens.add(.punctuation, location: mark, length: utf16 - mark)
                return true
            }
            if grammar.jsx, starts(with: "{") { return true }
            if scanWhitespace() { continue }
            if scanString() { continue }
            if isIdentStart(source[index]) {
                let name = utf16
                _ = consumeIdentifier()
                tokens.add(.attribute, location: name, length: utf16 - name)
                continue
            }
            emitOne()
        }
        return true
    }

    mutating func scanNumber() -> Bool {
        guard index < source.endIndex else { return false }
        let character = source[index]
        if character == "." {
            guard let next = peek(offset: 1), next.isNumber else { return false }
        } else if !character.isNumber {
            return false
        }
        let start = utf16
        if starts(with: "0x") || starts(with: "0X") || starts(with: "0b") || starts(with: "0B") || starts(with: "0o") || starts(with: "0O") {
            _ = consume()
            _ = consume()
            while index < source.endIndex, isHexOrUnderscore(source[index]) {
                _ = consume()
            }
            tokens.add(.number, location: start, length: utf16 - start)
            return true
        }
        var dotted = character == "."
        _ = consume()
        while index < source.endIndex {
            let current = source[index]
            if current.isNumber || current == "_" {
                _ = consume()
                continue
            }
            if current == ".", !dotted, let next = peek(offset: 1), next.isNumber {
                dotted = true
                _ = consume()
                continue
            }
            if current == "e" || current == "E" {
                let sign = peek(offset: 1)
                let digits = peek(offset: sign == "+" || sign == "-" ? 2 : 1)
                if let digits, digits.isNumber {
                    _ = consume()
                    if sign == "+" || sign == "-" { _ = consume() }
                    while index < source.endIndex, source[index].isNumber || source[index] == "_" {
                        _ = consume()
                    }
                }
                break
            }
            break
        }
        tokens.add(.number, location: start, length: utf16 - start)
        return true
    }

    mutating func scanWord() -> Bool {
        guard index < source.endIndex, isIdentStart(source[index]) else { return false }
        let start = utf16
        _ = consumeIdentifier()
        if grammar.rubyMethodSuffix { consumeRubySuffix() }
        let length = utf16 - start
        let word = utf16Slice(location: start, length: length)
        let kind = classify(word)
        tokens.add(kind, location: start, length: length)
        return true
    }

    mutating func scanMarkdownLineStart() -> Bool {
        guard onlyWhitespaceOnLine else { return false }
        if starts(with: "```") || starts(with: "~~~") {
            return consumeRestOfLine(as: .punctuation)
        }
        if isATXHeading() {
            return consumeRestOfLine(as: .keyword)
        }
        if starts(with: ">"), atLineMarker() {
            let start = utf16
            _ = consume()
            tokens.add(.punctuation, location: start, length: utf16 - start)
            return true
        }
        return false
    }

    mutating func scanMarkdownLink() -> Bool {
        guard starts(with: "](") else { return false }
        let start = utf16
        _ = consumePrefix("](")
        tokens.add(.punctuation, location: start, length: utf16 - start)
        let url = utf16
        while index < source.endIndex, source[index] != ")", source[index] != "\n", source[index] != "\r" {
            _ = consume()
        }
        if utf16 > url {
            tokens.add(.string, location: url, length: utf16 - url)
        }
        if starts(with: ")") {
            let mark = utf16
            _ = consume()
            tokens.add(.punctuation, location: mark, length: utf16 - mark)
        }
        return true
    }

    mutating func scanBacktick() -> Bool {
        guard starts(with: "`") else { return false }
        let start = utf16
        _ = consume()
        while index < source.endIndex, source[index] != "`", source[index] != "\n", source[index] != "\r" {
            _ = consume()
        }
        if starts(with: "`") { _ = consume() }
        tokens.add(.string, location: start, length: utf16 - start)
        return true
    }

    mutating func scanYAMLListOrKey() -> Bool {
        guard onlyWhitespaceOnLine else { return false }
        if starts(with: "- ") || starts(with: "-\t") {
            let start = utf16
            _ = consume()
            tokens.add(.punctuation, location: start, length: utf16 - start)
            return true
        }
        guard index < source.endIndex, isIdentStart(source[index]) else { return false }
        let savedIndex = index
        let savedUTF = utf16
        let savedColumn = onlyWhitespaceOnLine
        _ = consumeIdentifier()
        var cursor = index
        while cursor < source.endIndex, source[cursor] == " " || source[cursor] == "\t" {
            cursor = source.index(after: cursor)
        }
        guard cursor < source.endIndex, source[cursor] == ":" else {
            index = savedIndex
            utf16 = savedUTF
            onlyWhitespaceOnLine = savedColumn
            return false
        }
        tokens.add(.attribute, location: savedUTF, length: utf16 - savedUTF)
        return true
    }

    func classify(_ word: String) -> CodeTokenKind {
        if grammar.css, braceDepth > 0 {
            if nextNonSpace(is: ":") { return .attribute }
            if grammar.keywords.contains(word) { return .keyword }
            return .plain
        }
        if grammar.css, braceDepth == 0 {
            if grammar.keywords.contains(word) { return .keyword }
            return .type
        }
        if grammar.keywords.contains(word) { return .keyword }
        if grammar.types.contains(word) { return .type }
        if grammar.suffixTTypes, word.hasSuffix("_t"), word.count > 2 { return .type }
        if grammar.capitalizedTypes, let first = word.first, first.isUppercase { return .type }
        return .plain
    }

    mutating func consumeRestOfLine(as kind: CodeTokenKind) -> Bool {
        let start = utf16
        while index < source.endIndex {
            let character = consume()
            if character == "\n" || character == "\r" { break }
        }
        tokens.add(kind, location: start, length: utf16 - start)
        return true
    }

    mutating func consumeBracketed(open: String, close: Character) {
        _ = consumePrefix(open)
        var depth = 1
        while index < source.endIndex, depth > 0 {
            let character = consume()
            if String(character) == open { depth += 1 }
            if character == close { depth -= 1 }
            if character == "\n" { break }
        }
    }

    @discardableResult
    mutating func consumeIdentifier() -> Bool {
        guard index < source.endIndex, isIdentStart(source[index]) else { return false }
        _ = consume()
        while index < source.endIndex, isIdentContinue(source[index]) {
            _ = consume()
        }
        return true
    }

    mutating func consumeRubySuffix() {
        guard index < source.endIndex else { return }
        let character = source[index]
        guard character == "?" || character == "!" else { return }
        let next = peek(offset: 1)
        if let next, isIdentContinue(next) { return }
        _ = consume()
    }

    mutating func emitOne() {
        guard index < source.endIndex else { return }
        let start = utf16
        let character = consume()
        if character == "{" { braceDepth += 1 }
        if character == "}" { braceDepth = max(0, braceDepth - 1) }
        let kind: CodeTokenKind
        if grammar.yamlKeys, character == "~" {
            kind = .keyword
        } else if isPunctuation(character) {
            kind = .punctuation
        } else {
            kind = .plain
        }
        tokens.add(kind, location: start, length: utf16 - start)
    }

    mutating func consume() -> Character {
        let character = source[index]
        index = source.index(after: index)
        utf16 += character.utf16.count
        if character == "\n" || character == "\r" {
            onlyWhitespaceOnLine = true
        } else if character != " " && character != "\t" {
            onlyWhitespaceOnLine = false
        }
        return character
    }

    @discardableResult
    mutating func consumePrefix(_ prefix: String) -> Bool {
        guard starts(with: prefix) else { return false }
        for _ in prefix {
            _ = consume()
        }
        return true
    }

    func starts(with prefix: String) -> Bool {
        source[index...].hasPrefix(prefix)
    }

    func peek(offset: Int) -> Character? {
        guard let next = source.index(index, offsetBy: offset, limitedBy: source.endIndex), next < source.endIndex else {
            return nil
        }
        return source[next]
    }

    func isIdentStart(_ character: Character) -> Bool {
        if character.isLetter || character == "_" { return true }
        return grammar.dollarIdentifiers && character == "$"
    }

    func isIdentContinue(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_" || (grammar.dollarIdentifiers && character == "$")
    }

    func isWhitespace(_ character: Character) -> Bool {
        character == " " || character == "\t" || character == "\n" || character == "\r"
    }

    func isPunctuation(_ character: Character) -> Bool {
        "(){}[].,;:+-*/%=<>!&|?~^\\@#$`'\"".contains(character)
    }

    func isHexOrUnderscore(_ character: Character) -> Bool {
        character.isHexDigit || character == "_"
    }

    func rawHashStart() -> Int? {
        guard grammar.strings.rawHash, index < source.endIndex, source[index] == "#" else { return nil }
        var cursor = index
        var count = 0
        while cursor < source.endIndex, source[cursor] == "#" {
            count += 1
            cursor = source.index(after: cursor)
        }
        guard cursor < source.endIndex, source[cursor] == "\"" else { return nil }
        return count
    }

    func stringPrefixLength() -> Int? {
        var cursor = index
        var count = 0
        while cursor < source.endIndex, count < 2, source[cursor].isLetter {
            count += 1
            cursor = source.index(after: cursor)
        }
        guard count > 0, cursor < source.endIndex, source[cursor] == "\"" || source[cursor] == "'" else { return nil }
        let prefix = source[index..<cursor].lowercased()
        let allowed: Set<String> = ["f", "r", "b", "u", "fr", "rf", "br", "rb"]
        return allowed.contains(prefix) ? count : nil
    }

    func hexColorDigits() -> Int? {
        guard starts(with: "#") else { return nil }
        var cursor = source.index(after: index)
        var count = 0
        while cursor < source.endIndex, source[cursor].isHexDigit, count < 8 {
            count += 1
            cursor = source.index(after: cursor)
        }
        guard count == 3 || count == 4 || count == 6 || count == 8 else { return nil }
        if cursor < source.endIndex, isIdentContinue(source[cursor]) { return nil }
        return count
    }

    func looksLikeTag() -> Bool {
        guard starts(with: "<") else { return false }
        if !grammar.html, precededByIdentifier() { return false }
        var cursor = source.index(after: index)
        if cursor < source.endIndex, source[cursor] == "/" {
            cursor = source.index(after: cursor)
        }
        guard cursor < source.endIndex else { return false }
        let character = source[cursor]
        guard character.isLetter else { return false }
        if grammar.html { return true }
        if character.isUppercase { return true }
        return HTMLTag.names.contains(readIdentifier(from: cursor).lowercased())
    }

    func precededByIdentifier() -> Bool {
        guard index > source.startIndex else { return false }
        let previous = source.index(before: index)
        return isIdentContinue(source[previous])
    }

    func readIdentifier(from start: String.Index) -> String {
        var cursor = start
        var text = ""
        while cursor < source.endIndex, isIdentContinue(source[cursor]) {
            text.append(source[cursor])
            cursor = source.index(after: cursor)
        }
        return text
    }

    func isATXHeading() -> Bool {
        var cursor = index
        var count = 0
        while cursor < source.endIndex, source[cursor] == "#", count < 7 {
            count += 1
            cursor = source.index(after: cursor)
        }
        guard (1...6).contains(count) else { return false }
        if cursor == source.endIndex { return true }
        let next = source[cursor]
        return next == " " || next == "\t" || next == "\n" || next == "\r"
    }

    func atLineMarker() -> Bool {
        guard let next = peek(offset: 1) else { return true }
        return next == " " || next == "\t" || next == "\n" || next == "\r" || next == ">"
    }

    func nextNonSpace(is target: Character) -> Bool {
        var cursor = index
        while cursor < source.endIndex, source[cursor] == " " || source[cursor] == "\t" {
            cursor = source.index(after: cursor)
        }
        return cursor < source.endIndex && source[cursor] == target
    }

    func utf16Slice(location: Int, length: Int) -> String {
        let view = source.utf16
        guard let start = view.index(view.startIndex, offsetBy: location, limitedBy: view.endIndex),
              let end = view.index(start, offsetBy: length, limitedBy: view.endIndex) else {
            return ""
        }
        return String(decoding: view[start..<end], as: UTF16.self)
    }

    func columnIsClear(upTo limit: String.Index) -> Bool {
        var cursor = source.startIndex
        var clear = true
        while cursor < limit {
            let character = source[cursor]
            if character == "\n" || character == "\r" {
                clear = true
            } else if character != " " && character != "\t" {
                clear = false
            }
            cursor = source.index(after: cursor)
        }
        return clear
    }
}

private struct DiffScanner {
    let source: String

    func run() -> [CodeToken] {
        var tokens: [CodeToken] = []
        var index = source.startIndex
        var utf16 = 0
        while index < source.endIndex {
            let lineStart = utf16
            var line = ""
            while index < source.endIndex {
                let character = source[index]
                index = source.index(after: index)
                utf16 += character.utf16.count
                if character == "\n" || character == "\r" {
                    if character == "\r", index < source.endIndex, source[index] == "\n" {
                        index = source.index(after: index)
                        utf16 += 1
                    }
                    break
                }
                line.append(character)
            }
            let length = utf16 - lineStart
            if length > 0 {
                tokens.append(CodeToken(kind: kind(of: line), utf16Location: lineStart, utf16Length: length))
            }
        }
        return tokens
    }

    func kind(of line: String) -> CodeTokenKind {
        if line.hasPrefix("diff ")
            || line.hasPrefix("index ")
            || line.hasPrefix("Index: ")
            || line.hasPrefix("new file")
            || line.hasPrefix("deleted file")
            || line.hasPrefix("old mode")
            || line.hasPrefix("new mode")
            || line.hasPrefix("similarity ")
            || line.hasPrefix("dissimilarity ")
            || line.hasPrefix("rename ")
            || line.hasPrefix("copy ")
            || line.hasPrefix("--- ")
            || line.hasPrefix("+++ ")
            || line == "---"
            || line == "+++" {
            return .diffFile
        }
        if line.hasPrefix("@@") { return .diffHunk }
        if line.hasPrefix("+") { return .diffAdded }
        if line.hasPrefix("-") { return .diffRemoved }
        if line.hasPrefix("\\") { return .comment }
        return .plain
    }
}

private enum Keyword {
    static let swift = words("""
    associatedtype class deinit enum extension func import init inout internal let operator
    private protocol public static struct subscript typealias var break case catch continue
    default defer do else fallthrough for guard if in repeat return throw throws try catch
    as async await where while some any true false nil self Self super is
    """)
    static let swiftTypes = words("Int String Bool Double Float Void Any Never Array Dictionary Optional Result Set UInt Character")

    static let dart = words("""
    abstract as assert async await break case catch class const continue covariant default
    deferred do else enum export extends extension external factory false final finally for
    get hide if implements import in interface is late library mixin new null on operator
    part required rethrow return set show static super switch sync this throw true try
    typedef var void while with yield
    """)
    static let dartTypes = words("int double String bool num Object Function dynamic List Map Set Future Stream")

    static let kotlin = words("""
    abstract actual annotation as break by catch class companion const constructor continue
    crossinline data delegate do dynamic else enum expect external false final finally for
    fun get if import in infix init inline inner interface internal is it lateinit noinline
    null object open operator out override package private protected public reified return
    sealed set super suspend tailrec this throw true try typealias typeof val var vararg
    when where while
    """)
    static let kotlinTypes = words("Int String Boolean Long Double Float Unit Any Nothing List Map Set Byte Short Char")

    static let javascript = words("""
    async await break case catch class const continue debugger default delete do else export
    extends false finally for from function if import in instanceof let new null of return
    static super switch this throw true try typeof undefined var void while with yield
    """)

    static let typescript = words("""
    abstract as async await break case catch class const continue debugger declare default
    delete do else enum export extends false finally for from function if implements import
    in infer instanceof interface is keyof let module namespace never new null of package
    private protected public readonly return static super switch this throw true try type
    typeof undefined var void while with yield satisfies
    """)
    static let typescriptTypes = words("string number boolean any unknown never void object bigint symbol")

    static let python = words("""
    and as assert async await break class continue def del elif else except False finally
    for from global if import in is lambda None nonlocal not or pass raise return True try
    while with yield match case
    """)
    static let pythonTypes = words("int str float bool list dict set tuple bytes bytearray object complex type")

    static let json = words("true false null")
    static let yaml = words("true false yes no null True False Yes No Null TRUE FALSE NULL")

    static let shell = words("""
    if then else elif fi for while until do done case esac in function return exit local
    export readonly shift source alias unalias set unset echo cd test eval exec trap umask
    true false
    """)

    static let css = words("""
    important auto none inherit initial unset flex grid block inline bold solid transparent
    relative absolute fixed sticky center left right normal hidden visible
    """)

    static let ruby = words("""
    alias and begin break case class def defined do else elsif end ensure false for if in
    module next nil not or redo rescue retry return self super then true undef unless until
    when while yield require include extend attr_reader attr_writer attr_accessor
    """)

    static let go = words("""
    break case chan const continue default defer else fallthrough for func go goto if import
    interface map package range return select struct switch type var true false nil iota
    """)
    static let goTypes = words("bool byte complex64 complex128 error float32 float64 int int8 int16 int32 int64 rune string uint uint8 uint16 uint32 uint64 uintptr any")

    static let rust = words("""
    as async await break const continue crate dyn else enum extern false fn for if impl in
    let loop match mod move mut pub ref return self Self static struct super trait true type
    unsafe use where while abstract become box do final macro override priv typeof unsized
    virtual yield try gen
    """)
    static let rustTypes = words("i8 i16 i32 i64 i128 isize u8 u16 u32 u64 u128 usize f32 f64 bool char str String Vec Option Result")

    static let c = words("""
    auto break case char const continue default do double else enum extern float for goto if
    inline int long register restrict return short signed sizeof static struct switch typedef
    union unsigned void volatile while _Bool _Complex true false NULL
    """)
    static let cTypes = words("size_t ptrdiff_t intptr_t uintptr_t intmax_t uintmax_t")

    static let cpp = words("""
    alignas alignof and and_eq asm auto bitand bitor bool break case catch char char8_t
    char16_t char32_t class co_await co_return co_yield compl concept const consteval
    constexpr constinit const_cast continue decltype default delete do double dynamic_cast
    else enum explicit export extern false final float for friend goto if inline int long
    mutable namespace new noexcept not not_eq nullptr operator or or_eq override private
    protected public register reinterpret_cast requires return short signed sizeof static
    static_assert static_cast struct switch template this thread_local throw true try typedef
    typeid typename union unsigned using virtual void volatile wchar_t while xor xor_eq
    """)
    static let cppTypes = words("size_t ptrdiff_t string string_view vector array map set optional variant")

    static let objc = words("""
    auto break case char const continue default do double else enum extern float for goto if
    inline int long register restrict return short signed sizeof static struct switch typedef
    union unsigned void volatile while true false NULL YES NO nil Nil self super id instancetype
    Class SEL IMP BOOL IBOutlet IBAction
    """)
    static let objcTypes = words("size_t NSInteger NSUInteger CGFloat unichar")

    static let java = words("""
    abstract assert boolean break byte case catch char class const continue default do double
    else enum extends final finally float for goto if implements import instanceof int interface
    long native new null package private protected public return short static strictfp super
    switch synchronized this throw throws transient true false try var void volatile while yield
    record sealed permits
    """)
    static let javaTypes = words("String Object Integer Long Double Float Boolean Byte Short Character Void List Map Set Optional")
}

private enum HTMLTag {
    static let names: Set<String> = [
        "a", "abbr", "article", "aside", "b", "blockquote", "body", "br", "button", "code",
        "div", "em", "footer", "form", "h1", "h2", "h3", "h4", "h5", "h6", "head", "header",
        "hr", "html", "i", "img", "input", "label", "li", "link", "main", "meta", "nav", "ol",
        "option", "p", "path", "pre", "script", "section", "select", "span", "strong", "style",
        "svg", "table", "tbody", "td", "textarea", "th", "thead", "title", "tr", "ul",
    ]
}

private func words(_ text: String) -> Set<String> {
    Set(text.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).map(String.init))
}
