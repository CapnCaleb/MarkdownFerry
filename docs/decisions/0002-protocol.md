# 0002. Protocol

Accepted for step 2.

## Decision

FerryKit speaks one set of Codable messages on an `NWConnection`. There is no discovery, Bonjour, pairing, TLS, or Keychain in this step.

The messages are:

- `hello`, carrying the protocol version. This build speaks version 1.
- `listDocuments`.
- `documentList`, each row an id, display name, content hash, and modified date.
- `fetchDocument`, an id.
- `document`, an id, display name, content hash, and Markdown text.
- `documentChanged`, an id and the new content hash.
- `documentRemoved`, an id.
- `error`, one of `notFound`, `unsupportedVersion`, `malformedMessage`, or `frameTooLarge`.

A frame is a 4-byte big-endian payload length, then that many bytes. The length does not include itself. `FerryFrame.maximumPayloadBytes` (8 MiB) is the only size cap, and both the framer and the encoder use it. `LengthPrefixFramer` is the `NWProtocolFramer`. It does not consume a header until the whole frame is buffered, and it fails the connection on an oversize length before reading the body.

A zero-length frame is not a message. The framer fails the connection instead of waiting for a body that will never arrive.

The payload is UTF-8 JSON from `FerryMessageCodec`. Object keys are sorted. Modified dates are integer Unix milliseconds. A content hash is lowercase hex.

The server mints a `DocumentID` (a UUID) once per vended document. It stays put when the text changes. `ContentHash` is SHA-256 of the Markdown's UTF-8 bytes, and that hash is the version. A document whose hash does not match its Markdown is a malformed message.

`FerryConnection` sends one `FerryMessage` at a time and exposes incoming messages as an async sequence. It does not build a security stack. `FerryTransport.parameters(base:)` puts the framer on top of a parameter object the caller owns. The default base is plain TCP. Step 3 passes `NWParameters(tls:tcp:)` after adding a pre-shared key, and `FerryConnection` stays as it is.

`FerryProtocolError` is the thrown set: the connection closed, the connection failed, a frame is too large, a payload is not a message, or hello offered another version. "Not found" stays a message. This layer does not look documents up.

## Why

TCP delivers bytes, not messages, and it may split or join them. A length prefix plus `NWProtocolFramer` turns that back into messages inside Network.framework, which is the stack step 3 will put TLS under. The size cap is what stops a peer from forcing an unbounded read.

JSON is the Codable encoding already in Foundation, so the messages stay readable on the wire without another schema or a third-party codec. The hash is the version: a changed notice can name the new bytes without sending them, and a later fetch can be skipped when the hash still matches.

The connection takes the caller's `NWParameters` so TLS is a different base stack, not a rewrite of send and receive. Thrown errors are only the cases this process can act on. A missing document is the server's answer, and the client already knows which id it asked for.
