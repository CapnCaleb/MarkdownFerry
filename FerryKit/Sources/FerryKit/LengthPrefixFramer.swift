import Foundation
import Network

/// Frames each message as a big-endian length plus payload.
///
/// The header is left unconsumed until the whole frame is buffered. Consuming it on a short
/// read would make the next read treat the payload as a new header. An oversize length fails
/// the connection before the body is buffered.
final class LengthPrefixFramer: NWProtocolFramerImplementation {
    static let label = "FerryLengthPrefix"
    static let definition = NWProtocolFramer.Definition(implementation: LengthPrefixFramer.self)

    required init(framer: NWProtocolFramer.Instance) {}

    func start(framer: NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult {
        .ready
    }

    func wakeup(framer: NWProtocolFramer.Instance) {}

    func stop(framer: NWProtocolFramer.Instance) -> Bool {
        true
    }

    func cleanup(framer: NWProtocolFramer.Instance) {}

    func handleInput(framer: NWProtocolFramer.Instance) -> Int {
        while true {
            var payloadLength: Int?
            _ = framer.parseInput(
                minimumIncompleteLength: FerryFrame.headerByteCount,
                maximumLength: FerryFrame.headerByteCount
            ) { buffer, _ in
                guard let buffer, let length = FerryFrame.payloadLength(in: UnsafeRawBufferPointer(buffer)) else {
                    return 0
                }
                payloadLength = length
                return 0
            }

            guard let payloadLength else {
                return FerryFrame.headerByteCount
            }
            guard payloadLength > 0 else {
                framer.markFailed(error: NWError.posix(.EBADMSG))
                return 0
            }
            guard payloadLength <= FerryFrame.maximumPayloadBytes else {
                framer.markFailed(error: NWError.posix(.EMSGSIZE))
                return 0
            }

            let frameByteCount = FerryFrame.headerByteCount + payloadLength
            var frameReady = false
            _ = framer.parseInput(
                minimumIncompleteLength: frameByteCount,
                maximumLength: frameByteCount
            ) { buffer, _ in
                if let buffer, buffer.count >= frameByteCount {
                    frameReady = true
                }
                return 0
            }
            guard frameReady else {
                return frameByteCount
            }

            let consumedHeader = framer.parseInput(
                minimumIncompleteLength: FerryFrame.headerByteCount,
                maximumLength: FerryFrame.headerByteCount
            ) { buffer, _ in
                guard let buffer, buffer.count >= FerryFrame.headerByteCount else { return 0 }
                return FerryFrame.headerByteCount
            }
            guard consumedHeader else {
                framer.markFailed(error: NWError.posix(.EIO))
                return 0
            }

            let message = NWProtocolFramer.Message(definition: Self.definition)
            guard framer.deliverInputNoCopy(length: payloadLength, message: message, isComplete: true) else {
                framer.markFailed(error: NWError.posix(.EIO))
                return 0
            }
        }
    }

    func handleOutput(
        framer: NWProtocolFramer.Instance,
        message: NWProtocolFramer.Message,
        messageLength: Int,
        isComplete: Bool
    ) {
        // Each send is one complete message. A partial write would need its own header state.
        guard isComplete, let header = try? FerryFrame.header(payloadLength: messageLength) else {
            framer.markFailed(error: NWError.posix(.EMSGSIZE))
            return
        }
        framer.writeOutput(data: header)
        do {
            try framer.writeOutputNoCopy(length: messageLength)
        } catch {
            framer.markFailed(error: NWError.posix(.EIO))
        }
    }
}
