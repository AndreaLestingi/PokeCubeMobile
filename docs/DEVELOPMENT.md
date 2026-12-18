# Sviluppo P0 da Windows

Gli script sono audit e piani offline, non un'automazione remota validata. Nessun Hello World compilabile consegnato: Swift/Xcode assenti e fase di sola ricerca. Nessun installer o SDK vendorizzato.

1. Owner sceglie e autorizza provider, account, budget, eventuale trasferimento sorgenti e accesso remoto. GitHub Actions richiede un workflow futuro fuori dallo scope attuale; nessun workflow è stato creato. Per la prima prova interattiva alternativa usare un Mac ospitato con Xcode già installato e accesso RDP autorizzato.
2. Provider deve confermare versione esatta Xcode, macOS, runtime iOS, architettura, simulator GUI e spazio disco. Proposta iniziale Xcode 26.0 + iOS 26.0, macOS >=15.6; verificare disponibilità, poi fissare immagine/versioni effettive. Non usare un alias latest come prova riproducibile.
3. Solo dopo approvazione, sul desktop remoto creare in Xcode un progetto iOS App originale HelloP0, SwiftUI, bundle ID org.example.HelloP0, con target test. Nel ContentView usare Text("Hello World") e .onAppear { print("P0_HELLO_WORLD") }. Aggiungere un UI test che lancia XCUIApplication e verifica staticTexts["Hello World"].exists. Condividere lo scheme HelloP0. Nessun asset esterno.
4. Sul Mac eseguire i comandi sotto nel Terminal del progetto. Sono comandi macOS remoti, non dipendenza WSL; avviare un nuovo percorso evidence per ogni prova. Registrare stdout/stderr e `$?` immediatamente dopo ogni comando. Con SSH approvato usare autenticazione a chiave e host fingerprint verificato fuori banda; mai StrictHostKeyChecking=no. Tailscale è opzionale e richiede installazione/account/rete autorizzati, non risolve USB o firma.

```sh
mkdir -p evidence
sw_vers
uname -m
xcodebuild -version
xcrun swift --version
xcrun --sdk iphonesimulator --show-sdk-version
xcrun simctl list runtimes
xcrun simctl list devices available
xcodebuild -project HelloP0.xcodeproj -scheme HelloP0 -sdk iphonesimulator -configuration Debug -derivedDataPath evidence/build CODE_SIGNING_ALLOWED=NO build > evidence/build.log 2>&1
echo $?
```

Sostituire UUID con un dispositivo disponibile del runtime scelto; se già Booted omettere boot. Non usare indiscriminatamente il selettore booted quando più simulatori sono attivi.

```sh
xcrun simctl boot UUID
xcrun simctl bootstatus UUID -b
xcrun simctl install UUID evidence/build/Build/Products/Debug-iphonesimulator/HelloP0.app
xcrun simctl launch --console UUID org.example.HelloP0
```

Conservare il log della console contenente P0_HELLO_WORLD; launch --console rimane collegato: usare un secondo terminale per screenshot e terminate. Registrare anche l'eventuale interruzione, senza classificarla come test passato.

```sh
xcrun simctl io UUID screenshot evidence/hello.png
xcrun simctl terminate UUID org.example.HelloP0
xcodebuild -project HelloP0.xcodeproj -scheme HelloP0 -destination 'platform=iOS Simulator,id=UUID' -derivedDataPath evidence/build -resultBundlePath evidence/TestResults.xcresult CODE_SIGNING_ALLOWED=NO test > evidence/test.log 2>&1
echo $?
```

Recuperare evidence dal desktop remoto o, se SSH/SCP è autorizzato e disponibile, da PowerShell: `scp -r user@approved-host:/absolute/project/evidence ./docs/p0-run-YYYYMMDD`. Sostituire tutti i placeholder, verificare host key, non copiare keychain/provisioning/segreti. Nel runner CI archiviare gli stessi file come artifact anche su errore, fissare action a commit SHA e retention breve; implementazione workflow richiede incarico separato sul percorso .github/.

Da Windows, audit senza rete:

```powershell
& ./scripts/setup-windows.ps1
& ./scripts/build-ios.ps1
& ./scripts/test-ios.ps1
```

Per chiudere P0 consegnare sorgenti originali, progetto/scheme, versioni complete, comandi risolti, exit code, build.log, console app, screenshot e xcresult con test UI riuscito. L'owner valida il risultato. Simulator non prova prestazioni GPU, firma o funzionamento su iPhone reale; questi restano verifiche successive.
