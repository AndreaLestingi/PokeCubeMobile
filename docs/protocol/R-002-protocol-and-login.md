# R-002 — Protocollo nativo e autenticazione

Ricerca e handoff, 2026-12-18. Segue [R-001](R-001-feasibility.md). Obiettivo: gameplay completo iOS senza JVM/JIT. Questo documento propone verifiche; non certifica interoperabilità, autorizzazione o prestazioni. Nessun codice, account, login, JAR o server utilizzato. P0 resta un prerequisito dell'implementazione: R-001 ne riporta l'approvazione, non la rivalidiamo qui.

## Decisione e matrice

Il primo esperimento utile è un client headless originale per Java 1.21.1 vanilla, seguito da NeoForge senza mod proprietarie. Ricevere un chunk non dimostra gameplay completo. Il percorso API ufficiale esiste come richiesta di revisione, ma l'accettazione di un client indipendente iOS va confermata esplicitamente.

| Opzione | Valore | Ostacoli | Decisione proposta |
|---|---|---|---|
| Codec nativi originali, fonti pubbliche attribuite | Controllo dello scope, nessuna JVM/JIT | Specifica incompleta, manutenzione per versione | Candidato per prototipo vanilla |
| Riuso libreria Rust/C++ | Codec già esistenti, evidenza di client non Java | Licenze, provenienza dati, port iOS, dipendenze; nessuna prova NeoForge completa | Valutare dopo audit, nessun codice importato |
| Implementazione nativa anche NeoForge e mod | Coerente con obiettivo finale | Negoziazione e semantica di ogni mod, contenuti e diritti | Ricerca ulteriore; non ancora approvabile come prodotto |
| Companion bridge di R-001 | API circoscritta controllabile | Non soddisfa da sola il gameplay richiesto | Alternativa solo se owner cambia obiettivo |
| JVM/interprete/AOT di mod esistenti | Fuori scope | Vincolo no JVM; reflection, class-loading dinamico, mixin e JNI non disponibili nel client proposto | Esclusa, nessun benchmark runtime |

## Fonti e licenze

Tutte consultate il **2026-12-18**. La data di consultazione non è una data di aggiornamento. Branch e pagine mobili non costituiscono pin riproducibili; prima del codice occorrono commit/oldid, licenza del file e registro della provenienza. Nessuna copia di testo, tabelle o codice esterno inclusa.

