import Foundation
import Testing
@testable import FerryKit

@Test func contentHashIsSHA256OfUTF8() {
    #expect(ContentHash(of: "").hex == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    #expect(ContentHash(of: "abc").hex == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    let markdown = "# Title\n\nHello café"
    #expect(ContentHash(of: markdown) == ContentHash(of: markdown))
    #expect(ContentHash(of: markdown).bytes.count == ContentHash.byteCount)
}

@Test func protocolAcceptsOnlyTheCurrentVersion() throws {
    try FerryProtocol.accept(version: FerryProtocol.version)
    #expect(FerryProtocol.version == 3)
    for other: UInt16 in [0, 1, 2, 4] {
        #expect(throws: FerryProtocolError.unsupportedVersion(offered: other)) {
            try FerryProtocol.accept(version: other)
        }
    }
    #expect(FerryMessage.hello() == .hello(protocolVersion: FerryProtocol.version, deviceName: ""))
    #expect(FerryMessage.hello(deviceName: "  iPhone\n") == .hello(protocolVersion: FerryProtocol.version, deviceName: "iPhone"))
}

@Test func messagesRoundTrip() throws {
    let id = DocumentID(rawValue: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!)
    let other = DocumentID(rawValue: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!)
    let markdown = "# Title\n\nHello café — wave"
    let body = DocumentBody(id: id, displayName: "notes.md", markdown: markdown)
    let modifiedAt = Date(timeIntervalSince1970: 1_767_225_600.125)
    let listing = DocumentListing(
        id: id,
        displayName: "notes.md",
        contentHash: body.contentHash,
        modifiedAt: modifiedAt
    )
    let watched = DocumentListing(
        id: other,
        displayName: "next.md",
        contentHash: body.contentHash,
        modifiedAt: modifiedAt,
        origin: .folder(id: WatchedFolderID(), name: "Kestrel", path: "plans/next.md")
    )
    let empty = DocumentBody(id: other, displayName: "empty.md", markdown: "")
    let messages: [FerryMessage] = [
        .hello(protocolVersion: FerryProtocol.version, deviceName: ""),
        .hello(protocolVersion: FerryProtocol.version, deviceName: "iPhone"),
        .hello(protocolVersion: 99, deviceName: ""),
        .listDocuments,
        .documentList([]),
        .documentList([listing, watched]),
        .fetchDocument(id: id),
        .document(body),
        .document(empty),
        .documentChanged(listing),
        .documentChanged(watched),
        .documentRemoved(id: id),
        .documentAdded(listing),
        .documentAdded(watched),
        .error(.notFound),
        .error(.unsupportedVersion),
        .error(.malformedMessage),
        .error(.frameTooLarge),
    ]

    for message in messages {
        let payload = try FerryMessageCodec.encode(message)
        let decoded = try FerryMessageCodec.decode(payload)
        #expect(decoded == message)
    }
}

@Test func wireJSONUsesAKindDiscriminator() throws {
    let hello = try FerryMessageCodec.encode(.hello(protocolVersion: 1, deviceName: ""))
    #expect(String(decoding: hello, as: UTF8.self) == #"{"deviceName":"","kind":"hello","protocolVersion":1}"#)

    let named = try FerryMessageCodec.encode(.hello(protocolVersion: 1, deviceName: "iPhone"))
    #expect(String(decoding: named, as: UTF8.self) == #"{"deviceName":"iPhone","kind":"hello","protocolVersion":1}"#)

    let list = try FerryMessageCodec.encode(.listDocuments)
    #expect(String(decoding: list, as: UTF8.self) == #"{"kind":"listDocuments"}"#)

    let missing = try FerryMessageCodec.encode(.error(.notFound))
    #expect(String(decoding: missing, as: UTF8.self) == #"{"kind":"error","reason":"notFound"}"#)
}

