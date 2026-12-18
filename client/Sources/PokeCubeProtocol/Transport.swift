import Platform

/// Stateful, single-direction cipher. Serialize calls; never reuse for the other direction.
/// A failed update invalidates this stream. Key and IV must each contain 16 bytes.
public final class CFB8Stream {
    private var state: UnsafeMutableRawPointer?
    public init(key: [UInt8], iv: [UInt8], decrypt: Bool) throws {
        guard key.count == 16, iv.count == 16 else { throw ProtocolError.limit }
        state = key.withUnsafeBufferPointer { k in
            iv.withUnsafeBufferPointer { v in pc_cipher(k.baseAddress, v.baseAddress, decrypt ? 1 : 0) }
        }
        guard state != nil else { throw ProtocolError.unsupported }
    }
    deinit { pc_release(state) }
    public func update(_ input: [UInt8]) throws -> [UInt8] {
        guard let active = state else { throw ProtocolError.malformed }
        guard input.count <= 2_097_151 else { throw ProtocolError.limit }
        if input.isEmpty { return [] }
        var output = [UInt8](repeating: 0, count: input.count)
        let success = output.withUnsafeMutableBufferPointer { out in
            input.withUnsafeBufferPointer { pc_update(active, $0.baseAddress, $0.count, out.baseAddress) }
        }
        guard success != 0 else {
            pc_release(state); state = nil
            throw ProtocolError.malformed
        }
        return output
    }
}

/// Whole-frame codec: caller supplies exactly one frame, including length prefix.
/// Hard caps: wire body 2,097,151 bytes, inflated body 1,048,576 bytes.
/// nil threshold disables compression; nonnegative thresholds enable it.
public struct PacketFraming {
    public let threshold: Int?
    public init(threshold: Int? = nil) throws {
        if let threshold { guard threshold >= 0, threshold <= 1_048_576 else { throw ProtocolError.limit } }
        self.threshold = threshold
    }
    public func encode(_ packet: [UInt8]) throws -> [UInt8] {
        guard !packet.isEmpty, packet.count <= 1_048_576 else { throw ProtocolError.limit }
        var body = try WireWriter()
        if let threshold {
            if packet.count >= threshold {
                try body.varInt(Int32(packet.count))
                var output = [UInt8](repeating: 0, count: packet.count + packet.count / 1000 + 64)
                var size = output.count
                let ok = output.withUnsafeMutableBufferPointer { out in
                    packet.withUnsafeBufferPointer { pc_deflate($0.baseAddress, $0.count, out.baseAddress, &size) }
                }
                guard ok != 0 else { throw ProtocolError.malformed }
                try body.write(Array(output.prefix(size)))
            } else { try body.varInt(0); try body.write(packet) }
        } else { try body.write(packet) }
        var result = try WireWriter()
        try result.varInt(Int32(body.bytes.count))
        try result.write(body.bytes)
        return result.bytes
    }
    public func decode(_ frame: [UInt8]) throws -> [UInt8] {
        var outer = try WireReader(frame)
        let length = Int(try outer.varInt())
        guard outer.offset <= 3, length > 0 else { throw ProtocolError.malformed }
        var body = try WireReader(try outer.read(length))
        try outer.finish()
        guard let threshold else {
            guard body.remaining <= 1_048_576 else { throw ProtocolError.limit }
            return try body.read(body.remaining)
        }
        let size = Int(try body.varInt())
        guard size >= 0, size <= 1_048_576 else { throw ProtocolError.limit }
        if size == 0 {
            guard body.remaining > 0, body.remaining < threshold else { throw ProtocolError.malformed }
            return try body.read(body.remaining)
        }
        guard size >= threshold else { throw ProtocolError.malformed }
        let compressed = try body.read(body.remaining)
        var output = [UInt8](repeating: 0, count: size)
        let ok = output.withUnsafeMutableBufferPointer { out in
            compressed.withUnsafeBufferPointer { pc_inflate($0.baseAddress, $0.count, out.baseAddress, size) }
        }
        guard ok != 0 else { throw ProtocolError.malformed }
        return output
    }
}
