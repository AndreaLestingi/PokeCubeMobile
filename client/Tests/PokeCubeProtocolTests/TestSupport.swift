import XCTest
import Foundation
import Security
@testable import PokeCubeProtocol

/// Synthetic RSA key generated per test run (never a real server key).
struct RSAFixture {
    let privateKey: SecKey
    let spki: [UInt8]
    init(bits: Int = 1024) throws {
        let attributes: [String: Any] = [kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
                                         kSecAttrKeySizeInBits as String: bits]
        var error: Unmanaged<CFError>?
        guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, &error),
              let pub = SecKeyCopyPublicKey(key),
              let pkcs1 = SecKeyCopyExternalRepresentation(pub, &error) as Data? else {
            throw HandshakeCryptoError.invalidPublicKey
        }
        privateKey = key
        spki = Self.wrap(Array(pkcs1))
    }
    static func der(_ tag: UInt8, _ content: [UInt8]) -> [UInt8] {
        let n = content.count
        var out: [UInt8] = [tag]
        if n < 0x80 { out.append(UInt8(n)) }
        else if n < 0x100 { out += [0x81, UInt8(n)] }
        else { out += [0x82, UInt8(n >> 8), UInt8(n & 0xFF)] }
        return out + content
    }
    static func wrap(_ pkcs1: [UInt8], oid: [UInt8] = ServerKey.rsaOID) -> [UInt8] {
        der(0x30, der(0x30, der(0x06, oid) + [0x05, 0x00]) + der(0x03, [0] + pkcs1))
    }
    func decrypt(_ data: [UInt8]) throws -> [UInt8] {
        var error: Unmanaged<CFError>?
        guard let plain = SecKeyCreateDecryptedData(privateKey, .rsaEncryptionPKCS1, Data(data) as CFData, &error) as Data? else {
            throw HandshakeCryptoError.encryptionFailed
        }
        return Array(plain)
    }
}

/// In-memory half used by the server-side PacketConnection.
final class Loopback: ByteStream {
    var inbound: [UInt8] = []
    var outbound: [UInt8] = []
    var chunkLimit = Int.max
    func write(_ bytes: [UInt8]) async throws { outbound += bytes }
    func read(max: Int) async throws -> [UInt8] {
        let n = min(max, inbound.count, chunkLimit)
        let chunk = Array(inbound.prefix(n))
        inbound.removeFirst(n)
        return chunk
    }
    func close() {}
}

/// Scripted server transport. Client writes are decoded by a real server-side
/// PacketConnection and handed to `handler`, which may queue replies synchronously.
final class ScriptedServer: ByteStream {
    let wire = Loopback()
    lazy var server = PacketConnection(stream: wire)
    var handler: (ScriptedServer, [UInt8]) async throws -> Void = { _, _ in }
    var received: [[UInt8]] = []
    var clock = 0.0
    var idleStep = 1.0
    var readStep = 0.0
    var readSize = 65536
    var closeWhenDrained = false
    var closed = false

    func write(_ bytes: [UInt8]) async throws {
        wire.inbound += bytes
        while let packet = try await server.receive() {
            received.append(packet)
            try await handler(self, packet)
        }
    }
    func read(max: Int) async throws -> [UInt8] {
        if wire.outbound.isEmpty {
            if closeWhenDrained { throw TransportError.closed }
            clock += idleStep
            return []
        }
        clock += readStep
        let n = min(max, readSize, wire.outbound.count)
        let chunk = Array(wire.outbound.prefix(n))
        wire.outbound.removeFirst(n)
        return chunk
    }
    func close() { closed = true }
    func send(_ packet: [UInt8]) async throws { try await server.send(packet) }
    /// Raw bytes straight to the client (bypassing framing), for malformed-frame tests.
    func raw(_ bytes: [UInt8]) { wire.outbound += bytes }
    func ids(after index: Int = 0) -> [Int32] {
        received.dropFirst(index).compactMap { (packet: [UInt8]) -> Int32? in
            guard var r = try? WireReader(packet) else { return nil }
            return try? r.varInt()
        }
    }
}

