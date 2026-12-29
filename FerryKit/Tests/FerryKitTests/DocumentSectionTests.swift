import Foundation
import Testing
@testable import FerryKit

private let kestrel = WatchedFolderID(rawValue: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!)
private let heron = WatchedFolderID(rawValue: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!)

private func listing(_ path: String, at seconds: TimeInterval, in folder: (WatchedFolderID, String)? = nil) -> DocumentListing {
    DocumentListing(
        id: DocumentID(),
        displayName: (path as NSString).lastPathComponent,
        contentHash: ContentHash(of: path),
        modifiedAt: Date(timeIntervalSince1970: seconds),
        origin: folder.map { .folder(id: $0.0, name: $0.1, path: path) } ?? .dropped
    )
}

@Test func aFolderSectionIsNewestFirstAndDroppedFilesKeepTheirOrder() {
    let sections = DocumentSection.sections(for: [
        listing("first.md", at: 10),
        listing("old.md", at: 100, in: (kestrel, "Kestrel")),
        listing("plans/new.md", at: 300, in: (kestrel, "Kestrel")),
        listing("second.md", at: 900),
        listing("middle.md", at: 200, in: (kestrel, "Kestrel")),
    ])
    #expect(sections.map(\.title) == ["Kestrel", "Dropped Files"])
    #expect(sections.map(\.id) == [.folder(kestrel), .dropped])
    #expect(sections[0].documents.map(\.displayName) == ["new.md", "middle.md", "old.md"])
    #expect(sections[1].documents.map(\.displayName) == ["first.md", "second.md"])
}

@Test func anEditMovesADocumentToTheTop() {
    let folder = (kestrel, "Kestrel")
    let old = listing("a.md", at: 1, in: folder)
    let newer = listing("b.md", at: 2, in: folder)
    #expect(DocumentSection.sections(for: [old, newer])[0].documents == [newer, old])
    let edited = DocumentListing(
        id: old.id,
        displayName: old.displayName,
        contentHash: ContentHash(of: "edited"),
        modifiedAt: Date(timeIntervalSince1970: 3),
        origin: old.origin
    )
    #expect(DocumentSection.sections(for: [edited, newer])[0].documents == [edited, newer])
}

@Test func emptyGroupsHaveNoSection() {
    #expect(DocumentSection.sections(for: []).isEmpty)
    #expect(DocumentSection.sections(for: [listing("a.md", at: 1)]).map(\.id) == [.dropped])
    #expect(DocumentSection.sections(for: [listing("a.md", at: 1, in: (kestrel, "Kestrel"))]).map(\.id) == [.folder(kestrel)])
}

@Test func sectionOrderDoesNotDependOnArrival() {
    let a = listing("a.md", at: 1, in: (kestrel, "Zeta 10"))
    let b = listing("b.md", at: 2, in: (heron, "zeta 9"))
    #expect(DocumentSection.sections(for: [a, b]).map(\.title) == ["zeta 9", "Zeta 10"])
    #expect(DocumentSection.sections(for: [b, a]).map(\.title) == ["zeta 9", "Zeta 10"])

    let same = listing("c.md", at: 3, in: (heron, "Zeta 10"))
    #expect(DocumentSection.sections(for: [same, a]).map(\.id) == [.folder(kestrel), .folder(heron)])
    #expect(DocumentSection.sections(for: [a, same]).map(\.id) == [.folder(kestrel), .folder(heron)])
}

@Test func equalDatesAreInPathOrder() {
    let folder = (kestrel, "Kestrel")
    let rows = [listing("b.md", at: 1, in: folder), listing("a/z.md", at: 1, in: folder), listing("a.md", at: 1, in: folder)]
    #expect(DocumentSection.sections(for: rows)[0].documents.map(\.displayName) == ["a.md", "z.md", "b.md"])
}
