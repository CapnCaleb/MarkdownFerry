# 0013. Theme captured at open

Accepted for the theme lifetime fix. Supersedes the re-read added in 0012. That record is not rewritten.

## Decision

Caleb's rule, December 27: when a document opens and takes a theme, that theme is the default for that document. Once a new theme is picked, that is the new default.

A document copies `readingTheme` once, when its model is created, and does not read it again. `useSavedThemeIfUnchosen` and the `choseTheme` flag are gone. The document view does not read the saved identifier when it appears. Picking a theme changes that document and writes the identifier. Other documents that are already open keep the identifier they copied, including one the reader has not changed. A document opened after the pick reads the new identifier. UserDefaults still stores only that identifier.

The first open still shows the saved theme. The model copies it before the text view exists. `MarkdownRenderCache` builds the rendered string from the markdown and the theme it is given, on the first pass as well as later ones, so the text view's draw token records that theme together with that string. The re-read was not what made the first open correct. 0012's claim that the saved identifier is read again once the document is on screen, until the reader picks a theme in that document, is superseded. The render cache from 0012 stays.

## Why

A SwiftUI `.task` runs again when the view reappears. The re-read treated "the reader has not picked a theme in this document" as "this document should follow the saved identifier." An already-open document would then take a theme chosen in another document. The theme copied at open belongs to that document. Only a pick inside it changes it, and that pick is what documents opened later start from.
