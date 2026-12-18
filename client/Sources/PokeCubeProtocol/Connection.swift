import Foundation

/// Byte-level duplex transport. The live harness uses TCP; tests inject scripted fakes.
public protocol ByteStream: AnyObject {
    /// Writes every byte or throws.
    func write(_ bytes: [UInt8]) async throws
    /// Returns 1...max bytes, or an empty array when nothing arrived within the
    /// transport's poll interval. Throws `TransportError.closed` at end of stream.
    func read(max: Int) async throws -> [UInt8]
    func close()
}

/// Transport failures; never carry host names, addresses or OS error text.
public enum TransportError: Error, Equatable {
    case closed, resolve, connect, io, timeout, configuration
}

/// Stream deframer/framer with optional zlib compression and AES/CFB8 encryption.
/// Order on send: packet -> framing (compression) -> cipher. Reverse on receive.
/// Encryption, once enabled, stays on for both directions for the connection lifetime.
public final class PacketConnection {
    public static let maxFrame = 2_097_151
    private let stream: ByteStream
    private var framing: PacketFraming
    private var encryptor: CFB8Stream?
    private var decryptor: CFB8Stream?
    /// Plaintext (already decrypted) bytes not yet consumed as frames.
    private var inbox: [UInt8] = []
    public private(set) var failed = false
    public var isEncrypted: Bool { encryptor != nil }
    public var compressionThreshold: Int? { framing.threshold }

    public init(stream: ByteStream) {
        self.stream = stream
        // Construction with nil threshold cannot fail.
        self.framing = try! PacketFraming(threshold: nil)
    }
    /// Shared secret is both key and IV for each direction (separate cipher states).
    public func enableEncryption(secret: [UInt8]) throws {
        guard encryptor == nil else { throw ProtocolError.malformed }
        // Any buffered bytes would have been read as plaintext but belong to the cipher stream.
        guard inbox.isEmpty else { throw ProtocolError.malformed }
        encryptor = try CFB8Stream(key: secret, iv: secret, decrypt: false)
        decryptor = try CFB8Stream(key: secret, iv: secret, decrypt: true)
    }
    /// Negative threshold disables compression, as specified for Set Compression.
    public func setCompression(_ threshold: Int32) throws {
        framing = try PacketFraming(threshold: threshold < 0 ? nil : Int(threshold))
    }
    public func send(_ packet: [UInt8]) async throws {
        guard !failed else { throw ProtocolError.malformed }
        do {
            var frame = try framing.encode(packet)
            if let encryptor { frame = try encryptor.update(frame) }
            try await stream.write(frame)
        } catch { failed = true; throw error }
    }
    /// Returns one decoded packet (id + body), or nil when the transport was idle.
    public func receive() async throws -> [UInt8]? {
        guard !failed else { throw ProtocolError.malformed }
        do {
            while true {
                if let frame = try nextFrame() { return try framing.decode(frame) }
                let chunk = try await stream.read(max: 65536)
                if chunk.isEmpty { return nil }
                inbox += try decryptor?.update(chunk) ?? chunk
            }
        } catch { failed = true; throw error }
    }
    public func close() { stream.close() }

    /// Splits one complete frame (length prefix included) off the inbox, if available.
    private func nextFrame() throws -> [UInt8]? {
        var length = 0
        var prefix = 0
        while true {
            guard prefix < inbox.count else { return nil }
            guard prefix < 3 else { throw ProtocolError.overflow }
            let byte = inbox[prefix]
            length |= Int(byte & 0x7F) << (7 * prefix)
            prefix += 1
            if byte & 0x80 == 0 { break }
        }
        guard length > 0, prefix + length <= Self.maxFrame else { throw ProtocolError.limit }
        guard inbox.count >= prefix + length else { return nil }
        let frame = Array(inbox[0..<(prefix + length)])
        inbox.removeSubrange(0..<(prefix + length))
        return frame
    }
}
