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
            do { _ = try await AuthClient(transport: fake).minecraft("synthetic"); XCTFail("Expected failure") }
            catch { XCTAssertEqual(error as? AuthError, .xsts(code)) }
        }
    }
    func testNoEntitlement() async {
        let fake = Fake(Array(chain[1...3]) + [reply(#"{"items":[]}"#)])
        do { _ = try await AuthClient(transport: fake).minecraft("synthetic"); XCTFail("Expected failure") }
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
