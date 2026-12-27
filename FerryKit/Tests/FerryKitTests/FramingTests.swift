import Foundation
import Testing
@testable import FerryKit

@Test(.timeLimit(.minutes(1)))
func splitReadsReassembleOneFrame() async throws {
    let listener = try await FramedListener.listen()
    defer { listener.cancel() }
    let raw = RawSocket(port: listener.port)
    try await raw.start()
    defer { raw.cancel() }
    let server = try await listener.accept()
    let inbox = Inbox(connection: server)

    let payload = try FerryMessageCodec.encode(.listDocuments)
    let frame = try FerryFrame.header(payloadLength: payload.count) + payload

    try await raw.send(Data(frame.prefix(1)))
    try await Task.sleep(for: TestTiming.partialRead)
    #expect(inbox.receivedCount() == 0)
    #expect(inbox.terminalError() == nil)

    try await raw.send(Data(frame.dropFirst(1).prefix(3)))
    try await raw.send(Data(frame.dropFirst(4).prefix(1)))
    try await raw.send(Data(frame.dropFirst(5)))

    let message = try await inbox.next(within: TestTiming.message)
    #expect(message == .listDocuments)
    try await Task.sleep(for: TestTiming.partialRead)
    #expect(inbox.receivedCount() == 0)
    #expect(inbox.terminalError() == nil)
}

@Test(.timeLimit(.minutes(1)))
func coalescedReadsDeliverEachFrame() async throws {
    let listener = try await FramedListener.listen()
    defer { listener.cancel() }
    let raw = RawSocket(port: listener.port)
    try await raw.start()
    defer { raw.cancel() }
    let server = try await listener.accept()
    let inbox = Inbox(connection: server)

    let list = try FerryMessageCodec.encode(.listDocuments)
    let hello = try FerryMessageCodec.encode(.hello())
    let blob = (try FerryFrame.header(payloadLength: list.count) + list)
        + (try FerryFrame.header(payloadLength: hello.count) + hello)
    try await raw.send(blob)

    let first = try await inbox.next(within: TestTiming.message)
    let second = try await inbox.next(within: TestTiming.message)
    #expect(first == .listDocuments)
    #expect(second == .hello())
    #expect(inbox.receivedCount() == 0)
}

@Test(.timeLimit(.minutes(1)))
func oversizeFrameFailsTheConnection() async throws {
    let listener = try await FramedListener.listen()
    defer { listener.cancel() }
    let raw = RawSocket(port: listener.port)
    try await raw.start()
    defer { raw.cancel() }
    let server = try await listener.accept()
    let inbox = Inbox(connection: server)

    var claimed = UInt32(FerryFrame.maximumPayloadBytes + 1).bigEndian
    let header = withUnsafeBytes(of: &claimed) { Data($0) }
    try await raw.send(header)

    await #expect(throws: FerryProtocolError.frameTooLarge) {
        try await inbox.next(within: TestTiming.message)
    }
}

@Test(.timeLimit(.minutes(1)))
func emptyFrameIsMalformed() async throws {
    let listener = try await FramedListener.listen()
    defer { listener.cancel() }
    let raw = RawSocket(port: listener.port)
    try await raw.start()
    defer { raw.cancel() }
    let server = try await listener.accept()
    let inbox = Inbox(connection: server)

    try await raw.send(try FerryFrame.header(payloadLength: 0))

    await #expect(throws: FerryProtocolError.malformedMessage) {
        try await inbox.next(within: TestTiming.message)
    }
}

@Test(.timeLimit(.minutes(1)))
func garbageFrameIsMalformed() async throws {
    let listener = try await FramedListener.listen()
    defer { listener.cancel() }
    let raw = RawSocket(port: listener.port)
    try await raw.start()
    defer { raw.cancel() }
    let server = try await listener.accept()
    let inbox = Inbox(connection: server)

    let garbage = Data("not-json".utf8)
    try await raw.send(try FerryFrame.header(payloadLength: garbage.count) + garbage)

    await #expect(throws: FerryProtocolError.malformedMessage) {
        try await inbox.next(within: TestTiming.message)
    }
}
