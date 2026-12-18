import Foundation

/// Every protocol 767 packet id used by the join flow, in one place so a source audit
/// (docs/protocol/M2b-notes.md) can be checked line by line. Ids not listed here are
/// ignored in play and rejected in login/configuration.
public enum IDs767 {
    public enum LoginClientbound {
        public static let disconnect: Int32 = 0x00, encryptionRequest: Int32 = 0x01, success: Int32 = 0x02
        public static let setCompression: Int32 = 0x03, pluginRequest: Int32 = 0x04, cookieRequest: Int32 = 0x05
    }
    public enum LoginServerbound {
        public static let start: Int32 = 0x00, encryptionResponse: Int32 = 0x01, pluginResponse: Int32 = 0x02
        public static let acknowledged: Int32 = 0x03, cookieResponse: Int32 = 0x04
    }
    public enum ConfigClientbound {
        public static let cookieRequest: Int32 = 0x00, pluginMessage: Int32 = 0x01, disconnect: Int32 = 0x02
        public static let finish: Int32 = 0x03, keepAlive: Int32 = 0x04, ping: Int32 = 0x05, resetChat: Int32 = 0x06
        public static let registryData: Int32 = 0x07, removeResourcePack: Int32 = 0x08, addResourcePack: Int32 = 0x09
        public static let storeCookie: Int32 = 0x0A, transfer: Int32 = 0x0B, featureFlags: Int32 = 0x0C
        public static let updateTags: Int32 = 0x0D, knownPacks: Int32 = 0x0E, customReportDetails: Int32 = 0x0F
        public static let serverLinks: Int32 = 0x10
    }
    public enum ConfigServerbound {
        public static let clientInformation: Int32 = 0x00, cookieResponse: Int32 = 0x01, pluginMessage: Int32 = 0x02
        public static let finishAcknowledged: Int32 = 0x03, keepAlive: Int32 = 0x04, pong: Int32 = 0x05
        public static let resourcePackResponse: Int32 = 0x06, knownPacks: Int32 = 0x07
    }
    public enum PlayClientbound {
        public static let bundleDelimiter: Int32 = 0x00, chunkBatchFinished: Int32 = 0x0C, chunkBatchStart: Int32 = 0x0D
        public static let cookieRequest: Int32 = 0x16, disconnect: Int32 = 0x1D, keepAlive: Int32 = 0x26
        public static let chunkData: Int32 = 0x27, updateLight: Int32 = 0x2A, login: Int32 = 0x2B
        public static let ping: Int32 = 0x35, synchronizePosition: Int32 = 0x40, startConfiguration: Int32 = 0x69
        public static let transfer: Int32 = 0x73
    }
    public enum PlayServerbound {
        public static let confirmTeleport: Int32 = 0x00, chunkBatchReceived: Int32 = 0x08
        public static let acknowledgeConfiguration: Int32 = 0x0C, cookieResponse: Int32 = 0x11
        public static let keepAlive: Int32 = 0x18, positionAndRotation: Int32 = 0x1B, pong: Int32 = 0x27
    }
}

