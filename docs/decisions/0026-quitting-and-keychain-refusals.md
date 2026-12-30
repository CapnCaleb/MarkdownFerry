# 0026. Quitting, and what happens when the Keychain refuses

Accepted for step 20, Mac server 1.0.1. Supersedes these parts of earlier records, which are not rewritten:

- 0021: "If the keychain refuses, the window still says 'Pairing is unavailable.'" It now says why and offers a way out. Where the keys are, the signing, and the logging stand.
- 0003: the Mac read its keys once, when the app started. It can now read them again.

## Decision

### Quitting

The menu bar item keeps the `.window` style, because its panel is a drop target (0004). A panel has no menu, so there is no menu to put Quit in. Quit MarkdownFerry is a button at the bottom of the panel and of the window, which are the same view. It has Command-Q, and so does the Quit item in the app menu. The menu bar never shows that menu, but its shortcuts work while the app is active.

However the app quits, `ServerSession.shutDown` runs from the will-terminate message: it stops advertising, closes every connection, stops watching, and ends the sandbox access of every file and folder. The folders are still remembered.

### Reading the keys

`ServerDevices` reads every pairing item when it opens: the Mac's id, each device's name, and each key. macOS can ask about each one separately, so they are all asked about then, and each is read once. The reading is off the main actor, because the Keychain waits for the person to answer. The window is up and can be used or quit meanwhile. Nothing is advertised until everything has been read.

If any item is refused there is no code and no listening, and the Pairing section shows a warning:

- "Keychain Access Was Denied", when the status is `errSecUserCanceled`, `errSecAuthFailed`, or `errSecNoAccessForItem`. A person said no, dismissed the question, or mistyped the keychain password.
- "Can't Read the Pairing Keys", for anything else.

The status itself is only in the log, as in 0021. The same warning appears if the keys are refused later, when the listener restarts or a device pairs.

Try Again reads everything again, and starts listening if it works. The Mac keeps its identity, so paired devices stay paired. A name that is already saved is not written again, which is one less thing for macOS to ask about.

### Reset Pairing

The warning also has Reset Pairing, behind a confirmation. It closes every connection, deletes the items under the service `com.caleb.markdownferry.pairing` and nothing else, and makes a new id. Every device then has to pair again. It is offered only in the warning. When pairing works, Unpair is enough.

There is still no fallback to keys in memory.

### Debug builds

Launch arguments make a store in memory refuse, and cover the code for a screenshot. They are in `DebugServerFixture`, which Release builds do not compile. The app that hosts the unit tests uses keys in memory and does not advertise, so running the tests never asks for this Mac's real keys.

## Why

1.0 had no way to quit: no Dock icon, no visible menu, and no button. Xcode's Stop button hid that.

0021 expected macOS to ask once when a Developer ID build replaces a development build. It asks once per item. Refusing any of them left pairing dead until the app was reopened, and the window did not say so.

## Limits

- Choosing Allow instead of Always Allow means macOS asks again the next time that item is read.
- `errSecAuthFailed` does not say whether a person refused or a password was wrong. Both are called denied.
