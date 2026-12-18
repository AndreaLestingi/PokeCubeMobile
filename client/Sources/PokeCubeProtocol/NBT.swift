import Foundation

/// Nameless network NBT. Numeric floating values preserve their wire bit patterns.
/// Strings preserve Java modified-UTF8 bytes, validated on both encode and decode.
public indirect enum NBT: Equatable {
    case byte(Int8), short(Int16), int(Int32), long(Int64)
    case floatBits(UInt32), doubleBits(UInt64)
    case byteArray([UInt8]), string([UInt8]), list(type: UInt8, values: [NBT])
    case compound([Entry]), intArray([Int32]), longArray([Int64])
    public struct Entry: Equatable {
        public let name: [UInt8]
        public let value: NBT
        public init(name: [UInt8], value: NBT) { self.name = name; self.value = value }
    }
    private var tag: UInt8 {
        switch self {
        case .byte: return 1
        case .short: return 2
        case .int: return 3
        case .long: return 4
        case .floatBits: return 5
        case .doubleBits: return 6
        case .byteArray: return 7
        case .string: return 8
        case .list: return 9
        case .compound: return 10
        case .intArray: return 11
        case .longArray: return 12
        }
    }
    /// Fixed policy: 1 MiB encoded bytes, 32 levels (root = 0), 65,536 nodes/elements.
    public func encode() throws -> [UInt8] {
        var w = try WireWriter(limit: 1_048_576), budget = 65536
        try w.fixed(tag)
        try encodePayload(&w, depth: 0, budget: &budget)
        return w.bytes
    }
    public static func decode(_ bytes: [UInt8]) throws -> NBT {
        var r = try WireReader(bytes, limit: 1_048_576), budget = 65536
        let tag = try r.byte()
        let value = try decodePayload(&r, tag: tag, depth: 0, budget: &budget)
        try r.finish()
        return value
    }
    /// Reads one nameless network NBT value embedded in a larger packet, with the same
    /// depth/node policy as `decode`. A TAG_End root (network "no value") returns nil
    /// only when `allowEmpty` is true. The value may not span more than 1 MiB.
    public static func read(from r: inout WireReader, allowEmpty: Bool = false) throws -> NBT? {
        var budget = 65536
        let start = r.offset
        let tag = try r.byte()
        if tag == 0 {
            guard allowEmpty else { throw ProtocolError.malformed }
            return nil
        }
        let value = try decodePayload(&r, tag: tag, depth: 0, budget: &budget)
        guard r.offset - start <= 1_048_576 else { throw ProtocolError.limit }
        return value
    }
    /// Compound lookup by ASCII name; first match wins (duplicates are retained on decode).
    public subscript(name: String) -> NBT? {
        guard case let .compound(entries) = self else { return nil }
        let key = Array(name.utf8)
        return entries.first(where: { $0.name == key })?.value
    }
    private static func charge(_ count: Int, _ budget: inout Int) throws {
        guard count >= 0, count <= budget else { throw ProtocolError.limit }
        budget -= count
    }
    private static func validateText(_ bytes: [UInt8]) throws {
        guard bytes.count <= 65535 else { throw ProtocolError.limit }
        var i = 0
        while i < bytes.count {
            let first = bytes[i]; i += 1
            if first >= 1 && first <= 127 { continue }
            if first >= 0xC0 && first <= 0xDF {
                guard i < bytes.count, bytes[i] & 0xC0 == 0x80 else { throw ProtocolError.invalidUTF8 }
                let value = UInt16(first & 31) << 6 | UInt16(bytes[i] & 63)
                guard value >= 128 || (first == 0xC0 && bytes[i] == 0x80) else { throw ProtocolError.invalidUTF8 }
                i += 1
            } else if first >= 0xE0 && first <= 0xEF {
                guard bytes.count - i >= 2, bytes[i] & 0xC0 == 0x80, bytes[i+1] & 0xC0 == 0x80 else { throw ProtocolError.invalidUTF8 }
                let value = UInt16(first & 15) << 12 | UInt16(bytes[i] & 63) << 6 | UInt16(bytes[i+1] & 63)
                guard value >= 2048 else { throw ProtocolError.invalidUTF8 }
                i += 2
            } else { throw ProtocolError.invalidUTF8 }
        }
    }
    private static func text(_ r: inout WireReader) throws -> [UInt8] {
        let length = Int(try r.fixed(UInt16.self))
        let bytes = try r.read(length)
        try validateText(bytes); return bytes
    }
    private static func text(_ bytes: [UInt8], _ w: inout WireWriter) throws {
        try validateText(bytes); try w.fixed(UInt16(bytes.count)); try w.write(bytes)
    }
    private static func decodePayload(_ r: inout WireReader, tag: UInt8, depth: Int, budget: inout Int) throws -> NBT {
        guard depth <= 32 else { throw ProtocolError.limit }
        try charge(1, &budget)
        switch tag {
        case 1: return .byte(try r.fixed())
        case 2: return .short(try r.fixed())
        case 3: return .int(try r.fixed())
        case 4: return .long(try r.fixed())
        case 5: return .floatBits(try r.fixed())
        case 6: return .doubleBits(try r.fixed())
        case 7, 11, 12:
            let count = Int(try r.fixed(Int32.self))
            try charge(count, &budget)
            if tag == 7 { return .byteArray(try r.read(count)) }
            if tag == 11 {
                guard count <= r.remaining / 4 else { throw ProtocolError.truncated }
                var values: [Int32] = []
                for _ in 0..<count { values.append(try r.fixed()) }
                return .intArray(values)
            }
            guard count <= r.remaining / 8 else { throw ProtocolError.truncated }
            var values: [Int64] = []
            for _ in 0..<count { values.append(try r.fixed()) }
            return .longArray(values)
        case 8: return .string(try text(&r))
        case 9:
            let subtype = try r.byte(), count = Int(try r.fixed(Int32.self))
            guard count >= 0, count <= budget, subtype <= 12, subtype != 0 || count == 0 else { throw ProtocolError.malformed }
            var values: [NBT] = []
            for _ in 0..<count { values.append(try decodePayload(&r, tag: subtype, depth: depth+1, budget: &budget)) }
            return .list(type: subtype, values: values)
        case 10:
            var entries: [Entry] = []
            while true {
                let subtype = try r.byte()
                if subtype == 0 { break }
                let name = try text(&r)
                entries.append(Entry(name: name, value: try decodePayload(&r, tag: subtype, depth: depth+1, budget: &budget)))
            }
            return .compound(entries)
        default: throw ProtocolError.malformed
        }
    }
    private func encodePayload(_ w: inout WireWriter, depth: Int, budget: inout Int) throws {
        guard depth <= 32 else { throw ProtocolError.limit }
        try Self.charge(1, &budget)
        switch self {
        case let .byte(v): try w.fixed(v)
        case let .short(v): try w.fixed(v)
        case let .int(v): try w.fixed(v)
        case let .long(v): try w.fixed(v)
        case let .floatBits(v): try w.fixed(v)
        case let .doubleBits(v): try w.fixed(v)
        case let .byteArray(v):
            try Self.charge(v.count, &budget); try w.fixed(Int32(v.count)); try w.write(v)
        case let .string(v): try Self.text(v, &w)
        case let .intArray(v):
            try Self.charge(v.count, &budget); try w.fixed(Int32(v.count))
            for item in v { try w.fixed(item) }
        case let .longArray(v):
            try Self.charge(v.count, &budget); try w.fixed(Int32(v.count))
            for item in v { try w.fixed(item) }
        case let .list(type, values):
            guard values.count <= budget, type <= 12, type != 0 || values.isEmpty else { throw ProtocolError.limit }
            try w.fixed(type); try w.fixed(Int32(values.count))
            for value in values {
                guard value.tag == type else { throw ProtocolError.malformed }
                try value.encodePayload(&w, depth: depth+1, budget: &budget)
            }
        case let .compound(entries):
            guard entries.count <= budget else { throw ProtocolError.limit }
            for entry in entries {
                try w.fixed(entry.value.tag); try Self.text(entry.name, &w)
                try entry.value.encodePayload(&w, depth: depth+1, budget: &budget)
            }
            try w.fixed(UInt8(0))
        }
    }
}
