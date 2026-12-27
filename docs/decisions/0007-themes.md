# 0007. Themes

Accepted for step 7.

## Decision

`DocumentTheme` is still the only styling value. Five `ReadingTheme` values use it. Fonts stay on the Dynamic Type styles from step 6: body and code use the body style, and headings use title through callout. Nothing measures text.

Automatic is `DocumentTheme.standard`: system label, secondary label, link, background, secondary background, separator, and tint. Light and dark come from the device. Paper, Sepia, Night, and Gridglow name their own colors, the same in both appearances, so a paper page stays paper when the device is in dark mode.

Each theme names the page, body text, secondary text, heading, link, inline-code and code-block foreground and background (one pair, used for both), the quote bar, table rules, the thematic-break separator, and the selection tint. Paper is warm off-white `#F7F3EC` with soft near-black ink `#2A2622` and a deep blue link `#0C4A7A`. Sepia is `#F4ECD8` with brown ink `#443224` and a brown link `#7A3E18`. Night is deep charcoal `#1E2024`, not black, with soft light text `#D6D2CA` and a muted blue link `#7EA8B2`. Gridglow is an original theme: a near-black blue page `#080E1C`, cool light body text `#D2E0E6`, crisp cyan headings `#5AF0FF`, electric blue links `#5A96FF`, and warm orange `#FFA652` for code and quotes. Gridglow headings draw a one-point text shadow in the heading color. The radius does not scale and nothing animates. The other themes have no shadow.

The page color is the navigation container background and the text view background, including the area under the bars. The text view still ignores the vertical safe area, keeps automatic content-inset adjustment, and keeps the automatic scroll-edge effect, so the text still starts below the bars and can scroll under them. Paper and Sepia force a light color scheme. Night and Gridglow force a dark one. Automatic does not, so its semantic colors and the bar items follow the device. The text view's interface style matches that choice. Selection is the text view's tint. Automatic leaves the tint unset, which is the system tint. The other themes set their selection color. Link text keeps the theme's link color and stays underlined.

The theme control is a plain `circle.lefthalf.filled` image in the reader toolbar. It opens a menu with an inline picker. The current theme has the system's check. There is no accent button and no prominent button.

UserDefaults stores one string, `readingTheme`, the theme's raw value (`automatic`, `paper`, `sepia`, `night`, or `gridglow`). An unknown value is automatic. A window copies that identifier when its model is created and does not read it again. Changing the theme updates that window and writes the identifier. Other open windows keep the identifier they copied. The next window created after that reads the new value. A restored window still has no channel and no text. It may use the saved identifier for chrome. The identifier is not document content, and the window value is still only the UUID.

No new screen model was added. The theme lives on `DocumentWindowModel`. Its lifetime test still releases the model, and a themed window releases as well. Nothing is scheduled. Idle work was not added.

The FerryKit test checks body, heading, and code contrast at 4.5:1 for every theme in light and dark. Link contrast is 4.5:1 for the four themes that name a link color. Automatic's link is the system link color. On a light page that blue is under 4.5:1, so the test requires 3:1 for that pair. The link stays underlined.

## Why

The theme was already a value so this step could add colors without a second styling path. Copying the identifier into the window, instead of observing UserDefaults, is what keeps an open document from switching when another window changes the pick. Storing the identifier alone keeps the document text out of defaults. A fixed light or dark scheme is what keeps the bar items visible on a page that no longer follows the device. The one-point shadow is small enough that heading strokes stay sharp at the largest accessibility size.
