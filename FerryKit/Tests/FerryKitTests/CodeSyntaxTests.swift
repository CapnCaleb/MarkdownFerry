import Foundation
import Testing
@testable import FerryKit

@Test func eachLanguageClassifiesARepresentativeSnippet() {
    for sample in CodeSamples.all {
        let highlight = CodeHighlighter.highlight(sample.source, languageTag: sample.tag)
        #expect(highlight.language == sample.language, "\(sample.tag)")
        #expect(covers(sample.source, tokens: highlight.tokens), "\(sample.tag) coverage")
        for (word, kind) in sample.expected {
            #expect(kindAt(word, in: sample.source, tokens: highlight.tokens) == kind, "\(sample.tag) \(word)")
        }
    }
}

@Test func anUnknownOrMissingLanguageTagStaysPlain() {
    let source = "let value = 1"
    let missing = CodeHighlighter.highlight(source, languageTag: nil)
    #expect(missing.language == nil)
    #expect(missing.tokens.isEmpty)
    let blank = CodeHighlighter.highlight(source, languageTag: "   ")
    #expect(blank.language == nil)
    #expect(blank.tokens.isEmpty)
    let unknown = CodeHighlighter.highlight(source, languageTag: "fortran")
    #expect(unknown.language == nil)
    #expect(unknown.tokens.isEmpty)

    let indented = RenderedMarkdown(markdown: "    let value = 1\n")
    let indentedBlock = codeBlock(in: indented)
    #expect(indentedBlock?.language == nil)
    #expect(indentedBlock?.caption == nil)
    #expect(indentedBlock?.tokens.isEmpty == true)
    #expect(indentedBlock?.source == "let value = 1")

    let untagged = RenderedMarkdown(markdown: "```\nlet value = 1\n```\n")
    #expect(codeBlock(in: untagged)?.language == nil)
    #expect(codeBlock(in: untagged)?.caption == nil)

    let fortran = RenderedMarkdown(markdown: "```fortran\nlet value = 1\n```\n")
    #expect(codeBlock(in: fortran)?.language == nil)
    #expect(codeBlock(in: fortran)?.caption == "fortran")
    #expect(codeBlock(in: fortran)?.tokens.isEmpty == true)
}

@Test func fenceTagsAcceptCommonAliases() {
    #expect(CodeLanguage.recognized(from: "JS") == .javascript)
    #expect(CodeLanguage.recognized(from: "ts") == .typescript)
    #expect(CodeLanguage.recognized(from: "TSX") == .typescript)
    #expect(CodeLanguage.recognized(from: "jsx") == .javascript)
    #expect(CodeLanguage.recognized(from: "py") == .python)
    #expect(CodeLanguage.recognized(from: "sh") == .shell)
    #expect(CodeLanguage.recognized(from: "zsh") == .shell)
    #expect(CodeLanguage.recognized(from: "yml") == .yaml)
    #expect(CodeLanguage.recognized(from: "kt") == .kotlin)
    #expect(CodeLanguage.recognized(from: "rs") == .rust)
    #expect(CodeLanguage.recognized(from: "c++") == .cpp)
    #expect(CodeLanguage.recognized(from: "h") == .c)
    #expect(CodeLanguage.recognized(from: "m") == .objc)
    #expect(CodeLanguage.recognized(from: "objc") == .objc)
    #expect(CodeLanguage.recognized(from: "md") == .markdown)
    #expect(CodeLanguage.recognized(from: " {.Swift} ") == .swift)
    #expect(CodeLanguage.caption(from: "js") == "JavaScript")
    #expect(CodeLanguage.caption(from: "fortran") == "fortran")
    #expect(CodeLanguage.caption(from: nil) == nil)
    #expect(CodeLanguage.recognized(from: nil) == nil)
}

private struct CodeSample {
    var tag: String
    var language: CodeLanguage
    var source: String
    var expected: [String: CodeTokenKind]
}

