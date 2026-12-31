# Tables

A sample for the tests and for screenshots. Open it in the reader with `-MFOpenFixture`.

## Small

| Theme | Look | Glow |
| --- | --- | :---: |
| Paper | Clean and light | No |
| Sepia | Warm | No |
| Gridglow | **Neon** on navy | *Yes* |

Text after a table that fits the page.

## Alignment

| Left | Center | Right |
| :--- | :---: | ---: |
| `hello` | Bonjour | 1 |
| `fetch` | TLS-PSK | 20 |
| `document` | SHA-256 | 300 |

## Wide

Swipe the table sideways, or open it with the button at its corner.

| Step | Owner | What happens | Protocol message | Where it is decided | Tested by | Status |
| ---: | :--- | :--- | :--- | :--- | :--- | :---: |
| 1 | Mac | The menu bar app **advertises** itself on the local network, with its device id in the TXT record. | none | [0003](https://example.com/0003) | `DiscoveryTests` | Done |
| 2 | iPhone | The viewer finds the Mac and uses the *stored key*. It asks for a code only when there is none. | `hello` | [0003](https://example.com/0003) | `PairingTests` | Done |
| 3 | iPhone | The list of documents arrives, and later notices keep it current without polling. | `documentList` | [0002](https://example.com/0002) | `DocumentClientTests` | Done |
| 4 | Mac | A saved file is read again, hashed, and announced. ~~The old text is kept.~~ | `documentChanged` | [0004](https://example.com/0004) | `VendedDocumentTests` | Done |
| 5 | iPhone | A finished review goes back to the Mac it came from. | `review` | [0019](https://example.com/0019) | `ReviewDeliveryTests` | Done |

## After the Tables

The heading list still lands here.
