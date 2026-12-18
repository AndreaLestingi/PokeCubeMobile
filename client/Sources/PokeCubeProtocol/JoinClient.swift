import Foundation

public enum JoinPhase: String, Equatable { case login, config, play }

/// Typed failures of the join flow. Reasons are already sanitized; no host, token or
/// full UUID is ever stored in an error.
public enum JoinError: Error, Equatable {
    case serverDisconnect(phase: JoinPhase, reason: String)
    case unexpectedPacket(phase: JoinPhase, id: Int32)
    case malformedPacket(phase: JoinPhase, id: Int32, ProtocolError)
    case unsupported(phase: JoinPhase, feature: String)
    case profileMismatch
    case timeout(phase: JoinPhase)
    case noChunk
}

public enum JoinEvent: Equatable {
    case handshakeSent
    case encryptionEnabled(authenticated: Bool)
    case compression(threshold: Int32)
    case loginSuccess
    case loginPluginDeclined(channel: String)
    case cookieAnswered(JoinPhase)
    case pluginMessage(JoinPhase, channel: String)
    case knownPacks(server: Int, client: Int)
    case registry(id: String, entries: Int, withData: Int)
    case featureFlags(Int)
    case tags(registries: Int, tags: Int)
    case resourcePackDeclined(forced: Bool)
    case keepAlive(JoinPhase)
    case ping(JoinPhase)
    case configurationFinished
    case playLogin(dimension: String, sections: Int?)
    case teleportConfirmed
    case chunkBatchStart
    case chunkBatchAcknowledged(size: Int32)
    case lightUpdate(x: Int32, z: Int32, sky: Int, block: Int)
    case chunk(x: Int32, z: Int32)
    case reconfiguration
    case ignoredPlayPackets(Int)

    /// Fixed-format log line; the CI guard (client/join-log.py) allowlists these shapes.
    public var line: String {
        switch self {
        case .handshakeSent: return "join: handshake sent"
        case let .encryptionEnabled(auth): return "login: encryption enabled session=" + (auth ? "joined" : "skipped")
        case let .compression(t): return "login: compression threshold=\(t)"
        case .loginSuccess: return "login: success"
        case let .loginPluginDeclined(ch): return "login: plugin request declined " + Self.safe(ch)
        case let .cookieAnswered(p): return p.rawValue + ": cookie request answered empty"
        case let .pluginMessage(p, ch): return p.rawValue + ": plugin message " + Self.safe(ch)
        case let .knownPacks(s, c): return "config: known packs server=\(s) client=\(c)"
        case let .registry(id, n, d): return "config: registry " + Self.safe(id) + " entries=\(n) data=\(d)"
        case let .featureFlags(n): return "config: feature flags=\(n)"
        case let .tags(r, t): return "config: tags registries=\(r) tags=\(t)"
        case let .resourcePackDeclined(f): return "config: resource pack declined forced=\(f)"
        case let .keepAlive(p): return p.rawValue + ": keep-alive answered"
        case let .ping(p): return p.rawValue + ": ping answered"
        case .configurationFinished: return "config: finished"
        case let .playLogin(d, s): return "play: login dimension=" + Self.safe(d) + " sections=" + (s.map { String($0) } ?? "unknown")
        case .teleportConfirmed: return "play: teleport confirmed"
        case .chunkBatchStart: return "play: chunk batch start"
        case let .chunkBatchAcknowledged(n): return "play: chunk batch acknowledged size=\(n)"
        case let .lightUpdate(x, z, s, b): return "play: light update x=\(x) z=\(z) sky=\(s) block=\(b)"
        case let .chunk(x, z): return "play: chunk data x=\(x) z=\(z)"
        case .reconfiguration: return "play: reconfiguration acknowledged"
        case let .ignoredPlayPackets(n): return "play: ignored packets=\(n)"
        }
    }
    /// Identifiers are printed only when they look like "namespace:path".
    static func safe(_ identifier: String) -> String {
        identifier.count <= 96 && identifier.range(of: "^[a-z0-9_.-]+:[a-z0-9_./-]+$", options: .regularExpression) != nil
            ? identifier : "<invalid-id>"
    }
}

public struct JoinOptions {
    public var host: String
    public var port: UInt16
    public var viewDistance: Int8 = 2
    /// Maximum silence from the server before failing (seconds).
    public var idleTimeout: Double = 30
    /// Maximum time from connect to the first decoded chunk (seconds).
    public var deadline: Double = 120
    /// Keep answering keep-alives this long after the first chunk (seconds).
    public var linger: Double = 0
    public var brand = "pokecube-mobile"
    /// Reject servers that complete login without encryption (offline mode).
    public var requireEncryption = true
    public init(host: String, port: UInt16) { self.host = host; self.port = port }
}