func pkt(_ id: Int32, _ body: (inout WireWriter) throws -> Void = { _ in }) throws -> [UInt8] {
    try Serverbound767.packet(id, body)
}

/// Independent test-side packer (least significant bits first, no spanning).
func packLongs(_ values: [Int], bits: Int) -> [UInt64] {
    let perLong = 64 / bits
    var longs = [UInt64](repeating: 0, count: (values.count + perLong - 1) / perLong)
    for (index, value) in values.enumerated() {
        longs[index / perLong] |= UInt64(value) << UInt64((index % perLong) * bits)
    }
    return longs
}

/// Builds a paletted container. `palette` nil means direct (values are global ids).
func containerBytes(wireBits: Int, storageBits: Int, palette: [Int32]?, values: [Int], lengthOverride: Int? = nil) throws -> [UInt8] {
    var w = try WireWriter()
    try w.fixed(UInt8(wireBits))
    if wireBits == 0 {
        try w.varInt(palette?.first ?? 0)
        try w.varInt(Int32(lengthOverride ?? 0))
        return w.bytes
    }
    if let palette {
        try w.varInt(Int32(palette.count))
        for value in palette { try w.varInt(value) }
    }
    let longs = packLongs(values, bits: storageBits)
    try w.varInt(Int32(lengthOverride ?? longs.count))
    for long in longs { try w.fixed(long) }
    return w.bytes
}

func singleSection(nonAir: Int16, block: Int32, biome: Int32) throws -> [UInt8] {
    var w = try WireWriter()
    try w.fixed(nonAir)
    try w.write(try containerBytes(wireBits: 0, storageBits: 0, palette: [block], values: []))
    try w.write(try containerBytes(wireBits: 0, storageBits: 0, palette: [biome], values: []))
    return w.bytes
}

/// Light payload: `sky` sections with arrays, no block light arrays.
func lightBytes(skyBits: [Int], blockBits: [Int] = [], emptySky: UInt64 = 0) throws -> [UInt8] {
    var w = try WireWriter()
    func mask(_ bits: [Int]) throws {
        if bits.isEmpty { try w.varInt(0); return }
        var word: UInt64 = 0
        for bit in bits { word |= 1 << UInt64(bit) }
        try w.varInt(1); try w.fixed(word)
    }
    try mask(skyBits); try mask(blockBits)
    if emptySky == 0 { try w.varInt(0) } else { try w.varInt(1); try w.fixed(emptySky) }
    try w.varInt(0)
    try w.varInt(Int32(skyBits.count))
    for _ in skyBits { try w.varInt(2048); try w.write([UInt8](repeating: 0xFF, count: 2048)) }
    try w.varInt(Int32(blockBits.count))
    for _ in blockBits { try w.varInt(2048); try w.write([UInt8](repeating: 0x11, count: 2048)) }
    return w.bytes
}

func heightmapNBT() -> NBT {
    .compound([.init(name: Array("MOTION_BLOCKING".utf8), value: .longArray([Int64](repeating: 1, count: 37))),
               .init(name: Array("WORLD_SURFACE".utf8), value: .longArray([Int64](repeating: 2, count: 37)))])
}

/// Chunk Data and Update Light body (after the id).
func chunkBody(x: Int32, z: Int32, sections: [[UInt8]], blockEntities: Int = 0, trailingData: [UInt8] = [],
               light: [UInt8]? = nil) throws -> [UInt8] {
    var w = try WireWriter()
    try w.fixed(x); try w.fixed(z)
    try w.write(try heightmapNBT().encode())
    let data = sections.reduce([], +) + trailingData
    try w.varInt(Int32(data.count)); try w.write(data)
    try w.varInt(Int32(blockEntities))
    for index in 0..<blockEntities {
        try w.fixed(UInt8(index)); try w.fixed(Int16(64)); try w.varInt(7)
        if index % 2 == 0 { try w.fixed(UInt8(0)) } else { try w.write(try NBT.compound([]).encode()) }
    }
    try w.write(try light ?? lightBytes(skyBits: [0, 1]))
    return w.bytes
}
