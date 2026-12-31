# 0027. A Mac that can't be reached is not a Mac that needs a code

Accepted for step 21. The protocol stays at version 3. Supersedes these parts of earlier records, which are not rewritten:

- 0003: "The viewer sets the TLS server name…and selects that identity" stands, but a device whose id contains a zero byte is now identified by its UUID text, not by its 16 bytes. A handshake that does not finish is no longer read as a refusal.
- 0005: "No key, or a key the Mac rejects, asks for the six digits." It still does, but only for those two. A stored key and no answer is a state of its own. The Mac list was only what Bonjour could see. It now has the paired Macs that are away too.

## Decision

### Three outcomes

| What happened | What the phone shows |
| --- | --- |
| There is no key for this Mac | The code screen |
| The Mac answered and refused the key | "*Mac* doesn't recognize this iPhone anymore. Pair again with the code shown on it.", and the code screen |
| Anything else: off, asleep, another network, refused port, silence, a connection that drops | "MarkdownFerry Server Isn't Reachable", and Try Again |

Only a TLS alert about the key counts as a refusal: unknown identity, or a bad MAC. The key is not deleted when that happens. A new pairing replaces it.

A wrong code and a Mac that goes away while a code is being checked are told apart the same way.

### Asking at the address

With a Bonjour name as its endpoint, `NWConnection` never reports the TLS alert. It stays in `preparing` for as long as we waited, 45 seconds. With an address, the alert arrives in milliseconds. So:

1. Connect to the name, as before.
2. The block that picks the pre-shared key runs only when a server has answered. If it ran and the connection is not ready one second later, resolve the Mac's address with a plain TCP connection.
3. Repeat the handshake at that address. Its result is the answer.

If the block never ran, nothing answered, and the Mac is unreachable.

### Coming back

Nothing polls. The phone connects again when:

- Bonjour shows the Mac again, or shows that it started advertising again
- an open connection drops, once
- the app comes to the front
- someone taps Try Again

The Mac advertises again when it wakes, because a phone may not have noticed it was gone.

### The TXT record

Two optional entries. A peer that does not know them ignores them, and a Mac that does not send them still works.

- `mac`: an install id that Reset Pairing does not change. The Mac's device id does change, so this is how the phone knows that a "new" Mac is one it was paired with. The name is not enough, since two Macs can share one.
- `run`: new each time the Mac starts advertising.

### The Mac list

A paired Mac that is away stays in the list as "Paired, not reachable". Its name and install id are in the Keychain beside its key, and unpairing deletes them.

### Pair

Pair is only in the navigation bar, as the review sheet's Done is. It is dimmed until there are six digits. Return on a keyboard that has it also pairs.

## Why

The phone asked for a code because one error stood for four things: a refusal, a timeout, a cancelled attempt, and any TLS failure. It was read as a refusal. It was written that way because, over a Bonjour name, a timeout was the only sign of a refusal there was.

There was a second way to be asked for a code. The TLS library ends a pre-shared-key identity at its first zero byte. About 1 in 19 device ids contain one. Such a device could pair, and then was refused every time it came back. That had also made the pairing tests fail now and then since step 16.

## Limits

- A device with a zero byte in its id has to have both apps updated, and then pair once more if the Mac still refuses it.
- A Mac that was paired before this version is listed while away only after the phone has seen it once more. Until then its name is not known.
- A Mac app from before this version has no install id. After Reset Pairing it is listed as a new Mac beside the old one. The old row can be unpaired.
- A Mac that is off can take about six seconds to be called unreachable, because the phone tries before it says so.
- TLS alerts are not authenticated, so something on the network could fake a refusal. The result is the code screen, and the key is kept.
