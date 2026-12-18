# P0 Hello World — handoff owner

Solo prova originale della toolchain, nessuna implementazione prodotto.
Da Windows: revisionare e pubblicare personalmente il branch; rendere il workflow
disponibile nel default branch per workflow_dispatch, abilitare Actions e selezionare
Actions → P0 Hello iOS → Run workflow sul ref revisionato.
Prima del dispatch verificare quota gratuita e blocco della spesa nelle impostazioni
GitHub: il workflow non può leggere la quota dell'account. Se serve pagamento, fermarsi.
Nessun dispatch, push o autenticazione è stato effettuato dall'agente.

Il runner standard macos-15 usa Xcode 16.4 e runtime iOS 18.5 già presenti;
se mancano, fallisce senza scaricare SDK. DEVELOPER_DIR e xcode-select -p verificano
la selezione senza sudo o modifica globale. XcodeGen 2.44.1 viene estratto solo
nel workspace CI, non installato nel sistema. Il download è fissato alla release,
con hash registrato (non un checksum preventivamente verificato).
Il label del runner fissa la famiglia OS, non un'immagine immutabile.

Scaricare l'artefatto entro 7 giorni. Annotare in docs/P0-EVIDENCE.md URL run,
commit, image version, versioni effettive ed exit-codes.txt. Verificare che build,
launch e test abbiano exit 0, console.log contenga P0_HELLO_WORLD, screenshot.png
mostri Hello World e Hello.xcresult contenga il test UI riuscito. Conservare anche
i fallimenti; nessun retry automatico. Se un prerequisito fallisce gli artefatti
successivi possono mancare: non interpretarli come prove positive.
Il timeout o la perdita del runner possono impedire anche l'upload always().

L'app non è firmata ed è destinata solo al simulatore Apple sul runner macOS.
Non dimostra simulazione iOS locale su Windows, deploy device o debug remoto.
