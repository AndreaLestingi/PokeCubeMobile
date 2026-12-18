# M1-002 — handoff runtime-engineer

Data: 2026-12-18. Proposta su `agent/m1-002-protocol-core`; nessun commit,
push, dispatch, delega, installazione o costo avviato. Phase 0 approvata nella
decisione owner in `.team/DECISIONS.md`, con evidenza run 50387260508.

## Stato e accettazione

Implementazione originale offline in `client/`: buffer, framing zlib,
CommonCrypto CFB8, NBT e dieci pacchetti minimi. Otto metodi XCTest con fixture
sintetiche generate nel codice. NESSUNA compilazione o esecuzione XCTest locale:
Swift non trovato nel PATH Windows. Nessun run CI M1 esistente verificato.
Accettazione quindi NON raggiunta: owner/lead deve revisionare, pubblicare il
branch e avviare il workflow, poi registrare URL/run/commit/versioni/esiti.
Non sono misurate interoperabilita', memoria, throughput o prestazioni ARM64.
Il ruolo generale Java non introduce una JVM in questo task Swift.

## Fonti consultate e licenze

Tutte recuperate/consultate il 2026-12-18 tramite web pubblico; nessun file di
server, codice upstream, tabella o asset incorporato nel package.

- https://raw.githubusercontent.com/PrismarineJS/minecraft-data/master/data/pc/1.21.1/protocol.json
  Riferimento fattuale specifico 1.21.1 per ID e campi handshake/status/login.
  Licenza dichiarata MIT nel README:
  https://github.com/PrismarineJS/minecraft-data/blob/master/README.md?plain=1
  Il README segnala provenienza di alcuni dati da wiki e possibile revisione
  della licenza; non si assume che MIT cancelli diritti delle fonti originarie.
  URL master mutabile, non snapshot immutabile. Nessun generatore/import.
- https://minecraft.wiki/w/Minecraft_Wiki:Projects/wiki.vg_merge/Protocol
  Pagina consultata dichiara CC BY-SA 3.0 e protocollo 769 nel titolo introduttivo.
  Seconda verifica fattuale degli ID: handshake e status request/response 0;
  login clientbound disconnect 0, encryption request 1, success 2, compression 3;
  login serverbound start 0, encryption response 1, acknowledged 3.
  Concordanza degli ID con il file 1.21.1; NON equivalenza dei payload tra versioni.
  Disaccordo di versione: la wiki omette strictErrorHandling in Login Success;
  il file 1.21.1 lo include. Il codec 767 include quel booleano esplicitamente.
  Usati inoltre fatti su framing, stringhe, endian e UUID; nessun testo/copertura
  normativa della wiki viene riprodotto come specifica propria.
- https://minecraft.wiki/w/Java_Edition_protocol/Packets e https://wiki.vg/Protocol
  Aperture dirette fallite; risultati indicizzati della prima visibili, ma non
  usati come unica prova di versione. Anche tentativo oldid=2812517 fallito:
  NON considerato uno snapshot validato.
- https://pkg.go.dev/github.com/reallyoldfogie/mc-protocol-go/data/1.21.1
  Risultato indicizzato concordante per login/status, apertura fallita e licenza
  non verificata: non usato come base del codice o come verifica principale.
- https://minecraft.wiki/w/NBT_format (apertura fallita, estratti indicizzati),
  https://formats.kaitai.io/minecraft_nbt/index.html (CC0-1.0 dichiarata):
  fatti sui tag e distinzione modified UTF-8. Nessun parser generato/coperto.
- https://docs.oracle.com/en/java/javase/21/docs/api/java.base/java/io/DataInput.html
  Documentazione Oracle soggetta ai termini Oracle, non trattata come codice
  liberamente redistribuibile: consultata solo per semantica modified UTF-8.
  Nameless root richiesto dal task e coerente con anonymousNbt nella fonte 767.
- https://nvlpubs.nist.gov/nistpubs/Legacy/SP/nistspecialpublication800-38a.pdf
  Edizione 2001, F.3.7/F.3.8, primi 16 segmenti CFB8-AES128: chiave, IV,
  plaintext e ciphertext pubblici usati come vettore indipendente, non generati
  dalla funzione sotto test. https://csrc.nist.gov/pubs/sp/800/38/a/final
  e https://www.nist.gov/open/license : pubblicazione tecnica federale NIST;
  nessuna pretesa di certificazione NIST. I dati del vettore sono l'unica fixture
  esterna matematica; nessun contenuto di gioco.
- https://www.zlib.net/manual.html : API inflate/compress2 e fine stream;
  licenza zlib, libreria fornita dal sistema, nessuna sorgente redistribuita.
- https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man3/CCCryptor.3cc.html
  API e ciclo di vita CCCryptor; documentazione Apple soggetta ai termini Apple.
  Nessun SDK ridistribuito. Disponibilita' effettiva CFB8 da compilare su Xcode.

## Limiti esatti e API

