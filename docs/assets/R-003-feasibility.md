# R-003 — Fattibilità asset e rendering Metal

Data: 18 dicembre 2026. Solo ricerca; proposta da revisionare. Nessun codice, asset, archivio di gioco o benchmark prodotto. P0 approvata secondo `.team/DECISIONS.md`; l'obiettivo aggiornato è gameplay completo, non la sola companion proposta da R-001. L'allowlist Mojang riferita dall'owner riguarda il login: non dimostra diritti sui contenuti.

## Esito e architettura proposta

Un renderer originale Metal può consumare geometrie, texture e animazioni come dati senza JVM. Non è dimostrata la riproduzione completa di Minecraft/Pixelmon: i renderer Java personalizzati, le regole di animazione e gli eventi richiedono specifiche autorizzate e implementazioni native originali. Il protocollo rimane una dipendenza separata da R-001/R-002.

Preferenza condizionata: Metal nativo e pacchetti di dati preconvertiti, distribuiti soltanto tramite app autenticata, se il titolare approva espressamente trasformazioni, hosting e cache. Prima prova futura esclusivamente con contenuti originali; questo task non autorizza quella implementazione.

| Percorso grafico | Utilità | Limiti e scelta |
|---|---|---|
| Metal + MetalKit, Swift/Objective-C++ | MTKView, buffer, texture, pipeline e controllo del meshing | Preferito per iOS; shader e parser inclusi nella build, nessuna classe Java |
| Model I/O + MetalKit | Ponte Apple tra mesh standard e buffer Metal | Utile dopo conversione; non è documentato come importatore BMD o blockstate Minecraft |
| Vulkan tramite MoltenVK | Riutilizzo di un eventuale renderer Vulkan originale | Dipendenza e mapping aggiuntivi; Khronos ne annuncia la deprecazione nel 2026. Non adottarlo senza nuova verifica di manutenzione e supporto iOS; nessuna versione selezionata |

