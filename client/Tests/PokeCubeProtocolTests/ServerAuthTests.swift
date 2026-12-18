import XCTest
@testable import PokeCubeProtocol

final class ServerAuthTests: XCTestCase {
    /// Published Minecraft signed-hex examples (SHA-1 of the name only).
    func testServerHashPublishedVectors() {
        XCTAssertEqual(ServerHash.digest(of: Array("Notch".utf8)), "4ed1f46bbe04bc756bcb17c0c7ce3e4632f06a48")
        XCTAssertEqual(ServerHash.digest(of: Array("jeb_".utf8)), "-7c9d5b0044c130109a5d7b5fb5c317c02b4e28c1")
        XCTAssertEqual(ServerHash.digest(of: Array("simon".utf8)), "88e16a1019277b15d58faf0541e11910eb756f6")
    }
    func testSignedHexBoundaries() {
        XCTAssertEqual(ServerHash.signedHex([UInt8](repeating: 0, count: 20)), "0")
        XCTAssertEqual(ServerHash.signedHex([UInt8](repeating: 0xFF, count: 20)), "-1")
        XCTAssertEqual(ServerHash.signedHex([0x80] + [UInt8](repeating: 0, count: 19)), "-8" + String(repeating: "0", count: 39))
        XCTAssertEqual(ServerHash.signedHex([0x7F] + [UInt8](repeating: 0xFF, count: 19)), "7f" + String(repeating: "f", count: 38))
        XCTAssertEqual(ServerHash.signedHex([0x00, 0x00, 0x0A] + [UInt8](repeating: 0, count: 17)), "a" + String(repeating: "0", count: 34))
        XCTAssertEqual(ServerHash.signedHex([0xFF, 0x00] + [UInt8](repeating: 0, count: 18)), "-1" + String(repeating: "0", count: 38))  // two's complement of FF00..00 is 2^152
    }
    func testServerHashInputOrder() throws {
        let secret = [UInt8](0..<16), key: [UInt8] = [1, 2, 3]
        let combined = try ServerHash.digest(serverID: "", secret: secret, publicKey: key)
        XCTAssertEqual(combined, ServerHash.digest(of: secret + key))
        XCTAssertEqual(try ServerHash.digest(serverID: "ab", secret: secret, publicKey: key), ServerHash.digest(of: [97, 98] + secret + key))
        XCTAssertThrowsError(try ServerHash.digest(serverID: String(repeating: "a", count: 21), secret: secret, publicKey: key))
        XCTAssertThrowsError(try ServerHash.digest(serverID: "\u{1F600}", secret: secret, publicKey: key))
    }
    func testRSAEncryptRoundTrip() throws {
        let fixture = try RSAFixture()
        let secret = try ServerKey.randomBytes(16)
        XCTAssertEqual(secret.count, 16)
        XCTAssertNotEqual(secret, try ServerKey.randomBytes(16))
        let cipher = try ServerKey.encrypt(secret, spki: fixture.spki)
        XCTAssertEqual(cipher.count, 128)
        XCTAssertEqual(try fixture.decrypt(cipher), secret)
        // PKCS#1 v1.5 is randomized: two encryptions differ.
        XCTAssertNotEqual(cipher, try ServerKey.encrypt(secret, spki: fixture.spki))
        XCTAssertThrowsError(try ServerKey.encrypt([UInt8](repeating: 1, count: 118), spki: fixture.spki))
        XCTAssertThrowsError(try ServerKey.randomBytes(0))
    }
    func testSPKIRejectsMalformed() throws {
        let fixture = try RSAFixture()
        let good = fixture.spki
        XCTAssertNoThrow(try ServerKey.pkcs1(fromSPKI: good))
        var wrongOID = ServerKey.rsaOID; wrongOID[8] = 0x0B
        let inner = try ServerKey.pkcs1(fromSPKI: good)
        let cases: [[UInt8]] = [[], [0x30], good + [0], Array(good.dropLast()),
                                RSAFixture.wrap(inner, oid: wrongOID),
                                RSAFixture.der(0x30, RSAFixture.der(0x30, RSAFixture.der(0x06, ServerKey.rsaOID)) + RSAFixture.der(0x03, [1] + inner)),
                                RSAFixture.der(0x30, [0x30, 0x84, 0, 0, 0, 1]),
                                RSAFixture.wrap([0x30, 0x00])]
        for bytes in cases {
            XCTAssertThrowsError(try ServerKey.encrypt([1], spki: bytes)) {
                XCTAssertEqual($0 as? HandshakeCryptoError, .invalidPublicKey)
            }
        }
        // OID without the optional NULL is accepted.
        let noNull = RSAFixture.der(0x30, RSAFixture.der(0x30, RSAFixture.der(0x06, ServerKey.rsaOID)) + RSAFixture.der(0x03, [0] + inner))
        XCTAssertEqual(try ServerKey.pkcs1(fromSPKI: noNull), inner)
    }
}