/// Builders for serverbound packets (id + body).
public enum Serverbound767 {
    static func packet(_ id: Int32, _ body: (inout WireWriter) throws -> Void = { _ in }) throws -> [UInt8] {
        var w = try WireWriter()
        try w.varInt(id)
        try body(&w)
        return w.bytes
    }
    public static func clientInformation(viewDistance: Int8) throws -> [UInt8] {
        try packet(IDs767.ConfigServerbound.clientInformation) { w in
            try w.string("en_us", maxUnits: 16)
            try w.fixed(viewDistance)
            try w.varInt(2)            // chat mode: hidden (no chat content needed)
            try w.boolean(false)       // chat colors
            try w.fixed(UInt8(0x7F))   // displayed skin parts
            try w.varInt(1)            // main hand: right
            try w.boolean(false)       // text filtering
            try w.boolean(false)       // allow server listings
        }
    }
    public static func brand(_ name: String) throws -> [UInt8] {
        try packet(IDs767.ConfigServerbound.pluginMessage) { w in
            try w.string("minecraft:brand", maxUnits: 32767)
            try w.string(name, maxUnits: 64)
        }
    }
    /// Declares no known packs: the server then sends registry entries with full data.
    public static func knownPacks(_ packs: [KnownPack] = []) throws -> [UInt8] {
        try packet(IDs767.ConfigServerbound.knownPacks) { w in
            try w.varInt(Int32(packs.count))
            for pack in packs { try w.string(pack.namespace); try w.string(pack.id); try w.string(pack.version) }
        }
    }
    public static func long(_ id: Int32, _ value: Int64) throws -> [UInt8] { try packet(id) { try $0.fixed(value) } }
    public static func int(_ id: Int32, _ value: Int32) throws -> [UInt8] { try packet(id) { try $0.fixed(value) } }
    public static func cookieResponse(_ id: Int32, key: String) throws -> [UInt8] {
        try packet(id) { w in try w.string(key); try w.boolean(false) }
    }
    public static func loginPluginResponse(messageID: Int32) throws -> [UInt8] {
        try packet(IDs767.LoginServerbound.pluginResponse) { w in try w.varInt(messageID); try w.boolean(false) }
    }
    /// Result 1 = declined.
    public static func resourcePackDeclined(_ uuid: UUID) throws -> [UInt8] {
        try packet(IDs767.ConfigServerbound.resourcePackResponse) { w in try w.uuid(uuid); try w.varInt(1) }
    }
    public static func confirmTeleport(_ id: Int32) throws -> [UInt8] {
        try packet(IDs767.PlayServerbound.confirmTeleport) { try $0.varInt(id) }
    }
    public static func chunkBatchReceived(chunksPerTick: Float) throws -> [UInt8] {
        try packet(IDs767.PlayServerbound.chunkBatchReceived) { try $0.fixed(chunksPerTick.bitPattern) }
    }
    public static func positionAndRotation(_ p: PlayerPosition, onGround: Bool) throws -> [UInt8] {
        try packet(IDs767.PlayServerbound.positionAndRotation) { w in
            try w.fixed(p.x.bitPattern); try w.fixed(p.y.bitPattern); try w.fixed(p.z.bitPattern)
            try w.fixed(p.yaw.bitPattern); try w.fixed(p.pitch.bitPattern); try w.boolean(onGround)
        }
    }
}

public struct KnownPack: Equatable {
    public let namespace: String, id: String, version: String
    public init(namespace: String, id: String, version: String) { self.namespace = namespace; self.id = id; self.version = version }
}
public struct PlayerPosition: Equatable {
    public var x: Double, y: Double, z: Double, yaw: Float, pitch: Float
    public init(x: Double, y: Double, z: Double, yaw: Float, pitch: Float) {
        self.x = x; self.y = y; self.z = z; self.yaw = yaw; self.pitch = pitch
    }
}

extension WireReader {
    /// Resource identifiers ("namespace:path"), max 32767 units as in the protocol.
    mutating func identifier() throws -> String {
        let value = try string(maxUnits: 32767)
        guard !value.isEmpty else { throw ProtocolError.malformed }
        return value
    }
    mutating func double() throws -> Double { Double(bitPattern: try fixed(UInt64.self)) }
    mutating func float() throws -> Float { Float(bitPattern: try fixed(UInt32.self)) }
    mutating func count(max: Int) throws -> Int {
        let value = Int(try varInt())
        guard value >= 0, value <= max else { throw ProtocolError.limit }
        return value
    }
    mutating func rest(max: Int = 1_048_576) throws -> [UInt8] {
        guard remaining <= max else { throw ProtocolError.limit }
        return try read(remaining)
    }
}

