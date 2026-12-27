import Foundation
import Testing
@testable import FerryKit

@Test func sectionsFollowTheNewestOpenAndRowsAreNewestFirst() {
    var history = OpenHistory()
    history.record(fileName: "A.md", computerName: "Office Mac", openedAt: date(10))
    history.record(fileName: "C.md", computerName: "Home Mac", openedAt: date(20))
    history.record(fileName: "B.md", computerName: "Office Mac", openedAt: date(30))

    let sections = history.sections()
    #expect(sections.map(\.computerName) == ["Office Mac", "Home Mac"])
    #expect(sections[0].entries.map(\.fileName) == ["B.md", "A.md"])
    #expect(sections[1].entries.map(\.fileName) == ["C.md"])

    history.record(fileName: "C.md", computerName: "Home Mac", openedAt: date(40))
    let moved = history.sections()
    #expect(moved.map(\.computerName) == ["Home Mac", "Office Mac"])
    #expect(moved[0].entries.map(\.fileName) == ["C.md"])
    #expect(moved[0].entries[0].openedAt == date(40))
}

@Test func equalOpenDatesStayInNameOrder() {
    var history = OpenHistory()
    history.record(fileName: "B.md", computerName: "Zebra", openedAt: date(5))
    history.record(fileName: "A.md", computerName: "Zebra", openedAt: date(5))
    history.record(fileName: "C.md", computerName: "Alpha", openedAt: date(5))
    let sections = history.sections()
    #expect(sections.map(\.computerName) == ["Alpha", "Zebra"])
    #expect(sections[1].entries.map(\.fileName) == ["A.md", "B.md"])
}

@Test func reopeningTheSameFileOnTheSameComputerUpdatesThatRow() {
    var history = OpenHistory()
    history.record(fileName: "Notes.md", computerName: "Office Mac", openedAt: date(10))
    history.record(fileName: "Other.md", computerName: "Office Mac", openedAt: date(20))
    history.record(fileName: "Notes.md", computerName: "Office Mac", openedAt: date(30))
    #expect(history.entries.count == 2)
    #expect(history.sections().first?.entries.map(\.fileName) == ["Notes.md", "Other.md"])
    #expect(history.entries.first { $0.fileName == "Notes.md" }?.openedAt == date(30))
}

@Test func theSameNameFromTwoComputersStaysInBothSections() {
    var history = OpenHistory()
    history.record(fileName: "Notes.md", computerName: "Office Mac", openedAt: date(1))
    history.record(fileName: "Notes.md", computerName: "On This iPhone", openedAt: date(2))
    #expect(history.entries.count == 2)
    #expect(history.sections().map(\.computerName) == ["On This iPhone", "Office Mac"])
    #expect(history.sections().allSatisfy { $0.entries.map(\.fileName) == ["Notes.md"] })
}

@Test func filteringKeepsOneComputer() {
    var history = OpenHistory()
    history.record(fileName: "A.md", computerName: "Office Mac", openedAt: date(10))
    history.record(fileName: "Notes.md", computerName: "On This iPhone", openedAt: date(20))
    history.record(fileName: "Notes.md", computerName: "Office Mac", openedAt: date(15))

    #expect(history.entries.count == 3)
    let office = history.sections(computerName: "Office Mac")
    #expect(office.map(\.computerName) == ["Office Mac"])
    #expect(office.first?.entries.map(\.fileName) == ["Notes.md", "A.md"])
    #expect(history.computerNames == ["On This iPhone", "Office Mac"])
    #expect(history.sections(computerName: "Nope").isEmpty)
    #expect(history.activeFilter(nil) == nil)
    #expect(history.activeFilter("On This iPhone") == "On This iPhone")
    #expect(history.activeFilter("Nope") == nil)
}

