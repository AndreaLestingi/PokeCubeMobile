# R-001 — interoperabilità nativa iOS: ricerca e handoff

Data: 2026-12-18. P0 approvata e piano 4 scelto dal proprietario, come riportato nel task. Solo ricerca; nessuna implementazione, installazione, connessione a server o misura prestazionale. Ruolo e task letti in `.team/roles/runtime-engineer.md` e `.team/tasks/R-001-protocol-research.md`.

## Decisione proposta

Approfondire una companion mod server con API propria, inizialmente limitata a consultazione di dati autorizzati. Non dichiarare fattibile un sostituto completo del client Pixelmon. La possibilità di sviluppare sidemod non dimostra né compatibilità wire né diritto di distribuire un gioco derivato. Le conclusioni architetturali seguenti sono proposte, non risultati di esecuzione.

| Opzione | Lavoro iOS, senza JVM/JIT | Lavoro server | Ostacolo e risultato |
|---|---|---|---|
| Client protocollo vanilla | Codec, connessione, autenticazione, stato del mondo, input e rendering originali | Server esistente; eventuali adattamenti autorizzati | Il protocollo base non copre registri, entità e payload Pixelmon. Nessuna evidenza che il server accetti tale client: non approvare per gameplay |
| Client nativo che implementa anche NeoForge/Pixelmon | Tutto il precedente più negoziazione, registri e semantica delle estensioni | Adattatore eventuale | Specifica wire Pixelmon autorizzata non reperita; costo e rischio molto alti, bloccato senza collaborazione del titolare |
| Companion mod + HTTPS/WebSocket propri | DTO versionati, sessioni, UI e contenuti originali; nessun caricamento di mod Java | Mod Java, adattatore API Pixelmon, autorizzazione, snapshot/eventi e comandi validati | Candidato per funzionalità circoscritte; gameplay completo e giocatori senza client moddato restano non dimostrati |

## Protocollo e confini NeoForge

