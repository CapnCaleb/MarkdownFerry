# Ownership

Each file has one owner and one job. Change a file only to do that job.

## MarkdownFerry (iOS/iPadOS viewer)

| File | Job |
| --- | --- |
| `MarkdownFerry/MarkdownFerryApp.swift` | Viewer scene. Holds the browse session. Links FerryKit. |
| `MarkdownFerry/ContentView.swift` | Empty viewer screen. |
| `MarkdownFerry/ViewerSession.swift` | Starts Bonjour browse. No device list yet. |
| `MarkdownFerry/Assets.xcassets` | Viewer asset catalog. |

## MarkdownFerryServer (macOS menu bar)

| File | Job |
| --- | --- |
| `MarkdownFerryServer/MarkdownFerryServerApp.swift` | Menu bar window, hidden Dock icon, and the server window scene. |
| `MarkdownFerryServer/ServerWindowView.swift` | Server window: vended files, trusted devices, and the drop target. Renders no markdown. |
| `MarkdownFerryServer/ServerDocumentsView.swift` | Vended-file list, remove controls, and the import button. |
| `MarkdownFerryServer/ServerDevicesView.swift` | Current passcode and the trusted-device list with unpair. |
| `MarkdownFerryServer/ServerDocuments.swift` | Screen model for the vended-file list. Bookmarks stay in memory. |
| `MarkdownFerryServer/ServerDevices.swift` | Screen model for the passcode and trusted devices. |
| `MarkdownFerryServer/ServerSession.swift` | Pairing, Bonjour, and document sessions. Admitted connections stay open. |
| `MarkdownFerryServer/VendedFileRules.swift` | Which files can be vended, and how a row names them. |
| `MarkdownFerryServer/Assets.xcassets` | Server asset catalog. |
| `MarkdownFerryServerTests/ServerModelTests.swift` | Lifetime tests for the three screen models, and file-kind checks. |

## FerryKit

| File | Job |
| --- | --- |
| `FerryKit/Package.swift` | Local package manifest. No third-party dependencies. |
| `FerryKit/Sources/FerryKit/FerryKit.swift` | Shared library shell. |
| `FerryKit/Sources/FerryKit/FerryProtocol.swift` | Protocol version this build speaks. |
| `FerryKit/Sources/FerryKit/FerryProtocolError.swift` | Thrown errors at the protocol boundary. |
| `FerryKit/Sources/FerryKit/FerryFrame.swift` | Length-prefix header and the maximum payload size. |
| `FerryKit/Sources/FerryKit/LengthPrefixFramer.swift` | `NWProtocolFramer` that splits and joins frames. |
| `FerryKit/Sources/FerryKit/FerryTransport.swift` | Inserts the framer above a caller-supplied parameter stack. |
| `FerryKit/Sources/FerryKit/DocumentIdentity.swift` | Server-assigned document id and SHA-256 content hash. |
| `FerryKit/Sources/FerryKit/FerryMessage.swift` | Message types and their Codable fields. |
| `FerryKit/Sources/FerryKit/FerryMessageCodec.swift` | Encodes and decodes one message payload. |
| `FerryKit/Sources/FerryKit/FerryConnection.swift` | Sends and receives typed messages on an `NWConnection`. |
| `FerryKit/Sources/FerryKit/FerryService.swift` | Bonjour service type, instance-name limit, and device-id TXT record. |
| `FerryKit/Sources/FerryKit/FerryDeviceID.swift` | Stable id of one install. |
| `FerryKit/Sources/FerryKit/PairingKeyStore.swift` | Keychain protocol and the this-device-only generic-password store. |
| `FerryKit/Sources/FerryKit/PairingTranscript.swift` | Bytes of one passcode pairing exchange. |
| `FerryKit/Sources/FerryKit/FerryPairing.swift` | Passcode, TLS pre-shared keys, trust, and unpair. |
| `FerryKit/Sources/FerryKit/FerryAdvertiser.swift` | Advertises the Mac and accepts connections. |
| `FerryKit/Sources/FerryKit/FerryBrowser.swift` | Browses for Macs and reads their device ids. |
| `FerryKit/Sources/FerryKit/VendedFileSource.swift` | Read and watch seam for one vended file. |
| `FerryKit/Sources/FerryKit/VendedDocumentRegistry.swift` | In-memory vended-document list, fresh reads, and change events. |
| `FerryKit/Sources/FerryKit/SecurityScopedFileSource.swift` | macOS bookmark, fresh read, and file-system watch for one vended file. |
| `FerryKit/Sources/FerryKit/FerryDocumentServer.swift` | Hello, list, fetch, and change notices on an admitted connection. |
| `FerryKit/Tests/FerryKitTests/FerryKitTests.swift` | Proves the package tests run. |
| `FerryKit/Tests/FerryKitTests/MessageRoundTripTests.swift` | Message and header round trips. |
| `FerryKit/Tests/FerryKitTests/FramingTests.swift` | Split, coalesced, oversize, and malformed frames. |
| `FerryKit/Tests/FerryKitTests/LoopbackTests.swift` | In-process list and fetch. |
| `FerryKit/Tests/FerryKitTests/InProcessSupport.swift` | Loopback listener and raw socket helpers for the tests. |
| `FerryKit/Tests/FerryKitTests/MemoryPairingKeyStore.swift` | In-memory `PairingKeyStore` for tests. |
| `FerryKit/Tests/FerryKitTests/DiscoveryTests.swift` | Service name, TXT record, passcode shape, and device id. |
| `FerryKit/Tests/FerryKitTests/PairingTests.swift` | Passcode TLS, stored-key reconnect, and unpair over loopback. |
| `FerryKit/Tests/FerryKitTests/VendedDocumentTests.swift` | Fresh reads, change notices, and bookmark watches. |
| `FerryKit/Tests/FerryKitTests/DocumentServerTests.swift` | List, fetch, notices, and a connection that stays open after pairing. |

## Project

| File | Job |
| --- | --- |
| `MarkdownFerry.xcworkspace` | Holds the Xcode project and the FerryKit package. |
| `MarkdownFerry.xcodeproj/project.xcproj` | Two app targets, the FerryKit dependency, and build settings. |
| `MarkdownFerry.xcodeproj/xcshareddata/xcschemes/MarkdownFerry.xcscheme` | Builds and runs the viewer. |
| `MarkdownFerry.xcodeproj/xcshareddata/xcschemes/MarkdownFerryServer.xcscheme` | Builds, tests, and runs the menu bar server. |
| `Config/MarkdownFerry-Info.plist` | Viewer local-network usage string and Bonjour service list. |
| `Config/MarkdownFerryServer-Info.plist` | Server local-network usage string and Bonjour service list. |
| `Config/MarkdownFerryServer.entitlements` | Sandbox network server and client for the menu bar app. |

## Docs

| File | Job |
| --- | --- |
| `docs/PLAN.md` | Product plan and step list. |
| `docs/ownership.md` | This map. |
| `docs/decisions/0001-architecture.md` | Architecture decision. |
| `docs/decisions/0002-protocol.md` | Protocol, framing, and connection decision. |
| `docs/decisions/0003-discovery-and-pairing.md` | Bonjour, passcode TLS, and the long-term key. |
| `docs/decisions/0004-mac-server.md` | Menu bar server, in-memory bookmarks, and live document sessions. |
