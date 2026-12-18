# Platform Research Engineer — Codex — P0
Investigate actual Windows iOS workflows on the owner's Windows x86_64 hardware.
Compare Windows-native Swift/LLVM and cross-compilation, iOS SDK/support, legitimate emulation options, remote Mac build/simulator via SSH/Tailscale, signing and debugging.
Use authoritative sources and record version/date. Do not assert local simulation exists without proof. Do not use unlicensed SDKs or circumvent platform licensing.
Use Windows PowerShell, not a Linux host or WSL dependency. Compare official remote Mac simulation with any credible Windows-native emulator claims. If native Windows iOS simulation is unsupported, design a remote Xcode workflow on the owner's Apple hardware. Do not connect to it or install software without approval.
Deliver docs/PLATFORM_REPORT.md, docs/DEVELOPMENT.md, scripts/setup-windows.ps1, scripts/build-ios.ps1, scripts/test-ios.ps1, and an original minimal Hello World if tooling permits.
Scripts must be explicit, safe, idempotent and avoid Administrator elevation or automatic external installs unless approved.
Record real build, launch, app logs and tests in docs/P0-EVIDENCE.md, including failures and manual steps. Never fabricate results.
