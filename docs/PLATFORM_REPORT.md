# P0 — piattaforma (2026-12-18)

Stato: INCOMPLETO. Nessun Mac disponibile, nessuna build iOS verificata. Ricerca e proposte soltanto; nessun account, installazione, pagamento o collegamento remoto effettuato.

## Supporto e alternative

| Percorso | Possibilità e limiti | Costo indicativo USD |
|---|---|---|
| Windows x64, Swift/LLVM | Swift nativo per librerie/CLI Windows; richiede toolchain C++ e Windows SDK. Non include UIKit, SDK iOS, Xcode o simulatore Apple. Un target LLVM ARM64 non costituisce un toolchain iOS completo. | Toolchain gratuito; installazione da approvare |
| GitHub Actions macOS | Mac ospitato, Xcode e runtime secondo immagine. Build/test simulator batch; log, screenshot e xcresult come artifact. Non desktop remoto persistente né debug interattivo garantito. | Runner standard pubblico gratuito; privato dipende dalla quota/account. Fuori quota macOS $0.062/min: 20 minuti = $1.24, 10 prove = $12.40, esclusi artifact/IVA |
| MacinCloud | Mac fisico via RDP; Xcode preinstallato. Confermare versione/runtime e SSH prima dell'acquisto. Piani managed senza admin; Tailscale non presumibile. Debug LLDB/Xcode sul desktop remoto. | Da $1/h, minimo prepagato 25 ore ($25), oppure $4/giorno minimo 7 giorni ($28); refill automatico. Managed da $25/mese, possibile trial 24h condizionato |
| AWS EC2 Mac | Mac dedicato, SSH e desktop remoto configurabile; Xcode/runtime da verificare sulla AMI. Log via SCP; debug sul Mac. Nessun accesso diretto garantito al telefono USB locale. | Minimo host 24h; totale = 24 × tariffa regionale + EBS + trasferimenti/IP. Tariffa regionale non verificata: preventivo obbligatorio, non assunto gratuito |
| Appetize | Servizio browser cloud, non simulatore locale Windows né sostituto della build Xcode. | Free: 30 min/mese, 2 dispositivi attivi |
| Corellium | Virtualizzazione ARM per ricerca, via browser/cloud o appliance. Non Xcode Simulator Windows; autorizzazioni e contratto da valutare separatamente. | Preventivo, non verificato |

Fonti ufficiali consultate il 2026-12-18:
- [Swift Windows](https://www.swift.org/install/windows/manual/): pagina indica Swift 6.4.4, MSVC v143/VS2022 e Windows SDK; versioni osservate online, non installate.
- [Swift piattaforme](https://www.swift.org/about/): sviluppo Apple sul Mac; applicazioni Windows sul Windows.
- [Xcode requisiti](https://developer.apple.com/xcode/system-requirements): tabella dinamica osservata con Xcode 27.3/macOS 26.6+. Baseline conservativa proposta Xcode 26.0/macOS 15.6+, da confermare sul provider, non validata.
- [Xcode 26 release notes](https://developer.apple.com/documentation/Xcode-Release-Notes/xcode-26-release-notes): requisito Mac/macOS 15.6+.
- [GitHub billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions): tariffe e gratuità runner standard pubblici; verificare quota residua prima di avviare. Non rendere pubblico il repository per ottenere gratuità senza decisione owner.
- [MacinCloud PAYG](https://www.macincloud.com/pages/payg.html), [piani](https://checkout.macincloud.com/select): prezzi iniziali, prepagato e restrizioni; non un preventivo vincolante.
- [AWS FAQ](https://aws.amazon.com/ec2/faqs/), [hardware Mac](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-mac-instances.html): host dedicato, minimo 24h. Richiedere preventivo per regione/tipo prima di allocare; arrestare l'istanza non equivale a rilasciare l'host.
- [Appetize prezzi](https://site.appetize.io/pricing), [Corellium FAQ](https://support.corellium.com/troubleshooting-faqs/general-faqs).

## Emulazione, licenze e firma

Il [Remote iOS Simulator Microsoft](https://learn.microsoft.com/en-us/dotnet/maui/ios/remote-simulator?view=net-maui-9.0) visualizza su Windows un simulatore eseguito sul Mac. Non prova emulazione nativa Windows. Nessun percorso Apple supportato per Xcode Simulator su Windows è documentato dalle fonti consultate.

Esiste una recente [affermazione giornalistica su vphone-windows](https://www.techradar.com/pro/open-source-project-lets-you-run-ios-on-windows-without-any-apple-hardware): non verificata qui con fonte primaria o esecuzione. Riferisce setup WSL e software Apple; non soddisfa i vincoli del task e non dimostra licenza, compatibilità Xcode o riproducibilità. Non scaricare firmware/SDK da mirror né aggirare controlli. Non confondere assenza di supporto ufficiale con prova che nessun esperimento esista.

Per simulator build/test non serve iscrizione a pagamento o certificato di distribuzione. Su dispositivo fisico servono provisioning, firma e pairing compatibili; un iPhone collegato al PC non diventa automaticamente disponibile sul Mac cloud. Per test personali esiste Personal Team con limiti e scadenza 7 giorni; distribuzione/TestFlight richiedono normalmente Apple Developer Program, [99 USD/anno](https://developer.apple.com/help/account/membership/program-enrollment). [Limiti account](https://developer.apple.com/help/account/basics/about-your-developer-account). Non caricare chiavi di firma nei repository/artifact; il primo P0 deve usare solo simulatore.

## Raccomandazione

Prima prova batch su runner macOS GitHub già disponibile, dopo approvazione owner su accesso/repository/budget. Stima iniziale 20 minuti, $0 se idoneo al gratuito, altrimenti $1.24 più storage/IVA. Se serve interazione Xcode, valutare MacinCloud con minimo $25 e conferma scritta di Xcode/runtime/SSH. AWS non raccomandato per una singola prova per minimo 24h e gestione necessaria. Non esiste un Mac personale da configurare.

P0 resta bloccato fino a build, installazione, launch, log Hello World, screenshot e test con exit code/versioni reali, seguiti dalla validazione owner. Nessuna implementazione prodotto autorizzata.