Fonti: [MetalKit](https://developer.apple.com/documentation/MetalKit), [Model I/O](https://developer.apple.com/documentation/modelio), [stato Vulkan su Apple](https://www.khronos.org/blog/from-portability-to-conformance-a-new-chapter-for-layered-vulkan-on-apple). Un bridge grafico non esegue NeoForge, LWJGL o logica Pixelmon automaticamente.

## Formati e trasformazioni

Baseline Minecraft Java **1.21.1**, resource pack **34**, distinto dal data pack 48. Evitare di importare nelle specifiche le modifiche agli item introdotte in 1.21.4 e successive. [Versioni pack](https://minecraft.wiki/w/Pack_format).

| Contenuto | Evidenza pubblica e conversione proposta |
|---|---|
| Resource pack | `pack.mcmeta`, namespace sotto `assets/`, priorità dei pack; risolvere identificatori e override prima del baking. Validare versione, percorsi e dipendenze |
| Blockstate e modello JSON | `blockstates` seleziona varianti/multipart; `models` descrive parent, elementi, facce, UV e texture. Risolvere ereditarietà, rotazioni e condizioni; produrre vertici/indici, materiali e informazioni di culling |
| Item e renderer speciali | Modelli statici non coprono ogni oggetto, entità o block entity. Loader NeoForge e renderer programmati non sono convertibili come semplice JSON: catalogare eccezioni e ottenere semantica autorizzata |
| Texture | PNG e metadati `.mcmeta` per animazioni: decodifica, frame/timing, mipmap e gestione alpha/sRGB. `MTKTextureLoader` documenta PNG; ASTC è una possibile destinazione da validare sul target, non un risultato ottenuto |
| Atlas | `assets/<namespace>/atlases/<id>.json` elenca sorgenti sprite; generare packing e UV locali, padding contro bleeding e mipmap. Conservare le regole della versione 1.21.1; non copiare il layout di un atlas runtime |
| Pixelmon | Wiki indicizzata: riferimenti a modelli e clip `.bmd`. Support Team 2023: BMD è SMD compresso. Questo non specifica il layout binario corrente, pesi, interpolazione o compatibilità 1.21.1; vecchi riferimenti SMD/PQC non provano supporto attuale |
| Scheletro e clip | Richiedere specifica/export autorizzato; convertire mesh, normali, UV, ossa, bind pose, pesi e keyframe in schema dati nostro. Definire assi, unità, winding, loop, blending e eventi. glTF/GLB può essere intermedio candidato, non è un formato Pixelmon accertato né importatore Apple garantito |
| Pixelmon texture/audio | Catalogo e codec esatti della release non verificati. Non dichiarare tutte le texture PNG o tutti i suoni Ogg sulla sola base della struttura Minecraft; richiedere manifest ufficiale |

Riferimenti: [modelli NeoForge 1.21.1](https://docs.neoforged.net/docs/1.21.1/resources/client/models/), [atlas](https://minecraft.wiki/w/Atlas), [texture loader Apple](https://developer.apple.com/documentation/metalkit/mtktextureloader), [Custom texture Pixelmon](https://pixelmonmod.com/wiki/Custom_texture), [risposta Support Team su BMD](https://pixelmonmod.com/viewtopic.php?f=94&p=215809&t=33610). La pagina Custom texture è disponibile solo come estratto indicizzato in questa ricerca; nessun convertitore collegato è stato scaricato.

## Opzioni di consegna e condizioni

Il contratto firmato è custodito dall'owner; qui si usa solo il suo riassunto: asset Pixelmon nell'app, solo ai player, niente vendita o distribuzione as-is, niente asset nel repo, artifact CI o bundle pubblici. Cambiare estensione, comprimere o cifrare non dimostra conformità. Nemmeno l'hosting sul server personale del giocatore concede diritti aggiuntivi.

| Opzione | Vantaggi | Ostacoli e decisione |
|---|---|---|
| Download originale da fonte ufficiale + conversione locale | Provenienza controllabile; nessun mirror nostro degli originali | Occorre endpoint autorizzato di soli dati, licenza di conversione/cache e chiarimento se la consegna originale all'app viola “as-is”. Se disponibile solo JAR, percorso non praticabile nello scope attuale; nessun download effettuato |
| Originali dal server del player + conversione locale | Può seguire pack del server | Il server potrebbe redistribuire contenuti senza titolo; input non fidato, costi CPU/storage, rischio “as-is”. Non raccomandato senza permessi espliciti per ogni sorgente |
| Dati preconvertiti su servizio privato, download tramite app | Lavoro pesante fuori dal telefono, schema e hash riproducibili | Richiede consenso a trasformazioni e hosting, accesso solo player, revoca e retention; preferito condizionatamente. Non mettere gli asset nella CI pubblica |
| Dati preconvertiti nel bundle App Store | Offline e contenuto visibile al reviewer | Bundle pubblico incompatibile con il vincolo operativo riportato; non adottare senza esplicita revisione owner/titolare. Dimensioni e aggiornamenti aggiuntivi |
| Soli asset originali nostri | Permette prove del renderer e della pipeline | Non prova resa o compatibilità Pixelmon; adatto al prossimo esperimento autorizzato |

Proposta di pacchetto: manifest versionato con build sorgente, autorizzazione, hash SHA-256, versione convertitore/schema, lunghezze e limiti di risorse. Download TLS autenticato, firma del manifest, installazione atomica e rollback; cache nel sandbox, esclusione dei contenuti dai log e dai backup ove richiesto. Limitare decompressione, dimensioni immagini/mesh, profondità JSON, percorsi e riferimenti esterni. Revoca blocca nuovi accessi e invalida cache online; non promette recupero di copie offline o impossibilità di estrazione.

La [regola Apple 2.5.2](https://developer.apple.com/app-store/review/guidelines/) limita download/esecuzione di codice che introduce o cambia funzionalità. Progettare download come soli dati per capacità già presenti: mesh, clip dichiarative limitate, immagini e audio; niente JAR, script, bytecode, shader o plugin scaricati. La distinzione è semantica, non dipende dall'estensione. Presentare al reviewer il flusso completo e un accesso di prova; dati scaricabili non equivalgono a approvazione garantita. Verificare anche proprietà intellettuale (5.2) e completezza (2.1). Il testo corrente va ricontrollato prima della submission.

## Asset Mojang e launcher

Il percorso tecnico descritto dai launcher è manifest versioni, JSON della versione selezionata, `assetIndex`, oggetti nominati tramite hash SHA-1 e dimensione; gli oggetti si recuperano dal CDN `resources.download.minecraft.net/<primi-due-caratteri-hash>/<hash>`, con verifica e cache. [Descrizione tecnica comunitaria](https://ryanccn.dev/posts/inside-a-minecraft-launcher/). Non è un'autorizzazione legale né una prova fatta qui. Non tutti i contenuti stanno nell'asset index: risorse possono essere nel client, perciò l'indice non basta a ricostruire il mondo visivo; nessun JAR è stato richiesto.

Un percorso legittimo richiede account/entitlement e accesso API approvati, rispetto delle condizioni delle fonti e assenza di redistribuzione non autorizzata. CDN pubblicamente raggiungibile non significa licenza per riusare i dati in un altro client. [EULA](https://www.minecraft.net/en-us/eula) e [Usage Guidelines](https://www.minecraft.net/en-us/usage-guidelines) non sono un'autorizzazione specifica per PokeCube. Owner deve chiarire download, trasformazione e cache in un client iOS indipendente; alternativa per le prove: materiali originali, senza estrazione di risorse Mojang.

## Budget e piano di misura

Nessun valore di capacità iPhone è misurato. Obiettivi proposti: 60 fps = 16,67 ms/frame oppure 30 fps = 33,33 ms/frame (aritmetica, non benchmark). CPU e GPU sono pipeline concorrenti: misurarle separatamente insieme alla cadenza presentata, senza sommarle ingenuamente. Non esiste qui una soglia certificata di entità, chunk o memoria per “iPhone”.

Meshing proposto per sezioni: eliminazione facce interne, rebuild soltanto delle sezioni sporche e dei bordi dipendenti, code limitate fuori dal thread UI, upload scaglionati. Greedy meshing solo se materiale, UV, luce e ambient occlusion sono equivalenti. Frustum/distance culling prima delle draw; occlusion e LOD da introdurre solo dopo profiling. Separare opachi, cutout e trasparenti; trasparenze, liquidi e foliage richiedono prove specifiche.

Controllare numero di entità visibili, triangoli, ossa, clip attive e frequenza di aggiornamento; applicare LOD e animazione ridotta a distanza. Griglia sperimentale proposta, non capacità promessa: 0/16/64/128 entità originali e distanze 2/4/8 chunk. Includere aggiornamenti rapidi di blocchi, camera in movimento, teleport, pioggia/particelle e battaglia affollata; contare sezioni realmente residenti, non solo raggio orizzontale.

Esempi aritmetici di memoria: un atlas 4096² RGBA8 pesa 64 MiB base e circa 85,33 MiB con mip completi; uno 2048² pesa 16 MiB base. Dieci atlas 4096² sono circa 853 MiB con mip, prima di buffer e copie CPU. ASTC 4×4, se supportato, usa 16 byte/blocco e circa 21,33 MiB per 4096² con mip: è una stima del payload, non dell'allocazione reale. Buffer, allineamenti, staging e copie in volo aumentano il picco; dimensione PNG su disco non è memoria GPU.

Misura futura su device minimo scelto dall'owner e uno recente: modello/SoC, iOS, build, risoluzione, refresh, stato batteria, alimentazione e temperatura ambiente registrati. Proposta: warm-up 5 minuti, sessione 20 minuti, tre ripetizioni per scena; p50/p95/p99 frame time CPU/GPU, frame mancati, memoria picco, upload e thermal state. Durate sono protocollo proposto, non dati. Ridurre distanza, risoluzione e frequenza al crescere della pressione termica, con isteresi. Apple documenta tracce di allocazioni e stato termico in [analisi Metal](https://developer.apple.com/documentation/Xcode/Analyzing-the-performance-of-your-Metal-app) e influenza termica in [ottimizzazione GPU](https://developer.apple.com/documentation/xcode/optimizing-gpu-performance).

## Audio, controlli e contratti tra ruoli

Minecraft documenta suoni Ogg e mapping `sounds.json`, con proprietà come pitch/volume e scelte di eventi; suoni spaziali mono. [NeoForge 1.21.1 audio](https://docs.neoforged.net/docs/1.21.1/resources/client/sounds/). Pixelmon documenta storicamente l'override dei versi tramite sounds.json, ma ciò non certifica il catalogo attuale: [release 7.0.6](https://pixelmonmod.com/downloads.php?id=439). Richiedere formati e diritti esatti dei versi/musiche. Proposta nativa: AVAudioEngine, PCM per effetti brevi, streaming per musica con codec supportato da validare sul target; eventuale decoder Vorbis nativo richiede audit licenza e pin. Gestire interruzioni, cuffie, mute, background e limiti delle voci; test d'ascolto su device.

UI originale UIKit/SwiftUI sopra MTKView; touch multitocco per movimento e camera, azioni configurabili, safe area, dimensioni dinamiche, accessibilità e feedback. Separare gesture UI e mondo, cancellare input a pausa/perdita focus. Nessuna copia di schermate o icone dei giochi. Latenza, occlusione delle dita e comodità richiedono utenti/device, non screenshot del simulatore.

Handoff proposto al runtime: snapshot/delta di sezioni con revisione, ID logici namespaced e mapping sessione, luce/biomi, trasformazioni entità timestampate, eventi clip e audio, descrittori autorizzati di forma/materiale. Il renderer non interpreta classi Java. Specificare unità/assi, tick, interpolazione, proprietà dei buffer, ordine degli eventi, cancellazione e backpressure; fallback originale per risorse mancanti, niente crash o download arbitrario dal pacchetto di rete. Al ruolo iOS: MTKView/lifecycle, resize, audio session, touch, cache e telemetria termica. Contratti non ancora concordati: nessun altro ruolo contattato o file altrui modificato.

## Verifiche future, rischi e azioni owner

GitHub Actions macOS simulator può verificare build, parser e meshing con fixture originali, mapping e rifiuto dati malformati, UI e rendering compatibile con le capacità del simulatore. Non prova GPU iPhone, ASTC/device family effettiva, memoria disponibile, termica, batteria o latenza touch. [Apple sui limiti Metal del simulatore](https://developer.apple.com/documentation/metal/developing-metal-apps-that-run-in-simulator). P0 prova soltanto Hello World; nessuna CI lanciata per R-003.

| Rischio/domanda aperta | Azione owner prima della fase interessata |
|---|---|
| “Non as-is” ambiguo, hosting/cache/offline non espliciti | Ottenere interpretazione scritta delle due pipeline e trasformazioni consentite; precisare chi è player e come verificarlo |
| Diritti Mojang e titolari Pokémon separati | Verificare copertura per immagini, nomi, musica, versi e asset Minecraft; durata, territori, attribuzioni e revoca del contratto |
| Formato BMD e comportamenti incompleti | Chiedere specifiche/export e campioni autorizzati fuori da repo/CI; scegliere release Pixelmon esatta e hash, risolvendo discrepanza R-001 |
| Semantica Java non rappresentata dagli asset | Concordare inventario renderer speciali e stati con runtime e titolare, includendo battaglie e forme |
| App Review e distribuzione solo ai player | Validare flusso dati, accesso reviewer e distribuzione privata degli asset; nessuna promessa di ammissione |
| Prestazioni sconosciute | Scegliere device minimo, memoria/qualità obiettivo e accesso hardware; autorizzare separatamente implementazione e prove senza spese automatiche |

Consegna: renderer nativo plausibile come architettura; compatibilità completa, pipeline contrattualmente conforme e capacità su device restano da dimostrare. Le azioni sopra sono un handoff, non richieste di autorizzazione necessarie a chiudere questa ricerca.
