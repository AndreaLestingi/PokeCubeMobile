# R-003 — Evidenze, limiti e handoff

Data 2026-12-18. Ricerca pubblica e letture locali; nessuna implementazione. Rapporto: [R-003-feasibility.md](R-003-feasibility.md).

## Letture e comandi eseguiti

PowerShell del workspace Windows, nessuna installazione o modifica di configurazione. Comandi esatti, ogni invocazione terminata con exit code 0:

1. `Get-Content AGENTS.md; rg --files -g '*R-001*' -g '*DECISIONS*' -g '*graphics*' -g '*R-003*'; git status --short; Get-ChildItem docs`
2. `Get-Content docs/protocol/R-001-feasibility.md; Get-Content docs/P0-EVIDENCE.md; rg --files --hidden -g '*DECISIONS*' -g 'AGENTS.md' -g '*graphics*' -g '*R-003*'`
3. `Get-Content .team/DECISIONS.md,.team/roles/graphics-engineer.md,.team/tasks/R-003-assets-and-rendering.md`
4. `git diff --check; git status --short; Get-ChildItem docs/assets -File | Select-Object Name,Length; git branch --show-current`

Le invocazioni combinate hanno exit di processo, non exit individuali certificati per ogni cmdlet. Nessun errore visibile. Stato iniziale pulito. Alcuni testi UTF-8 preesistenti sono apparsi con mojibake in console; nessuna correzione fuori scope. Scrittura di soli Markdown nuovi tramite apply_patch.

## Fonti e affidabilità

URL e associazione alle affermazioni nel rapporto; consultazione via ricerca web il 18 dicembre 2026. Non sono state scaricate distribuzioni, asset o converter. Le pagine online sono mutabili, non snapshot versionati.

| Fonte | Uso e limite |
|---|---|
| Apple App Review Guidelines | Regole correnti 2.5.2, 2.1, 5.2; nessun parere preventivo App Review ottenuto |
| Apple MetalKit, Model I/O, MTKTextureLoader | API documentate; nessuna compilazione o verifica dell'SDK in questo task |
| Apple simulator e analisi GPU | Distinzione prove host/device e strumenti; nessuna traccia acquisita |
| NeoForge docs percorso 1.21.1, models/sounds | Documentazione specifica di versione, non specifica completa Pixelmon |
| Minecraft Wiki pack format e atlas | Fonte comunitaria; pagine correnti possono mescolare versioni, quindi pin 1.21.1 da verificare su future fixture autorizzate |
| Pixelmon Custom texture | Solo estratto indicizzato con riferimenti BMD; apertura diretta fallita con “not accessible via this tool” |
| Pixelmon Support Team, thread 2023 | Evidenza storica BMD/SMD, non specifica binaria corrente |
| Pixelmon release 7.0.6 | Evidenza storica sounds.json; insufficiente a certificare codec e catalogo attuale |
| Articolo Inside a Minecraft Launcher | Meccanismo tecnico comunitario del CDN, non permesso legale |
| Mojang EULA e Usage Guidelines | Consultate; nessuna nuova autorizzazione dedotta |
| Khronos blog e README MoltenVK | Stato corrente di deprecazione; nessun bridge installato o pin selezionato |

Anche l'apertura diretta di `https://minecraft.wiki/w/Assets` è fallita: non usata come prova. La ricerca Pixelmon Ogg non ha fornito specifica corrente sufficiente. Nessun esame del contratto privato: si rispetta la sintesi owner in DECISIONS, inclusa la formalizzazione del 16 dicembre. Nessun contatto esterno o delega.

## Test e versioni

Controlli documentali: presenza di matrice opzioni, rischi, azioni owner, domande aperte, riferimenti e separazione fra misure e proposte; verifica finale di scope e whitespace registrata sotto. `git diff --check` da solo non ispeziona file untracked: il controllo finale usa anche diff no-index dei documenti nuovi.

Versione studiata: Minecraft 1.21.1, pack 34; Pixelmon e NeoForge esatti ancora da fissare. Versioni iOS/Xcode riportate nella P0 sono evidenza storica letta (Xcode 16.4, iOS simulator 18.5), non test ripetuti. Nessuna versione renderer, decoder o convertitore è stata testata.

NON ESEGUITI: unit test, build, CI, simulatore, firma, installazione device, benchmark GPU/CPU, ascolto audio, conversione o controllo visivo di asset. Nessun hardware iPhone disponibile in questa sessione. I numeri del rapporto sono aritmetica o parametri proposti per prove future. Non certificano fps, numero massimo di entità o limite di memoria.

Controllo finale eseguito: `git diff --no-index --check -- /dev/null docs/assets/R-003-feasibility.md; git diff --no-index --check -- /dev/null docs/assets/R-003-evidence.md; git status --short --untracked-files=all`, processo exit 0. Nessun errore whitespace; solo avviso Git LF→CRLF. Stato: esattamente i due nuovi Markdown in docs/assets. Branch osservato: `agent/r-003-assets-and-rendering`.

Handoff owner: revisionare la proposta e ottenere i chiarimenti contrattuali/formato indicati nel rapporto; concordare contratto runtime/iOS e device minimo prima di assegnare un esperimento distinto con contenuti originali. Nessun commit, push, modifica orchestration/configurazione, costo, pacchetto di sistema o azione ristretta effettuati.