La [release ufficiale Minecraft 1.21.1](https://www.minecraft.net/en-us/article/minecraft-java-edition-1-21-1) identifica una versione concreta, ma non costituisce una specifica completa dei pacchetti Java. Non è stata reperita nelle fonti ufficiali consultate una specifica wire completa con ID, codec e sequenze sufficiente a implementare il client. Le tabelle comunitarie emerse nella ricerca non sono state assunte come evidenza autorizzata: numero di protocollo e inventario pacchetti restano da verificare con documentazione concessa dal titolare. Non confondere versione Minecraft, versione protocollo, versione NeoForge e versione dei payload.

La [documentazione payload NeoForge 1.21.1](https://docs.neoforged.net/docs/1.21.1/networking/payload/) descrive registrazione di payload, codec e fasi configuration/play. Una connessione TCP riuscita non equivale all'accettazione delle estensioni. Per un client diretto occorre verificare negoziazione delle versioni, presenza dei canali richiesti, direzioni e gestione dei rifiuti. L'eventuale opzionalità di un canale della nostra mod non rende opzionali quelli di Pixelmon.

Le [configuration task](https://docs.neoforged.net/docs/1.21.1/networking/configuration-tasks/) possono preparare il client prima dell'ingresso in gioco e dipendere dalla presenza della mod. Il client deve completare le task richieste e i relativi acknowledgement: ignorarle non prova compatibilità. La documentazione non è una specifica completa dell'handshake interno NeoForge.

I [registri NeoForge](https://docs.neoforged.net/docs/1.21.1/concepts/registries/) prevedono registri sincronizzabili. Un adattatore deve distinguere identità logiche e identificatori numerici della sessione; sincronizzare identificatori non trasferisce implementazione, modelli o comportamento degli oggetti. Non assumere che un client vanilla sappia interpretare contenuti modded. Nessun test di join è stato eseguito.

## API Pixelmon e separazione delle responsabilità

Le [Javadoc pubblicate da Pixelmon](https://reforged.gg/docs/1211/) espongono pacchetti API, fra cui eventi, Pokémon e battaglie; la pagina consultata si identifica come **9.3.15-PIPE30122**. Non prova compatibilità binaria con le release successive. La [FAQ ufficiale](https://pixelmonmod.com/wiki/Frequently_asked_questions/en) permette di referenziare il JAR per sviluppare sidemod, ma contiene una descrizione dell'API come non documentata: la presenza delle Javadoc rende necessario chiarire l'attualità della FAQ. Nessun JAR è stato scaricato o decompilato. API pubblicata non significa che ogni classe elencata sia un contratto stabile o utilizzabile lato server.

Non è stata individuata un'API HTTP/WebSocket ufficiale Pixelmon nelle fonti consultate. Il bridge sarebbe software originale da progettare, non una funzionalità esistente. Occorre chiedere quali API supportate consentano lettura della squadra, eventi e azioni, e se richiedano un giocatore Minecraft connesso. Non presumere che un giocatore simulato sia supportato o autorizzato.

Proposta server: mantenere simulazione, inventari, battaglie, persistenza e verifica dei permessi sul server; trasformare solo dati autorizzati in uno schema nostro. Eseguire operazioni di gioco sul thread appropriato, isolando I/O, con code limitate, rate limit, controllo delle revisioni e idempotenza delle azioni. Nessuna deserializzazione di classi Java provenienti dal client. Snapshot iniziale, delta sequenziati e risincronizzazione dopo disconnessione devono essere specificati.

Proposta client: compilazione nativa ARM64, trasporto TLS, memorizzazione sicura delle credenziali applicative, visualizzazione e input originali. Non eseguire bytecode, reflection Java, class-loading dinamico o JNI Pixelmon su iOS. Non sono state valutate prestazioni AOT/interprete: il task specifico esclude runtime Java e codice. La JVM resta sul server.

## Autenticazione e diritti: condizioni bloccanti

Microsoft documenta [authorization code con PKCE per app mobili](https://learn.microsoft.com/en-us/entra/identity-platform/v2-oauth2-auth-code-flow). Questo documenta un flusso OAuth generale, **non** concede accesso ai servizi Minecraft/Xbox né attesta entitlement Java o autenticazione di una sessione di gioco. Per il client diretto restano da ottenere requisiti ufficiali di registrazione/approvazione app, scope, Xbox/Minecraft Services, verifica licenza/profilo e autenticazione della sessione server. Non riutilizzare client ID altrui né raccogliere password. Nessuna chiamata autenticata è stata tentata.

Per il bridge si propone associazione esplicita a un account verificato tramite una sessione di gioco autorizzata e credenziali proprie revocabili e limitate per scope. È una proposta da approvare, non un modo per eludere entitlement o online authentication. Se l'obiettivo esclude del tutto il client ufficiale, questo modello potrebbe non soddisfarlo. Non disabilitare online-mode come soluzione.

La [Minecraft EULA](https://www.minecraft.net/en-us/eula) contempla strumenti e plugin, ma impone limiti alla distribuzione e all'uso di software e contenuti Mojang. Le [Usage Guidelines](https://www.minecraft.net/en-us/usage-guidelines) aggiungono condizioni di uso e presentazione del marchio. Queste fonti non sono un'autorizzazione specifica al progetto. Il [canale PixelmonMod su CurseForge](https://www.curseforge.com/minecraft/mc-mods/pixelmon/files/8042508) riporta All Rights Reserved. Richiedere chiarimento scritto per API, dati esportabili, client indipendente e distribuzione; eventuali diritti su Pokémon, nomi, immagini e audio devono essere chiariti separatamente con i titolari appropriati. L'autorizzazione del gestore del server non sostituisce quelle dei titolari. Nessun asset o codice proprietario va incorporato. Valutazione giuridica finale demandata al proprietario e al suo consulente.

## Pinning proposto, non validato

Baseline candidata: Minecraft **1.21.1**, NeoForge **21.1.248**, Pixelmon **9.4.3**; Java server **21**, vendor e patch da fissare prima di esecuzioni. Il [mirror ufficiale](https://pixelmonmod.com/mirror/core/1.21.1/) associa 1.21.1 e NeoForge 21.1.248 a Pixelmon 9.4.4, chiamandola stable; il [canale di distribuzione del produttore](https://www.curseforge.com/minecraft/mc-mods/pixelmon/files/all) distingue 9.4.3 release e 9.4.4 beta. Questa incongruenza va risolta prima di bloccare gli artefatti: il terzetto proposto non è certificato compatibile. Le [note ufficiali](https://pixelmonmod.com/wiki/Version_History/1.21.1) sono un ulteriore riferimento per la verifica.

Registrare in futuro URL esatto dell'artefatto autorizzato, versione, SHA-256, licenza, dipendenze, configurazione e datapack; niente dipendenze latest o aggiornamenti automatici. Fissare anche Xcode/SDK iOS approvati in P0, target iOS e revisione del protocollo proprio (proposta v1). Non inventare questi valori qui. Tenere l'adattatore Pixelmon separato dal contratto pubblico; richiedere nuove verifiche a ogni aggiornamento.

## Rischi e prossimi criteri di verifica

| Rischio | Gravità | Condizione per avanzare |
|---|---|---|
| Mancanza autorizzazione dati/contenuti/client | Bloccante | Risposta scritta dei titolari e revisione dei termini |
| Login Minecraft non autorizzato o non documentato | Bloccante per accesso diretto | Percorso ufficiale approvato e account di prova autorizzati |
| API dipendente da giocatore connesso | Alta | Conferma del maintainer e prova su server isolato autorizzato |
| Disallineamento release/Javadoc | Alta | Artefatti e API esatte fissati; verifica contratti |
| Desync, replay, abuso comandi, dati personali | Alta | Modello permessi, limiti, revoca e prove negative |
| Capacità e latenza ignote | Aperta | Misure reali con carico e hardware dichiarati |

Test futuri, soggetti a nuova autorizzazione di implementazione: avvio server isolato con versioni fissate; handshake e rifiuto versione/canale incompatibile; stabilità registri dopo riavvio; lettura API con e senza giocatore connesso; rifiuto sessioni scadute e operazioni non autorizzate; riconnessione con snapshot; assenza di doppie azioni dopo retry. Solo dopo, misurare latenza, memoria e throughput specificando strumenti, durata e carico. Nessuno di questi test è stato eseguito in R-001.

## Domande e handoff al proprietario

1. È sufficiente una companion app di consultazione, oppure serve presenza e gameplay completi senza client ufficiale? La seconda richiesta cambia radicalmente la fattibilità.
2. Quale server controllato e quale insieme minimo di funzioni sono autorizzati per un futuro esperimento?
3. Chi ottiene chiarimenti scritti da Pixelmon e dai titolari dei contenuti, e conferma i vincoli Minecraft/Microsoft?
4. È accettabile associare l'app tramite una sessione di gioco autorizzata? Quale percorso ufficiale di autenticazione può usare il progetto?
5. Confermare release stabile, Javadoc corrispondenti e supporto alle API senza client moddato prima di implementare.

Esito: ricerca consegnata; bridge circoscritto raccomandato per ulteriore valutazione. Nessuna promessa di interoperabilità o prestazione. Non sono state intraprese azioni ristrette; nessuna richiesta di installazione, pubblicazione o accesso produzione è necessaria per questa consegna.
