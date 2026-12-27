import Foundation
import Testing
import UniformTypeIdentifiers
@testable import FerryKit

@Test func markdownAndPlainTextAreAcceptedAndSourceCodeIsNot() {
    #expect(LocalMarkdownFile.accepts(fileExtension: "md", contentType: nil))
    #expect(LocalMarkdownFile.accepts(fileExtension: "markdown", contentType: nil))
    #expect(LocalMarkdownFile.accepts(fileExtension: "MD", contentType: nil))
    #expect(LocalMarkdownFile.accepts(fileExtension: "txt", contentType: nil))
    #expect(LocalMarkdownFile.accepts(fileExtension: "text", contentType: nil))
    #expect(LocalMarkdownFile.accepts(fileExtension: "notes", contentType: .markdown))
    #expect(LocalMarkdownFile.accepts(fileExtension: "notes", contentType: .plainText))
    #expect(!LocalMarkdownFile.accepts(fileExtension: "notes", contentType: nil))
    #expect(!LocalMarkdownFile.accepts(fileExtension: "swift", contentType: .swiftSource))
    #expect(!LocalMarkdownFile.accepts(fileExtension: "png", contentType: .png))
}

@Test func anInboxFileIsInsideTheDirectoryAndALookalikeIsNot() {
    let inbox = URL(fileURLWithPath: "/tmp/MarkdownFerry/Inbox", isDirectory: true)
    let notes = inbox.appending(path: "Notes.md")
    let nested = inbox.appending(path: "Drafts/Notes.md")
    let sibling = URL(fileURLWithPath: "/tmp/MarkdownFerry/Inbox2/Notes.md")
    let outside = URL(fileURLWithPath: "/tmp/MarkdownFerry/Notes.md")
    #expect(LocalMarkdownFile.isInboxCopy(notes, inboxDirectory: inbox))
    #expect(LocalMarkdownFile.isInboxCopy(nested, inboxDirectory: inbox))
    #expect(!LocalMarkdownFile.isInboxCopy(inbox, inboxDirectory: inbox))
    #expect(!LocalMarkdownFile.isInboxCopy(sibling, inboxDirectory: inbox))
    #expect(!LocalMarkdownFile.isInboxCopy(outside, inboxDirectory: inbox))
}

@Test func aPickedFileIsReadIntoMemoryAndLeftInPlace() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "Notes.md")
    let bytes = Data("secret text\n".utf8)
    try bytes.write(to: url)
    let inbox = directory.appending(path: "Inbox", directoryHint: .isDirectory)

    let document = try LocalMarkdownFile.read(url, inboxDirectory: inbox)
    #expect(document.title == "Notes.md")
    #expect(document.markdown == "secret text\n")
    #expect(try Data(contentsOf: url) == bytes)
    let names = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        .map(\.lastPathComponent)
        .sorted()
    #expect(names == ["Notes.md"])
}

@Test func anInboxCopyIsDeletedAfterTheBytesAreInMemory() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let inbox = directory.appending(path: "Inbox", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
    let url = inbox.appending(path: "Notes.md")
    try Data("secret text\n".utf8).write(to: url)

    let document = try LocalMarkdownFile.read(url, inboxDirectory: inbox)
    #expect(document.markdown == "secret text\n")
    #expect(document.title == "Notes.md")
    #expect(!FileManager.default.fileExists(atPath: url.path))
    let left = try FileManager.default.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil)
    #expect(left.isEmpty)
}

@Test func aFailedInboxReadStillDeletesTheCopy() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let inbox = directory.appending(path: "Inbox", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
    let binary = inbox.appending(path: "Notes.md")
    try Data([0xFF, 0xFE, 0xFD]).write(to: binary)
    let source = inbox.appending(path: "Main.swift")
    try Data("secret source\n".utf8).write(to: source)

    #expect(throws: LocalMarkdownError.notUTF8) {
        try LocalMarkdownFile.read(binary, inboxDirectory: inbox)
    }
    #expect(throws: LocalMarkdownError.unsupportedType) {
        try LocalMarkdownFile.read(source, inboxDirectory: inbox)
    }
    #expect(!FileManager.default.fileExists(atPath: binary.path))
    #expect(!FileManager.default.fileExists(atPath: source.path))
}

@Test func aFileOutsideTheInboxIsNotDeletedWhenItCannotBeOpened() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let inbox = directory.appending(path: "Inbox", directoryHint: .isDirectory)
    let lookalike = directory.appending(path: "Inbox2", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: lookalike, withIntermediateDirectories: true)
    let url = lookalike.appending(path: "Notes.swift")
    try Data("secret source\n".utf8).write(to: url)

    #expect(throws: LocalMarkdownError.unsupportedType) {
        try LocalMarkdownFile.read(url, inboxDirectory: inbox)
    }
    #expect(try Data(contentsOf: url) == Data("secret source\n".utf8))
}

@Test func anEmptyMarkdownFileIsAnEmptyDocument() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "Empty.md")
    try Data().write(to: url)
    let inbox = directory.appending(path: "Inbox", directoryHint: .isDirectory)
    let document = try LocalMarkdownFile.read(url, inboxDirectory: inbox)
    #expect(document.title == "Empty.md")
    #expect(document.markdown.isEmpty)
    #expect(FileManager.default.fileExists(atPath: url.path))
}

private func makeTemporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appending(path: "MarkdownFerry-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
