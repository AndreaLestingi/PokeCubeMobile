import Foundation

/// Paletted container decoding for protocol 767 chunk sections (pre-1.21.5 layout:
/// bits-per-entry byte, palette, VarInt long count, longs). Entries never span longs;
/// entry i lives in long i / (64 / bits) at bit offset (i % (64 / bits)) * bits.
public enum ContainerKind: Equatable {
    case blockStates, biomes
    public var entries: Int { self == .blockStates ? 4096 : 64 }
    /// Wire values at or above this are direct (global palette).
    var directFrom: Int { self == .blockStates ? 9 : 4 }
    /// Smallest indirect width actually used for storage (block states round 1...4 up to 4).
    var minimumIndirect: Int { self == .blockStates ? 4 : 1 }
}
public enum PaletteFormat: Equatable { case single, indirect, direct }

public struct PalettedContainer: Equatable {
    public let format: PaletteFormat
    /// Bits per entry as sent on the wire.
    public let wireBits: Int
    /// Bits per entry used to unpack the long array.
    public let storageBits: Int
    public let palette: [Int32]
    /// Global registry ids, one per entry (4096 or 64).
    public let values: [Int32]

    /// Number of longs required for `entries` values at `bits` per entry.
    public static func longCount(entries: Int, bits: Int) -> Int {
        guard bits > 0 else { return 0 }
        let perLong = 64 / bits
        return (entries + perLong - 1) / perLong
    }
    /// - Parameter globalLimit: when known, every resulting id must be below it.
    public static func read(_ r: inout WireReader, kind: ContainerKind, globalLimit: Int? = nil) throws -> PalettedContainer {
        let wire = Int(try r.byte())
        let entries = kind.entries
        func check(_ value: Int32) throws {
            guard value >= 0 else { throw ProtocolError.malformed }
            if let globalLimit { guard Int(value) < globalLimit else { throw ProtocolError.malformed } }
        }
        if wire == 0 {
            let value = try r.varInt()
            try check(value)
            guard try r.varInt() == 0 else { throw ProtocolError.malformed }
            return PalettedContainer(format: .single, wireBits: 0, storageBits: 0, palette: [value],
                                     values: [Int32](repeating: value, count: entries))
        }
        guard wire <= 31 else { throw ProtocolError.unsupported }
        let format: PaletteFormat = wire >= kind.directFrom ? .direct : .indirect
        let bits = format == .indirect ? max(wire, kind.minimumIndirect) : wire
        var palette: [Int32] = []
        if format == .indirect {
            let count = Int(try r.varInt())
            guard count >= 1, count <= (1 << bits), count <= r.remaining else { throw ProtocolError.malformed }
            palette.reserveCapacity(count)
            for _ in 0..<count {
                let value = try r.varInt()
                try check(value)
                palette.append(value)
            }
        }
        let expected = longCount(entries: entries, bits: bits)
        guard Int(try r.varInt()) == expected else { throw ProtocolError.malformed }
        guard expected <= r.remaining / 8 else { throw ProtocolError.truncated }
        var longs: [UInt64] = []
        longs.reserveCapacity(expected)
        for _ in 0..<expected { longs.append(try r.fixed(UInt64.self)) }
        let perLong = 64 / bits
        let mask: UInt64 = (1 << UInt64(bits)) - 1
        var values: [Int32] = []
        values.reserveCapacity(entries)
        for index in 0..<entries {
            let raw = Int((longs[index / perLong] >> UInt64((index % perLong) * bits)) & mask)
            if format == .indirect {
                guard raw < palette.count else { throw ProtocolError.malformed }
                values.append(palette[raw])
            } else {
                let value = Int32(raw)
                try check(value)
                values.append(value)
            }
        }
        return PalettedContainer(format: format, wireBits: wire, storageBits: bits, palette: palette, values: values)
    }
}

public struct ChunkSection: Equatable {
    /// Non-air block count declared by the server (excludes every kind of air).
    public let nonAirBlocks: Int
    public let blockStates: PalettedContainer
    public let biomes: PalettedContainer
    /// Entries whose global id is not 0. Id 0 is plain air in vanilla registries; this
    /// diagnostic differs from `nonAirBlocks` when cave/void air or modded air is present.
    public var nonZeroStates: Int { blockStates.values.reduce(0) { $0 + ($1 != 0 ? 1 : 0) } }

    public static func read(_ r: inout WireReader, biomeLimit: Int? = nil) throws -> ChunkSection {
        let count = Int(try r.fixed(Int16.self))
        guard (0...4096).contains(count) else { throw ProtocolError.malformed }
        let blocks = try PalettedContainer.read(&r, kind: .blockStates)
        let biomes = try PalettedContainer.read(&r, kind: .biomes, globalLimit: biomeLimit)
        return ChunkSection(nonAirBlocks: count, blockStates: blocks, biomes: biomes)
    }
}

/// Java BitSet on the wire: VarInt long count followed by longs.
public struct WireBitSet: Equatable {
    public let words: [UInt64]
    public var cardinality: Int { words.reduce(0) { $0 + $1.nonzeroBitCount } }
    public func contains(_ bit: Int) -> Bool {
        bit >= 0 && bit / 64 < words.count && words[bit / 64] & (1 << UInt64(bit % 64)) != 0
    }
    static func read(_ r: inout WireReader) throws -> WireBitSet {
        let count = Int(try r.varInt())
        guard count >= 0, count <= 64 else { throw ProtocolError.limit }
        guard count <= r.remaining / 8 else { throw ProtocolError.truncated }
        var words: [UInt64] = []
        for _ in 0..<count { words.append(try r.fixed(UInt64.self)) }
        return WireBitSet(words: words)
    }
}

