# Ownership

Each file has one owner and one job. Change a file only to do that job.

## MarkdownFerry (iOS/iPadOS viewer)

| File | Job |
| --- | --- |
| `MarkdownFerry/MarkdownFerryApp.swift` | Viewer scene. Links FerryKit. |
| `MarkdownFerry/ContentView.swift` | Empty viewer screen. |
| `MarkdownFerry/Assets.xcassets` | Viewer asset catalog. |

## MarkdownFerryServer (macOS menu bar)

| File | Job |
| --- | --- |
| `MarkdownFerryServer/MarkdownFerryServerApp.swift` | Menu bar item, hidden Dock icon, and the server window scene. Links FerryKit. |
| `MarkdownFerryServer/ServerPlaceholderView.swift` | Empty server window. |
| `MarkdownFerryServer/Assets.xcassets` | Server asset catalog. |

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
| `FerryKit/Tests/FerryKitTests/FerryKitTests.swift` | Proves the package tests run. |
| `FerryKit/Tests/FerryKitTests/MessageRoundTripTests.swift` | Message and header round trips. |
| `FerryKit/Tests/FerryKitTests/FramingTests.swift` | Split, coalesced, oversize, and malformed frames. |
| `FerryKit/Tests/FerryKitTests/LoopbackTests.swift` | In-process list and fetch. |
| `FerryKit/Tests/FerryKitTests/InProcessSupport.swift` | Loopback listener and raw socket helpers for the tests. |

## Project

| File | Job |
| --- | --- |
| `MarkdownFerry.xcworkspace` | Holds the Xcode project and the FerryKit package. |
| `MarkdownFerry.xcodeproj/project.xcproj` | Two app targets, the FerryKit dependency, and build settings. |
| `MarkdownFerry.xcodeproj/xcshareddata/xcschemes/MarkdownFerry.xcscheme` | Builds and runs the viewer. |
| `MarkdownFerry.xcodeproj/xcshareddata/xcschemes/MarkdownFerryServer.xcscheme` | Builds and runs the menu bar server. |

## Docs

| File | Job |
| --- | --- |
| `docs/PLAN.md` | Product plan and step list. |
| `docs/ownership.md` | This map. |
| `docs/decisions/0001-architecture.md` | Architecture decision. |
| `docs/decisions/0002-protocol.md` | Protocol, framing, and connection decision. |