public struct JoinProfile {
    public let name: String
    public let id: UUID
    public init(name: String, id: UUID) { self.name = name; self.id = id }
}

/// Headless protocol 767 client: login (online mode), configuration, play until one
/// chunk is decoded. Networking, clock, randomness and session join are injected.
public final class JoinClient {
    private let connection: PacketConnection
    private let options: JoinOptions
    private let profile: JoinProfile
    private let authenticate: (String) async throws -> Void
    private let now: () -> Double
    private let random: (Int) throws -> [UInt8]
    private let events: (JoinEvent) -> Void

    public private(set) var phase: JoinPhase = .login
    public private(set) var registryCounts: [String: Int] = [:]
    private var dimensionTypes: [Clientbound767.RegistryEntry] = []
    private var sectionCount: Int?
    private var playLoginSeen = false
    private var position = PlayerPosition(x: 0, y: 0, z: 0, yaw: 0, pitch: 0)
    private var firstChunk: ChunkColumn?
    private var lightLogged = false
    private var ignored = 0

    public init(connection: PacketConnection, options: JoinOptions, profile: JoinProfile,
                authenticate: @escaping (String) async throws -> Void,
                now: @escaping () -> Double,
                random: @escaping (Int) throws -> [UInt8] = ServerKey.randomBytes,
                events: @escaping (JoinEvent) -> Void = { _ in }) {
        self.connection = connection; self.options = options; self.profile = profile
        self.authenticate = authenticate; self.now = now; self.random = random; self.events = events
    }

    /// Runs until the first chunk is decoded (plus `linger`), then returns it.
    /// The caller closes the transport afterwards; Java protocol has no client "quit" packet.
    public func run() async throws -> ChunkColumn {
        let start = now()
        try await connection.send(Packet767.handshake(address: options.host, port: options.port, nextState: 2).encode())
        try await connection.send(Packet767.loginStart(name: profile.name, uuid: profile.id).encode())
        events(.handshakeSent)
        var lastPacket = start
        var chunkTime = 0.0
        while true {
            if let chunk = firstChunk, now() - chunkTime >= options.linger {
                if ignored > 0 { events(.ignoredPlayPackets(ignored)) }
                return chunk
            }
            if firstChunk == nil, now() - start > options.deadline { throw JoinError.noChunk }
            let received: [UInt8]?
            do { received = try await connection.receive() }
            catch let error as ProtocolError { throw JoinError.malformedPacket(phase: phase, id: -1, error) }
            guard let packet = received else {
                if now() - lastPacket > options.idleTimeout { throw JoinError.timeout(phase: phase) }
                continue
            }
            lastPacket = now()
            var reader = try WireReader(packet)
            let id: Int32
            do { id = try reader.varInt() } catch let error as ProtocolError {
                throw JoinError.malformedPacket(phase: phase, id: -1, error)
            }
            let body = Array(packet[reader.offset...])
            let current = phase
            do {
                switch current {
                case .login: try await login(id, packet: packet, body: body)
                case .config: try await configuration(id, body: body)
                case .play:
                    let hadChunk = firstChunk != nil
                    try await play(id, body: body)
                    if !hadChunk, firstChunk != nil { chunkTime = now() }
                }
            } catch let error as ProtocolError {
                throw JoinError.malformedPacket(phase: current, id: id, error)
            }
        }
    }

    // MARK: login

