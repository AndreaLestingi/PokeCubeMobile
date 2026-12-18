# R-001 — Plan 4 research: native client + NeoForge/Pixelmon server (protocol feasibility)
Role: runtime-engineer (phase 1 role; runner blocks it until the owner authorizes a research-only exception in DECISIONS.md)
Goal: document, from official/authorized sources only, how a native iOS client (no JVM, no JIT) could interoperate with a NeoForge server running Pixelmon.
Allowed paths: docs/protocol/ only. No code, no copied assets/UI/proprietary code, no decompilation of third-party jars.
Questions: Minecraft Java protocol docs and versions; NeoForge network/handshake and registry sync, what a non-modded or custom client can legally do; Pixelmon's published/authorized APIs or server-side extension points (e.g. a companion server mod or HTTP/WebSocket API we author); licensing and ToS limits; authentication (Microsoft/Mojang) constraints; what must be built server-side vs client-side.
Acceptance: option matrix (vanilla-protocol client vs companion server mod with own protocol), risks, licensing blockers, version pinning proposal, open questions for the owner. No benchmarks invented. Handoff in Italian.
Owner-gated: not part of P0; do not run until the owner records the exception.