private enum CodeSamples {
    static let all: [CodeSample] = [
        CodeSample(
            tag: "swift",
            language: .swift,
            source: """
            // note
            let name: String = "hi"
            let count = 1
            @available(*)
            struct Ferry {}
            """,
            expected: [
                "note": .comment,
                "let": .keyword,
                "name": .plain,
                "String": .type,
                "hi": .string,
                "count": .plain,
                "1": .number,
                "available": .attribute,
                "struct": .keyword,
                "Ferry": .type,
                ":": .punctuation,
            ]
        ),
        CodeSample(
            tag: "dart",
            language: .dart,
            source: """
            // note
            class Counter extends StatelessWidget {
              final int value = 1;
              @override
              Widget build() => Text('hi');
            }
            """,
            expected: [
                "note": .comment,
                "class": .keyword,
                "Counter": .type,
                "extends": .keyword,
                "StatelessWidget": .type,
                "final": .keyword,
                "int": .type,
                "value": .plain,
                "1": .number,
                "override": .attribute,
                "Widget": .type,
                "hi": .string,
            ]
        ),
        CodeSample(
            tag: "kt",
            language: .kotlin,
            source: "data class User(val name: String = \"ada\")",
            expected: [
                "data": .keyword,
                "class": .keyword,
                "User": .type,
                "val": .keyword,
                "name": .plain,
                "String": .type,
                "ada": .string,
            ]
        ),
        CodeSample(
            tag: "js",
            language: .javascript,
            source: """
            // sum
            export const value = 1;
            const label = "hi";
            """,
            expected: [
                "sum": .comment,
                "export": .keyword,
                "const": .keyword,
                "value": .plain,
                "1": .number,
                "hi": .string,
            ]
        ),
        CodeSample(
            tag: "ts",
            language: .typescript,
            source: """
            type User = { name: string };
            const user: User = { name: "ada" };
            """,
            expected: [
                "type": .keyword,
                "User": .type,
                "string": .type,
                "const": .keyword,
                "ada": .string,
            ]
        ),
        CodeSample(
            tag: "py",
            language: .python,
            source: """
            # note
            def total(values: list) -> int:
                return 1
            @decorator
            name = "ada"
            """,
            expected: [
                "note": .comment,
                "def": .keyword,
                "list": .type,
                "int": .type,
                "return": .keyword,
                "1": .number,
                "decorator": .attribute,
                "ada": .string,
            ]
        ),
        CodeSample(
            tag: "json",
            language: .json,
            source: "{ \"name\": \"ada\", \"count\": 1, \"ok\": true }",
            expected: [
                "name": .string,
                "ada": .string,
                "1": .number,
                "true": .keyword,
                "{": .punctuation,
            ]
        ),
        CodeSample(
            tag: "yml",
            language: .yaml,
            source: """
            # note
            name: ada
            count: 1
            ok: true
            """,
            expected: [
                "note": .comment,
                "name": .attribute,
                "ada": .plain,
                "1": .number,
                "true": .keyword,
            ]
        ),
        CodeSample(
            tag: "bash",
            language: .shell,
            source: """
            # run
            echo "hi"
            count=1
            """,
            expected: [
                "run": .comment,
                "echo": .keyword,
                "hi": .string,
                "1": .number,
            ]
        ),
        CodeSample(
            tag: "html",
            language: .html,
            source: """
            <!-- note -->
            <p class="title">Hi</p>
            """,
            expected: [
                "note": .comment,
                "p": .keyword,
                "class": .attribute,
                "title": .string,
                "Hi": .plain,
            ]
        ),
        CodeSample(
            tag: "css",
            language: .css,
            source: """
            /* note */
            .title { color: #fff; }
            """,
            expected: [
                "note": .comment,
                "title": .attribute,
                "color": .attribute,
                "fff": .number,
                "{": .punctuation,
            ]
        ),
        CodeSample(
            tag: "ruby",
            language: .ruby,
            source: """
            # note
            class User
              def label
                "ada"
              end
            end
            """,
            expected: [
                "note": .comment,
                "class": .keyword,
                "User": .type,
                "def": .keyword,
                "ada": .string,
                "end": .keyword,
            ]
        ),
        CodeSample(
            tag: "go",
            language: .go,
            source: """
            // note
            package main
            func main() {
                count := 1
                label := "ada"
            }
            """,
            expected: [
                "note": .comment,
                "package": .keyword,
                "func": .keyword,
                "main": .plain,
                "count": .plain,
                "1": .number,
                "ada": .string,
            ]
        ),
        CodeSample(
            tag: "rs",
            language: .rust,
            source: """
            // note
            fn main() {
                let count: i32 = 1;
                let label = "ada";
            }
            #[derive(Debug)]
            struct User;
            """,
            expected: [
                "note": .comment,
                "fn": .keyword,
                "let": .keyword,
                "i32": .type,
                "1": .number,
                "ada": .string,
                "derive": .attribute,
                "struct": .keyword,
                "User": .type,
            ]
        ),
        CodeSample(
            tag: "c",
            language: .c,
            source: """
            // note
            #include <stdio.h>
            int main(void) {
                const char *label = "ada";
                size_t count = 1;
                return 0;
            }
            """,
            expected: [
                "note": .comment,
                "include": .attribute,
                "int": .keyword,
                "void": .keyword,
                "const": .keyword,
                "ada": .string,
                "size_t": .type,
                "return": .keyword,
                "0": .number,
            ]
        ),
        CodeSample(
            tag: "c++",
            language: .cpp,
            source: """
            // note
            #include <string>
            class User {
            public:
                int count = 1;
                std::string label = "ada";
            };
            """,
            expected: [
                "note": .comment,
                "include": .attribute,
                "class": .keyword,
                "User": .type,
                "public": .keyword,
                "int": .keyword,
                "string": .type,
                "ada": .string,
                "1": .number,
            ]
        ),
        CodeSample(
            tag: "m",
            language: .objc,
            source: """
            // note
            @interface User : NSObject
            @property NSString *label;
            @end
            """,
            expected: [
                "note": .comment,
                "interface": .attribute,
                "User": .type,
                "NSObject": .type,
                "property": .attribute,
                "NSString": .type,
                "end": .attribute,
            ]
        ),
        CodeSample(
            tag: "java",
            language: .java,
            source: """
            // note
            public class User {
                private String label = "ada";
                @Override
                public int count() { return 1; }
            }
            """,
            expected: [
                "note": .comment,
                "public": .keyword,
                "class": .keyword,
                "User": .type,
                "private": .keyword,
                "String": .type,
                "ada": .string,
                "Override": .attribute,
                "int": .keyword,
                "return": .keyword,
                "1": .number,
            ]
        ),
        CodeSample(
            tag: "md",
            language: .markdown,
            source: """
            # Title

            `code`

            [Docs](https://example.com)
            """,
            expected: [
                "Title": .keyword,
                "code": .string,
                "https://example.com": .string,
            ]
        ),
        CodeSample(
            tag: "diff",
            language: .diff,
            source: """
            diff --git a/A.swift b/A.swift
            --- a/A.swift
            +++ b/A.swift
            @@ -1 +1 @@
             context
            -removed
            +added
            """,
            expected: [
                "diff": .diffFile,
                "---": .diffFile,
                "+++": .diffFile,
                "@@": .diffHunk,
                "context": .plain,
                "removed": .diffRemoved,
                "added": .diffAdded,
            ]
        ),
    ]
}

private func codeBlock(in rendered: RenderedMarkdown) -> RenderedCodeBlock? {
    for run in rendered.content.runs {
        if let block = run[RenderedCodeBlockAttribute.self] {
            return block
        }
    }
    return nil
}

private func covers(_ source: String, tokens: [CodeToken]) -> Bool {
    let length = source.utf16.count
    var cursor = 0
    for token in tokens {
        if token.utf16Location != cursor || token.utf16Length <= 0 { return false }
        cursor += token.utf16Length
    }
    return cursor == length
}

private func kindAt(_ word: String, in source: String, tokens: [CodeToken]) -> CodeTokenKind? {
    guard let range = source.range(of: word) else { return nil }
    let start = source.utf16.distance(from: source.startIndex, to: range.lowerBound)
    return tokens.first { token in
        token.utf16Location <= start && start < token.utf16Location + token.utf16Length
    }?.kind
}