- Buffer: massimo 2.097.151 byte anche se il chiamante propone un limite maggiore.
  VarInt 5 byte/32 bit e VarLong 10 byte/64 bit; bit eccedenti rifiutati.
  Codifiche non minime entro questi limiti accettate. UUID 16 byte in ordine wire.
  Stringhe: massimo 32.767 unita' UTF-16 e tre volte quel numero di byte UTF-8.
  Parsing fallito invalida il reader; scritture composte possono essere parziali.
- Framing: input intero massimo 2.097.151 byte, prefisso massimo tre byte;
  payload non vuoto massimo 1.048.576 byte, stessa cap per decompressione.
  Nessuna allocazione basata sulla lunghezza dichiarata prima del controllo.
  Inflate deve consumare tutto l'input e produrre esattamente la lunghezza attesa.
  Guardia zip-bomb tramite cap assoluto, non rapporto di compressione.
  Politica stretta: anche payload non compressi sopra soglia rifiutati;
  alcuni server vanilla sono piu' permissivi. Soglia configurabile 0...1.048.576;
  nil disabilita. Set Compression negativo e' modellato, il chiamante lo mappa a nil.
  Nessuna gestione di frammenti TCP o transizioni automatiche.
- CFB8: chiave/IV esattamente 16 byte, singolo update massimo 2.097.151 byte;
  una istanza per direzione, chiamate seriali, stato continuo. Nessuna crypto
  personalizzata. RSA wrapper opzionale NON implementato; nessun login online.
- NBT: tutti i tag payload 1...12, root senza nome, TAG_End solo terminatore;
  cap encoded 1 MiB, profondita' root 0 fino a 32, budget aggregato 65.536
  nodi/elementi array. Stringhe/nomi massimo 65.535 byte modified UTF-8 validato,
  esposti come byte per conservare surrogate UTF-16 anche isolate.
  Liste con conteggi negativi rifiutate (politica stretta); nomi duplicati conservati.
- Pacchetti: protocollo fisso 767; hostname 255 unita', username 16, server ID 20;
  blob crittografici massimo 8.192 byte; proprieta' massimo 16, nome 64,
  valore 32.767, firma 1.024. Booleani diversi da 0/1 rifiutati; trailing bytes
  e pacchetti fuori dal subset rifiutati. JSON opaco, non validato semanticamente.
- Apple-only (macOS 13+/iOS 16+), nessuna dipendenza Swift scaricata. zlib e
  CommonCrypto seguono SDK/OS del runner: non sono vendorizzati o fissati a
  release autonoma. Xcode 16.4 fissato, runner macos-15 resta una label mutabile.

## Verifiche effettive e handoff

Comandi Windows eseguiti nel solo worktree assegnato:
- Letture `Get-Content AGENTS.md`, task/ruolo, DECISIONS, P0-EVIDENCE e workflow P0;
  `rg --files`, `rg -n`, `git status --short`: sessioni exit 0.
- `Get-Command swift -ErrorAction SilentlyContinue`: nessun risultato (nessuna
  toolchain trovata nel PATH), non e' una prova di assenza sull'intero disco.
- `& 'C:/Program Files/Git/usr/bin/bash.exe' -n client/test.sh`: exit 0,
  solo sintassi shell, Git Bash presente; nessuna installazione o WSL.
- `git diff --check`: exit 0; i file nuovi non tracciati non sono inclusi dal
  comando standard, per questo segue verifica esplicita con --no-index.
- Primo controllo in ciclo `git diff --no-index --check /dev/null <file>`:
  sessione exit 1 per gestione errata dell'exit 1 (differenze) come fallimento;
  solo avviso LF/CRLF, nessun errore whitespace indicato. Ripetuto su TUTTI i
  file nuovi con `git -c core.autocrlf=false diff --no-index --check -- /dev/null
  <file>`, accettando 0/1 solo senza diagnostica: exit 0 della sessione.
  Ripetuti anche `bash -n client/test.sh` e `git diff --check`: exit 0.

Workflow: workflow_dispatch e push sui percorsi richiesti, macos-15/Xcode 16.4,
timeout 15 minuti, contents: read, azioni fissate a SHA, credenziali checkout
non persistite, artifact log 7 giorni. Script emette nomi XCTest falliti,
riepilogo notice e errore separato per build fallita senza test. Non dichiara
zero test come successo. Il package/test non usa rete; checkout/upload del job
richiedono naturalmente GitHub. Nessun dispatch eseguito da questo worker.

Owner/lead: revisionare diff e limiti, eseguire CI reale e valutare eventuali
errori di compilazione/import C prima del merge. Anche un run macOS positivo
non prova esecuzione iOS/device, compatibilita' server o prestazioni.

## Evidenza CI (aggiunta dal lead)
Run https://github.com/AndreaLestingi/PokeCubeMobile/actions/runs/50397381399 (branch main, commit 8724a3e, macos-15, Xcode 16.4): job success; annotazione `Tests run=8; failed=0; swift exit=0`; artifact `m1-tests-50397381399-1` (log). Letto via API pubblica: annotazioni e stato; il log completo non e' stato ispezionato dal lead. Copertura limitata ai test elencati nel pacchetto (8 XCTest); nessuna prova su iOS/device, nessun server, RSA non implementato.
