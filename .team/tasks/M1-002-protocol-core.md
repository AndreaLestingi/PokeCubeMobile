# M1-002 — Offline protocol core (Swift package) for Minecraft Java 1.21.1, protocol 767
Role: runtime-engineer
Note: first implementation task (P1, M1). Original code only, synthetic fixtures only. Retry of M1-001, which stopped for a clarification. CLARIFICATION: you MAY read public web sources (official docs, public protocol documentation, NIST test vectors, licenses) to verify packet IDs, licenses and crypto vectors, and must record them in docs/protocol/M1-notes.md. The Swift package and its tests must stay fully offline: no network access at build or test time, no accounts, no real server, no game assets, no copied code or tables.
Goal: a small, dependency-free (or pinned) Swift package `PokeCubeProtocol` that parses/serializes the low-level protocol pieces and the minimal handshake/status/login packets, with strict bounds and tests that run on GitHub-hosted macOS.
Allowed paths: client/ (new Swift package), .github/workflows/m1-protocol-tests.yml, docs/protocol/M1-notes.md. Nothing else.
Scope:
- VarInt/VarLong, length-prefixed strings (UTF-8, limits), UUID, fixed ints, byte buffer reader/writer with overflow/truncation errors (no crashes, no unbounded allocation).
- Packet framing: uncompressed and compressed (threshold, zlib, max decompressed length cap, zip-bomb guard).
- AES-128-CFB8 stream (one continuous state per direction) via a platform API (e.g. CommonCrypto) verified with independent vectors you can justify (e.g. NIST SP 800-38A CFB8 vectors), RSA public-key encrypt wrapper only if done with system Security APIs; no custom crypto.
- Network NBT (nameless root, 1.20.2+ format) decode/encode with depth and size limits.
- Handshake, Status request/response, Login Start/Disconnect/Encryption Request/Encryption Response/Set Compression/Login Success/Login Acknowledged: model + encode/decode for protocol 767, with packet IDs taken from sources recorded in docs/protocol/M1-notes.md (URL, retrieval date, license, what you used). Derive and write original code; do not copy text/tables; cross-check IDs between at least two sources and flag disagreements instead of guessing.
- Public API small and documented; errors typed; no force unwraps in parsing paths.
Tests (XCTest, `swift test`): round-trips, boundary values, malformed/truncated/oversized input, compression limits, CFB8 vectors, NBT depth bomb. Deterministic fixtures generated in test code; no files from real servers.
CI: workflow_dispatch plus push on paths client/** and the workflow file, runner pinned (macos-15), Xcode pinned like P0-002, timeout <= 15 min, no secrets, permissions contents: read. On failure emit `::error` annotations with failing test names and a `::notice` summary (tests run/failed), and upload the `swift test` log as artifact (retention 7 days). The owner reads results from the run page.
Local checks you can do on Windows: syntax review, `git diff --check`; do NOT claim tests passed until a CI run exists. State clearly what is unverified.
Acceptance: package builds and all tests pass in a real CI run (owner/lead triggers it), notes file lists sources/licenses and unknowns, handoff in Italian with exact limits. No NeoForge/Pixelmon logic in this task.
