import Foundation
import CryptoKit
import Security

/// Failures of the online-mode encryption handshake. No key material is carried.
public enum HandshakeCryptoError: Error, Equatable {
    case invalidPublicKey, unsupportedKeySize, encryptionFailed, randomUnavailable, invalidServerID
}

/// Minecraft "server hash": SHA-1 over server id (ISO-8859-1), shared secret and the
/// server public key DER, rendered as a signed two's-complement hex number without
/// leading zeros (negative values get a "-" prefix).
public enum ServerHash {
    public static func digest(serverID: String, secret: [UInt8], publicKey: [UInt8]) throws -> String {
        guard serverID.utf16.count <= 20, let id = serverID.data(using: .isoLatin1) else {
            throw HandshakeCryptoError.invalidServerID
        }
        var hasher = Insecure.SHA1()
        hasher.update(data: id)
        hasher.update(data: Data(secret))
        hasher.update(data: Data(publicKey))
        return signedHex(Array(hasher.finalize()))
    }
    /// Hash of arbitrary bytes; used by the published name vectors.
    public static func digest(of bytes: [UInt8]) -> String {
        signedHex(Array(Insecure.SHA1.hash(data: Data(bytes))))
    }
    public static func signedHex(_ digest: [UInt8]) -> String {
        var bytes = digest
        let negative = (bytes.first ?? 0) & 0x80 != 0
        if negative {
            // Two's-complement negation: invert, then add one from the least significant byte.
            var carry = true
            for index in stride(from: bytes.count - 1, through: 0, by: -1) {
                bytes[index] = ~bytes[index]
                if carry {
                    let (value, overflow) = bytes[index].addingReportingOverflow(1)
                    bytes[index] = value
                    carry = overflow
                }
            }
        }
        let digits = Array("0123456789abcdef")
        var hex = ""
        for byte in bytes {
            hex.append(digits[Int(byte >> 4)]); hex.append(digits[Int(byte & 15)])
        }
        while hex.count > 1 && hex.hasPrefix("0") { hex.removeFirst() }
        return (negative ? "-" : "") + hex
    }
}

/// RSA public-key helpers built on the system Security framework (no custom RSA).
public enum ServerKey {
    /// DER OID 1.2.840.113549.1.1.1 (rsaEncryption).
    static let rsaOID: [UInt8] = [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x01]

    /// Extracts the PKCS#1 RSAPublicKey from an X.509 SubjectPublicKeyInfo DER blob.
    /// Strict: definite lengths only, no trailing bytes, rsaEncryption OID required.
    public static func pkcs1(fromSPKI der: [UInt8]) throws -> [UInt8] {
        guard !der.isEmpty, der.count <= 8192 else { throw HandshakeCryptoError.invalidPublicKey }
        var outer = DERReader(der)
        var spki = DERReader(try outer.element(tag: 0x30))
        try outer.finish()
        var algorithm = DERReader(try spki.element(tag: 0x30))
        guard try algorithm.element(tag: 0x06) == rsaOID else { throw HandshakeCryptoError.invalidPublicKey }
        if !algorithm.isAtEnd {
            guard try algorithm.element(tag: 0x05).isEmpty else { throw HandshakeCryptoError.invalidPublicKey }
        }
        try algorithm.finish()
        let bits = try spki.element(tag: 0x03)
        try spki.finish()
        guard bits.count > 1, bits[0] == 0 else { throw HandshakeCryptoError.invalidPublicKey }
        let key = Array(bits.dropFirst())
        var rsa = DERReader(key)
        var fields = DERReader(try rsa.element(tag: 0x30))
        try rsa.finish()
        _ = try fields.element(tag: 0x02); _ = try fields.element(tag: 0x02)
        try fields.finish()
        return key
    }
    /// RSA PKCS#1 v1.5 encryption with the server key (1024...4096-bit accepted).
    public static func encrypt(_ plain: [UInt8], spki: [UInt8]) throws -> [UInt8] {
        let pkcs1 = try pkcs1(fromSPKI: spki)
        let attributes: [String: Any] = [kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
                                         kSecAttrKeyClass as String: kSecAttrKeyClassPublic]
        var error: Unmanaged<CFError>?
        guard let key = SecKeyCreateWithData(Data(pkcs1) as CFData, attributes as CFDictionary, &error) else {
            error?.release()
            throw HandshakeCryptoError.invalidPublicKey
        }
        let block = SecKeyGetBlockSize(key)
        guard (128...512).contains(block) else { throw HandshakeCryptoError.unsupportedKeySize }
        guard SecKeyIsAlgorithmSupported(key, .encrypt, .rsaEncryptionPKCS1), plain.count <= block - 11 else {
            throw HandshakeCryptoError.encryptionFailed
        }
        guard let output = SecKeyCreateEncryptedData(key, .rsaEncryptionPKCS1, Data(plain) as CFData, &error) as Data? else {
            error?.release()
            throw HandshakeCryptoError.encryptionFailed
        }
        return Array(output)
    }
    /// Cryptographically secure random bytes from the system RNG.
    public static func randomBytes(_ count: Int) throws -> [UInt8] {
        guard count > 0, count <= 64 else { throw HandshakeCryptoError.randomUnavailable }
        var bytes = [UInt8](repeating: 0, count: count)
        guard SecRandomCopyBytes(kSecRandomDefault, count, &bytes) == errSecSuccess else {
            throw HandshakeCryptoError.randomUnavailable
        }
        return bytes
    }
}

/// Minimal bounded DER reader for the SubjectPublicKeyInfo envelope only.
struct DERReader {
    private let bytes: [UInt8]
    private var offset = 0
    init(_ bytes: [UInt8]) { self.bytes = bytes }
    var isAtEnd: Bool { offset == bytes.count }
    mutating func next() throws -> UInt8 {
        guard offset < bytes.count else { throw HandshakeCryptoError.invalidPublicKey }
        defer { offset += 1 }
        return bytes[offset]
    }
    mutating func element(tag: UInt8) throws -> [UInt8] {
        guard try next() == tag else { throw HandshakeCryptoError.invalidPublicKey }
        let first = try next()
        var length = 0
        if first < 0x80 {
            length = Int(first)
        } else {
            let count = Int(first & 0x7F)
            guard (1...3).contains(count) else { throw HandshakeCryptoError.invalidPublicKey }
            for _ in 0..<count { length = length << 8 | Int(try next()) }
            guard length >= 0x80 else { throw HandshakeCryptoError.invalidPublicKey }
        }
        guard length <= bytes.count - offset else { throw HandshakeCryptoError.invalidPublicKey }
        defer { offset += length }
        return Array(bytes[offset..<(offset + length)])
    }
    func finish() throws { guard isAtEnd else { throw HandshakeCryptoError.invalidPublicKey } }
}
