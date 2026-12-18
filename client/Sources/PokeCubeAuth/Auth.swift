import Foundation
import CryptoKit
import Security

public enum AuthError: Error, Equatable {
    case malformed, oversized, transport, expired, denied, noEntitlement, invalidRedirect
    case http(Int), xsts(Int64)
    case invalidGrant, oauth, noJavaProfile
}
public enum XboxFailure: Equatable {
    case noAccount, bannedOrUnavailableRegion, familyRequired, unknown
    public init(code: Int64) {
        switch code {
        case 2148916233: self = .noAccount
        case 2148916235: self = .bannedOrUnavailableRegion
        case 2148916238: self = .familyRequired
        default: self = .unknown
        }
    }
}
public struct OAuthTokens {
    public let accessToken: String
    public let refreshToken: String?
}
public struct Reply {
    public let status: Int
    public let data: Data
    public let retryAfter: String?
    public init(status: Int, data: Data, retryAfter: String? = nil) {
        self.status = status; self.data = data; self.retryAfter = retryAfter
    }
}
public protocol HTTPTransport { func send(_ request: URLRequest) async throws -> Reply }
public final class SecureTransport: NSObject, HTTPTransport, URLSessionTaskDelegate {
    public static let limit = 262144
    public override init() {}
    public func urlSession(_ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    public func send(_ request: URLRequest) async throws -> Reply {
        guard request.url?.scheme == "https" else { throw AuthError.transport }
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil; config.httpCookieStorage = nil
        config.timeoutIntervalForRequest = 30; config.timeoutIntervalForResource = 60
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else { throw AuthError.transport }
            var data = Data()
            for try await byte in bytes {
                guard data.count < Self.limit else { throw AuthError.oversized }
                data.append(byte)
            }
            return Reply(status: http.statusCode, data: data, retryAfter: http.value(forHTTPHeaderField: "Retry-After"))
        } catch let error as AuthError { throw error }
        catch { throw AuthError.transport }
    }
}
public struct PKCE {
    public static func random() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { throw AuthError.transport }
        return base64(Data(bytes))
    }
    static func base64(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    public static func challenge(_ verifier: String) -> String { base64(Data(SHA256.hash(data: Data(verifier.utf8)))) }
    public static func authorizationURL(clientID: String, redirect: String = AuthClient.nativeRedirect, state: String, verifier: String) throws -> URL {
        var parts = URLComponents(string: AuthClient.microsoft + "/authorize")
        parts?.queryItems = ["client_id": clientID, "redirect_uri": redirect, "state": state,
            "response_type": "code", "scope": AuthClient.scope, "code_challenge_method": "S256",
            "code_challenge": challenge(verifier)].map { URLQueryItem(name: $0.key, value: $0.value) }
        guard !state.isEmpty, let url = parts?.url else { throw AuthError.invalidRedirect }
        return url
    }
    public static func parse(_ callback: URL, redirect: URL = URL(string: AuthClient.nativeRedirect)!, state: String) throws -> String {
        guard var parts = URLComponents(url: callback, resolvingAgainstBaseURL: false),
              callback.fragment == nil, !state.isEmpty else { throw AuthError.invalidRedirect }
        let items = parts.queryItems ?? []
        parts.query = nil
        guard parts.url == redirect, Set(items.map(\.name)).count == items.count,
              items.first(where: { $0.name == "state" })?.value == state else { throw AuthError.invalidRedirect }
        if items.contains(where: { $0.name == "error" }) { throw AuthError.denied }
        guard let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty else { throw AuthError.invalidRedirect }
        return code
    }
}
public final class AuthClient {
    public static let nativeRedirect = "https://login.microsoftonline.com/common/oauth2/nativeclient"
    public static let scope = "XboxLive.signin offline_access"
    public static let microsoft = "https://login.microsoftonline.com/consumers/oauth2/v2.0"
    let transport: HTTPTransport
    let mask: (String) -> Void
    let sleep: (Double) async throws -> Void
    let now: () -> Date
    public init(transport: HTTPTransport, mask: @escaping (String) -> Void = { _ in },
                now: @escaping () -> Date = Date.init,
                sleep: @escaping (Double) async throws -> Void = { try await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }) {
        self.transport = transport; self.mask = mask; self.now = now; self.sleep = sleep
    }
    static func object(_ reply: Reply) throws -> [String: Any] {
        guard reply.data.count <= SecureTransport.limit else { throw AuthError.oversized }
        guard let object = try? JSONSerialization.jsonObject(with: reply.data) as? [String: Any] else { throw AuthError.malformed }
        return object
    }
    func string(_ object: [String: Any], _ key: String) throws -> String {
        guard let value = object[key] as? String, !value.isEmpty else { throw AuthError.malformed }
        return value
    }
    func request(_ endpoint: String, _ body: [String: Any]? = nil, form: Bool = false, bearer: String? = nil) throws -> URLRequest {
        guard let url = URL(string: endpoint), url.scheme == "https" else { throw AuthError.transport }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let bearer { request.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization") }
        if let body {
            request.httpMethod = "POST"
            if form {
                let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
                request.httpBody = Data(body.sorted(by: { $0.key < $1.key }).map {
                    ($0.key.addingPercentEncoding(withAllowedCharacters: allowed) ?? "") + "=" +
                    (String(describing: $0.value).addingPercentEncoding(withAllowedCharacters: allowed) ?? "")
                }.joined(separator: "&").utf8)
                request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            } else {
                request.httpBody = try JSONSerialization.data(withJSONObject: body)
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }
        }
        return request
    }
    func exchange(_ request: URLRequest) async throws -> Reply {
        for attempt in 0...3 {
            let reply = try await transport.send(request)
            guard reply.data.count <= SecureTransport.limit else { throw AuthError.oversized }
            if reply.status != 429 && reply.status < 500 { return reply }
            guard attempt < 3 else { throw AuthError.http(reply.status) }
            var delay = pow(2.0, Double(attempt)) + Double.random(in: 0...1)
            if let header = reply.retryAfter {
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss z"
                let seconds = Double(header) ?? formatter.date(from: header)?.timeIntervalSince(now())
                guard let seconds, seconds.isFinite, seconds <= 60 else { throw AuthError.http(reply.status) }
                delay = max(delay, seconds)
            }
            try await sleep(delay)
        }
        throw AuthError.transport
    }
    func checked(_ request: URLRequest) async throws -> [String: Any] {
        let reply = try await exchange(request)
        let object = try Self.object(reply)
        guard (200...299).contains(reply.status) else {
            if let code = object["XErr"] as? NSNumber { throw AuthError.xsts(code.int64Value) }
            throw AuthError.http(reply.status)
        }
        return object
    }
    public func authorizationCode(clientID: String, code: String, verifier: String? = nil) async throws -> OAuthTokens {
        var fields = ["grant_type": "authorization_code", "code": code]
        if let verifier { fields["code_verifier"] = verifier; mask(verifier) }
        mask(code)
        return try await tokens(clientID: clientID, fields: fields)
    }
    public func refresh(clientID: String, refreshToken: String) async throws -> OAuthTokens {
        mask(refreshToken)
        return try await tokens(clientID: clientID, fields: ["grant_type": "refresh_token", "refresh_token": refreshToken])
    }
    private func tokens(clientID: String, fields: [String: String]) async throws -> OAuthTokens {
        var body = fields
        body["client_id"] = clientID; body["scope"] = Self.scope
        body["redirect_uri"] = Self.nativeRedirect
        let reply = try await exchange(request(Self.microsoft + "/token", body, form: true))
        let object = try Self.object(reply)
        if object["error"] != nil || reply.status != 200 {
            switch object["error"] as? String {
            case "invalid_grant": throw AuthError.invalidGrant
            case "access_denied": throw AuthError.denied
            default: throw AuthError.oauth
            }
        }
        let access = try string(object, "access_token"); mask(access)
        var refresh: String?
        if object["refresh_token"] != nil { refresh = try string(object, "refresh_token"); mask(refresh!) }
        return OAuthTokens(accessToken: access, refreshToken: refresh)
    }
    public func login(clientID: String, showCode: (String) -> Void) async throws -> String {
        let started = now()
        let device = try await checked(request(Self.microsoft + "/devicecode", ["client_id": clientID, "scope": "XboxLive.signin"], form: true))
        let code = try string(device, "device_code"); mask(code)
        let userCode = try string(device, "user_code")
        guard userCode.range(of: "^[A-Z0-9-]{4,16}$", options: .regularExpression) != nil,
              let expiry = device["expires_in"] as? Double, expiry > 0, expiry <= 900,
              let interval = (device["interval"] ?? 5) as? Double, interval > 0, interval <= 900 else { throw AuthError.malformed }
        showCode(userCode)
        var wait = interval
        let deadline = started.addingTimeInterval(expiry)
        while now() < deadline {
            try await sleep(wait)
            guard now() < deadline else { throw AuthError.expired }
            let reply = try await exchange(request(Self.microsoft + "/token",
                ["client_id": clientID, "device_code": code, "grant_type": "urn:ietf:params:oauth:grant-type:device_code"], form: true))
            let object = try Self.object(reply)
            if reply.status == 200 {
                let token = try string(object, "access_token"); mask(token)
                return try await minecraft(token, checkEntitlements: true)
            }
            switch object["error"] as? String {
            case "authorization_pending": continue
            case "slow_down": wait += 5
            case "expired_token": throw AuthError.expired
            case "access_denied", "authorization_declined": throw AuthError.denied
            default: throw AuthError.http(reply.status)
            }
        }
        throw AuthError.expired
    }
    public func minecraft(_ microsoftToken: String, checkEntitlements: Bool = false) async throws -> String {
        try await minecraftSession(microsoftToken, checkEntitlements: checkEntitlements).shortID
    }
    /// Full session for server joins. The access token stays in memory only.
    public func minecraftSession(_ microsoftToken: String, checkEntitlements: Bool = false) async throws -> MinecraftSession {
        let xbox = try await checked(request("https://user.auth.xboxlive.com/user/authenticate",
            ["Properties": ["AuthMethod": "RPS", "SiteName": "user.auth.xboxlive.com", "RpsTicket": "d=" + microsoftToken],
             "RelyingParty": "http://auth.xboxlive.com", "TokenType": "JWT"]))
        let xboxToken = try string(xbox, "Token"); mask(xboxToken)
        let xsts = try await checked(request("https://xsts.auth.xboxlive.com/xsts/authorize",
            ["Properties": ["SandboxId": "RETAIL", "UserTokens": [xboxToken]],
             "RelyingParty": "rp://api.minecraftservices.com/", "TokenType": "JWT"]))
        let xstsToken = try string(xsts, "Token"); mask(xstsToken)
        guard let claims = xsts["DisplayClaims"] as? [String: Any],
              let users = claims["xui"] as? [[String: Any]], let user = users.first else { throw AuthError.malformed }
        let hash = try string(user, "uhs"); mask(hash)
        let identity = "XBL3.0 x=" + hash + ";" + xstsToken; mask(identity)
        let mc = try await checked(request("https://api.minecraftservices.com/authentication/login_with_xbox", ["identityToken": identity]))
        let token = try string(mc, "access_token"); mask(token)
        if checkEntitlements {
        let entitlements = try await checked(request("https://api.minecraftservices.com/entitlements/mcstore", bearer: token))
        guard let items = entitlements["items"] as? [[String: Any]] else { throw AuthError.malformed }
        guard items.contains(where: { ($0["name"] as? String) == "game_minecraft" }) else { throw AuthError.noEntitlement }
        }
        let profileReply = try await exchange(request("https://api.minecraftservices.com/minecraft/profile", bearer: token))
        if profileReply.status == 404 { throw AuthError.noJavaProfile }
        guard profileReply.status == 200 else { throw AuthError.http(profileReply.status) }
        let profile = try Self.object(profileReply)
        let id = try string(profile, "id")
        let name = try string(profile, "name")
        guard id.range(of: "^[a-fA-F0-9]{32}$", options: .regularExpression) != nil else { throw AuthError.malformed }
        return MinecraftSession(accessToken: token, profileID: id.lowercased(), name: name)
    }
}
