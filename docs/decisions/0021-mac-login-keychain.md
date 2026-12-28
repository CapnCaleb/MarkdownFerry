# 0021. The Mac keeps pairing keys in the login keychain

Accepted. Replaces the part of 0003 that put the Mac's keys in the data-protection keychain, and the part of 0008 that said nothing logs. The iPhone and iPad are unchanged.

## Decision

### Where the keys are

On macOS, `KeychainPairingKeyStore` uses the user's login keychain. On iOS and iPadOS it still uses the data-protection keychain with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`. The item class, the service name, and the account names are the same on both. Nothing is synchronized, and the two apps still share no keys.

There is no fallback to memory. If the keychain refuses, the window still says "Pairing is unavailable."

### Signing

The `MarkdownFerryServer` target has the development team, like the viewer. Both test targets have it too, because the hardened runtime only loads a test bundle signed by the app's own team. A login keychain item trusts the signature of the app that made it. A team signature names the certificate, so it stays the same when the app is rebuilt. An ad hoc signature is the hash of that one build, so macOS would treat every rebuild as a different app and ask before letting it read its own keys.

Anyone else building the Mac app picks their own team in Xcode. A Developer ID build has a different signature from a development build, so macOS may ask once when one replaces the other.

### Logging

A refused request logs the operation and its `OSStatus`, under the subsystem `com.caleb.markdownferry` and the category `keychain`. It never logs an account, a device, or a key. Nothing else logs.

## Why

The data-protection keychain on macOS takes only apps with an application identifier or a keychain access group, and both need a provisioning profile. The Mac app has no profile, so every request failed with `errSecMissingEntitlement` (-34018), whether the app was signed ad hoc or by the team. The app hid the status, which is why this was found late. iOS apps always have an application identifier, so the viewer never had this problem.

A profile would have fixed it too, but then every build would need one, for an app that uses no other restricted entitlement.

## What this gives up

The login keychain is a file, `~/Library/Keychains/login.keychain-db`. It is not in the app's container. It has no accessibility classes, so "this device only" is not enforced: a Time Machine backup or Migration Assistant can carry the keys to another Mac, still encrypted with the login password. It unlocks at login and by default stays unlocked while the screen is locked. Other apps can see that an item exists, but macOS asks before one reads it. That fits an app that aims to be a good citizen and not a vault.
