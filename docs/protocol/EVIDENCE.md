# Evidenze R-001

Sessione 2026-12-18, PowerShell nel worktree assegnato. Nessun runtime o server eseguito; versioni nel rapporto sono proposte documentali, non versioni testate.

Comandi eseguiti (testo esatto) e codici di uscita:

```powershell
Get-Content AGENTS.md; Get-ChildItem docs; git status --short; rg --files -g '*R-001*' -g '*runtime*' -g 'AGENTS.md'
```

Exit 0. Stato iniziale pulito. La visualizzazione iniziale mostra caratteri accentati mal decodificati; istruzioni leggibili.

```powershell
Get-ChildItem -Force; rg --files .team .agents 2>$null
```

Exit 1: inventario `.team` ottenuto, `.agents` non presente nell'inventario; stderr soppresso dal comando. Nessuna modifica.

```powershell
Get-Content .team/roles/runtime-engineer.md; Get-Content .team/tasks/R-001-protocol-research.md
```

Exit 0: ruolo e scope confermati.

```powershell
New-Item -ItemType Directory -Force docs/protocol | Out-Null
```

Exit 0. Documenti creati con apply_patch soltanto nella directory consentita.

```powershell
git diff --check; git status --short; Get-ChildItem docs/protocol
```

Exit 0; nessun errore whitespace riportato e sola directory `docs/protocol/` non tracciata. Limite: `git diff --check` non controlla il contenuto dei file non tracciati. Non sono stati aggiunti all'indice.

Fonti web consultate tramite ricerca e apertura pagine; URL e attribuzioni nel rapporto. Non usate come evidenza le fonti comunitarie apparse nei risultati. Le aperture delle pagine Pixelmon `/wiki/Development` e `/wiki/Developers` hanno restituito Internal Error: ciò non dimostra l'inesistenza delle pagine. Accessibile l'indice Javadoc `/docs/1211/`, con versione diversa dal candidato di pinning. Riscontrata discordanza stable/beta fra mirror e canale di distribuzione. Non conservati dump o copie estese delle pagine.

Verifica documentale: matrice opzioni, rischi, autenticazione, separazione client/server, pinning e domande presenti. Nessun test automatico di interoperabilità, benchmark ARM64, prova iOS, login o verifica legale definitiva. Nessuna installazione, commit, push, delega o modifica a configurazioni agenti.
