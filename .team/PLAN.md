# Roadmap
- P0: Windows/iOS platform feasibility; verified build, launch, logs, tests. Owner gate.
- P1: original minimal native app and licensed integration proof of concept.
- P2: runtime and graphics research; benchmark before architecture selection.
- P3: interoperability feasibility with documented and authorized APIs, no copied assets.
- P4: QA, performance tests, signing/distribution requirements and release review.
P0 approved by owner on 2026-12-18 (see DECISIONS.md). Direction: native iOS client + NeoForge/Pixelmon server (plan 4). Next: R-001 protocol research, then P1 scope definition; each task needs a task file, budget snapshot and review.

## Maintenance cycle
Pin supported versions. Monitor new upstream releases, assess authorized interface changes, implement only targeted adapters, run regression tests and obtain owner approval before switching versions. No automatic releases.

## P1 — native client core (owner-approved direction, 2026-12-18)
Goal: full gameplay iOS client, no JVM/JIT, original code; device minimum iPhone 11; Pixelmon 9.4.3 release; MC 1.21.1 / protocol 767; NeoForge 21.1.248 (see DECISIONS.md, docs/protocol, docs/assets).
- M1: offline protocol core (Swift package, synthetic fixtures, CI on GitHub macOS) — task M1-001.
- M2: vanilla online on the local dev server with Mojang login (owner allowlist), receive one chunk.
- M3: NeoForge negotiation and registry sync, still without Pixelmon.
- M4: Metal rendering prototype with original assets, device measurements (iPhone 11).
- M5+: Pixelmon asset pipeline (JAR -> converted data), gameplay. Each milestone needs its own task file, budget snapshot and review; no proprietary assets in repo/CI.
