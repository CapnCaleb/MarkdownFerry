# 0019. The review message, protocol version 2, and no TLS resumption

Accepted. Supersedes the version number in 0002 and adds two messages to it. Adds one rule to the TLS setup in 0003. Those records are not rewritten.

## Decision

### Messages

| Message | From | Fields |
| --- | --- | --- |
| `review` | viewer | the whole `Review`: id, document name, Mac name, version, created date, items |
| `reviewReceived` | Mac | the review's id |
| `error` with `reviewNotSaved` | Mac | none |

`reviewReceived` is sent after the file is on disk, not when the message arrives. The 8 MiB frame limit is unchanged and applies to a review.

A connection must have passed TLS with an issued key and said hello before it can send a review. A review with no items is malformed.

### Version 2

An older peer does not know `review`. The version goes from 1 to 2, and a peer on the other version is refused at the first message with the existing version error. The viewer says to update rather than that the Mac is missing. Both apps have to be updated together.

### Sending

`FerryMacLink.send` uses the open connection. If that fails because the connection is gone, it reconnects once with the stored key and sends again. The review keeps its id, so a Mac that saved the first copy and lost the reply replaces the file instead of making a second one.

The client waits 15 seconds for the answer, then closes the connection, which counts as gone. A Mac that never answers is therefore reported after two waits at most. It is one timer for one send. Nothing runs while no review is being sent.

### No TLS session resumption

Session resumption and tickets are off on both sides of the pairing TLS. With them on, a process that had connected once could resume that session while presenting a key the Mac never issued, and the Mac accepted it. The rejection test for reviews found this. Resumption also meant an unpaired device might come back on an old session. A full handshake with a pre-shared key is cheap on a local network.

## Why

Clearing the review on arrival instead of on save would lose it when the disk is full or the folder is refused. Text is the one thing the viewer cannot get back, so the Mac has to say it is safe first.
