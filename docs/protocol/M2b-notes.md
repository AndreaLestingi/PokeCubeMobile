# M2B-002 — join online-mode e decodifica di un chunk (proposta da validare)

Data: 2026-12-18. Branch `agent/m2b-002-join-and-chunk`, ruolo ios-engineer.
Nessun commit, push, dispatch, delega, installazione o costo avviato dall'agente.
Codice Swift originale; nessuna tabella/codice copiato, nessuna logica Pixelmon/NeoForge-mod.

## Stato in breve

- Implementati: `PacketConnection` (deframing da stream, compressione, CFB8),
  `ServerHash` + `ServerKey` (SHA-1 con segno, RSA PKCS#1 v1.5 via Security.framework),
  `JoinClient` (login → configuration → play), `ChunkColumn` (sezioni, paletted
  container single/indirect/direct, heightmap NBT, block entity, luce),
  `AuthClient.minecraftSession`/`joinServer`, eseguibile `pokecube-join`,
  guardia `client/join-log.py`, workflow `.github/workflows/m2b-join.yml`.
- **Nessuna compilazione né test eseguiti** (Swift non disponibile su Windows):
  accettazione NON raggiunta finché un run CI reale non è verde.
- **Verifica incrociata degli ID su due fonti NON eseguita**: in questa sessione
  WebFetch, WebSearch e l'esecuzione di Python locale sono stati negati dal sistema
  permessi. Gli ID e i layout sotto provengono dalla conoscenza del protocollo 767
  dell'agente e vanno trattati come **non verificati** (vedi "Fonti").

## Flusso (testo)

```
pokecube-join
 ├─ env: POKECUBE_ENTRA_CLIENT_ID, refresh token (--refresh-token-env), SERVER_HOST/PORT
 ├─ refresh OAuth → XBL → XSTS → Minecraft → profile   (M2-002, solo memoria)
 ├─ TCP connect (timeout 10 s, poll lettura 1 s)
 │
 ├─ HANDSHAKE  C→S Handshake(767, host, port, next=2)
 ├─ LOGIN      C→S Login Start(name, uuid)
 │             S→C [Login Plugin Request → C→S Plugin Response(successful=false)]
 │             S→C [Cookie Request → C→S Cookie Response(nessun payload)]
 │             S→C Encryption Request(serverId, chiave SPKI DER, verify token, shouldAuthenticate)
 │                 client: secret = 16 byte SecRandomCopyBytes
 │                         RSA(secret), RSA(token) con SecKey (chiave validata PRIMA del join)
 │                         se shouldAuthenticate: POST sessionserver /session/minecraft/join
 │                           {accessToken, selectedProfile(32 hex), serverId(hash con segno)} → 2xx
 │             C→S Encryption Response → da qui AES-128/CFB8 key=IV=secret, entrambe le direzioni
 │             S→C Set Compression(threshold; <0 = disattivata)
 │             S→C Login Success(uuid deve == profilo; altrimenti profileMismatch)
 │             C→S Login Acknowledged
 ├─ CONFIG     C→S Client Information(en_us, view 2, chat hidden, …), Plugin minecraft:brand
 │             S→C Known Packs → C→S Known Packs(0 pack) ⇒ il server invia i registri con NBT
 │             S→C Registry Data* (conta voci; dimension_type conservato per l'altezza)
 │             S→C Update Tags, Feature Flags, Plugin Message (ignorati con limiti)
 │             S→C Keep Alive → C→S stesso id; Ping → Pong
 │             S→C Add Resource Pack → C→S Response(declined)
 │             S→C Transfer → errore tipizzato unsupported(transfer)
 │             S→C ID sconosciuto → errore tipizzato unexpectedPacket (nessuna ipotesi)
 │             S→C Finish Configuration → C→S Acknowledge Finish Configuration
 ├─ PLAY       S→C Login(play) → sezioni = height/16 del dimension_type indicizzato
 │             S→C Synchronize Player Position → C→S Confirm Teleport + Set Position&Rotation
 │             S→C Keep Alive/Ping → risposta immediata con lo stesso valore
 │             S→C Chunk Batch Start … Chunk Data* … Chunk Batch Finished → C→S Batch Received(8.0)
 │             S→C Chunk Data and Update Light (primo) → decodifica completa ⇒ riepilogo
 │             S→C Update Light (primo) → decodifica di controllo
 │             S→C Start Configuration (corpo vuoto) → C→S Acknowledge Configuration → CONFIG
 │             altri ID → ignorati e contati
 └─ linger 20 s (keep-alive ancora risposti) → shutdown+close TCP → "join: disconnected cleanly"
```

Il protocollo Java non ha un pacchetto "quit" lato client: la disconnessione
educata è la chiusura del socket dopo aver smesso di inviare.

## Tabella ID usati (protocollo 767) — NON verificati su fonti in questa sessione

Tutti in `client/Sources/PokeCubeProtocol/JoinPackets.swift` (`IDs767`).

| Fase/direzione | ID |
|---|---|
| Login S→C | 0x00 Disconnect (JSON), 0x01 Encryption Request, 0x02 Login Success, 0x03 Set Compression, 0x04 Login Plugin Request, 0x05 Cookie Request |
| Login C→S | 0x00 Login Start, 0x01 Encryption Response, 0x02 Login Plugin Response, 0x03 Login Acknowledged, 0x04 Cookie Response |
| Config S→C | 0x00 Cookie Request, 0x01 Plugin Message, 0x02 Disconnect (NBT), 0x03 Finish, 0x04 Keep Alive, 0x05 Ping, 0x06 Reset Chat, 0x07 Registry Data, 0x08 Remove Resource Pack, 0x09 Add Resource Pack, 0x0A Store Cookie, 0x0B Transfer, 0x0C Feature Flags, 0x0D Update Tags, 0x0E Known Packs, 0x0F Custom Report Details, 0x10 Server Links |
| Config C→S | 0x00 Client Information, 0x01 Cookie Response, 0x02 Plugin Message, 0x03 Ack Finish, 0x04 Keep Alive, 0x05 Pong, 0x06 Resource Pack Response, 0x07 Known Packs |
| Play S→C | 0x0C Chunk Batch Finished, 0x0D Chunk Batch Start, 0x16 Cookie Request, 0x1D Disconnect (NBT), 0x26 Keep Alive, 0x27 Chunk Data and Update Light, 0x2A Update Light, 0x2B Login, 0x35 Ping, 0x40 Synchronize Player Position, 0x69 Start Configuration, 0x73 Transfer |
| Play C→S | 0x00 Confirm Teleportation, 0x08 Chunk Batch Received, 0x0C Acknowledge Configuration, 0x11 Cookie Response, 0x18 Keep Alive, 0x1B Set Player Position and Rotation, 0x27 Pong |

Gli ID login 0x00–0x03 coincidono con quelli già verificati su due fonti in M1
(`M1-notes.md`). Rischio maggiore: ID play alti (0x69 Start Configuration, 0x73
Transfer); mitigazione: vengono onorati solo se il corpo ha la forma attesa
(vuoto / stringa+VarInt), altrimenti il pacchetto è ignorato. Un ID play errato per
Keep Alive/Chunk Data produce un errore tipizzato `malformed packet`, visibile nel run.

Layout dati assunti (767, pre-1.21.2/1.21.5): Login(play) senza sea level;
Synchronize Position = x,y,z double, yaw,pitch float, flags byte (0x01 X, 0x02 Y,
0x04 Z, 0x08 yaw, 0x10 pitch relativi), teleport id VarInt; Set Position&Rotation
con booleano onGround; heightmap come NBT compound di long array; paletted
container = byte bpe, palette, VarInt lunghezza, long; blocchi: 0 single, 1–4
indiretto a 4 bit, 5–8 indiretto, ≥9 diretto; biomi: 0 single, 1–3 indiretto,
≥4 diretto; 4096/64 voci; nessuna voce a cavallo di due long, bit meno
significativi prima; luce: 4 BitSet (VarInt + long) e array da 2048 byte, numero
array = bit impostati nella maschera.

## Fonti

| Fonte | Data | Licenza | Uso |
|---|---|---|---|
| https://raw.githubusercontent.com/PrismarineJS/minecraft-data/master/data/pc/1.21.1/protocol.json | tentativo 2026-12-18 | MIT dichiarata (da M1) | **non letta**: WebFetch negato |
| https://web.archive.org/web/20240915000000/https://wiki.vg/Protocol | tentativo 2026-12-18 | CC BY-SA (da verificare) | **non letta**: WebFetch negato |
| https://web.archive.org/web/20240915000000/https://wiki.vg/Chunk_Format | tentativo 2026-12-18 | idem | **non letta** |
| https://web.archive.org/web/20240915000000/https://wiki.vg/Protocol_Encryption | tentativo 2026-12-18 | idem | **non letta**; vettori Notch/jeb_/simon da conoscenza nota, da confermare |
| `docs/protocol/M1-notes.md` (fonti M1 già citate) | 2026-12-18 | — | ID login 0x00–0x03, framing, NBT, CFB8 NIST |
| Documentazione Apple Security (SecKeyCreateWithData, SecKeyCreateEncryptedData, SecRandomCopyBytes) e CryptoKit Insecure.SHA1 | conoscenza | termini Apple | API di sistema, nessun SDK ridistribuito |

Disaccordi tra fonti: non valutabili (nessuna fonte letta in questa sessione).
**Azione richiesta**: il lead/owner concede WebFetch (o incolla le pagine) e un worker
confronta `IDs767` e i layout sopra con almeno due fonti, annotando qui i risultati.
In alternativa il run live contro il server reale è la prova empirica finale.

## Tabella errori (output `join failed: …`)

| Messaggio | Causa | Azione owner |
|---|---|---|
| `missing configuration` | secret/env mancanti o porta non valida | controllare i 4 secret |
| `refresh token rejected` / `XSTS n` / `HTTP n` | catena auth M2-002 | rinnovare refresh token (M2-002) |
| `invalid profile` | nome profilo non valido per il protocollo | — |
| `transport resolve` / `transport connect` / `transport timeout` | DNS o porta non raggiungibile | port forward, firewall, server avviato |
| `transport closed` | il server ha chiuso il TCP senza motivo | log del server |
| `encryption invalidPublicKey` / `unsupportedKeySize` / `encryptionFailed` | chiave server inattesa | log, versione server |
| `session join insufficientPrivileges` | multiplayer disabilitato sull'account Xbox | impostazioni privacy account |
| `session join banned` / `forbidden` / `HTTP n` | ban, token Minecraft rifiutato, rete | — |
| `server disconnect (login): multiplayer.disconnect.not_whitelisted` | account non in whitelist | `whitelist add <nome>` |
| `server disconnect (login): multiplayer.disconnect.unverified_username` | session join non visto dal server | ripetere; orologio/rete |
| `server disconnect (config/play): …` | testo sanificato del server | leggere il motivo |
| `unsupported login unencrypted-login` | server in offline-mode | `online-mode=true` |
| `unsupported config/play transfer` | richiesto trasferimento ad altro server | non supportato |
| `unexpected packet <fase> 0x..` | ID non previsto in login/config, o chunk prima di Login(play) | possibile ID errato: segnalare |
| `malformed packet <fase> 0x.. <causa>` | corpo non conforme o limiti superati (`framing` = errore di frame) | possibile layout errato: segnalare |
| `profile mismatch` | UUID Login Success ≠ profilo | — |
| `timeout <fase>` | >30 s senza pacchetti dal server | rete/server |
| `no chunk before deadline` | nessun chunk entro 120 s | log server |

## Sicurezza e privacy

- Host/porta solo da `POKECUBE_SERVER_HOST`/`POKECUBE_SERVER_PORT`; mai stampati, mai
  in errori (TransportError non contiene host, IP o errno). `::add-mask::` nel
  workflow prima dell'uso e nell'harness per client id, refresh/access token, host,
  porta, profile id (32 hex e forma con trattini) e nome profilo.
- Il nome profilo non viene mai stampato; l'UUID solo come 8 caratteri.
- `join-log.py`: allowlist per riga + denylist (IPv4, IPv6, UUID con trattini,
  32 hex, JWT, sequenze token ≥40 caratteri, URL, host letterale e `:porta`).
  Qualsiasi violazione o riga inattesa ⇒ exit 1 (job fallito). Le righe
  `::add-mask::` vanno solo in console, mai nel file. Uno step successivo riscansiona
  `join-sanitized.log`; l'artifact (1 giorno) viene caricato solo se la scansione passa.
- I motivi di disconnessione sono ridotti a ASCII sicuro, con IP/hex/token redatti,
  max 160 caratteri. Token solo in memoria; nessuna garanzia di azzeramento String Swift.

## Limiti e punti aperti

- Nessuna build/test locale; nessun run CI; nessun join live: tutto da provare.
- ID/layout 767 non verificati su fonti (vedi sopra).
- NeoForge 21.1.248 senza mod: si assume che accetti client vanilla (negoziazione
  NeoForge tramite plugin message ignorati). Non verificato; un rifiuto comparirà come
  `server disconnect (config): …`.
- `nonAir` è il conteggio dichiarato dal server; `nonZero` conta gli id ≠ 0 (aria
  semplice = 0 nei registri vanilla, assunzione); differiscono con cave/void air.
  Nessuna tabella di block state: i valori diretti dei blocchi non sono validati
  oltre i bit; i biomi sono validati contro la dimensione del registro sincronizzato.
- Politiche strette: lunghezza long array esatta, array vuoto per single-valued,
  nessun byte residuo; un server terzo più permissivo potrebbe essere rifiutato.
- Limiti: frame 2.097.151 byte, inflate 1 MiB, NBT 1 MiB/65.536 nodi/profondità 32,
  registri 8192 voci, tag 262.144, sezioni 256, block entity 16.384, BitSet 64 long.
- Il loop usa socket POSIX bloccanti con poll da 1 s dentro funzioni async (adatto a
  un harness CLI con una connessione, non a un'app iOS: lì servirà Network.framework).
- macOS runner ≠ iOS/device; nessuna misura di prestazioni.

## Verifiche locali eseguite (Windows)

- Revisione statica di tutti i file Swift, Python, YAML.
- `git diff --check` (vedi handoff per esito).
- Tentati e negati dai permessi: WebFetch (3 agenti), WebSearch, `py -3` per
  ricalcolare i vettori SHA-1, `git check-ignore`.

## Handoff owner (passi esatti)

1. **Revisione e pubblicazione**: revisionare il diff del branch; commit/push sono a
   cura dell'owner. Il workflow push `M1 offline protocol tests` partirà sui file
   `client/**` e deve restare verde.
2. **Primo run senza secret del server**: Actions → *M2b manual join* → Run workflow
   sul branch. Attesi: step test con notice `Tests run=…; failed=0`, build
   `pokecube-join` ok, live saltato con notice `Optional live join skipped`.
   Se la compilazione fallisce, inviare il log `m2b-tests-*` per la correzione.
3. **Server (solo per la durata della prova)**, in `C:\Users\andrea\PokeCubeServer`:
   - `server.properties`: `online-mode=true`, `white-list=true`,
     `enforce-whitelist=true`; impostare `server-ip=` vuoto (o l'IP LAN del PC) al
     posto di `127.0.0.1`, altrimenti il runner GitHub non può raggiungerlo.
   - Console server: `whitelist add <proprio nome Java>`; nessun altro account.
   - Router: port forward TCP della porta esterna scelta verso il PC:25565.
     Windows Defender Firewall: regola in ingresso TCP solo su quella porta, profilo
     privato/pubblico secondo la rete. Gli IP dei runner GitHub variano: non è
     praticabile un'allowlist di IP. Valutare un hostname dinamico invece dell'IP.
   - Avviare il server senza mod (`mods/` senza Pixelmon, che è per M3+).
4. **Secret** (Settings → Secrets and variables → Actions → New repository secret):
   `POKECUBE_SERVER_HOST` (hostname/IP pubblico), `POKECUBE_SERVER_PORT` (porta
   esterna), più `POKECUBE_ENTRA_CLIENT_ID` e `POKECUBE_REFRESH_TOKEN` di M2-002.
   Non inserirli in chat, file o codice.
5. **Run live**: ripetere il dispatch. Leggere lo step *Optional live join*; atteso,
   in ordine: `profile ok: xxxxxxxx`, `join: connected`, `join: handshake sent`,
   `login: encryption enabled session=joined`, `login: compression threshold=256`,
   `login: success`, righe `config: …` (known packs, registry, tags),
   `config: finished`, `play: login dimension=minecraft:overworld sections=24`,
   `play: teleport confirmed`, `play: chunk data x=… z=…`, almeno un
   `play: keep-alive answered` durante i 20 s di linger, il riepilogo `chunk:` /
   `section N:` / `light:`, infine `join: disconnected cleanly`. Lo step
   *Scan sanitized log* deve stampare `sanitized log scan ok`; l'artifact
   `m2b-join-<run>` (1 giorno) contiene le stesse righe. Nel log del server deve
   comparire l'accesso del proprio account e poi la disconnessione.
   In caso di errore usare la tabella sopra; un `unexpected packet`/`malformed packet`
   indica un probabile ID/layout da correggere (inviare la riga, è già sanificata).
6. **Chiusura**: subito dopo il run rimuovere il port forward dal router, eliminare la
   regola firewall, ripristinare `server-ip=127.0.0.1` e riavviare il server (o
   fermarlo). Eliminare i secret `POKECUBE_SERVER_HOST`/`POKECUBE_SERVER_PORT`; per il
   refresh token seguire la revoca descritta in M2-002. Verificare dall'esterno che
   la porta non risponda più.
7. Annotare in questo file URL del run, SHA, versioni Swift/Xcode, numero test,
   esito live e righe rilevanti (già sanificate).

## Evidenza CI (lead)
Run https://github.com/AndreaLestingi/PokeCubeMobile/actions/runs/50404438414 (main, 6ddf957, macos-15): `Tests run=51; failed=0; swift exit=0`. Il primo run (50404141921, 6dfa4e0) aveva 1 fallimento: `testSignedHexBoundaries`, causato da un'aspettativa errata nel test (2^152 = "1" + 38 zeri esadecimali, il test ne aspettava 36); implementazione corretta, test fixato dal lead. Join dal vivo NON ancora eseguito.

## Primo run dal vivo (lead) — 2026-12-18
Run https://github.com/AndreaLestingi/PokeCubeMobile/actions/runs/50404887123 (workflow_dispatch, c100be5). Log sanificato: `profile ok: 57aa285b` poi `join failed: transport connect`. Esito: **catena di login Microsoft -> Xbox -> XSTS -> Minecraft -> profilo VERIFICATA dal vivo** (UUID corrisponde all'account in whitelist); **connessione TCP al server NON riuscita** dal runner (nessun tentativo visibile nel log del server). Controlli locali: server in ascolto su 0.0.0.0:25570, firewall Windows con regole in ingresso per java.exe, IP pubblico = IP indicato dall'owner, raggiungibile dalla LAN; non raggiungibile dall'IP pubblico dal PC stesso (test hairpin, non conclusivo). Causa probabile: inoltro porta sul router assente/errato o blocco in ingresso del provider. Join/chunk NON ancora provati.
