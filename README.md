# PokeCube Mobile — AI team starter

Starter kit di orchestrazione, non gioco, launcher o emulatore già pronto.
Obiettivo: ricerca di fattibilità iOS da Windows e sviluppo di un client originale interoperabile entro API, licenze e permessi autorizzati.

## Prerequisiti
Windows 11 x64 (PowerShell), Git for Windows, Python 3.10+ (launcher py), Node.js recente, Claude Code e Codex CLI.
Installa Claude Code nativo seguendo https://code.claude.com/docs/en/setup (non WSL) e Codex con:
```powershell
npm.cmd install -g @openai/codex
codex.cmd login
claude
```
Autenticati in Claude Code e chiudi la prima sessione. Evita crediti extra a pagamento nelle impostazioni dei provider.

## Avvio
Dopo aver estratto l'archivio:
```powershell
cd pokecube-agent-team-windows
git init -b main
git add .
git commit -m "Initialize agent team"
py -3 -m unittest discover -s tests -v
py -3 scripts/team.py status
```
Configura nome/email Git se richiesto. Sono inclusi nove ruoli worker e il lead Sonnet.

Se lo script PowerShell non è consentito dalla tua policy, non modificarla globalmente: avvia direttamente `claude --model claude-sonnet-5-5` dalla cartella dopo `py -3 scripts/team.py status`.

## Modelli
Claude lead e upstream-monitor: claude-sonnet-5-5; altri worker Claude: claude-opus-5-5.
Codex: gpt-6-astra (nome documentato; Astra 6.1 non verificato). Se un ID non è disponibile nel tuo account, seleziona un modello esatto supportato e imposta:
```powershell
$env:ASTRA_MODEL = 'gpt-6-astra'
$env:OPUS_MODEL = 'claude-opus-5-5'
$env:SONNET_MODEL = 'claude-sonnet-5-5'
```
Non ci sono fallback automatici: un errore del provider rimane un errore.

## Budget: aggiorna prima di ogni task
Leggi usage sessione e settimana nelle dashboard: https://claude.ai/settings/usage e https://chatgpt.com/codex/settings/usage (oppure /status in Codex).
Inserisci i valori *consumati*, non quelli rimanenti. Giorno 1-7 a partire dal reset settimanale di ciascun provider.
```powershell
$c1 = Read-Host "Claude % sessione usata"
$c2 = Read-Host "Claude % settimana usata"
$c3 = Read-Host "Claude giorno dal reset (1-7)"
py -3 scripts/team.py usage claude $c1 $c2 $c3
$o1 = Read-Host "Codex % sessione usata"
$o2 = Read-Host "Codex % settimana usata"
$o3 = Read-Host "Codex giorno dal reset (1-7)"
py -3 scripts/team.py usage codex $o1 $o2 $o3
```
Il runner rifiuta snapshot più vecchi di 15 minuti, nuove attività da 60% sessione, oltre i tetti settimanali progressivi (15/30/45/60/75/85/95), e più di un worker alla volta. I valori sono una policy locale, non una quota del provider; non può misurare o interrompere in modo affidabile una sessione in corso. Il budget per modello e la riserva sono linee guida, non ripartizioni forzate. Nessun riavvio automatico.

## Plugin ufficiale (opzionale)
Dentro Claude Code:
```text
/plugin marketplace add openai/codex-plugin-cc
/plugin install codex@openai-codex
/reload-plugins
/codex:setup
```
Su Windows nativo Claude Code non offre il sandbox di WSL: controlla attentamente le autorizzazioni e non usare bypassPermissions. Il runner usa direttamente le due CLI, senza dipendere dal plugin. Non delegare lo stesso task sia tramite plugin sia tramite runner; i comandi plugin manuali non sono soggetti alle nostre guardie.

## Arruola il team
```powershell
.\scripts\start.ps1
```
Prompt iniziale per Sonnet:
"Leggi CLAUDE.md e .team/PLAN.md. Avvia esclusivamente platform-research con il runner per P0-001. Non aggirare il gate o il budget. Riportami risultati e passaggi che devo eseguire."

Oppure dal terminale senza orchestratore:
```powershell
py -3 scripts/team.py run platform-research P0-001 --dry-run
py -3 scripts/team.py run platform-research P0-001
```
Il runner crea un worktree Git e conserva l'output in .team/state/. Se Claude non ammette sessioni annidate nel tuo ambiente, lancia il runner da un secondo terminale. Le autorizzazioni richieste dalle CLI non vengono disabilitate; alcuni task potrebbero fermarsi in attesa di intervento o con tool negati.

## Integra i risultati
Dopo avere ispezionato diff, log, licenze e test, solo tu puoi effettuare il merge:
```powershell
git -C .team/worktrees/P0-001 status
git -C .team/worktrees/P0-001 diff
# Dopo verifica, aggiungi anche file nuovi pertinenti e committa:
git -C .team/worktrees/P0-001 add docs scripts
git -C .team/worktrees/P0-001 commit -m "Platform research evidence"
git merge --no-ff agent/p0-001
```
Aggiungi eventuali esempi pertinenti separatamente e non salvare segreti. Se la ricerca non riesce, crea un nuovo task ID, ad es. P0-002, assegnato a platform-research e ripeti. Non sovrascrivere worktree esistenti.
La prova reale build/launch/log/test va in docs/P0-EVIDENCE.md. Solo dopo verifica effettiva:
```powershell
py -3 scripts/team.py approve-p0 --owner-confirm
```
Questa approvazione locale non verifica magicamente la correttezza dell'evidenza: è una responsabilità dell'owner. Non è un confine di sicurezza contro processi con accesso ai file.

## Dopo P0
Copia .team/tasks/EXAMPLE.md in un nuovo ID, definisci ruolo e scope, poi committa.
Aggiorna usage e lancia, per esempio:
```powershell
py -3 scripts/team.py run ios-engineer P1-001
```
Per la revisione crea un task con Role: code-reviewer, indicando la base Git e i file pertinenti. La CLI Codex opera in sandbox read-only per quel ruolo.
Le definizioni .claude/agents/ possono essere ispezionate in /agents; per l'esecuzione ordinaria usa il runner.

## Aggiornamenti periodici
Sono compresi anche upstream-monitor (Sonnet) e migration-engineer (Astra), entrambi dopo il gate P0. Mantieni la versione funzionante fino a completamento di test e review. Nessun aggiornamento automatico.

## Riferimenti
- https://github.com/openai/codex-plugin-cc
- https://chatgpt.com/codex/pricing/
- https://code.claude.com/docs/en/sub-agents
- https://code.claude.com/docs/en/settings
- https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices
- https://www.swift.org/install/windows/

## Limiti
Nessun agente, account, server o Mac è stato connesso durante la preparazione del kit. Il simulatore iOS ufficiale funziona su macOS; ricerca Windows e fallback remoto sono attività da validare. Il progetto non contiene codice di Minecraft, Pixelmon o asset proprietari. Il kit non garantisce esecuzione senza JIT o approvazione App Store. 
