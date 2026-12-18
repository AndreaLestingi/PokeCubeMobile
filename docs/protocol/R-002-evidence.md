# R-002 — evidenze e limiti

Data 2026-12-18; worktree C:\Users\andrea\Desktop\PokeCubeMobile\.team\worktrees\R-002-protocol-and-login. Branch osservato: agent/r-002-protocol-and-login. Ricerca soltanto; fonti e conclusioni nel [report](R-002-protocol-and-login.md).

## Comandi locali eseguiti

PowerShell nativo. Blocchi riportati esattamente; exit code del processo 0 per tutti i primi quattro blocchi. Il codice del blocco non certifica individualmente ciascun comando: output e fallimenti sono descritti sotto.

```powershell
Get-Content AGENTS.md; Get-Content docs/protocol/R-001-feasibility.md; git status --short; rg --files -g '*runtime*' -g '*R-002*' -g AGENTS.md
```

Lette istruzioni e antecedente, stato iniziale pulito. La visualizzazione Get-Content ha mostrato mojibake su alcuni accenti UTF-8; contenuti inglesi del contratto leggibili. Nessuna riscrittura dei file originari.

```powershell
Get-Content .team/roles/runtime-engineer.md; rg --files .team/tasks; git branch --show-current
```

Ruolo verificato, task enumerati, branch sopra rilevato.

```powershell
Get-Content .team/tasks/R-002-protocol-and-login.md
```

Task locale coerente con incarico utente: solo nuovi documenti sotto docs/protocol/.

```powershell
git diff --check; git status --short; $PSVersionTable.PSVersion.ToString(); git --version; Get-Item docs/protocol/R-002-protocol-and-login.md | Select-Object Name,Length
```

Output: nessun errore diff; solo report nuovo non tracciato, 17657 byte al momento del controllo; PowerShell 5.1.26100.10248, Git 2.56.0.windows.2. Attenzione: git diff --check non controlla il contenuto dei file non tracciati. Per questo segue controllo diretto su entrambi i documenti nuovi.

## Ricerca web

Strumento web.run, operazioni search_query/open/find/click su pagine pubbliche, senza autenticazione. Non sono comandi shell, quindi exit code non applicabile. URL utilizzati e date sono nella tabella fonti del report. Query rilevanti riproducibili:

- Minecraft Java third party launcher application review authentication API access request form
- site.github.com NeoForged NeoForge 1.21.1 NetworkRegistry RegistryManager
- minecraft protocol wiki license 1.21.1 767
- native Minecraft client mcc botcraft azalea 1.21.1 license
- Minecraft Java API access application approval form Mojang
- site.minecraft.wiki protocol encryption sessionserver join
- site.minecraft.wiki "CC BY-SA" "wiki.vg"

Esiti: protocollo 767 corroborato da wiki e PrismarineJS; documentazione NeoForge esplicitamente versionata 1.21–1.21.1; NetworkRegistry pubblico raggiungibile; licenza MIT documentazione, MIT Azalea, GPL-3.0 Botcraft e riserva provenienza minecraft-data leggibili. Nessun commit storico o oldid fissato: nessuna pretesa di specifica eseguibile completa.

Fallimenti/limiti web: aperture dirette Minecraft Wiki Microsoft_authentication, Encryption e Copyrights hanno restituito Internal Error in alcuni tentativi; contenuti auth/encryption poi disponibili tramite indice di ricerca. NeoForge LICENSE.txt, LICENSE, README-LICENSE.md e relativo URL raw non leggibili dallo strumento: licenza precisa lasciata non certificata. Articolo ufficiale API inglese restituisce solo struttura/footer, mentre ricerca della versione ufficiale es-mx restituisce il testo con avviso di traduzione AI. Link modulo candidato proviene da testimonianza Q&A, non da un collegamento ufficiale seguito con successo; owner deve riconfermarlo. Non è stato aperto né inviato. Nessuna quota API numerica ufficiale verificata. Risultati estranei e articoli di stampa non usati come prova.

## Verifiche finali e handoff

Controllo diretto previsto/eseguito a chiusura (output nella sessione): verifica UTF-8, assenza spazi finali, presenza dei due file e stato Git. Non è un test funzionale del protocollo. Le creazioni avvengono mediante apply_patch, senza script o codice di prodotto aggiunto.

```powershell
$paths = @('docs/protocol/R-002-protocol-and-login.md','docs/protocol/R-002-evidence.md'); foreach ($p in $paths) { $s = Get-Content -Raw -Encoding UTF8 $p; if ($s.Contains([char]0xFFFD) -or $s -match '(?m)[ \t]+$') { throw "Text check failed: $p" }; Write-Output "PASS $p" }; git status --short; git diff --check
```

Non eseguiti: build, test unitari, login, join, download/decompilazione JAR, collegamenti a server di gioco, workflow CI, benchmark ARM64 o iOS. Nessun pacchetto installato, delega, commit, push, modifica configurazione/stato orchestrazione o acquisto crediti. Nessuna richiesta di azione ristretta necessaria per completare questa ricerca.

Consegna owner: riesaminare matrice e M0, confermare percorso ufficiale di approvazione per client iOS, risolvere licenze/pin e autorizzare il task sperimentale successivo. La compatibilità completa resta non dimostrata; i test documentali non attestano fattibilità del prodotto.