/// Decoders for the clientbound bodies (after the id) the join flow interprets.
public enum Clientbound767 {
    public struct RegistryEntry: Equatable {
        public let id: String
        public let data: NBT?
    }
    public struct RegistryData: Equatable {
        public let registry: String
        public let entries: [RegistryEntry]
    }
    public static func registryData(_ body: [UInt8]) throws -> RegistryData {
        var r = try WireReader(body)
        let registry = try r.identifier()
        let count = try r.count(max: 8192)
        var entries: [RegistryEntry] = []
        for _ in 0..<count {
            let id = try r.identifier()
            var data: NBT? = nil
            if try r.boolean() { data = try NBT.read(from: &r) }
            entries.append(RegistryEntry(id: id, data: data))
        }
        try r.finish()
        return RegistryData(registry: registry, entries: entries)
    }
    /// Returns (registries, total tags). Entries are bounded and discarded.
    public static func updateTags(_ body: [UInt8]) throws -> (registries: Int, tags: Int) {
        var r = try WireReader(body)
        let registries = try r.count(max: 1024)
        var tags = 0
        for _ in 0..<registries {
            _ = try r.identifier()
            let count = try r.count(max: 65536)
            for _ in 0..<count {
                _ = try r.identifier()
                let values = try r.count(max: 65536)
                guard values <= r.remaining else { throw ProtocolError.truncated }
                for _ in 0..<values { guard try r.varInt() >= 0 else { throw ProtocolError.malformed } }
            }
            tags += count
            guard tags <= 262144 else { throw ProtocolError.limit }
        }
        try r.finish()
        return (registries, tags)
    }
    public static func knownPacks(_ body: [UInt8]) throws -> [KnownPack] {
        var r = try WireReader(body)
        let count = try r.count(max: 64)
        var packs: [KnownPack] = []
        for _ in 0..<count {
            packs.append(KnownPack(namespace: try r.string(), id: try r.string(), version: try r.string()))
        }
        try r.finish()
        return packs
    }
    public static func featureFlags(_ body: [UInt8]) throws -> [String] {
        var r = try WireReader(body)
        let count = try r.count(max: 256)
        var flags: [String] = []
        for _ in 0..<count { flags.append(try r.identifier()) }
        try r.finish()
        return flags
    }
    public struct PlayLogin: Equatable {
        public let entityID: Int32
        public let dimensionNames: [String]
        public let viewDistance: Int32
        public let dimensionType: Int32
        public let dimensionName: String
        public let gameMode: UInt8
    }
    /// Login (play), protocol 767 field order.
    public static func playLogin(_ body: [UInt8]) throws -> PlayLogin {
        var r = try WireReader(body)
        let entity = try r.fixed(Int32.self)
        _ = try r.boolean()                       // hardcore
        let dimensionCount = try r.count(max: 1024)
        var names: [String] = []
        for _ in 0..<dimensionCount { names.append(try r.identifier()) }
        _ = try r.varInt()                        // max players
        let view = try r.varInt()
        _ = try r.varInt()                        // simulation distance
        _ = try r.boolean(); _ = try r.boolean(); _ = try r.boolean() // reduced debug, respawn screen, limited crafting
        let dimensionType = try r.varInt()
        let dimensionName = try r.identifier()
        _ = try r.fixed(Int64.self)               // hashed seed
        let gameMode = try r.byte()
        _ = try r.byte()                          // previous game mode
        _ = try r.boolean(); _ = try r.boolean()  // debug, flat
        if try r.boolean() { _ = try r.identifier(); _ = try r.fixed(Int64.self) } // death location
        _ = try r.varInt()                        // portal cooldown
        _ = try r.boolean()                       // enforces secure chat
        try r.finish()
        guard dimensionType >= 0 else { throw ProtocolError.malformed }
        return PlayLogin(entityID: entity, dimensionNames: names, viewDistance: view,
                         dimensionType: dimensionType, dimensionName: dimensionName, gameMode: gameMode)
    }
    public struct Teleport: Equatable {
        public let position: PlayerPosition
        public let flags: UInt8
        public let id: Int32
    }
    public static func synchronizePosition(_ body: [UInt8]) throws -> Teleport {
        var r = try WireReader(body)
        let position = PlayerPosition(x: try r.double(), y: try r.double(), z: try r.double(),
                                      yaw: try r.float(), pitch: try r.float())
        let flags = try r.byte()
        let id = try r.varInt()
        try r.finish()
        return Teleport(position: position, flags: flags, id: id)
    }
    public static func long(_ body: [UInt8]) throws -> Int64 {
        var r = try WireReader(body); let value = try r.fixed(Int64.self); try r.finish(); return value
    }
    public static func int(_ body: [UInt8]) throws -> Int32 {
        var r = try WireReader(body); let value = try r.fixed(Int32.self); try r.finish(); return value
    }
    public static func varInt(_ body: [UInt8]) throws -> Int32 {
        var r = try WireReader(body); let value = try r.varInt(); try r.finish(); return value
    }
    public static func identifierOnly(_ body: [UInt8]) throws -> String {
        var r = try WireReader(body); let value = try r.identifier(); try r.finish(); return value
    }
    /// Plugin message channel; payload is bounded and discarded.
    public static func pluginChannel(_ body: [UInt8]) throws -> String {
        var r = try WireReader(body); let channel = try r.identifier(); _ = try r.rest(); return channel
    }
    public static func loginPluginRequest(_ body: [UInt8]) throws -> (messageID: Int32, channel: String) {
        var r = try WireReader(body)
        let id = try r.varInt(), channel = try r.identifier()
        _ = try r.rest()
        return (id, channel)
    }
    /// Add Resource Pack (configuration): only the UUID and forced flag are retained.
    public static func addResourcePack(_ body: [UInt8]) throws -> (uuid: UUID, forced: Bool) {
        var r = try WireReader(body)
        let uuid = try r.uuid()
        _ = try r.string(maxUnits: 32767)   // URL (never logged)
        _ = try r.string(maxUnits: 40)      // hash
        let forced = try r.boolean()
        if try r.boolean() { _ = try NBT.read(from: &r) }
        try r.finish()
        return (uuid, forced)
    }
    /// Text component carried as network NBT (configuration/play disconnect).
    public static func nbtText(_ body: [UInt8]) throws -> String {
        var r = try WireReader(body)
        guard let value = try NBT.read(from: &r) else { throw ProtocolError.malformed }
        try r.finish()
        return TextComponent.plain(value)
    }
}