/// Light payload shared by Chunk Data and Update Light. Nibble arrays are 2048 bytes;
/// each mask's cardinality must equal the number of arrays sent for it.
public struct LightData: Equatable {
    public let skyMask, blockMask, emptySkyMask, emptyBlockMask: WireBitSet
    public let skyArrays: Int
    public let blockArrays: Int
    static func read(_ r: inout WireReader) throws -> LightData {
        let sky = try WireBitSet.read(&r), block = try WireBitSet.read(&r)
        let emptySky = try WireBitSet.read(&r), emptyBlock = try WireBitSet.read(&r)
        func arrays(_ mask: WireBitSet) throws -> Int {
            let count = Int(try r.varInt())
            guard count >= 0, count <= 4096, count == mask.cardinality else { throw ProtocolError.malformed }
            for _ in 0..<count {
                guard try r.varInt() == 2048 else { throw ProtocolError.malformed }
                _ = try r.read(2048)
            }
            return count
        }
        let skyCount = try arrays(sky)
        let blockCount = try arrays(block)
        return LightData(skyMask: sky, blockMask: block, emptySkyMask: emptySky, emptyBlockMask: emptyBlock,
                         skyArrays: skyCount, blockArrays: blockCount)
    }
}

public struct ChunkHeightmap: Equatable {
    public let name: String
    public let longs: Int
}

public struct BlockEntityRecord: Equatable {
    public let packedXZ: UInt8
    public let y: Int16
    public let type: Int32
    public let hasData: Bool
}

/// Decoded Chunk Data and Update Light (protocol 767). Nothing is rendered.
public struct ChunkColumn: Equatable {
    public let x: Int32
    public let z: Int32
    public let heightmaps: [ChunkHeightmap]
    public let sections: [ChunkSection]
    public let blockEntities: [BlockEntityRecord]
    public let light: LightData

    public static let maxSections = 256

    /// - Parameters:
    ///   - body: packet bytes after the packet id.
    ///   - sectionCount: from the dimension type (height / 16) when known; otherwise sections
    ///     are read until the data array is exhausted.
    ///   - biomeLimit: biome registry size when known.
    public static func decode(_ body: [UInt8], sectionCount: Int?, biomeLimit: Int? = nil) throws -> ChunkColumn {
        var r = try WireReader(body)
        let x = try r.fixed(Int32.self), z = try r.fixed(Int32.self)
        guard let heightRoot = try NBT.read(from: &r), case let .compound(entries) = heightRoot else {
            throw ProtocolError.malformed
        }
        guard entries.count <= 16 else { throw ProtocolError.limit }
        var heightmaps: [ChunkHeightmap] = []
        for entry in entries {
            guard case let .longArray(longs) = entry.value, longs.count <= 1024,
                  let name = String(bytes: entry.name, encoding: .utf8),
                  name.range(of: "^[A-Z_]{1,32}$", options: .regularExpression) != nil else { throw ProtocolError.malformed }
            heightmaps.append(ChunkHeightmap(name: name, longs: longs.count))
        }
        let size = Int(try r.varInt())
        guard size >= 0, size <= r.remaining else { throw ProtocolError.malformed }
        var data = try WireReader(try r.read(size))
        var sections: [ChunkSection] = []
        if let sectionCount {
            guard (1...maxSections).contains(sectionCount) else { throw ProtocolError.limit }
            for _ in 0..<sectionCount { sections.append(try ChunkSection.read(&data, biomeLimit: biomeLimit)) }
        } else {
            while data.remaining > 0 {
                guard sections.count < maxSections else { throw ProtocolError.limit }
                sections.append(try ChunkSection.read(&data, biomeLimit: biomeLimit))
            }
        }
        try data.finish()
        let blockEntityCount = Int(try r.varInt())
        guard blockEntityCount >= 0, blockEntityCount <= 16384, blockEntityCount <= r.remaining else { throw ProtocolError.limit }
        var blockEntities: [BlockEntityRecord] = []
        for _ in 0..<blockEntityCount {
            let xz = try r.byte(), y = try r.fixed(Int16.self), type = try r.varInt()
            guard type >= 0 else { throw ProtocolError.malformed }
            let nbt = try NBT.read(from: &r, allowEmpty: true)
            blockEntities.append(BlockEntityRecord(packedXZ: xz, y: y, type: type, hasData: nbt != nil))
        }
        let light = try LightData.read(&r)
        try r.finish()
        return ChunkColumn(x: x, z: z, heightmaps: heightmaps, sections: sections, blockEntities: blockEntities, light: light)
    }
}

/// Standalone Update Light packet body (after the packet id).
public struct LightUpdate: Equatable {
    public let x: Int32
    public let z: Int32
    public let light: LightData
    public static func decode(_ body: [UInt8]) throws -> LightUpdate {
        var r = try WireReader(body)
        let x = try r.varInt(), z = try r.varInt()
        let light = try LightData.read(&r)
        try r.finish()
        return LightUpdate(x: x, z: z, light: light)
    }
}
