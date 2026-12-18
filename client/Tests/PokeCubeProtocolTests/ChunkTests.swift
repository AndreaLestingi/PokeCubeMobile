import XCTest
@testable import PokeCubeProtocol

final class ChunkTests: XCTestCase {
    func read(_ bytes: [UInt8], _ kind: ContainerKind, limit: Int? = nil) throws -> PalettedContainer {
        var r = try WireReader(bytes)
        let c = try PalettedContainer.read(&r, kind: kind, globalLimit: limit)
        try r.finish()
        return c
    }
    func testSingleValued() throws {
        let blocks = try read(try containerBytes(wireBits: 0, storageBits: 0, palette: [42], values: []), .blockStates)
        XCTAssertEqual(blocks.format, .single)
        XCTAssertEqual(blocks.values.count, 4096)
        XCTAssertTrue(blocks.values.allSatisfy { $0 == 42 })
        let biomes = try read(try containerBytes(wireBits: 0, storageBits: 0, palette: [3], values: []), .biomes)
        XCTAssertEqual(biomes.values, [Int32](repeating: 3, count: 64))
        // Single-valued with a non-empty long array is rejected (strict).
        XCTAssertThrowsError(try read(try containerBytes(wireBits: 0, storageBits: 0, palette: [1], values: [], lengthOverride: 1) + [UInt8](repeating: 0, count: 8), .blockStates))
    }
    func testIndirectBlockWidths() throws {
        let palette: [Int32] = [0, 1, 9, 33]
        let indices = (0..<4096).map { ($0 * 7) % 4 }
        // Wire widths 1...4 are stored with 4 bits for block states.
        for wire in 1...4 {
            let c = try read(try containerBytes(wireBits: wire, storageBits: 4, palette: palette, values: indices), .blockStates)
            XCTAssertEqual(c.format, .indirect)
            XCTAssertEqual(c.storageBits, 4)
            XCTAssertEqual(c.values, indices.map { palette[$0] })
        }
        // Boundary widths 5 and 8 (last indirect), 12 and 8 values per long respectively.
        for bits in [5, 8] {
            let big = (0..<(1 << bits)).map { Int32($0 * 3) }
            let idx = (0..<4096).map { ($0 * 31) % big.count }
            let c = try read(try containerBytes(wireBits: bits, storageBits: bits, palette: big, values: idx), .blockStates)
            XCTAssertEqual(c.storageBits, bits)
            XCTAssertEqual(c.values, idx.map { big[$0] })
            XCTAssertEqual(PalettedContainer.longCount(entries: 4096, bits: bits), bits == 5 ? 342 : 512)
        }
    }
    func testNoSpanningAcrossLongs() throws {
        // 5 bits: 12 entries per long, top 4 bits of each long unused.
        var values = [Int](repeating: 0, count: 4096)
        values[11] = 31; values[12] = 17
        let palette = (0..<32).map { Int32($0) }
        let bytes = try containerBytes(wireBits: 5, storageBits: 5, palette: palette, values: values)
        let c = try read(bytes, .blockStates)
        XCTAssertEqual(c.values[11], 31); XCTAssertEqual(c.values[12], 17)
        let longs = packLongs(values, bits: 5)
        XCTAssertEqual(longs[0], UInt64(31) << 55)
        XCTAssertEqual(longs[1], 17)
    }
    func testDirectBlocksAndBiomes() throws {
        let blockValues = (0..<4096).map { ($0 * 2654435761) % 26000 }
        for bits in [9, 15] {
            let values = blockValues.map { $0 % (1 << bits) }
            let c = try read(try containerBytes(wireBits: bits, storageBits: bits, palette: nil, values: values), .blockStates)
            XCTAssertEqual(c.format, .direct)
            XCTAssertEqual(c.values, values.map { Int32($0) })
        }
        let biomeValues = (0..<64).map { $0 % 60 }
        let direct = try read(try containerBytes(wireBits: 6, storageBits: 6, palette: nil, values: biomeValues), .biomes, limit: 64)
        XCTAssertEqual(direct.format, .direct)
        XCTAssertEqual(direct.values, biomeValues.map { Int32($0) })
        let four = try read(try containerBytes(wireBits: 4, storageBits: 4, palette: nil, values: biomeValues.map { $0 % 16 }), .biomes)
        XCTAssertEqual(four.format, .direct)
        // Biome ids above the synced registry size are rejected.
        XCTAssertThrowsError(try read(try containerBytes(wireBits: 6, storageBits: 6, palette: nil, values: biomeValues), .biomes, limit: 10))
    }
    func testIndirectBiomes() throws {
        for bits in 1...3 {
            let palette = (0..<(1 << bits)).map { Int32($0 + 1) }
            let idx = (0..<64).map { $0 % palette.count }
            let c = try read(try containerBytes(wireBits: bits, storageBits: bits, palette: palette, values: idx), .biomes)
            XCTAssertEqual(c.format, .indirect)
            XCTAssertEqual(c.storageBits, bits)
            XCTAssertEqual(c.values, idx.map { palette[$0] })
        }
    }
    func testMalformedContainers() throws {
        let palette: [Int32] = [0, 1]
        let indices = [Int](repeating: 3, count: 4096) // index 3 outside a 2-entry palette
        let cases: [[UInt8]] = [
            try containerBytes(wireBits: 4, storageBits: 4, palette: palette, values: indices),
            try containerBytes(wireBits: 4, storageBits: 4, palette: palette, values: [Int](repeating: 0, count: 4096), lengthOverride: 255),
            try containerBytes(wireBits: 4, storageBits: 4, palette: [], values: [Int](repeating: 0, count: 4096)),
            try containerBytes(wireBits: 4, storageBits: 4, palette: (0..<17).map { Int32($0) }, values: [Int](repeating: 0, count: 4096)),
            [32, 0],
            [4, 1, 0x80],
        ]
        for bytes in cases { XCTAssertThrowsError(try read(bytes, .blockStates)) }
        let good = try containerBytes(wireBits: 8, storageBits: 8, palette: palette, values: [Int](repeating: 1, count: 4096))
        for cut in [1, 3, 100, good.count - 1] { XCTAssertThrowsError(try read(Array(good.prefix(cut)), .blockStates)) }
    }
    func testChunkColumnAndLight() throws {
        var mixed = try WireWriter()
        try mixed.fixed(Int16(2048))
        let indices = (0..<4096).map { $0 % 2 }
        try mixed.write(try containerBytes(wireBits: 4, storageBits: 4, palette: [0, 7], values: indices))
        try mixed.write(try containerBytes(wireBits: 1, storageBits: 1, palette: [0, 2], values: (0..<64).map { $0 % 2 }))
        let sections = [try singleSection(nonAir: 0, block: 0, biome: 1), mixed.bytes, try singleSection(nonAir: 4096, block: 1, biome: 1)]
        let body = try chunkBody(x: -3, z: 12, sections: sections, blockEntities: 2)
        for count in [3, nil] as [Int?] {
            let column = try ChunkColumn.decode(body, sectionCount: count, biomeLimit: 3)
            XCTAssertEqual(column.x, -3); XCTAssertEqual(column.z, 12)
            XCTAssertEqual(column.sections.map(\.nonAirBlocks), [0, 2048, 4096])
            XCTAssertEqual(column.sections[1].nonZeroStates, 2048)
            XCTAssertEqual(column.heightmaps, [ChunkHeightmap(name: "MOTION_BLOCKING", longs: 37), ChunkHeightmap(name: "WORLD_SURFACE", longs: 37)])
            XCTAssertEqual(column.blockEntities.map(\.hasData), [false, true])
            XCTAssertEqual(column.light.skyArrays, 2)
            XCTAssertTrue(column.light.skyMask.contains(1))
            XCTAssertFalse(column.light.skyMask.contains(2))
            XCTAssertEqual(column.summaryLines.first, "chunk: x=-3 z=12 sections=3 heightmaps=MOTION_BLOCKING:37,WORLD_SURFACE:37 blockEntities=2")
            XCTAssertEqual(column.summaryLines[2], "section 1: nonAir=2048 nonZero=2048 blocks=indirect/4/2 biomes=indirect/1/2")
        }
        XCTAssertThrowsError(try ChunkColumn.decode(body, sectionCount: 4))   // fewer sections than the dimension
        XCTAssertThrowsError(try ChunkColumn.decode(body, sectionCount: 2))   // leftover section data
        XCTAssertThrowsError(try ChunkColumn.decode(body + [0], sectionCount: 3))
        XCTAssertThrowsError(try ChunkColumn.decode(body, sectionCount: 3, biomeLimit: 2))
        XCTAssertThrowsError(try ChunkColumn.decode(try chunkBody(x: 0, z: 0, sections: sections, trailingData: [0]), sectionCount: 3))
        for cut in stride(from: 0, to: body.count, by: max(1, body.count / 40)) {
            XCTAssertThrowsError(try ChunkColumn.decode(Array(body.prefix(cut)), sectionCount: nil))
        }
        // Light arrays must match the mask cardinality (mask 0b11 but one array) and be 2048 bytes.
        var w = try WireWriter()
        try w.varInt(1); try w.fixed(UInt64(3)); try w.varInt(0); try w.varInt(0); try w.varInt(0)
        try w.varInt(1); try w.varInt(2048); try w.write([UInt8](repeating: 0, count: 2048)); try w.varInt(0)
        XCTAssertThrowsError(try ChunkColumn.decode(try chunkBody(x: 0, z: 0, sections: sections, light: w.bytes), sectionCount: 3))
        var short = try WireWriter()
        try short.varInt(1); try short.fixed(UInt64(1)); try short.varInt(0); try short.varInt(0); try short.varInt(0)
        try short.varInt(1); try short.varInt(2047); try short.write([UInt8](repeating: 0, count: 2047)); try short.varInt(0)
        XCTAssertThrowsError(try ChunkColumn.decode(try chunkBody(x: 0, z: 0, sections: sections, light: short.bytes), sectionCount: 3))
    }
    func testUpdateLight() throws {
        var w = try WireWriter()
        try w.varInt(-5); try w.varInt(9)
        try w.write(try lightBytes(skyBits: [3], blockBits: [4, 5]))
        let update = try LightUpdate.decode(w.bytes)
        XCTAssertEqual(update.x, -5); XCTAssertEqual(update.z, 9)
        XCTAssertEqual(update.light.skyArrays, 1); XCTAssertEqual(update.light.blockArrays, 2)
        XCTAssertThrowsError(try LightUpdate.decode(w.bytes + [0]))
        XCTAssertThrowsError(try LightUpdate.decode(Array(w.bytes.dropLast())))
    }
    func testNetworkNBTEmbedded() throws {
        var w = try WireWriter()
        try w.write(try NBT.compound([.init(name: Array("height".utf8), value: .int(384))]).encode())
        try w.fixed(UInt8(0))
        try w.write([9])
        var r = try WireReader(w.bytes)
        let value = try NBT.read(from: &r)
        XCTAssertEqual(value?["height"], .int(384))
        XCTAssertNil(try NBT.read(from: &r, allowEmpty: true))
        XCTAssertEqual(try r.byte(), 9)
        var end = try WireReader([0])
        XCTAssertThrowsError(try NBT.read(from: &end))
    }
}
