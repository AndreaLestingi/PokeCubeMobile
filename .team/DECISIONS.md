# Decisions
- Primary: Windows x86_64, Intel i5-13400F, RTX 3060, 32 GB RAM.
- 2026-12-18: owner has NO Mac. The MacBook Air M2 fallback is withdrawn (supersedes earlier entry). Research must assume Windows only; any remote Mac is a rented/hosted option to be evaluated, never assumed, and needs owner approval for any cost (paid_overage=false).
- Sonnet 5.5 orchestrates; Opus 5.5 and Astra workers.
- No JIT or sideloading for end users; development signing on own devices is a separate matter.
- No assumptions about iOS emulator availability or third-party distribution rights.
- Record date, decision, alternatives, evidence and owner approval here.
- 2026-12-18: P0-001 (platform-research) completato come ricerca; P0 NON approvato (nessuna build/launch/log/test iOS verificata). Alternative valutate: GitHub Actions macOS ($0 o ~$1.24/20 min), MacinCloud (min $25), AWS EC2 Mac (min 24h, sconsigliato), solo Windows (nessun simulator/SDK iOS). Evidenza: branch agent/p0-001, docs/PLATFORM_REPORT.md e docs/P0-EVIDENCE.md. Decisione owner: opzione C, nessuna spesa e nessun nuovo worker; P0 resta bloccato finche' l'owner non sceglie un percorso con Mac ospitato. Merge di agent/p0-001 non ancora deciso.
