import Foundation

public enum PacketContext { case handshake, statusServerbound, statusClientbound, loginServerbound, loginClientbound }
public struct ProfileProperty: Equatable {
    public let name: String
    public let value: String
    public let signature: String?
    public init(name: String, value: String, signature: String? = nil) {
        self.name = name; self.value = value; self.signature = signature
    }
}
/// Protocol 767 payloads including packet ID, excluding framing/encryption.
/// JSON strings are opaque; this codec performs no authentication or networking.
public enum Packet767: Equatable {
    case handshake(address: String, port: UInt16, nextState: Int32)
    case statusRequest, statusResponse(String)
    case loginStart(name: String, uuid: UUID)
    case disconnect(String)
    case encryptionRequest(serverID: String, publicKey: [UInt8], token: [UInt8], authenticate: Bool)
    case encryptionResponse(secret: [UInt8], token: [UInt8])
    case setCompression(Int32)
    case loginSuccess(uuid: UUID, name: String, properties: [ProfileProperty], strict: Bool)
    case loginAcknowledged

    public func encode() throws -> [UInt8] {
        var w = try WireWriter()
        switch self {
        case let .handshake(address, port, next):
            guard (1...3).contains(next) else { throw ProtocolError.malformed }
            try w.varInt(0); try w.varInt(767); try w.string(address, maxUnits: 255)
            try w.fixed(port); try w.varInt(next)
        case .statusRequest: try w.varInt(0)
        case let .statusResponse(json), let .disconnect(json): try w.varInt(0); try w.string(json)
        case let .loginStart(name, uuid):
            try w.varInt(0); try w.string(name, maxUnits: 16); try w.uuid(uuid)
        case let .encryptionRequest(id, key, token, auth):
            try w.varInt(1); try w.string(id, maxUnits: 20); try w.blob(key); try w.blob(token); try w.boolean(auth)
        case let .encryptionResponse(secret, token):
            try w.varInt(1); try w.blob(secret); try w.blob(token)
        case let .setCompression(threshold): try w.varInt(3); try w.varInt(threshold)
        case let .loginSuccess(uuid, name, properties, strict):
            guard properties.count <= 16 else { throw ProtocolError.limit }
            try w.varInt(2); try w.uuid(uuid); try w.string(name, maxUnits: 16)
            try w.varInt(Int32(properties.count))
            for p in properties {
                try w.string(p.name, maxUnits: 64); try w.string(p.value); try w.boolean(p.signature != nil)
                if let signature = p.signature { try w.string(signature, maxUnits: 1024) }
            }
            try w.boolean(strict)
        case .loginAcknowledged: try w.varInt(3)
        }
        return w.bytes
    }
    public static func decode(_ bytes: [UInt8], context: PacketContext) throws -> Self {
        var r = try WireReader(bytes)
        let id = try r.varInt()
        let packet: Self
        switch (context, id) {
        case (.handshake, 0):
            guard try r.varInt() == 767 else { throw ProtocolError.unsupported }
            let address = try r.string(maxUnits: 255)
            let port = try r.fixed(UInt16.self)
            let next = try r.varInt()
            guard (1...3).contains(next) else { throw ProtocolError.malformed }
            packet = .handshake(address: address, port: port, nextState: next)
        case (.statusServerbound, 0): packet = .statusRequest
        case (.statusClientbound, 0): packet = .statusResponse(try r.string())
        case (.loginServerbound, 0): packet = .loginStart(name: try r.string(maxUnits: 16), uuid: try r.uuid())
        case (.loginClientbound, 0): packet = .disconnect(try r.string())
        case (.loginClientbound, 1):
            packet = .encryptionRequest(serverID: try r.string(maxUnits: 20), publicKey: try r.blob(), token: try r.blob(), authenticate: try r.boolean())
        case (.loginServerbound, 1): packet = .encryptionResponse(secret: try r.blob(), token: try r.blob())
        case (.loginClientbound, 3): packet = .setCompression(try r.varInt())
        case (.loginServerbound, 3): packet = .loginAcknowledged
        case (.loginClientbound, 2):
            let uuid = try r.uuid(), name = try r.string(maxUnits: 16)
            let count = try r.varInt()
            guard count >= 0, count <= 16 else { throw ProtocolError.limit }
            var properties: [ProfileProperty] = []
            for _ in 0..<Int(count) {
                let key = try r.string(maxUnits: 64), value = try r.string()
                let signature = try r.boolean() ? r.string(maxUnits: 1024) : nil
                properties.append(ProfileProperty(name: key, value: value, signature: signature))
            }
            packet = .loginSuccess(uuid: uuid, name: name, properties: properties, strict: try r.boolean())
        default: throw ProtocolError.unsupported
        }
        try r.finish()
        return packet
    }
}

extension WireReader {
    mutating func boolean() throws -> Bool {
        let value = try byte()
        guard value <= 1 else { throw ProtocolError.malformed }
        return value == 1
    }
    mutating func blob() throws -> [UInt8] {
        let count = Int(try varInt())
        guard count >= 0, count <= 8192 else { throw ProtocolError.limit }
        return try read(count)
    }
}
extension WireWriter {
    mutating func boolean(_ value: Bool) throws { try write([value ? 1 : 0]) }
    mutating func blob(_ value: [UInt8]) throws {
        guard value.count <= 8192 else { throw ProtocolError.limit }
        try varInt(Int32(value.count)); try write(value)
    }
}
