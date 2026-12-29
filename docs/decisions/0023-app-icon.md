# 0023. App icon

Accepted for step 18. Supersedes no earlier record.

## Decision

### One icon file

`MarkdownFerry.icon`, an Icon Composer bundle at the repository root, is the icon of both apps. It is one file reference in `project.xcproj`, in the resources phase of the MarkdownFerry and MarkdownFerryServer targets. Both targets set `ASSETCATALOG_COMPILER_APPICON_NAME` to `MarkdownFerry` for every configuration. It stays at the root because each app's folder belongs to one target.

The light, dark, clear, and tinted appearances all come from that file. There is no `AppIcon` set in either catalog, and none should be added.

### Menu bar

`MenuBarFerry` in the server's catalog is an SVG template image, 22 by 18 points, with its vector data kept. The system colors it for the menu bar. It is drawn from the icon's layers:

- The smokestack is unchanged.
- The deck starts 64 units in from the stern, so the shape reads as a ship when it is not cut off by the icon's edge. Its one whole window is cut out. The window the icon's edge cuts in half is left out.
- The hull's lower edge is cut along the top curve of the wave.
- The wave is a line that follows the same curve, 88 units lower, so there is a gap under the hull.
- The "md" mark is left out. It cannot be read at this size.

### Inside the apps

- The Mac's No documents state shows the app's own icon, from `NSApplication.applicationIconImage`. There is no copy to keep up to date.
- The viewer's No Macs and Select a Mac states show `FerryIcon`, a light and a dark picture of the icon at 64 points. iOS has no public way to ask for the app's icon at a chosen size and appearance.

Symbols that name an action, a row, a tab, or an error are still SF Symbols. A Mac in the list is still a computer.

## When the icon changes

`FerryIcon` and `MenuBarFerry` are derived and do not follow the icon by themselves. Make the `FerryIcon` pictures again with the tool inside Icon Composer, at 64, 128, and 192 pixels, for the `Default` and `Dark` renditions:

```sh
"/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool" \
  "$PWD/MarkdownFerry.icon" --export-image \
  --output-file "$PWD/MarkdownFerry/Assets.xcassets/FerryIcon.imageset/FerryIcon-dark@2x.png" \
  --platform iOS --rendition Dark --width 128 --height 128 --scale 1
```

Redraw `MenuBarFerry.svg` by hand if the ship's outline changes.
