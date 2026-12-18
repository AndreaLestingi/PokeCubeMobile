# PokeCubeProtocol

Original offline protocol 767 experiment. Build with Xcode 16.4, Swift 6.1.2:
`cd client && swift test --disable-automatic-resolution`.
No package dependencies or network operations. Apple CommonCrypto and system zlib
are used through a small C bridge; Linux and Windows builds are unsupported.

Use `Packet767.encode()` then `PacketFraming.encode()` then `CFB8Stream.update()`.
Reverse that order for decoding. Supply the packet state/direction explicitly.
Encryption requires separate persistent encrypt/decrypt objects with externally
provided key/IV; never recreate a stream between packets. Calls are serialized.
Framing accepts exactly one complete frame, not arbitrary socket fragments.
Discard readers/writers after any error; discard a cipher after update failure.

`WireReader`/`WireWriter` provide big-endian integers, signed VarInts, UTF-8
strings and UUIDs. `NBT` handles nameless roots with all twelve payload types;
text uses validated modified-UTF8 byte arrays, preserving UTF-16 surrogate units.
NBT compound ordering and duplicate names are retained; root TAG_End is rejected.
See docs/protocol/M1-notes.md for exact limits, source audit and unverified work.
