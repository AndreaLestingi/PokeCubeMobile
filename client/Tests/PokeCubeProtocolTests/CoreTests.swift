import XCTest
@testable import PokeCubeProtocol

final class CoreTests: XCTestCase {
    func testCompression() throws {
        let thresholds: [Int?] = [nil, 0, 64, 1024]
        for threshold in thresholds {
            let codec = try PacketFraming(threshold: threshold)
            for size in [1,63,64,65,4096] {
                let bytes = (0..<size).map { UInt8($0 % 251) }
                let encoded = try codec.encode(bytes)
                XCTAssertEqual(try codec.decode(encoded), bytes)
                XCTAssertThrowsError(try codec.decode(Array(encoded.dropLast())))
                XCTAssertThrowsError(try codec.decode(encoded + [0]))
            }
        }
        let codec = try PacketFraming(threshold: 0)
        var bomb = try WireWriter()
        try bomb.varInt(1_048_577)
        var frame = try WireWriter()
        try frame.varInt(Int32(bomb.bytes.count)); try frame.write(bomb.bytes)
        XCTAssertThrowsError(try codec.decode(frame.bytes))
        XCTAssertThrowsError(try codec.encode([UInt8](repeating: 0, count: 1_048_577)))
        XCTAssertThrowsError(try codec.decode([2,1,0]))
        var corrupted = try codec.encode([UInt8](repeating: 65, count: 256))
        corrupted[corrupted.count - 1] ^= 1
        XCTAssertThrowsError(try codec.decode(corrupted))
    }
    func testCFB8NIST() throws {
        func hex(_ value: String) throws -> [UInt8] {
            let chars = Array(value)
            return try stride(from: 0, to: chars.count, by: 2).map {
                guard let byte = UInt8(String(chars[$0...$0+1]), radix: 16) else { throw ProtocolError.malformed }
                return byte
            }
        }
        let key = try hex("2b7e151628aed2a6abf7158809cf4f3c")
        let iv = try hex("000102030405060708090a0b0c0d0e0f")
        let plain = try hex("6bc1bee22e409f96e93d7e117393172a")
        let cipher = try hex("3b79424c9c0dd436bace9e0ed4586a4f")
        let enc = try CFB8Stream(key: key, iv: iv, decrypt: false)
        var result: [UInt8] = []
        for byte in plain { result += try enc.update([byte]) }
        XCTAssertEqual(result, cipher)
        let dec = try CFB8Stream(key: key, iv: iv, decrypt: true)
        XCTAssertEqual(try dec.update(cipher), plain)
        let chunked = try CFB8Stream(key: key, iv: iv, decrypt: true)
        let first = try chunked.update(Array(cipher.prefix(7)))
        XCTAssertEqual(first + (try chunked.update(Array(cipher.dropFirst(7)))), plain)
        XCTAssertThrowsError(try CFB8Stream(key: [], iv: iv, decrypt: false))
    }
    func testNBT() throws {
        XCTAssertEqual(try NBT.int(1).encode(), [3,0,0,0,1])
        let values: [NBT] = [.byte(-1), .short(.min), .int(.max), .long(.min), .floatBits(0x7fc00000),
            .doubleBits(0), .byteArray([0,255]), .string([0xC0,0x80]), .list(type: 3, values: [.int(1)]),
            .compound([.init(name: [65], value: .string([66]))]), .intArray([1,-1]), .longArray([.min,.max])]
        for value in values {
            let bytes = try value.encode()
            XCTAssertEqual(try NBT.decode(bytes), value)
            XCTAssertThrowsError(try NBT.decode(Array(bytes.dropLast())))
        }
        var nested = NBT.int(1)
        for _ in 0..<34 { nested = .compound([.init(name: [], value: nested)]) }
        XCTAssertThrowsError(try nested.encode())
        var wire: [UInt8] = [10]
        for _ in 0..<34 { wire += [10,0,0] }
        wire += [UInt8](repeating: 0, count: 35)
        XCTAssertThrowsError(try NBT.decode(wire))
        XCTAssertThrowsError(try NBT.decode([7,127,255,255,255]))
        XCTAssertThrowsError(try NBT.string([0xF0,0x90,0x80,0x80]).encode())
    }
    func testPackets() throws {
        let id = UUID(uuid: (0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15))
        let fixtures: [(Packet767, PacketContext)] = [
            (.handshake(address: "example.invalid", port: 25565, nextState: 2), .handshake),
            (.statusRequest, .statusServerbound), (.statusResponse("{}"), .statusClientbound),
            (.loginStart(name: "Synthetic", uuid: id), .loginServerbound),
            (.disconnect("{}"), .loginClientbound),
            (.encryptionRequest(serverID: "", publicKey: [1,2], token: [3], authenticate: true), .loginClientbound),
            (.encryptionResponse(secret: [1], token: [2]), .loginServerbound),
            (.setCompression(256), .loginClientbound), (.loginAcknowledged, .loginServerbound),
            (.loginSuccess(uuid: id, name: "Synthetic", properties: [.init(name: "test", value: "v", signature: "s")], strict: true), .loginClientbound)]
        for (packet, context) in fixtures {
            let bytes = try packet.encode()
            XCTAssertEqual(try Packet767.decode(bytes, context: context), packet)
            XCTAssertThrowsError(try Packet767.decode(bytes + [0], context: context))
            for length in 0..<bytes.count {
                XCTAssertThrowsError(try Packet767.decode(Array(bytes.prefix(length)), context: context))
            }
        }
    }
}