| Fonte | Versione/data e utilità | Licenza e limite |
|---|---|---|
| [Mojang release 1.21.1](https://www.minecraft.net/en-us/article/minecraft-java-edition-1-21-1) | Release 2024-08-08; ancora ufficiale della versione | Materiale Mojang, non specifica wire completa né licenza OSS |
| [Protocol version](https://minecraft.wiki/w/Protocol_version), [dati PrismarineJS](https://github.com/PrismarineJS/minecraft-data/blob/master/data/pc/common/protocolVersions.json) | Concordano su 1.21.1 = 767; 1.21 condivide 767 | Comunitari; uguaglianza dell'ID non certifica registri/datapack |
| [Packets](https://minecraft.wiki/w/Java_Edition_protocol/Packets), [Encryption](https://minecraft.wiki/w/Java_Edition_protocol/Encryption) | Pagine correnti, non snapshot 1.21.1; riferimento strutturale | Importazioni wiki.vg con CC BY-SA; verificare versione e footer della revisione. Non applicare automaticamente la licenza generale CC BY-NC-SA del wiki |
| [Chiusura wiki.vg](https://tkte.ch/articles/2024/11/11/sunsetting.html), [migrazione](https://minecraft.wiki/w/Minecraft_Wiki%3AProjects/wiki.vg_merge) | Annuncio 2024-11-11, chiusura 2024-11-30 | Confermano CC BY-SA e storia importata; mirror non equivalgono a specifica vigente |
| [minecraft-data](https://github.com/PrismarineJS/minecraft-data) | Schemi e dati multiversione; selezionare mapping 1.21.1 e dipendenze condivise | MIT dichiarata, ma README segnala dati estratti da wiki.vg/gamepedia e possibile adeguamento licenza: audit per dataset obbligatorio |
| [NeoForge payload](https://docs.neoforged.net/docs/1.21.1/networking/payload/), [task](https://docs.neoforged.net/docs/1.21.1/networking/configuration-tasks/), [registri](https://docs.neoforged.net/docs/1.21.1/concepts/registries/) | Sezione esplicita 1.21–1.21.1; API, non specifica wire esaustiva | [Repository documentazione](https://github.com/neoforged/Documentation) dichiara MIT |
| [NeoForge branch 1.21.1](https://github.com/neoforged/NeoForge/tree/1.21.1), [NetworkRegistry](https://github.com/neoforged/NeoForge/blob/1.21.1/src/main/java/net/neoforged/neoforge/network/registration/NetworkRegistry.java) | Sorgente pubblico pertinente alla negoziazione; branch mobile, non build 21.1.248 fissata | LICENSE.txt e README-LICENSE.md presenti ma apertura fallita: licenza precisa/eccezioni non certificate qui. Non trattare patch Mojang come codice liberamente riutilizzabile |
| [OAuth Microsoft](https://learn.microsoft.com/en-us/entra/identity-platform/v2-oauth2-auth-code-flow) | Contratto generale authorization code/PKCE, pagina corrente | Documentazione ufficiale, non concessione Minecraft/Xbox |
| [Review API Mojang](https://help.minecraft.net/hc/es-mx/articles/16254801392141-New-Java-Edition-Game-Service-API-Review-or-Application-Process) | Testo ufficiale indicizzato: nuove app richiedono revisione manuale/allowlist | Traduzione AI segnalata dalla pagina; versione inglese resa senza corpo. Nessun SLA pubblico verificato |
| [Microsoft authentication](https://minecraft.wiki/w/Microsoft_authentication), [Mojang API](https://minecraft.wiki/w/Mojang_API) | Descrivono catena token ed entitlement; non contratto ufficiale completo | Documentazione comunitaria; attribuire e verificare termini di ogni pagina |
| [EULA](https://www.minecraft.net/en-us/eula) | Termini correnti consultati | Vincoli proprietari; nessuna licenza del progetto deducibile dalla sola interoperabilità |
| [GitHub runner](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) | Disponibilità macOS/architetture da fissare al momento della prova | Nessuna esecuzione o prenotazione; disponibilità e costi dipendono dal repository/piano |

Raccomandazione licenze: usare documentazione comunitaria come riferimento fattuale, con URL, revisione, autori tramite cronologia e data in un registro delle decisioni. Scrivere descrizioni e codec originali; non tradurre tabelle o convertire automaticamente schemi senza audit. Attribuzione da sola non risolve share-alike o restrizioni non commerciali su materiale copiato/adattato. Il badge MIT di un aggregatore non sana diritti upstream. La policy del task vieta comunque copiare codice proprietario; nessuna decompilazione necessaria per questa ricerca. Mapping ufficiali e release notes non sono una specifica aperta dell'intero gioco.

## Piano di ricostruzione del protocollo

Baseline candidata: 1.21.1/protocollo 767; NeoForge 21.1.248 rimane proposta di R-001, da correlare a tag/commit esatto. Non usare gli ID dei pacchetti della pagina corrente (che descrive release successive).

| Strato | Contratto da documentare e verificare prima di dichiarare supporto |
|---|---|
| Handshake/login | TCP, VarInt framing, protocollo, host/porta e intento; Login Start, rifiuti, success e acknowledgment. Stato e direzione determinano significato degli ID |
| Compressione | Cambio formato dopo Set Compression; soglia, lunghezza decompressa, zlib, frame non compressi nel formato nuovo. Limiti su allocazioni e decompressione |
| Cifratura | RSA PKCS#1 v1.5 per segreto/token; AES-128-CFB8 continuo, IV iniziale uguale al segreto, stato separato per direzione. Non resettare il cifrario a ogni pacchetto; include framing |
| Configuration | Client information, known packs, registry data, tag, plugin payload, keepalive e completamento con ack; verificare i casi di ritorno in configuration. Non dichiarare known packs che non si possono interpretare |
| Play minimo | Login play, dimensione, posizione/teleport confirm, keepalive, chunk batch e feedback. Mantenere il flusso anche mentre arrivano pacchetti non visualizzati |
| Chunk | NBT di rete, heightmaps, sezioni, palette block states/biomi, bit packing e long array, block entities, light masks/array. Dimensione e registri determinano interpretazione; non basta decomprimere bytes |
| Entità/gameplay | UUID vs ID runtime, spawn, metadata tipizzati, attributi, delta movimento, equipaggiamento, item components e inventari; poi predizione, collisioni, interazioni e chat firmata. Fuori dal primo chunk |
| NeoForge | Inventario canali per fase/direzione, versioni richieste/opzionali, risultato negoziazione, codec payload, task e ack, registri e mapping ID. Separare il protocollo del loader da quello di ciascuna mod |

Le righe sono un inventario progettuale da validare contro fonti fissate e fixture originali, non un elenco di codec implementati. Le fonti Encryption e Packets supportano framing/login generale; per dettagli 767 dei chunk/entità serve ancora la revisione storica e il confronto con dati versionati.

Per NeoForge partire da NetworkRegistry e seguire riferimenti a negotiation, payload, configuration e registries nel medesimo commit. Produrre una tabella originale campo/tipo/fase/direzione e una macchina a stati, includendo rifiuto canale mancante, mismatch di versione e timeout. Le task possono completarsi sul server oppure richiedere ack client: non inventare un ack universale. La sync associa nomi e ID, non trasferisce il comportamento delle classi. Serve ancora derivare l'ordine esatto e i codec della build scelta; non sono stati verificati byte per byte qui. Payload obbligatori sconosciuti richiedono arresto esplicito, non dichiarazioni false di supporto. NeoForge accettato non significa Pixelmon compatibile.

## Login: percorso ufficiale e ciò che resta da autorizzare

L'articolo Mojang sopra richiede che nuove integrazioni passino revisione e allowlist. La [versione inglese](https://help.minecraft.net/hc/en-us/articles/16254801392141-New-Java-Edition-Game-Service-API-Review-or-Application-Process) non ha restituito il testo. Un [thread Microsoft Q&A](https://learn.microsoft.com/en-us/answers/questions/5984225/minecraft-services-http-403-invalid-app-registrati) riporta questo [modulo candidato](https://forms.cloud.microsoft/Pages/ResponsePage.aspx?id=v4j5cvGGr0GRqy180BHbR-ajEQ1td1ROpz00KtS8Gd5UNVpPTkVLNFVROVQxNkdRMEtXVjNQQjdXVC4u): owner deve verificarlo attraverso il supporto ufficiale prima di inviare dati. Non aperto/compilato in R-002. Risposte Q&A su ID@Xbox non sono prova che quel programma sia obbligatorio o sufficiente per un launcher; chiedere al team Mojang indicato nell'articolo, enforce@minecraft.net, senza invii automatici da questo task.

Proposta da sottoporre a quel team: app pubblica nativa iOS, client ID proprio Microsoft Entra con account personali, redirect registrati, browser di sistema e authorization code con PKCE; niente segreto incorporato. Richiedere conferma di scope, audience Xbox e uso in CI. Non assumere che un'approvazione per launcher comprenda un client sostitutivo.

Catena tecnica descritta dalla comunità, da confermare nell'approvazione: token Microsoft con XboxLive.signin (offline_access solo se autorizzato per refresh), user token Xbox, XSTS con audience Minecraft, scambio presso Minecraft Services authentication/login_with_xbox, poi entitlement e profilo Java. XSTS richiede gestione dei rifiuti relativi a profilo Xbox, età/famiglia e restrizioni. Un token emesso non prova possesso del gioco. Verificare entitlements/mcstore e minecraft/profile secondo il contratto approvato, incluse sottoscrizioni e scadenza; non usare lookup pubblico UUID come verifica di proprietà. Token Microsoft, XSTS e Minecraft non sono intercambiabili. Fonte: [API comunitaria](https://minecraft.wiki/w/Mojang_API).

Join online, secondo [Encryption](https://minecraft.wiki/w/Java_Edition_protocol/Encryption): calcolare SHA-1 di server ID, segreto condiviso e chiave pubblica, rappresentato come intero signed esadecimale; POST HTTPS sessionserver.mojang.com/session/minecraft/join con token Minecraft, UUID profilo e hash. Successo atteso 204; il server verifica hasJoined. Questo passaggio è distinto da OAuth e dalla cifratura TCP. Non inviare il bearer token al game server. Gestire 403, token scaduto, multiplayer disabilitato e ban senza aggirarli.

Non è stato trovato un contratto ufficiale completo di quote per endpoint: nessun numero comunitario diventa limite garantito. Proposta: niente polling aggressivo, timeout, retry limitati con backoff/jitter e Retry-After quando presente; 401 richiede rinnovo controllato, 403 diagnosi/stop, 429 attesa. Chiedere limiti per app/account/IP e test CI. Nessuna misura di rate eseguita.

Divieti espliciti EULA comprendono redistribuire il gioco/modded version e concedere accesso al materiale Mojang in modi non consentiti. La policy del progetto vieta inoltre codice/asset proprietari, credenziali altrui, login e server in questo task. Come requisiti della proposta: niente phishing/raccolta password, client ID altrui, aggiramento allowlist, entitlement, ban o parental controls; niente offline-mode come sostituto dell'autenticazione. Questi requisiti progettuali non vengono presentati come citazioni di clausole API non reperite. L'approvazione API non concede diritti su Pixelmon/Pokémon o approvazione App Store.

## Precedenti non Java

| Progetto | Evidenza pubblica | Cosa non prova |
|---|---|---|
| [Botcraft](https://github.com/adepierre/Botcraft), C++, GPL-3.0 | Client/bot, mondo, entità, compressione e login; dichiara supporto multiversione includente 1.21.1 | Nessun test nostro; mod payload possono restare bytes da implementare. Renderer macOS limitato; build può scaricare asset, quindi non eseguita. Nessuna prova iOS/NeoForge/Pixelmon |
| [Azalea](https://github.com/azalea-rs/azalea), Rust, MIT | Client headless e strumenti con protocollo, mondo, fisica | Master segue versioni recenti, non pin 1.21.1; grafica non è obiettivo. Nessuna prova iOS o gameplay completo |

Dimostrano l'esistenza di implementazioni non JVM, non le prestazioni del nostro progetto. Nessun benchmark dei README è assunto come risultato locale; nessun codice copiato.

## Milestone e costo indicativo

Stime di pianificazione, non misure: per un ingegnere esperto, ordine di settimane–pochi mesi per prototipo vanilla con fonti/permessi pronti; mesi per hardening e subset NeoForge; gameplay completo e mod proprietarie può richiedere più anni-persona e collaborazione dei titolari. Attese di approvazione non stimabili. Aggiornare le stime dopo ogni gate; nessuna promessa di RAM, FPS o throughput.

1. **M0 — autorizzazioni e pin:** owner conferma P0, API/client iOS, server e account di prova, budget CI e licenze; fissare commit fonti, toolchain Xcode/SDK, build server e dipendenze. Bloccante.
2. **M1 — offline originale:** parser con fixture sintetiche, roundtrip e input troncati/malformati; test VarInt/NBT/palette, soglia zlib e limiti anti-bomb, crypto con vettori pubblici consentiti. Nessun accesso account. Gate: report riproducibile, zero crash e allocazioni limitate per input ostile.
3. **M2 — vanilla online:** su server isolato autorizzato, autenticare realmente, completare configuration, decodificare un chunk e confrontare coordinate, sezioni e campioni di blocchi con fixture nota autorizzata; mantenere keepalive/ack e chiudere. Log sanificato deve distinguere token, join, configuration e chunk, senza registrarne segreti. Gate: successo end-to-end e casi negativi token scaduto/entitlement assente/versione errata.
4. **M3 — NeoForge:** stesso risultato con loader fissato, poi payload originale minimo e registry sync controllata; rifiuti deterministici per canali/registri incompatibili. Non introduce Pixelmon.
5. **M4 — iOS e gameplay:** build nativa ARM64 con toolchain P0, poi dispositivo reale autorizzato; misure CPU, picco memoria, throughput decode e riconnessione su workload dichiarato. Estensione gameplay e mod richiede un nuovo piano.

GitHub Actions macOS può ospitare build/test headless del core e, previa autorizzazione, server Java isolato nello stesso job: la JVM server non viola il vincolo del client. Selezionare runner ARM64 disponibile nel piano e fissare immagine/versioni, registrando uname -m e xcodebuild -version; non confondere x64, simulatore ARM64 e iPhone fisico. Sessione online solo manuale su ambiente protetto, niente segreti per PR non fidate, niente refresh token negli artifact/cache; interazione iniziale dell'owner e politica di rinnovo da approvare. Test CI ordinari usano fixture, non continui login. Nessun workflow scritto o avviato; nessun credito aggiuntivo impegnato. CI macOS da sola non prova memoria, energia, sospensione o distribuzione iOS.

## Azioni owner e questioni aperte

- Confermare evidenza P0 e autorizzare separatamente implementazione, download server consentiti, account, collegamenti e budget runner.
- Registrare app propria e richiedere allowlist tramite percorso ufficiale verificato, dichiarando esplicitamente client nativo iOS e CI; ottenere scope, termini, quote e gestione minori/sottoscrizioni. Nessun modulo inviato da noi.
- Far verificare licenze NeoForge per file, revisioni wiki e provenienza dataset prima del riuso; risolvere corrispondenza build/commit 21.1.248 e compatibilità mod evidenziata in R-001.
- Ottenere specifiche e autorizzazioni dei titolari delle mod/contenuti per il gameplay finale; approvare server isolato e criteri del chunk noto.
- Questioni ancora aperte: approvabilità del client iOS indipendente; requisiti Xbox ulteriori; API ufficiale completa/quote; ordine wire NeoForge esatto; registri/payload proprietari; revisione 767 riproducibile; fattibilità su dispositivo reale.

Handoff: ricerca completata, implementazione non iniziata. Candidato al prossimo task: M0 e specifica originale versionata, poi M1 solo dopo autorizzazione. Test e limiti della presente consegna in [evidenze](R-002-evidence.md).
