# R-002 — Minecraft 1.21.1 / NeoForge protocol sources and official third-party login path
Role: runtime-engineer
Note: research only, no code. Follows R-001 (docs/protocol/R-001-feasibility.md). Owner goal: full gameplay with a native iOS client (no JVM, no JIT).
Goal: identify verifiable sources and a realistic plan for (a) speaking the Minecraft Java 1.21.1 protocol plus NeoForge negotiation/registry sync from a native client, and (b) an official, permitted authentication path for a third-party client.
Allowed paths: docs/protocol/ only (new files). No code, no downloading or decompiling Mojang/NeoForge/Pixelmon jars, no accounts, no logins, no connections to servers.
Questions:
- Protocol: which sources exist (official Mojang material, NeoForge docs/source on GitHub, community protocol documentation) and their licenses; how current they are for 1.21.1; what must be re-derived vs reusable; handshake, configuration phase, play phase, compression, encryption, chunk/entity formats, NeoForge payload/registry negotiation. Give a licensing-aware recommendation on using community docs as a reference (attribute, do not copy text).
- Login: Microsoft/Xbox/Minecraft Services authentication for third-party launchers/clients; app registration and approval requirements; what the owner must apply for; session server join flow; limits (rate, entitlement checks); what is explicitly forbidden.
- Existing open-source native or non-Java clients and what they prove feasible (cite, do not copy code).
- Risks, effort order of magnitude (no invented benchmarks), and a milestone proposal for a minimal prototype (connect, authenticate, receive one chunk) that could be proven on GitHub Actions macOS runners.
Acceptance: option matrix, source list with dates, licensing notes, owner action list, open questions. Evidence file with commands and limits. Handoff in Italian.
