# M2-002 — flusso launcher (proposta da validare)

P0 approvato secondo la nota M2-001 ereditata. Implementazione Swift originale;
nessuna modifica Entra richiesta, nessun runtime Java o claim di prestazioni.

## Flusso finale

- GET https://login.microsoftonline.com/consumers/oauth2/v2.0/authorize:
  response_type=code, client_id da POKECUBE_ENTRA_CLIENT_ID,
  scope=XboxLive.signin offline_access, state, PKCE S256.
- Redirect predefinito: https://login.microsoftonline.com/common/oauth2/nativeclient.
  Parser puro: controlla URL, state, duplicati e frammenti; restituisce code oppure
  errore tipizzato. Il chiamante conserva e consuma state/verifier una sola volta.
- POST https://login.microsoftonline.com/consumers/oauth2/v2.0/token form encoded:
  client_id, scope, redirect_uri; grant_type=authorization_code con code e
  code_verifier opzionale, oppure grant_type=refresh_token con refresh_token.
  Restituisce access token e refresh token opzionale (anche ruotato) solo in memoria.
- POST https://user.auth.xboxlive.com/user/authenticate: AuthMethod RPS,
  SiteName user.auth.xboxlive.com, RpsTicket d=<access token>,
  RelyingParty http://auth.xboxlive.com, TokenType JWT.
- POST https://xsts.auth.xboxlive.com/xsts/authorize: SandboxId RETAIL,
  UserTokens [XBL token], RelyingParty rp://api.minecraftservices.com/, TokenType JWT.
- POST https://api.minecraftservices.com/authentication/login_with_xbox:
  identityToken XBL3.0 x=<uhs>;<XSTS token>.
- GET https://api.minecraftservices.com/minecraft/profile con Bearer Minecraft:
  id 32 hex e name non vuoto. Output: solo primi otto caratteri UUID.
- EXTRA opzionale: GET https://api.minecraftservices.com/entitlements/mcstore,
  checkEntitlements=true richiede game_minecraft. Non richiesto dal live harness.
  Device flow precedente resta alternativa nella libreria, con test sintetici;
  non richiede configurazione Entra per compilazione/test e non viene usato dal CLI.

## Errori e protezioni

| Condizione | Risultato |
|---|---|
| invalid_grant | invalidGrant (token scaduto/revocato o grant invalido) |
| access_denied | denied |
| altro errore OAuth | oauth, nessuna descrizione remota |
| XErr 2148916233 | noAccount |
| XErr 2148916235 | bannedOrUnavailableRegion |
| XErr 2148916238 | familyRequired |
| altri XErr | unknown |
| profile 404 | noJavaProfile |
| profile 401 | http(401) |
| JSON invalido/campi mancanti | malformed |
| body oltre 256 KiB | oversized |
| 429/5xx | massimo tre retry, backoff con jitter e Retry-After |

XErr resta disponibile come numero in AuthError.xsts; XboxFailure ne fornisce
la classificazione. Retry-After secondi/data HTTP: massimo 60 s; header invalido
oppure superiore al limite termina il retry. Timeout richiesta 30 s, risorsa 60 s.
Sessione ephemeral, niente cache/cookie, redirect HTTP rifiutati, TLS di sistema.
Nessun token persistito. add-mask viene emesso solo nel protocollo Actions;
il CLI non stampa body o descrizioni remote. Nessuna garanzia di azzeramento delle
String Swift in memoria. Nessuna UI/webview implementata.

## Handoff owner: CI e live opzionale

1. Revisionare e pubblicare personalmente queste modifiche; nessun commit/push
   o dispatch è stato eseguito dall'agente. Verificare quota/costi prima del run.
2. Avviare Actions ? M2 manual login ? Run workflow sulla revisione approvata.
   Senza secret, test offline e build devono passare; il live viene saltato con notice.
3. Solo per il live: il refresh token è una credenziale OAuth che consente di
   ottenere nuovi access token senza un nuovo login. Usare un token ottenuto dal
   proprio launcher autorizzato per lo stesso client/account e offline_access.
   Non inserirlo in chat, argomenti CLI, file o codice.
4. Settings ? Secrets and variables ? Actions ? New repository secret:
   POKECUBE_REFRESH_TOKEN e POKECUBE_ENTRA_CLIENT_ID. Entrambi sono opzionali;
   nessuno è stato creato dall'agente. Non occorre cambiare la registrazione Entra.
5. Ripetere il dispatch. Il CLI legge --refresh-token-env POKECUBE_REFRESH_TOKEN,
   esegue refresh ? XBL ? XSTS ? Minecraft ? profile. Atteso profile ok: 8 hex.
   Il token ruotato non viene salvato: non usare il run come archivio credenziali.
6. Dopo il test eliminare i secret dal repository; questo NON revoca il token.
   Revocare il consenso dell'app dalle autorizzazioni dell'account Microsoft e
   usare la funzione di disconnessione globale nelle impostazioni di sicurezza.
   La propagazione può non essere immediata; verificare che un successivo refresh
   venga rifiutato. Potrebbe essere necessario autorizzare nuovamente il launcher.
7. Annotare URL run, SHA, versione Swift/Xcode, exit code e risultati reali.

## Evidenza e limiti

Windows PowerShell: Get-Command swift -ErrorAction SilentlyContinue non restituisce
un eseguibile; nessuna compilazione/test Swift eseguiti localmente. Revisione
statica del codice. git diff --check iniziale exit 1 per riga vuota EOF, corretta.
I test sintetici coprono grant/refresh, OAuth errors, RFC7636 appendix B,
authorize/nativeclient, state errato/error/code mancante, XBL/XSTS, XErr,
Minecraft/profile 200/404/401, JSON malformato, dimensione body e Retry-After.
Nessuna rete nei test. Il run precedente M2-001 (16 test verdi) non valida M2-002.
Accettazione M2-002 ancora pendente: serve un vero run CI della nuova revisione.
Live, compatibilità account e policy Microsoft/Xbox non ancora verificati.
Reflection, class loading, JNI e AOT/interprete non coinvolti in questo task.

## Evidenza CI (lead) â€” M2-002
Run https://github.com/AndreaLestingi/PokeCubeMobile/actions/runs/50399498990 (main, 4624bd3, macos-15): job success; annotazione `Tests run=20; failed=0; swift exit=0` (8 M1 + 12 auth). Login dal vivo NON eseguito.
