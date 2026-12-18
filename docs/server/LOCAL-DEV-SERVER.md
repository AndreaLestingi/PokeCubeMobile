# Server di sviluppo locale (non nel repo)

Cartella: `C:\Users\andrea\PokeCubeServer` (fuori dal repo: contiene mondo, whitelist e dati di gioco).
- NeoForge **21.1.248**, Minecraft **1.21.1**, **Java 21** (Temurin 21.0.13.9) fissato nello script di avvio.
- Installer scaricato da maven.neoforged.net, sha256 `68eeab77059ba53df1812f1afa5bf530ab2566a3cdcd5f924aa6e71be42e410c` (coincide con il file `.sha256` pubblicato).
- `server.properties`: solo `127.0.0.1:25565`, `online-mode=true`, whitelist attiva, max 4 giocatori, rcon/query disattivi.
- Avvio: `powershell -File C:\Users\andrea\PokeCubeServer\start-server.ps1` (solo dopo `eula=true` in `server\eula.txt`, accettato dall'owner).
- Nessuna mod caricata. Pixelmon non installato: versione da fissare (9.4.3 release vs 9.4.4 stable sul mirror, vedi R-001).
- Non esporre la porta su Internet senza decisione dell'owner.
