# R-003 — Asset pipeline and Metal rendering feasibility for a native iOS Minecraft+Pixelmon client
Role: graphics-engineer
Note: research only, no code. Follows R-001. Owner-reported permission: Pixelmon assets may be used in PokeCube, distributed only to players, never sold, never redistributed as-is, only through the owner's app (see DECISIONS.md; written proof held by the owner).
Goal: document how a native iOS (Metal) client could render Minecraft 1.21.1 world content and Pixelmon models/animations/audio without a JVM, and how assets could reach the app in compliance with those conditions.
Allowed paths: docs/assets/ only (new files). No code, no extracting, copying or committing any game asset, no downloading or decompiling jars.
Questions:
- Formats: Minecraft resource pack/model/blockstate/texture-atlas formats; Pixelmon model, animation, texture, and audio formats as publicly documented; what conversion would be needed for Metal.
- Pipeline options that respect "not as-is": runtime download from the user's own server or official sources and on-device conversion, versus pre-converted bundles; legal and App Store implications of each (App Review 2.5.2 style restrictions on downloaded executable code vs. downloaded data).
- Mojang assets: how third-party launchers obtain them legitimately at runtime.
- Rendering budget on iPhone: chunk meshing, culling, entity counts, texture memory and thermal limits; use only documented figures, label estimates, no invented benchmarks.
- Audio, input (touch controls) and UI considerations; what can be proven on GitHub Actions simulator vs what needs a real device.
Acceptance: option matrix, risks, owner action list, open questions, evidence file with limits. Handoff in Italian.
