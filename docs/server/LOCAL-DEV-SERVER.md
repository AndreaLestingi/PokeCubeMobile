# Server di sviluppo locale (non nel repo)

Cartella: `C:\Users\andrea\PokeCubeServer` (fuori dal repo: contiene mondo, whitelist e dati di gioco).
- NeoForge **21.1.248**, Minecraft **1.21.1**, **Java 21** (Temurin 21.0.13.9) fissato nello script di avvio.
- Installer scaricato da maven.neoforged.net, sha256 `68eeab77059ba53df1812f1afa5bf530ab2566a3cdcd5f924aa6e71be42e410c` (coincide con il file `.sha256` pubblicato).
- `server.properties`: solo `127.0.0.1:25565`, `online-mode=true`, whitelist attiva, max 4 giocatori, rcon/query disattivi.
- Avvio: `powershell -File C:\Users\andrea\PokeCubeServer\start-server.ps1` (solo dopo `eula=true` in `server\eula.txt`, accettato dall'owner).
- Nessuna mod caricata. Pixelmon non installato: versione da fissare (9.4.3 release vs 9.4.4 stable sul mirror, vedi R-001).
- Non esporre la porta su Internet senza decisione dell'owner.

## Pixelmon (aggiornamento 2026-12-18)
- `mods/Pixelmon.jar` messo dall'owner (non nel repo). Dichiara version 9.4.3, modId `pixelmon` e `tcg`, Minecraft [1.21.1,1.21.2), NeoForge >=21.1.0.
- SHA-256: `244a3797b6a5caca44a410fbced70c81000830b5c83b2b2aefbf0aeedb9171be` (502.294.239 byte). Licenza dichiarata nel JAR: All rights reserved (Ikara Software); uso secondo il contratto dell'owner.
- Avvio verificato con NeoForge 21.1.248 + Java 21, `-Xmx6G`: mod rilevato e caricato, "Done" senza errori (solo warning del mod/mixin).