    private func login(_ id: Int32, packet: [UInt8], body: [UInt8]) async throws {
        typealias C = IDs767.LoginClientbound
        switch id {
        case C.disconnect:
            var r = try WireReader(body)
            let json = try r.string()
            try r.finish()
            throw JoinError.serverDisconnect(phase: .login, reason: TextComponent.plain(json: json))
        case C.encryptionRequest:
            guard !connection.isEncrypted else { throw JoinError.unexpectedPacket(phase: .login, id: id) }
            guard case let .encryptionRequest(serverID, key, token, auth) = try Packet767.decode(packet, context: .loginClientbound),
                  !key.isEmpty, (1...64).contains(token.count) else { throw ProtocolError.malformed }
            let secret = try random(16)
            guard secret.count == 16 else { throw HandshakeCryptoError.randomUnavailable }
            // Validate the key and encrypt first, so a bad key never reaches the session server.
            let response = Packet767.encryptionResponse(secret: try ServerKey.encrypt(secret, spki: key),
                                                        token: try ServerKey.encrypt(token, spki: key))
            if auth { try await authenticate(try ServerHash.digest(serverID: serverID, secret: secret, publicKey: key)) }
            try await connection.send(response.encode())
            try connection.enableEncryption(secret: secret)
            events(.encryptionEnabled(authenticated: auth))
        case C.setCompression:
            guard case let .setCompression(threshold) = try Packet767.decode(packet, context: .loginClientbound) else {
                throw ProtocolError.malformed
            }
            try connection.setCompression(threshold)
            events(.compression(threshold: threshold))
        case C.success:
            guard connection.isEncrypted || !options.requireEncryption else {
                throw JoinError.unsupported(phase: .login, feature: "unencrypted-login")
            }
            guard case let .loginSuccess(uuid, _, _, _) = try Packet767.decode(packet, context: .loginClientbound) else {
                throw ProtocolError.malformed
            }
            guard uuid == profile.id else { throw JoinError.profileMismatch }
            try await connection.send(Packet767.loginAcknowledged.encode())
            phase = .config
            events(.loginSuccess)
            try await connection.send(Serverbound767.clientInformation(viewDistance: options.viewDistance))
            try await connection.send(Serverbound767.brand(options.brand))
        case C.pluginRequest:
            let request = try Clientbound767.loginPluginRequest(body)
            try await connection.send(Serverbound767.loginPluginResponse(messageID: request.messageID))
            events(.loginPluginDeclined(channel: request.channel))
        case C.cookieRequest:
            let key = try Clientbound767.identifierOnly(body)
            try await connection.send(Serverbound767.cookieResponse(IDs767.LoginServerbound.cookieResponse, key: key))
            events(.cookieAnswered(.login))
        default:
            throw JoinError.unexpectedPacket(phase: .login, id: id)
        }
    }

    // MARK: configuration

    private func configuration(_ id: Int32, body: [UInt8]) async throws {
        typealias C = IDs767.ConfigClientbound
        typealias S = IDs767.ConfigServerbound
        switch id {
        case C.cookieRequest:
            let key = try Clientbound767.identifierOnly(body)
            try await connection.send(Serverbound767.cookieResponse(S.cookieResponse, key: key))
            events(.cookieAnswered(.config))
        case C.pluginMessage:
            events(.pluginMessage(.config, channel: try Clientbound767.pluginChannel(body)))
        case C.disconnect:
            throw JoinError.serverDisconnect(phase: .config, reason: try Clientbound767.nbtText(body))
        case C.finish:
            guard body.isEmpty else { throw ProtocolError.malformed }
            try await connection.send(Serverbound767.packet(S.finishAcknowledged))
            phase = .play
            events(.configurationFinished)
        case C.keepAlive:
            try await connection.send(Serverbound767.long(S.keepAlive, try Clientbound767.long(body)))
            events(.keepAlive(.config))
        case C.ping:
            try await connection.send(Serverbound767.int(S.pong, try Clientbound767.int(body)))
            events(.ping(.config))
        case C.resetChat, C.removeResourcePack, C.storeCookie, C.customReportDetails, C.serverLinks:
            break // informational; frame length already bounds the body
        case C.registryData:
            let data = try Clientbound767.registryData(body)
            registryCounts[data.registry] = data.entries.count
            if data.registry == "minecraft:dimension_type" { dimensionTypes = data.entries }
            events(.registry(id: data.registry, entries: data.entries.count,
                             withData: data.entries.filter { $0.data != nil }.count))
        case C.addResourcePack:
            let pack = try Clientbound767.addResourcePack(body)
            try await connection.send(Serverbound767.resourcePackDeclined(pack.uuid))
            events(.resourcePackDeclined(forced: pack.forced))
        case C.transfer:
            throw JoinError.unsupported(phase: .config, feature: "transfer")
        case C.featureFlags:
            events(.featureFlags(try Clientbound767.featureFlags(body).count))
        case C.updateTags:
            let tags = try Clientbound767.updateTags(body)
            events(.tags(registries: tags.registries, tags: tags.tags))
        case C.knownPacks:
            let server = try Clientbound767.knownPacks(body)
            try await connection.send(Serverbound767.knownPacks([]))
            events(.knownPacks(server: server.count, client: 0))
        default:
            throw JoinError.unexpectedPacket(phase: .config, id: id)
        }
    }

    // MARK: play

