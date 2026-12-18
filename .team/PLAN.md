# Roadmap
- P0: Windows/iOS platform feasibility; verified build, launch, logs, tests. Owner gate.
- P1: original minimal native app and licensed integration proof of concept.
- P2: runtime and graphics research; benchmark before architecture selection.
- P3: interoperability feasibility with documented and authorized APIs, no copied assets.
- P4: QA, performance tests, signing/distribution requirements and release review.
P0 approved by owner on 2026-12-18 (see DECISIONS.md). Direction: native iOS client + NeoForge/Pixelmon server (plan 4). Next: R-001 protocol research, then P1 scope definition; each task needs a task file, budget snapshot and review.

## Maintenance cycle
Pin supported versions. Monitor new upstream releases, assess authorized interface changes, implement only targeted adapters, run regression tests and obtain owner approval before switching versions. No automatic releases.
