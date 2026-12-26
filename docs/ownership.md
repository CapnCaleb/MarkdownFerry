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
| `FerryKit/Tests/FerryKitTests/FerryKitTests.swift` | Swift Testing target. Proves the package tests run. |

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