    private func play(_ id: Int32, body: [UInt8]) async throws {
        typealias C = IDs767.PlayClientbound
        typealias S = IDs767.PlayServerbound
        switch id {
        case C.login:
            let login = try Clientbound767.playLogin(body)
            playLoginSeen = true
            sectionCount = sections(forDimensionType: Int(login.dimensionType))
            events(.playLogin(dimension: login.dimensionName, sections: sectionCount))
        case C.synchronizePosition:
            let teleport = try Clientbound767.synchronizePosition(body)
            let p = teleport.position, f = teleport.flags
            position = PlayerPosition(x: f & 0x01 != 0 ? position.x + p.x : p.x,
                                      y: f & 0x02 != 0 ? position.y + p.y : p.y,
                                      z: f & 0x04 != 0 ? position.z + p.z : p.z,
                                      yaw: f & 0x08 != 0 ? position.yaw + p.yaw : p.yaw,
                                      pitch: f & 0x10 != 0 ? position.pitch + p.pitch : p.pitch)
            try await connection.send(Serverbound767.confirmTeleport(teleport.id))
            try await connection.send(Serverbound767.positionAndRotation(position, onGround: false))
            events(.teleportConfirmed)
        case C.keepAlive:
            try await connection.send(Serverbound767.long(S.keepAlive, try Clientbound767.long(body)))
            events(.keepAlive(.play))
        case C.ping:
            try await connection.send(Serverbound767.int(S.pong, try Clientbound767.int(body)))
            events(.ping(.play))
        case C.chunkBatchStart:
            guard body.isEmpty else { throw ProtocolError.malformed }
            if firstChunk == nil { events(.chunkBatchStart) }
        case C.chunkBatchFinished:
            let size = try Clientbound767.varInt(body)
            guard size >= 0 else { throw ProtocolError.malformed }
            try await connection.send(Serverbound767.chunkBatchReceived(chunksPerTick: 8))
            events(.chunkBatchAcknowledged(size: size))
        case C.chunkData:
            guard firstChunk == nil else { ignored += 1; return }
            guard playLoginSeen else { throw JoinError.unexpectedPacket(phase: .play, id: id) }
            let biomes = registryCounts["minecraft:worldgen/biome"].flatMap { $0 > 0 ? $0 : nil }
            let column = try ChunkColumn.decode(body, sectionCount: sectionCount, biomeLimit: biomes)
            firstChunk = column
            events(.chunk(x: column.x, z: column.z))
        case C.updateLight:
            guard !lightLogged else { ignored += 1; return }
            let update = try LightUpdate.decode(body)
            lightLogged = true
            events(.lightUpdate(x: update.x, z: update.z, sky: update.light.skyArrays, block: update.light.blockArrays))
        case C.disconnect:
            throw JoinError.serverDisconnect(phase: .play, reason: try Clientbound767.nbtText(body))
        case C.cookieRequest:
            let key = try Clientbound767.identifierOnly(body)
            try await connection.send(Serverbound767.cookieResponse(S.cookieResponse, key: key))
            events(.cookieAnswered(.play))
        case C.startConfiguration where body.isEmpty:
            // Start Configuration has no fields; a non-empty body is treated as another packet.
            try await connection.send(Serverbound767.packet(S.acknowledgeConfiguration))
            phase = .config
            events(.reconfiguration)
        case C.transfer where Self.isTransfer(body):
            throw JoinError.unsupported(phase: .play, feature: "transfer")
        default:
            ignored += 1
        }
    }

    /// Section count = dimension height / 16, from the synced dimension_type entry.
    func sections(forDimensionType index: Int) -> Int? {
        guard index >= 0, index < dimensionTypes.count,
              case let .int(height)? = dimensionTypes[index].data?["height"],
              height >= 16, height <= 4064, height % 16 == 0 else { return nil }
        return Int(height) / 16
    }
    static func isTransfer(_ body: [UInt8]) -> Bool {
        guard var r = try? WireReader(body), (try? r.string(maxUnits: 255)) != nil,
              (try? r.varInt()) != nil else { return false }
        return r.remaining == 0
    }
}

extension ChunkColumn {
    /// Allowlisted summary lines for the live harness (no rendering).
    public var summaryLines: [String] {
        let maps = heightmaps.map { $0.name + ":" + String($0.longs) }.joined(separator: ",")
        var lines = ["chunk: x=\(x) z=\(z) sections=\(sections.count) heightmaps=" + (maps.isEmpty ? "none" : maps)
                     + " blockEntities=\(blockEntities.count)"]
        for (index, s) in sections.enumerated() {
            lines.append("section \(index): nonAir=\(s.nonAirBlocks) nonZero=\(s.nonZeroStates) blocks="
                + Self.describe(s.blockStates) + " biomes=" + Self.describe(s.biomes))
        }
        lines.append("chunk: total nonAir=\(sections.reduce(0) { $0 + $1.nonAirBlocks })")
        lines.append("light: sky=\(light.skyArrays) block=\(light.blockArrays) emptySky=\(light.emptySkyMask.cardinality) emptyBlock=\(light.emptyBlockMask.cardinality)")
        return lines
    }
    static func describe(_ c: PalettedContainer) -> String {
        switch c.format {
        case .single: return "single"
        case .indirect: return "indirect/\(c.storageBits)/\(c.palette.count)"
        case .direct: return "direct/\(c.storageBits)"
        }
    }
}
