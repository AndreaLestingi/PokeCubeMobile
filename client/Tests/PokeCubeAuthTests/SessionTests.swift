import XCTest
import Foundation
@testable import PokeCubeAuth

final class SessionTests: XCTestCase {
    let profileID = "0123456789abcdef0123456789abcdef"
    func reply(_ text: String, _ status: Int) -> Reply { Reply(status: status, data: Data(text.utf8)) }

    func testJoinRequestShapeAndSuccess() async throws {
        let fake = Fake([Reply(status: 204, data: Data())])
        var masks: [String] = []
        let client = AuthClient(transport: fake, mask: { masks.append($0) }, sleep: { _ in })
        try await client.joinServer(accessToken: "synthetic-mc", profileID: profileID, serverHash: "-7c9d5b0044c130109a5d7b5fb5c317c02b4e28c1")
        XCTAssertEqual(fake.requests.count, 1)
        let request = try XCTUnwrap(fake.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "https://sessionserver.mojang.com/session/minecraft/join")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: String])
        XCTAssertEqual(body, ["accessToken": "synthetic-mc", "selectedProfile": profileID,
                              "serverId": "-7c9d5b0044c130109a5d7b5fb5c317c02b4e28c1"])
        XCTAssertTrue(masks.contains("synthetic-mc"))
    }
    func testJoinErrorsAreTyped() async {
        let cases: [(Reply, SessionJoinError)] = [
            (reply(#"{"error":"InsufficientPrivilegesException","errorMessage":"sensitive"}"#, 403), .insufficientPrivileges),
            (reply(#"{"error":"UserBannedException"}"#, 403), .banned),
            (reply(#"{"error":"ForbiddenOperationException"}"#, 403), .forbidden),
            (reply("", 401), .forbidden),
            (reply("not json", 400), .http(400)),
        ]
        for (response, expected) in cases {
            do {
                try await AuthClient(transport: Fake([response]), sleep: { _ in })
                    .joinServer(accessToken: "t", profileID: profileID, serverHash: "1")
                XCTFail("expected \(expected)")
            } catch { XCTAssertEqual(error as? SessionJoinError, expected) }
        }
    }
    func testJoinRejectsInvalidInputWithoutNetwork() async {
        for (id, hash) in [("01234567-89ab-cdef-0123-456789abcdef", "1"), (profileID, "zz"), (profileID, ""),
                           (profileID, String(repeating: "a", count: 41))] {
            let fake = Fake([])
            do {
                try await AuthClient(transport: fake).joinServer(accessToken: "t", profileID: id, serverHash: hash)
                XCTFail("expected invalid input")
            } catch { XCTAssertEqual(error as? SessionJoinError, .invalidInput) }
            XCTAssertEqual(fake.requests.count, 0)
        }
    }
    func testMinecraftSessionKeepsFullProfileInMemory() async throws {
        let replies = [reply(#"{"Token":"synthetic-xbox"}"#, 200),
                       reply(#"{"Token":"synthetic-xsts","DisplayClaims":{"xui":[{"uhs":"synthetic-hash"}]}}"#, 200),
                       reply(#"{"access_token":"synthetic-mc"}"#, 200),
                       reply(#"{"id":"0123456789ABCDEF0123456789abcdef","name":"Synthetic_1"}"#, 200)]
        let session = try await AuthClient(transport: Fake(replies)).minecraftSession("synthetic")
        XCTAssertEqual(session.accessToken, "synthetic-mc")
        XCTAssertEqual(session.profileID, profileID)
        XCTAssertEqual(session.shortID, "01234567")
        XCTAssertEqual(session.uuid?.uuidString.lowercased(), "01234567-89ab-cdef-0123-456789abcdef")
        XCTAssertTrue(session.hasValidName)
        XCTAssertFalse(MinecraftSession(accessToken: "t", profileID: profileID, name: "bad name!").hasValidName)
        XCTAssertFalse(MinecraftSession(accessToken: "t", profileID: profileID, name: String(repeating: "a", count: 17)).hasValidName)
    }
}