@Test func aListingCarriesItsGroupAndPath() throws {
    let id = DocumentID(rawValue: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!)
    let folder = WatchedFolderID(rawValue: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!)
    let hash = ContentHash(of: "abc")
    let watched = DocumentListing(
        id: id,
        displayName: "next.md",
        contentHash: hash,
        modifiedAt: Date(timeIntervalSince1970: 1_700_000_000),
        origin: .folder(id: folder, name: "Kestrel", path: "plans/next.md")
    )
    let changed = String(decoding: try FerryMessageCodec.encode(.documentChanged(watched)), as: UTF8.self)
    #expect(changed == #"{"kind":"documentChanged","listing":{"contentHash":"\#(hash.hex)","displayName":"next.md","# +
        #""id":"11111111-1111-1111-1111-111111111111","modifiedAt":1700000000000,"# +
        #""origin":{"id":"33333333-3333-3333-3333-333333333333","kind":"folder","name":"Kestrel","path":"plans/next.md"}}}"#)

    let dropped = DocumentListing(id: id, displayName: "a.md", contentHash: hash, modifiedAt: .now)
    let added = String(decoding: try FerryMessageCodec.encode(.documentAdded(dropped)), as: UTF8.self)
    #expect(added.contains(#""origin":{"kind":"dropped"}"#))

    #expect(watched.origin.subfolder == "plans")
    #expect(DocumentOrigin.folder(id: folder, name: "Kestrel", path: "top.md").subfolder == nil)
    #expect(DocumentOrigin.dropped.subfolder == nil)
}

@Test func aVersionTwoChangeNoticeIsMalformed() {
    let hash = ContentHash(of: "abc").hex
    let old = #"{"contentHash":"\#(hash)","id":"11111111-1111-1111-1111-111111111111","kind":"documentChanged"}"#
    #expect(throws: FerryProtocolError.malformedMessage) {
        try FerryMessageCodec.decode(Data(old.utf8))
    }
}

@Test func tamperedDocumentHashIsMalformed() throws {
    let body = DocumentBody(id: DocumentID(), displayName: "notes.md", markdown: "hello")
    let payload = try FerryMessageCodec.encode(.document(body))
    let object = try #require(JSONSerialization.jsonObject(with: payload) as? [String: Any])
    var tampered = object
    tampered["contentHash"] = String(repeating: "0", count: ContentHash.byteCount * 2)
    let data = try JSONSerialization.data(withJSONObject: tampered)
    #expect(throws: FerryProtocolError.malformedMessage) {
        try FerryMessageCodec.decode(data)
    }
}

@Test func unknownMessageIsMalformed() {
    #expect(throws: FerryProtocolError.malformedMessage) {
        try FerryMessageCodec.decode(Data(#"{"kind":"nope"}"#.utf8))
    }
    #expect(throws: FerryProtocolError.malformedMessage) {
        try FerryMessageCodec.decode(Data())
    }
}

@Test func encodedMessageOverTheFrameLimitIsRejected() {
    let markdown = String(repeating: "a", count: FerryFrame.maximumPayloadBytes)
    let message = FerryMessage.document(
        DocumentBody(id: DocumentID(), displayName: "big.md", markdown: markdown)
    )
    #expect(throws: FerryProtocolError.frameTooLarge) {
        try FerryMessageCodec.encode(message)
    }
}

@Test func lengthHeaderIsBigEndianAndBounded() throws {
    let one = try FerryFrame.header(payloadLength: 1)
    #expect([UInt8](one) == [0, 0, 0, 1])
    let page = try FerryFrame.header(payloadLength: 256)
    #expect([UInt8](page) == [0, 0, 1, 0])

    let maximum = try FerryFrame.header(payloadLength: FerryFrame.maximumPayloadBytes)
    let decoded = maximum.withUnsafeBytes { FerryFrame.payloadLength(in: $0) }
    #expect(decoded == FerryFrame.maximumPayloadBytes)
    #expect(FerryFrame.headerByteCount == 4)

    #expect(throws: FerryProtocolError.frameTooLarge) {
        try FerryFrame.header(payloadLength: FerryFrame.maximumPayloadBytes + 1)
    }
    #expect(throws: FerryProtocolError.frameTooLarge) {
        try FerryFrame.header(payloadLength: -1)
    }
}
