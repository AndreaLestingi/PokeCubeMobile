import XCTest
import Foundation
@testable import PokeCubeAuth

final class Fake: HTTPTransport {
    var replies: [Reply]
    var requests: [URLRequest] = []
    init(_ replies: [Reply]) { self.replies = replies }
    func send(_ request: URLRequest) async throws -> Reply {
        requests.append(request)
        guard !replies.isEmpty else { throw AuthError.transport }
        return replies.removeFirst()
    }
}
final class AuthTests: XCTestCase {
    func reply(_ text: String, _ status: Int = 200) -> Reply { Reply(status: status, data: Data(text.utf8)) }
    var device: Reply { reply(#"{"device_code":"synthetic","user_code":"ABCD-EFGH","expires_in":900,"interval":5}"#) }
    var chain: [Reply] { [
        reply(#"{"access_token":"synthetic-ms"}"#),
        reply(#"{"Token":"synthetic-xbox"}"#),
        reply(#"{"Token":"synthetic-xsts","DisplayClaims":{"xui":[{"uhs":"synthetic-hash"}]}}"#),
        reply(#"{"access_token":"synthetic-mc"}"#),
        reply(#"{"items":[{"name":"game_minecraft"}]}"#),
        reply(#"{"id":"0123456789abcdef0123456789abcdef","name":"Synthetic"}"#)
    ] }
    func testPKCEVector() throws {
        XCTAssertEqual(PKCE.challenge("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"), "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        XCTAssertEqual(try PKCE.random().count, 43)
        let redirect = try XCTUnwrap(URL(string: "example://callback"))
        let good = try XCTUnwrap(URL(string: "example://callback?state=s&code=c"))
        XCTAssertEqual(try PKCE.parse(good, redirect: redirect, state: "s"), "c")
        XCTAssertThrowsError(try PKCE.parse(good, redirect: redirect, state: "wrong"))
        let duplicate = try XCTUnwrap(URL(string: "example://callback?state=s&state=s&code=c"))
        XCTAssertThrowsError(try PKCE.parse(duplicate, redirect: redirect, state: "s"))
        let url = try PKCE.authorizationURL(clientID: "synthetic", redirect: redirect.absoluteString, state: "s", verifier: "v")
        XCTAssertTrue(url.absoluteString.contains("code_challenge_method=S256"))
    }
    func testPendingSlowDownAndSuccess() async throws {
        let fake = Fake([device, reply(#"{"error":"authorization_pending"}"#, 400),
                         reply(#"{"error":"slow_down"}"#, 400)] + chain)
        var delays: [Double] = []
        var masks: [String] = []
        let client = AuthClient(transport: fake, mask: { masks.append($0) }, sleep: { delays.append($0) })
        let result = try await client.login(clientID: "synthetic", showCode: { _ in })
        XCTAssertEqual(result, "01234567")
        XCTAssertEqual(delays, [5, 5, 10])
        XCTAssertTrue(masks.contains("synthetic-mc"))
        XCTAssertEqual(fake.requests.count, 9)
        XCTAssertTrue(fake.requests.allSatisfy { $0.url?.scheme == "https" })
    }
    func testTerminalErrors() async {
        for (code, expected) in [("expired_token", AuthError.expired), ("access_denied", .denied), ("authorization_declined", .denied)] {
            let fake = Fake([device, reply("{\"error\":\"" + code + "\"}", 400)])
            do {
                _ = try await AuthClient(transport: fake, sleep: { _ in }).login(clientID: "synthetic", showCode: { _ in })
                XCTFail("Expected failure")
            } catch { XCTAssertEqual(error as? AuthError, expected) }
            XCTAssertEqual(fake.requests.count, 2)
        }
    }
    func testXSTSErrors() async {
        for code in [Int64(2148916233), 2148916238, 2148916227, 2148916235, 2148916236, 2148916237] {
            let fake = Fake([chain[1], reply("{\"XErr\":" + String(code) + "}", 401)])
            do { _ = try await AuthClient(transport: fake).minecraft("synthetic", checkEntitlements: true); XCTFail("Expected failure") }
            catch { XCTAssertEqual(error as? AuthError, .xsts(code)) }
        }
    }
    func testNoEntitlement() async {
        let fake = Fake(Array(chain[1...3]) + [reply(#"{"items":[]}"#)])
        do { _ = try await AuthClient(transport: fake).minecraft("synthetic", checkEntitlements: true); XCTFail("Expected failure") }
        catch { XCTAssertEqual(error as? AuthError, .noEntitlement) }
        XCTAssertEqual(fake.requests.count, 4)
    }
    func testMalformedAndOversized() {
        XCTAssertThrowsError(try AuthClient.object(reply("{"))) { XCTAssertEqual($0 as? AuthError, .malformed) }
        XCTAssertThrowsError(try AuthClient.object(Reply(status: 200, data: Data(repeating: 0, count: SecureTransport.limit + 1)))) {
            XCTAssertEqual($0 as? AuthError, .oversized)
        }
    }
    func testRetryAfter() async throws {
        let fake = Fake([Reply(status: 429, data: Data(), retryAfter: "7"), reply("{}")])
        var waits: [Double] = []
        let client = AuthClient(transport: fake, sleep: { waits.append($0) })
        _ = try await client.exchange(client.request("https://example.invalid"))
        XCTAssertEqual(waits, [7])
    }
    func testLocalExpiry() async {
        var time = Date(timeIntervalSince1970: 0)
        let fake = Fake([device])
        let client = AuthClient(transport: fake, now: { time }, sleep: { _ in time += 901 })
        do { _ = try await client.login(clientID: "synthetic", showCode: { _ in }); XCTFail("Expected failure") }
        catch { XCTAssertEqual(error as? AuthError, .expired) }
        XCTAssertEqual(fake.requests.count, 1)
    }
}


extension AuthTests {
    func testNativeRedirectAndAuthorization() throws {
        let url = try PKCE.authorizationURL(clientID: "synthetic", state: "state", verifier: "verifier")
        let parts = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let fields = Dictionary(uniqueKeysWithValues: (parts.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(fields["redirect_uri"], AuthClient.nativeRedirect)
        XCTAssertEqual(fields["scope"], "XboxLive.signin offline_access")
        XCTAssertEqual(fields["state"], "state")
        XCTAssertEqual(parts.host, "login.microsoftonline.com")
        XCTAssertEqual(try PKCE.parse(URL(string: AuthClient.nativeRedirect + "?state=s&code=c")!, state: "s"), "c")
        for query in ["state=wrong&code=c", "state=s&error=access_denied", "state=s", "state=s&code="] {
            XCTAssertThrowsError(try PKCE.parse(URL(string: AuthClient.nativeRedirect + "?" + query)!, state: "s"))
        }
    }
    func testTokenGrants() async throws {
        let fake = Fake([reply(#"{"access_token":"access","refresh_token":"rotated"}"#), reply(#"{"access_token":"access"}"#)])
        let client = AuthClient(transport: fake)
        let refreshed = try await client.refresh(clientID: "synthetic", refreshToken: "a+b&c")
        XCTAssertEqual(refreshed.refreshToken, "rotated")
        let exchanged = try await client.authorizationCode(clientID: "synthetic", code: "code", verifier: "verifier")
        XCTAssertEqual(exchanged.accessToken, "access")
        let bodies = fake.requests.map { String(data: $0.httpBody!, encoding: .utf8)! }
        XCTAssertTrue(bodies[0].contains("refresh_token=a%2Bb%26c"))
        XCTAssertTrue(bodies[0].contains("grant_type=refresh_token"))
        XCTAssertTrue(bodies[1].contains("grant_type=authorization_code"))
        XCTAssertTrue(bodies[1].contains("code_verifier=verifier"))
        XCTAssertTrue(bodies.allSatisfy { $0.contains("scope=XboxLive.signin%20offline_access") })
        XCTAssertTrue(fake.requests.allSatisfy { $0.url?.absoluteString == AuthClient.microsoft + "/token" })
    }
    func testTokenFailures() async {
        for (body, status, expected) in [(#"{"error":"invalid_grant","error_description":"sensitive"}"#, 400, AuthError.invalidGrant), (#"{"error":"unknown"}"#, 400, .oauth), ("{}", 200, .malformed), ("{", 200, .malformed)] {
            do {
                _ = try await AuthClient(transport: Fake([reply(body, status)])).refresh(clientID: "synthetic", refreshToken: "synthetic")
                XCTFail("Expected failure")
            } catch { XCTAssertEqual(error as? AuthError, expected) }
        }
    }
    func testProfileWithoutEntitlements() async throws {
        let fake = Fake(Array(chain[1...3]) + [chain[5]])
        let result = try await AuthClient(transport: fake).minecraft("synthetic")
        XCTAssertEqual(result, "01234567")
        XCTAssertEqual(fake.requests.count, 4)
        for (status, expected) in [(404, AuthError.noJavaProfile), (401, .http(401))] {
            do {
                _ = try await AuthClient(transport: Fake(Array(chain[1...3]) + [reply("", status)])).minecraft("synthetic")
                XCTFail("Expected failure")
            } catch { XCTAssertEqual(error as? AuthError, expected) }
        }
        XCTAssertEqual(XboxFailure(code: 2148916233), .noAccount)
        XCTAssertEqual(XboxFailure(code: 2148916235), .bannedOrUnavailableRegion)
        XCTAssertEqual(XboxFailure(code: 2148916238), .familyRequired)
        XCTAssertEqual(XboxFailure(code: 1), .unknown)
    }
}
