# 0003. Discovery and pairing

Accepted for step 3.

## Decision

The Mac advertises `_mdferry._tcp` with `NWListener`. The viewer browses with `NWBrowser`. Both stacks set `includePeerToPeer`, so the two devices can meet on Wi-Fi that isolates clients. The Bonjour instance name is the Mac's sharing name, cut to one 63-byte DNS label without splitting a character. The TXT record's `id` entry is the Mac's `FerryDeviceID`. A result with no id is ignored.

`FerryConnection` is unchanged. `FerryPairing` builds `NWParameters(tls:tcp:)`, adds a pre-shared key, and passes that object to `FerryTransport.parameters(base:)`. The framer stays above TLS.

The first connection uses TLS 1.2 and `TLS_PSK_WITH_AES_128_GCM_SHA256`. That is the pre-shared-key API Network.framework exposes. The key is HKDF-SHA256 of the six-digit passcode, with a fixed salt and info string. Both sides register it under the identity `mdferry.passcode.v1`. The viewer sets the TLS server name to `mdferry-pair` and selects that identity. A wrong passcode is a different key, and the handshake ends in a TLS error (`waiting` with a bad MAC, not a clean `failed`). Peer certificates are not required.

After that handshake, a short framed transcript runs on the same connection. The viewer sends its device id (`FP01`, role 1). The Mac generates a random 32-byte key, stores it under the viewer's id, and sends the key with its own id (role 2). The viewer stores that key under the Mac's id and sends a confirm (role 3). If the confirm does not arrive, the Mac deletes the key it just wrote. The passcode is not the long-term key. It only unlocks this exchange. The Mac then shows a new passcode and restarts the listener, because a listener copies its TLS keys at start.

A later connection does not show a passcode. The viewer offers its device id as the PSK identity, the stored key as the PSK, and its device id as the TLS server name. The Mac's listener has every stored key, each under that peer's device id. `FerryPairing.receive` reads the server name. `mdferry-pair` runs the transcript. A device id means the peer is already trusted: no application bytes are read, so the same connection can be handed to `FerryConnection`. The menu bar app closes every accepted connection in this step. Document sessions come later.

Each side stores its device id and one key per peer in the Keychain as `kSecClassGenericPassword`, service `com.caleb.markdownferry.pairing`, accessible `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, in the data-protection keychain, not synchronized. The two apps do not share a keychain. Unpair deletes that peer's item. The other side still has its copy, so its next TLS handshake fails and it has to enter a new passcode. A new passcode exchange replaces the key.

`PairingKeyStore` is the storage seam. `KeychainPairingKeyStore` is the shipping implementation. Tests use an in-memory store in the test target. There is no test path inside the keychain type.

The viewer and the Mac both declare `NSLocalNetworkUsageDescription` and `NSBonjourServices` (`_mdferry._tcp`). The Mac sandbox allows incoming and outgoing network connections.

## Why

Bonjour with peer-to-peer is the supported way for an iPhone to find a Mac on a network that does not forward client multicast. The device id in the TXT record lets the viewer choose a stored key before it connects, without a second protocol.

TLS-PSK makes a wrong passcode fail in the handshake, before any document bytes or the long-term key are sent. HKDF is in CryptoKit. There is no SPAKE API in CryptoKit or Network.framework, and this step takes no third-party code. The long-term key is random and per peer, so unpairing one device does not change another device's key, and the passcode can change without invalidating a pair that already finished.

The server name is how one listener tells a passcode connection from a trusted one before the framer delivers a byte. `FerryConnection` keeps owning document traffic. The transcript is not a `FerryMessage`.

The listener cannot grow its PSK set in place, so the Mac rebuilds it after pair and unpair. The Keychain is behind a protocol so the handshake tests never touch it and the shipping type has no in-memory branch.
