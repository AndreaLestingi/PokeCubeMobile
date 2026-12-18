# Evidenze P0 — 2026-12-18

Stato INCOMPLETO. Branch osservato: agent/p0-001. Nessun commit/push, delega, installazione, account o connessione remota. Ricerca web pubblica svolta per il confronto richiesto. Solo docs/ e nuovi script piattaforma modificati.

## Comandi realmente eseguiti e risultati

- `Get-Content AGENTS.md; git status --short; Get-ChildItem docs,scripts -ErrorAction SilentlyContinue; Get-ChildItem .team -ErrorAction SilentlyContinue`: processo exit 0; stato iniziale pulito, docs assente, scripts preesistenti start.ps1/team.py non modificati.
- `Get-ChildItem .team/roles,.team/tasks; Get-Content .team/roles/platform-research*; Get-Content .team/tasks/P0-001*; $PSVersionTable; [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture; Get-Command swift,clang,xcodebuild,ssh -ErrorAction SilentlyContinue`: processo exit 1, tool mancanti. PowerShell Desktop 5.1.26100.10248, build 10.0.26100.10248, architettura X64. Assenza dal PATH non prova assenza su tutto il disco.
- `git branch --show-current; ssh -V`: exit 0. Branch agent/p0-001; OpenSSH_10.5p1, OpenSSL 3.5.9 29 Sep 2026; SSH in C:/Program Files/Git/usr/bin/ssh.exe. Nessuna connessione.
- `& ./scripts/setup-windows.ps1`: completato, Swift/Clang/xcodebuild MISSING; SSH presente.
- `& ./scripts/build-ios.ps1` e `& ./scripts/test-ios.ps1`: completati, PLAN ONLY. Nessuna compilazione/test iOS.
- Parser PowerShell: `[System.Management.Automation.Language.Parser]::ParseFile` su tutti e tre gli script, zero errori.
- `& ./scripts/build-ios.ps1 -Execute` e `& ./scripts/test-ios.ps1 -Execute`, ciascuno in try/catch: eccezione BLOCKED attesa e verificata. Non accesso remoto.
- Sessione combinata audit/anteprime/parser/guardie/`git diff --check`: exit 0. Gli script PowerShell invocati nello stesso processo non hanno un exit code nativo individuale; nessuna eccezione inattesa.

## Prove non disponibili

| Prova | Esito |
|---|---|
| Build iOS | NON ESEGUITA: nessun SDK/Xcode/Mac autorizzato |
| Install/launch simulator | NON ESEGUITI: nessun simulatore disponibile |
| Log app e screenshot | NON ACQUISITI |
| XCTest/UI test | NON ESEGUITI |
| Firma/device/debug remoto | NON VERIFICATI |
| Hello World compilabile | Non creato: tooling non disponibile; istruzioni originali in DEVELOPMENT.md |

Le versioni nelle fonti online non sono versioni testate. Prezzi USD indicativi alla data di ricerca, non preventivi; prezzo regionale AWS e quota GitHub dell'owner non disponibili. Nessun benchmark inventato. I comandi remoti sono una procedura da validare, con placeholder espliciti, non una pipeline pronta certificata.

Handoff: owner sceglie provider e autorizza budget/accesso; seguire DEVELOPMENT.md, registrare ogni exit code e raccogliere build.log, console Hello World, screenshot e xcresult. Poi validazione owner prima di qualsiasi prodotto. Un eventuale workflow GitHub richiede autorizzazione di scope per .github/, attualmente non consentito.

## P0-002 — 2026-12-18, handoff CI

Stato INCOMPLETO: nessun run eseguito, URL non disponibile. Branch agent/p0-002,
base b66aac4. Letti AGENTS.md, ruolo e task. Ancestry P0-001 verificata con
`git merge-base --is-ancestor agent/p0-001 HEAD`, exit 0.
Questa sezione aggiorna P0-002; le sezioni precedenti sono storico P0-001.

Preparati workflow manuale, Hello World SwiftUI originale, UI test XCTest e
progetto generato con XcodeGen 2.44.1. Versioni proposte, NON testate:
macos-15, Xcode 16.4, runtime iOS 18.5; actions fissate a SHA.
DEVELOPER_DIR seleziona Xcode, xcode-select -p verifica senza sudo.
Fonti consultate il 2026-12-18:
- https://raw.githubusercontent.com/actions/runner-images/main/images/macos/macos-15-Readme.md
- https://github.com/yonaskolb/XcodeGen/releases/tag/2.44.1

Test locali reali, PowerShell 5.1.26100.10248:
- `& 'C:/Program Files/Git/usr/bin/bash.exe' -n examples/hello-ios/prove.sh`: exit 0 (Git Bash, non WSL; sola sintassi).
- `git diff --check`: exit 0.
- Ricerca iniziale examples/project.yml: exit 1 perché ancora assente.
- Primo tentativo patch del presente documento: contesto non trovato; nessuna modifica applicata.

Build/launch/log app/screenshot/UI test: NON ESEGUITI. Nessun risultato inventato.
Nessun commit, push, dispatch, installazione, delega o spesa. Solo percorsi ammessi.
Limiti: progetto e Swift non compilati; runner label mutabile; archivio XcodeGen
fissato a release con hash registrato nel run, non verificato preventivamente.
Artefatti mancanti dopo errori precoci sono dichiarati mancanti, non successi.

Owner: seguire examples/hello-ios/README.md, verificare quota gratuita e blocco
spesa prima di push/dispatch manuali. Fermarsi se serve pagamento. Dopo il run
registrare qui URL, commit, versioni effettive ed exit-codes.txt; verificare build,
launch, marker P0_HELLO_WORLD, screenshot e xcresult. Nessun retry automatico.
Accettazione ancora bloccata dal run reale e dalla validazione owner.

## Run reale su GitHub Actions — 2026-12-18 (P0-002)

Run: https://github.com/AndreaLestingi/PokeCubeMobile/actions/runs/50387260508 — commit 87d1bfcbf258ecee5f72b4becfe72a426316155e — runner macos-15, image 20261215.0602.1. Esito job: success. File in `docs/p0-run-50387260508/` (artifact `p0-ios-50387260508-1`, esaminato dal lead; xcresult e binari XcodeGen non copiati nel repo).

Versioni effettive: macOS 15.8.3 (24H241), Xcode 16.4 (16F6), Apple Swift 6.1.2, XcodeGen 2.44.1 (sha256 a2e905fb…1b73), simulator iPhone 16 con runtime iOS 18.5 (22F77).

Exit code: tutti 0 (sw_vers, xcode-select, xcode-version, runtimes, swift-version, download, archive-hash, unpack, generator-version, generate, create, boot, bootstatus, build, install, launch, test, relaunch, screenshot, console, marker, shutdown; script_exit=0).

Verificato: build-for-testing `TEST BUILD SUCCEEDED`; install e launch del bundle org.pokecubemobile.p0hello (pid 6562); marker `P0_HELLO_WORLD` presente nel log unificato (3 lanci); test UI `testHelloWorldVisible` passed, 1 test 0 failure; `screenshot.png` 1179x2556 mostra "Hello World" su iPhone 16 simulato.

Limiti: solo simulatore su runner macOS ospitato (non emulazione su Windows); nessuna firma, device fisico, debug LLDB interattivo né prestazioni GPU; label runner non immutabile; hash XcodeGen registrato ma non verificato a priori; un solo run.