@Test func deletingTheLastRowRemovesTheSectionAndForgetsThatFilter() {
    var history = OpenHistory()
    history.record(fileName: "A.md", computerName: "Office Mac", openedAt: date(10))
    history.record(fileName: "B.md", computerName: "Office Mac", openedAt: date(30))
    history.record(fileName: "C.md", computerName: "Home Mac", openedAt: date(20))

    history.delete(computerName: "Office Mac", fileName: "B.md")
    #expect(history.sections().map(\.computerName) == ["Home Mac", "Office Mac"])
    #expect(history.sections()[1].entries.map(\.fileName) == ["A.md"])
    #expect(history.activeFilter("Office Mac") == "Office Mac")

    history.delete(computerName: "Office Mac", fileName: "A.md")
    #expect(history.computerNames == ["Home Mac"])
    #expect(history.activeFilter("Office Mac") == nil)
    #expect(history.sections(computerName: "Office Mac").isEmpty)

    history.clear()
    #expect(history.isEmpty)
    #expect(history.sections().isEmpty)
    #expect(history.computerNames.isEmpty)
    #expect(history.activeFilter("Home Mac") == nil)
}

@Test func theStoreRoundTripsNamesAndDropsAnythingElse() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "Nested/history.json")
    let store = OpenHistoryStore(fileURL: url)
    var history = OpenHistory()
    history.record(
        fileName: "Notes.md",
        computerName: "Office Mac",
        openedAt: Date(timeIntervalSince1970: 1_700_000_000)
    )
    history.record(
        fileName: "Plan.md",
        computerName: "Home Mac",
        openedAt: Date(timeIntervalSince1970: 1_700_000_100)
    )
    try store.save(history)
    #expect(try store.load() == history)

    let data = try Data(contentsOf: url)
    let rows = try #require(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
    #expect(rows.count == 2)
    #expect(rows.allSatisfy { Set($0.keys) == ["computerName", "fileName", "openedAt"] })

    var dirtied = rows
    dirtied[0]["markdown"] = "secret text"
    dirtied[0]["path"] = "/tmp/Notes.md"
    try JSONSerialization.data(withJSONObject: dirtied).write(to: url)
    let loaded = try store.load()
    try store.save(loaded)
    let text = String(decoding: try Data(contentsOf: url), as: UTF8.self)
    #expect(text.contains("Notes.md"))
    #expect(!text.contains("secret"))
    #expect(!text.contains("/tmp"))
    #expect(!text.contains("markdown"))
    #expect(!text.contains("\"path\""))
}

@Test func aSavedFileCollapsesDuplicateNamesToTheNewerOpen() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "history.json")
    let older = OpenHistoryEntry(fileName: "Notes.md", computerName: "Office Mac", openedAt: date(10))
    let newer = OpenHistoryEntry(fileName: "Notes.md", computerName: "Office Mac", openedAt: date(20))
    try JSONEncoder().encode([older, newer]).write(to: url)
    let loaded = try OpenHistoryStore(fileURL: url).load()
    #expect(loaded.entries.count == 1)
    #expect(loaded.entries[0].openedAt == date(20))
}

@Test func aMissingFileIsEmptyAndBadFilesThrow() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let missing = OpenHistoryStore(fileURL: directory.appending(path: "missing.json"))
    #expect(try missing.load() == OpenHistory())
    #expect(!FileManager.default.fileExists(atPath: missing.fileURL.path))

    let broken = directory.appending(path: "broken.json")
    try Data("not json".utf8).write(to: broken)
    #expect(throws: OpenHistoryError.unreadable) {
        try OpenHistoryStore(fileURL: broken).load()
    }

    let blocker = directory.appending(path: "not-a-directory")
    try Data("x".utf8).write(to: blocker)
    let blocked = OpenHistoryStore(fileURL: blocker.appending(path: "history.json"))
    #expect(throws: OpenHistoryError.unwritable) {
        try blocked.save(OpenHistory())
    }
}

@Test func theViewerHistoryFileLivesInApplicationSupport() {
    let url = OpenHistoryStore.applicationSupportURL
    #expect(url.lastPathComponent == "history.json")
    #expect(url.pathComponents.contains("Application Support"))
    #expect(url.pathComponents.contains("MarkdownFerry"))
    #expect(!url.pathComponents.contains("Documents"))
}

private func date(_ seconds: TimeInterval) -> Date {
    Date(timeIntervalSince1970: seconds)
}

private func makeTemporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appending(path: "MarkdownFerry-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