/// Flattens chat components to a short, sanitized, non-sensitive line.
public enum TextComponent {
    public static func plain(_ nbt: NBT) -> String {
        var parts: [String] = []
        collect(nbt, into: &parts, depth: 0)
        return sanitize(parts.joined(separator: " "))
    }
    /// Login-phase disconnect reason is a JSON text component string.
    public static func plain(json: String) -> String {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            return sanitize(json)
        }
        var parts: [String] = []
        collect(json: object, into: &parts, depth: 0)
        return sanitize(parts.joined(separator: " "))
    }
    private static func text(_ bytes: [UInt8]) -> String { String(decoding: bytes, as: UTF8.self) }
    private static func collect(_ nbt: NBT, into parts: inout [String], depth: Int) {
        guard depth < 8, parts.count < 16 else { return }
        switch nbt {
        case let .string(bytes): parts.append(text(bytes))
        case let .list(_, values): for value in values { collect(value, into: &parts, depth: depth + 1) }
        case .compound:
            if case let .string(bytes)? = nbt["translate"] { parts.append(text(bytes)) }
            if case let .string(bytes)? = nbt["text"], !bytes.isEmpty { parts.append(text(bytes)) }
            if case let .string(bytes)? = nbt[""], !bytes.isEmpty { parts.append(text(bytes)) }
            if let extra = nbt["extra"] { collect(extra, into: &parts, depth: depth + 1) }
        default: break
        }
    }
    private static func collect(json: Any, into parts: inout [String], depth: Int) {
        guard depth < 8, parts.count < 16 else { return }
        if let value = json as? String { parts.append(value); return }
        if let list = json as? [Any] { for value in list { collect(json: value, into: &parts, depth: depth + 1) }; return }
        guard let object = json as? [String: Any] else { return }
        if let key = object["translate"] as? String { parts.append(key) }
        if let value = object["text"] as? String, !value.isEmpty { parts.append(value) }
        if let extra = object["extra"] { collect(json: extra, into: &parts, depth: depth + 1) }
    }
    /// Keeps a conservative ASCII subset, redacts IPv4-like and long hex/token-like runs,
    /// caps the length. The CI log guard re-checks this independently.
    public static func sanitize(_ input: String) -> String {
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 ._:,!'()-")
        var output = String(input.prefix(512).map { allowed.contains($0) ? $0 : " " })
        output = output.replacingOccurrences(of: "[0-9]{1,3}([.][0-9]{1,3}){3}", with: "<ip>", options: .regularExpression)
        output = output.replacingOccurrences(of: "[0-9A-Fa-f-]{12,}", with: "<id>", options: .regularExpression)
        output = output.replacingOccurrences(of: "[A-Za-z0-9_.-]{40,}", with: "<redacted>", options: .regularExpression)
        output = output.replacingOccurrences(of: " +", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return String(output.prefix(160))
    }
}
