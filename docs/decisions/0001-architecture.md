# 0001. Architecture

Accepted for step 1.

## Decision

MarkdownFerry is two app targets plus one local Swift package:

- `MarkdownFerry` is the iOS/iPadOS SwiftUI viewer.
- `MarkdownFerryServer` is the macOS SwiftUI menu bar server (`MenuBarExtra`, no Dock icon) with a window that lists nothing yet.
- `FerryKit` holds shared behavior. The apps stay thin. The package has a Swift Testing target.

Documents live only in memory. The apps do not write a document to disk, a cache, SwiftData, or state restoration.

The viewer renders with the system text stack. Apple's `swift-markdown` parses the document and supplies the header outline. ZeroKit is not a dependency and must not become one. `swift-markdown` is not linked in this step.

The Mac app is a menu bar server. It vends documents. It does not render Markdown.

Signing stays automatic. The project does not hardcode a development team. Bundle IDs are `com.caleb.markdownferry` and `com.caleb.markdownferry.server`.

## Why

The product is a Mac that hands files to paired Apple devices, and a viewer that reads them. Sharing message types, discovery, pairing, and the in-memory store through FerryKit keeps that logic in one place and leaves each app as a scene shell.

In-memory documents are the privacy boundary: a force-quit drops the text. A system renderer keeps partial selection and copy, which a later "send this selection to an agent" action needs. ZeroKit is dropped so rendering does not block on a third-party stack. A menu bar server matches a machine that should stay out of the Dock while it vends files.
