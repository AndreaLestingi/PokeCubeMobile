import Foundation

/// Failures are recoverable. A reader that throws must be discarded.
public enum ProtocolError: Error, Equatable {
    case truncated, overflow, limit, invalidUTF8, malformed, unsupported
}

/// Bounded, big-endian wire reader. Input is capped before it is retained.
public struct WireReader {
    private let bytes: [UInt8]
    public private(set) var offset = 0
    public var remaining: Int { bytes.count - offset }
    public init(_ bytes: [UInt8], limit: Int = 2_097_151) throws {
        guard limit >= 0, limit <= 2_097_151, bytes.count <= limit else { throw ProtocolError.limit }
        self.bytes = bytes
    }
    public mutating func read(_ count: Int) throws -> [UInt8] {
        guard count >= 0 else { throw ProtocolError.malformed }
        guard count <= remaining else { throw ProtocolError.truncated }
        defer { offset += count }
        return Array(bytes[offset..<(offset + count)])
    }
    public mutating func byte() throws -> UInt8 {
        guard remaining > 0 else { throw ProtocolError.truncated }
        defer { offset += 1 }
        return bytes[offset]
    }
    public mutating func fixed<T: FixedWidthInteger>(_ type: T.Type = T.self) throws -> T {
        var result: T = 0
        for _ in 0..<MemoryLayout<T>.size { result = (result &<< 8) | T(truncatingIfNeeded: try byte()) }
        return result
    }
    private mutating func variable(bits: Int) throws -> UInt64 {
        var value: UInt64 = 0
        let count = (bits + 6) / 7
        for index in 0..<count {
            let b = try byte()
            let payload = UInt64(b & 127)
            if index == count - 1, payload >= (UInt64(1) << (bits - 7 * index)) {
                throw ProtocolError.overflow
            }
            value |= payload << (index * 7)
            if b & 128 == 0 { return value }
        }
        throw ProtocolError.overflow
    }
    public mutating func varInt() throws -> Int32 { Int32(bitPattern: UInt32(try variable(bits: 32))) }
    public mutating func varLong() throws -> Int64 { Int64(bitPattern: try variable(bits: 64)) }
    public mutating func string(maxUnits: Int = 32767) throws -> String {
        guard maxUnits >= 0, maxUnits <= 32767 else { throw ProtocolError.limit }
        let length = Int(try varInt())
        guard length >= 0, length <= maxUnits * 3 else { throw ProtocolError.limit }
        guard let value = String(bytes: try read(length), encoding: .utf8) else { throw ProtocolError.invalidUTF8 }
        guard value.utf16.count <= maxUnits else { throw ProtocolError.limit }
        return value
    }
    public mutating func uuid() throws -> UUID {
        let b = try read(16)
        return UUID(uuid: (b[0],b[1],b[2],b[3],b[4],b[5],b[6],b[7],b[8],b[9],b[10],b[11],b[12],b[13],b[14],b[15]))
    }
    public func finish() throws { guard remaining == 0 else { throw ProtocolError.malformed } }
}

/// Writer with a fixed maximum output size; no partial append on capacity failure.
public struct WireWriter {
    public private(set) var bytes: [UInt8] = []
    private let limit: Int
    public init(limit: Int = 2_097_151) throws {
        guard limit >= 0, limit <= 2_097_151 else { throw ProtocolError.limit }
        self.limit = limit
    }
    public mutating func write(_ value: [UInt8]) throws {
        guard value.count <= limit - bytes.count else { throw ProtocolError.limit }
        bytes.append(contentsOf: value)
    }
    public mutating func fixed<T: FixedWidthInteger>(_ value: T) throws {
        try write((0..<MemoryLayout<T>.size).reversed().map { UInt8(truncatingIfNeeded: value &>> ($0 * 8)) })
    }
    private mutating func variable(_ value: UInt64) throws {
        var remaining = value
        var result: [UInt8] = []
        repeat {
            let low = UInt8(remaining & 127)
            remaining >>= 7
            result.append(low | (remaining == 0 ? 0 : 128))
        } while remaining != 0
        try write(result)
    }
    public mutating func varInt(_ value: Int32) throws { try variable(UInt64(UInt32(bitPattern: value))) }
    public mutating func varLong(_ value: Int64) throws { try variable(UInt64(bitPattern: value)) }
    public mutating func string(_ value: String, maxUnits: Int = 32767) throws {
        guard maxUnits >= 0, maxUnits <= 32767, value.utf16.count <= maxUnits,
              value.utf8.count <= maxUnits * 3 else { throw ProtocolError.limit }
        try varInt(Int32(value.utf8.count))
        try write(Array(value.utf8))
    }
    public mutating func uuid(_ value: UUID) throws {
        var tuple = value.uuid
        try withUnsafeBytes(of: &tuple) { try write(Array($0)) }
    }
}
