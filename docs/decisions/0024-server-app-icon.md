# 0024. The Mac app has its own icon

Accepted. Supersedes 0023 on one icon file for both apps. The rest of 0023 stands. That record is not rewritten.

## Decision

Each app has its own Icon Composer bundle at the repository root, in the resources phase of its own target only:

| App | Bundle | `ASSETCATALOG_COMPILER_APPICON_NAME`, every configuration |
| --- | --- | --- |
| MarkdownFerry (iOS) | `MarkdownFerry.icon` | `MarkdownFerry` |
| MarkdownFerryServer (macOS) | `MarkdownFerryServer.icon` | `MarkdownFerryServer` |

The server's icon is the same ferry with a cloche in place of the "md" mark. Neither app ships the other's icon.

## Inside the apps

- The Mac's No documents state still asks for `NSApplication.applicationIconImage`, so it shows the cloche with no change to the code.
- The viewer's `FerryIcon` pictures still come from `MarkdownFerry.icon`.
- `MenuBarFerry` is unchanged. At 18 points the cloche would be under 4 points wide and about 2 points tall, too small to read. The outline it is drawn from is the same in both icons.

## When an icon changes

A change to `MarkdownFerry.icon` needs new `FerryIcon` pictures, as 0023 describes. A change to `MarkdownFerryServer.icon` needs nothing else, unless the ship's outline changes. Then redraw `MenuBarFerry.svg` by hand.
