# M2a — proposta login, non ancora validata

P0 approvato dall'owner in .team/DECISIONS.md. Solo login: nessun join,
NeoForge, asset, runtime Java o misura di prestazioni. Implementazione originale.
Nessun commit, push, dispatch, installazione o spesa eseguiti.

## Contratto e fonti

Fonti consultate il 2026-12-18:
- [Microsoft device flow](https://learn.microsoft.com/en-us/entra/identity-platform/v2-oauth2-device-code).
- [RFC 8628](https://www.rfc-editor.org/rfc/rfc8628): polling e slow_down.
- [RFC 7636](https://www.rfc-editor.org/rfc/rfc7636): S256 e vettore appendice B.
- [Minecraft Wiki](https://minecraft.wiki/w/Microsoft_authentication):
  descrizione comunitaria del protocollo, non una garanzia ufficiale di supporto.
  Nessun codice copiato. I dettagli Xbox/Minecraft richiedono conferma nel run reale.

Base Microsoft: https://login.microsoftonline.com/consumers/oauth2/v2.0
POST /devicecode: form client_id, scope=XboxLive.signin; risposta device_code,
user_code, verification_uri, expires_in, interval (default 5).
POST /token: form client_id, device_code,
grant_type=urn:ietf:params:oauth:grant-type:device_code; risposta access_token.
Nessun offline_access, refresh o client secret: non necessari per questa sessione.
GET /authorize: client_id, redirect_uri, response_type=code, scope,
state, code_challenge, code_challenge_method=S256. Solo costruzione URL e parsing
callback in questo task; scambio authorization code e UI iOS fuori scope.

| Endpoint HTTPS | Richiesta JSON / autorizzazione | Risposta utilizzata |
|---|---|---|
| user.auth.xboxlive.com/user/authenticate | Properties: AuthMethod=RPS, SiteName=user.auth.xboxlive.com, RpsTicket=d=ACCESS_TOKEN; RelyingParty=http://auth.xboxlive.com; TokenType=JWT | Token |
| xsts.auth.xboxlive.com/xsts/authorize | Properties: SandboxId=RETAIL, UserTokens=[Token]; RelyingParty=rp://api.minecraftservices.com/; TokenType=JWT | Token, DisplayClaims.xui[0].uhs |
| api.minecraftservices.com/authentication/login_with_xbox | identityToken=XBL3.0 x=UHS;XSTS_TOKEN | access_token |
| api.minecraftservices.com/entitlements/mcstore | GET, Bearer Minecraft token | items[].name, richiede game_minecraft |
| api.minecraftservices.com/minecraft/profile | GET, stesso Bearer | id (32 hex), name non vuoto |

Il relying party Xbox con prefisso http è un identificatore, non una richiesta HTTP.
Il profilo e l'entitlement entrambi validi costituiscono successo; non attestano
una licenza perpetua né la possibilità di entrare in un server.

| Errore | Comportamento |
|---|---|
| authorization_pending | attende ancora interval |
| slow_down | aggiunge 5 secondi permanentemente |
| expired_token / scadenza locale | termina expired |
| access_denied / authorization_declined | termina denied |
| XSTS 2148916233 | account Xbox assente |
| XSTS 2148916238 | account minore, requisiti famiglia |
| XSTS 2148916227 | ban Xbox |
| XSTS 2148916235 | restrizione geografica |
| XSTS 2148916236 / 2148916237 | verifica adulta richiesta |
| altri XErr | errore tipizzato con codice numerico, senza messaggio remoto |
| 401/403/404 | HTTP tipizzato; verificare account/allowlist/profilo |
| 429/5xx | massimo tre retry, backoff esponenziale e jitter |
| JSON invalido, campi mancanti, oltre 256 KiB | rifiuta risposta |

Retry-After supporta secondi e data HTTP. Se supera 60 secondi o è invalido
si termina senza retry; non si anticipa il retry richiesto. Errori di trasporto
terminano senza retry. Timeout richiesta 30 s, risorsa 60 s; job 20 minuti.
Il controllo scadenza avviene prima del polling; una richiesta già iniziata
può completarsi dopo la scadenza. Nessun rinnovo automatico.

## Sicurezza e limiti

Sessione ephemeral, niente cookie/cache persistenti, redirect HTTP rifiutati,
trust TLS di sistema. Token in memoria: nessuna promessa di azzeramento sicuro
delle copie String di Swift. Il callback mask registra device_code, token,
user hash e identityToken prima di ogni possibile output applicativo.
Il log applicativo non stampa mai risposte o descrizioni arbitrarie degli errori.
login-log.py inoltra add-mask direttamente ad Actions senza salvarlo; persiste
solo righe ammesse, poi grep impedisce upload di stringhe lunghe/JWT.
Il codice utente resta visibile per consentire il login: non condividere il run
durante la sessione. L'input workflow è un identificatore pubblico, non un secret:
GitHub può conservarlo nei metadati del dispatch. Non inserire mai un client secret.

PKCE genera 32 byte con SecRandomCopyBytes, SHA256 e base64url. Il chiamante
deve conservare verifier/state in memoria per una sola transazione e consumarli
una sola volta. Redirect esatto, state obbligatorio, parametri duplicati rifiutati.
Nessuna ASWebAuthenticationSession implementata. Nessuna interfaccia Java,
reflection, class-loading o JNI coinvolta.

## Handoff owner

1. Verificare quota gratuita e assenza di spese autorizzate prima di eseguire CI.
2. Entra: abilitare Allow public client flows e supporto account Microsoft
   personali; allowlist Mojang dichiarata già concessa dall'owner.
   Per iOS futuro registrare piattaforma mobile/desktop e redirect esatto scelto
   dall'app con relativo URL scheme; non usare un client secret.
3. Rivedere e pubblicare personalmente il branch. Il workflow M1 esistente
   esegue i test su push che modifica client/. M2 resta esclusivamente dispatch.
4. Rendere disponibile il workflow sul default branch dopo review, poi
   Actions → M2 manual login → Run workflow → branch revisionato → client_id.
5. Aprire lo step Browser login. Inserire il codice mostrato su
   https://microsoft.com/link dal proprio browser e autenticarsi con l'account
   personale proprietario di Minecraft Java. Non inviare token alla chat.
6. Successo atteso: test offline verdi, entitlement yes, profile ok: seguito da
   otto caratteri, job verde e solo artifact m2-login-sanitized.
7. Registrare URL run, SHA, versioni Swift/Xcode, exit code ed esito effettivo.
   Finché manca quel run, M2 NON accettato.

## Verifiche locali

Windows PowerShell; Swift e Python non trovati nel PATH tramite Get-Command.
Nessuna compilazione o esecuzione Swift dichiarata. Revisione statica manuale.
Fixture sintetiche XCTest: catena riuscita, pending/slow_down, scadenza,
rifiuto, XSTS, no-entitlement, JSON invalido, body sovradimensionato,
Retry-After, PKCE e callback. Nessuna rete nei test.
Primo tentativo di scrittura rifiutato dal parser JavaScript dello strumento:
nessun comando eseguito; ripetuto tramite apply_patch.
Comando finale e risultato git diff --check registrati nell'handoff.
Limiti aperti: compilazione Swift, disponibilità Xcode sul runner,
compatibilità effettiva device flow con l'app allowlisted e policy account,
trasporto URLSession e filtro Python ancora da eseguire su macOS.

## Evidenza CI (lead)
Run https://github.com/AndreaLestingi/PokeCubeMobile/actions/runs/50398842024 (main, b66f8cb, macos-15): `Tests run=16; failed=0; swift exit=0` (8 M1 + 8 auth). Login dal vivo NON ancora eseguito.
