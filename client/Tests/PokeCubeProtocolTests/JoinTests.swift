import XCTest
@testable import PokeCubeProtocol

struct Logged {
    let phase: String
    let id: Int32
    let body: [UInt8]
}
final class ServerState {
    var phase = "handshake"
    var secret: [UInt8]?
    var log: [Logged] = []
    func bodies(_ phase: String, _ id: Int32) -> [[UInt8]] {
        log.filter { $0.phase == phase && $0.id == id }.map { $0.body }
    }
}
final class Recorder {
    var hashes: [String] = []
    var events: [JoinEvent] = []
}
/// Lets a test replace one stage of an otherwise vanilla-like scripted server.
struct Hooks {
    var afterLoginStart: ((ScriptedServer) async throws -> Void)? = nil
    var config: ((ScriptedServer) async throws -> Void)? = nil
    var play: ((ScriptedServer) async throws -> Void)? = nil
    var onPlayPacket: ((ScriptedServer, Int32, [UInt8]) async throws -> Void)? = nil
    var loginSuccessUUID: UUID? = nil
    var threshold: Int32 = 256
}

func be<T: FixedWidthInteger>(_ value: T) throws -> [UInt8] {
    var w = try WireWriter(); try w.fixed(value); return w.bytes
}

final class JoinTests: XCTestCase {
    static let profile = JoinProfile(name: "Synthetic", id: UUID(uuid: (0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15)))
    static let token: [UInt8] = [9, 8, 7, 6]

    static func split(_ packet: [UInt8]) throws -> (Int32, [UInt8]) {
        var r = try WireReader(packet)
        let id = try r.varInt()
        return (id, Array(packet[r.offset...]))
    }

    func makeServer(_ fixture: RSAFixture, _ state: ServerState, hooks: Hooks = Hooks()) -> ScriptedServer {
        let server = ScriptedServer()
        let profile = Self.profile, token = Self.token
        server.handler = { s, packet in
            let (id, body) = try JoinTests.split(packet)
            state.log.append(Logged(phase: state.phase, id: id, body: body))
            switch (state.phase, id) {
            case ("handshake", 0):
                XCTAssertEqual(try Packet767.decode(packet, context: .handshake),
                               .handshake(address: "server.invalid", port: 25565, nextState: 2))
                state.phase = "login"
            case ("login", 0):
                XCTAssertEqual(try Packet767.decode(packet, context: .loginServerbound), .loginStart(name: "Synthetic", uuid: profile.id))
                if let hook = hooks.afterLoginStart { try await hook(s); return }
                try await s.send(Packet767.encryptionRequest(serverID: "", publicKey: fixture.spki, token: token, authenticate: true).encode())
            case ("login", 1):
                guard case let .encryptionResponse(encryptedSecret, encryptedToken) = try Packet767.decode(packet, context: .loginServerbound) else {
                    XCTFail("encryption response"); return
                }
                let secret = try fixture.decrypt(encryptedSecret)
                XCTAssertEqual(secret.count, 16)
                XCTAssertEqual(try fixture.decrypt(encryptedToken), token)
                state.secret = secret
                try s.server.enableEncryption(secret: secret)
                try await s.send(Packet767.setCompression(hooks.threshold).encode())
                try s.server.setCompression(hooks.threshold)
                try await s.send(Packet767.loginSuccess(uuid: hooks.loginSuccessUUID ?? profile.id, name: "Synthetic",
                                                        properties: [], strict: true).encode())
            case ("login", 3):
                state.phase = "config"
                if let hook = hooks.config { try await hook(s) } else { try await JoinTests.vanillaConfig(s) }
            case ("config", 3):
                state.phase = "play"
                if let hook = hooks.play { try await hook(s) } else { try await JoinTests.vanillaPlay(s) }
            case ("play", _):
                try await hooks.onPlayPacket?(s, id, body)
            default:
                break
            }
        }
        return server
    }

    static func vanillaConfig(_ s: ScriptedServer) async throws {
        try await s.send(pkt(0x0E) { w in try w.varInt(1); try w.string("minecraft"); try w.string("core"); try w.string("1.21.1") })
        try await s.send(pkt(0x01) { w in try w.string("minecraft:brand"); try w.string("vanilla") })
        try await s.send(pkt(0x07) { w in
            try w.string("minecraft:dimension_type"); try w.varInt(2)
            try w.string("minecraft:overworld"); try w.boolean(true)
            try w.write(try NBT.compound([.init(name: Array("height".utf8), value: .int(384)),
                                          .init(name: Array("min_y".utf8), value: .int(-64))]).encode())
            try w.string("minecraft:the_nether"); try w.boolean(true)
            try w.write(try NBT.compound([.init(name: Array("height".utf8), value: .int(256))]).encode())
        })
        try await s.send(pkt(0x07) { w in
            try w.string("minecraft:worldgen/biome"); try w.varInt(3)
            for name in ["minecraft:plains", "minecraft:desert", "minecraft:ocean"] { try w.string(name); try w.boolean(false) }
        })
        try await s.send(pkt(0x0C) { w in try w.varInt(1); try w.string("minecraft:vanilla") })
        try await s.send(pkt(0x0D) { w in
            try w.varInt(1); try w.string("minecraft:block"); try w.varInt(1)
            try w.string("minecraft:logs"); try w.varInt(2); try w.varInt(5); try w.varInt(6)
        })
        try await s.send(pkt(0x04) { try $0.fixed(Int64(0x1122334455)) })
        try await s.send(pkt(0x05) { try $0.fixed(Int32(77)) })
        try await s.send(pkt(0x10) { try $0.varInt(0) })
        try await s.send(pkt(0x03))
    }
    static func playLogin(dimensionType: Int32 = 0) throws -> [UInt8] {
        try pkt(0x2B) { w in
            try w.fixed(Int32(1)); try w.boolean(false)
            try w.varInt(2); try w.string("minecraft:overworld"); try w.string("minecraft:the_nether")
            try w.varInt(4); try w.varInt(10); try w.varInt(10)
            try w.boolean(false); try w.boolean(true); try w.boolean(false)
            try w.varInt(dimensionType); try w.string("minecraft:overworld"); try w.fixed(Int64(12345))
            try w.fixed(UInt8(0)); try w.fixed(UInt8(0xFF))
            try w.boolean(false); try w.boolean(false); try w.boolean(false)
            try w.varInt(0); try w.boolean(false)
        }
    }
    static func overworldChunk() throws -> [UInt8] {
        var sections: [[UInt8]] = []
        for index in 0..<24 {
            sections.append(try singleSection(nonAir: index < 4 ? 4096 : 0, block: index < 4 ? 1 : 0, biome: 1))
        }
        return try chunkBody(x: 1, z: -2, sections: sections, blockEntities: 1)
    }
    static func vanillaPlay(_ s: ScriptedServer) async throws {
        try await s.send(playLogin())
        try await s.send(pkt(0x22) { w in try w.fixed(UInt8(13)); try w.fixed(UInt32(0)) }) // ignored
        try await s.send(pkt(0x40) { w in
            try w.fixed(Double(8.5).bitPattern); try w.fixed(Double(70).bitPattern); try w.fixed(Double(-3.5).bitPattern)
            try w.fixed(Float(90).bitPattern); try w.fixed(Float(0).bitPattern); try w.fixed(UInt8(0)); try w.varInt(42)
        })
        try await s.send(pkt(0x26) { try $0.fixed(Int64(99)) })
        try await s.send(pkt(0x35) { try $0.fixed(Int32(5)) })
        try await s.send(pkt(0x0D))
        var light = try WireWriter()
        try light.varInt(1); try light.varInt(2); try light.write(try lightBytes(skyBits: [2]))
        try await s.send(pkt(0x2A) { try $0.write(light.bytes) })
        try await s.send(pkt(0x27) { try $0.write(try overworldChunk()) })
        try await s.send(pkt(0x0C) { try $0.varInt(1) })
    }

    func client(_ server: ScriptedServer, _ rec: Recorder, configure: (inout JoinOptions) -> Void = { _ in }) -> JoinClient {
        var options = JoinOptions(host: "server.invalid", port: 25565)
        configure(&options)
        return JoinClient(connection: PacketConnection(stream: server), options: options, profile: Self.profile,
                          authenticate: { rec.hashes.append($0) }, now: { server.clock },
                          events: { rec.events.append($0) })
    }
    func expectFailure(_ server: ScriptedServer, configure: (inout JoinOptions) -> Void = { _ in },
                       _ check: (Error) -> Void) async {
        do {
            _ = try await client(server, Recorder(), configure: configure).run()
            XCTFail("expected failure")
        } catch { check(error) }
    }

    // MARK: tests

    func testFullJoinEncryptionCompressionConfigurationAndChunk() async throws {
        let fixture = try RSAFixture()
        let state = ServerState()
        let server = makeServer(fixture, state)
        server.readSize = 7 // fragmented TCP reads
        let rec = Recorder()
        let column = try await client(server, rec) { $0.linger = 2 }.run()

        XCTAssertEqual(column.x, 1); XCTAssertEqual(column.z, -2)
        XCTAssertEqual(column.sections.count, 24)
        XCTAssertEqual(column.sections.prefix(5).map { $0.nonAirBlocks }, [4096, 4096, 4096, 4096, 0])
        let secret = try XCTUnwrap(state.secret)
        XCTAssertEqual(rec.hashes, [try ServerHash.digest(serverID: "", secret: secret, publicKey: fixture.spki)])

        XCTAssertEqual(state.bodies("config", 0x00).count, 1)          // client information
        XCTAssertEqual(state.bodies("config", 0x02).count, 1)          // brand
        XCTAssertEqual(state.bodies("config", 0x07), [[0]])            // known packs: none
        XCTAssertEqual(state.bodies("config", 0x04), [try be(Int64(0x1122334455))])
        XCTAssertEqual(state.bodies("config", 0x05), [try be(Int32(77))])
        XCTAssertEqual(state.bodies("config", 0x03), [[]])             // finish acknowledged
        XCTAssertEqual(state.bodies("play", 0x00), [[42]])             // teleport confirmed
        XCTAssertEqual(state.bodies("play", 0x1B).first.map { Array($0.prefix(8)) }, try be(Double(8.5).bitPattern))
        XCTAssertEqual(state.bodies("play", 0x18), [try be(Int64(99))])
        XCTAssertEqual(state.bodies("play", 0x27), [try be(Int32(5))])
        XCTAssertEqual(state.bodies("play", 0x08), [try be(Float(8).bitPattern)])

        XCTAssertEqual(rec.events.first, .handshakeSent)
        for event in [JoinEvent.encryptionEnabled(authenticated: true), .compression(threshold: 256), .loginSuccess,
                      .knownPacks(server: 1, client: 0), .registry(id: "minecraft:dimension_type", entries: 2, withData: 2),
                      .registry(id: "minecraft:worldgen/biome", entries: 3, withData: 0), .featureFlags(1),
                      .tags(registries: 1, tags: 1), .keepAlive(.config), .ping(.config), .configurationFinished,
                      .playLogin(dimension: "minecraft:overworld", sections: 24), .teleportConfirmed, .keepAlive(.play),
                      .chunkBatchStart, .lightUpdate(x: 1, z: 2, sky: 1, block: 0), .chunk(x: 1, z: -2),
                      .chunkBatchAcknowledged(size: 1), .ignoredPlayPackets(1),
                      .pluginMessage(.config, channel: "minecraft:brand")] {
            XCTAssertTrue(rec.events.contains(event), event.line)
        }
        for line in rec.events.map({ $0.line }) + column.summaryLines {
            XCTAssertFalse(line.contains("server.invalid") || line.contains("Synthetic") || line.contains("00010203"), line)
        }
    }
    func testLoginPluginAndCookieRequestsAnswered() async throws {
        let fixture = try RSAFixture()
        let state = ServerState()
        var hooks = Hooks()
        hooks.afterLoginStart = { s in
            try await s.send(pkt(0x04) { w in try w.varInt(7); try w.string("neoforge:query"); try w.write([1, 2]) })
            try await s.send(pkt(0x05) { try $0.string("minecraft:token") })
            try await s.send(Packet767.encryptionRequest(serverID: "", publicKey: fixture.spki, token: JoinTests.token, authenticate: false).encode())
        }
        let rec = Recorder()
        _ = try await client(makeServer(fixture, state, hooks: hooks), rec).run()
        XCTAssertEqual(state.bodies("login", 0x02), [[7, 0]])
        var cookie = try WireWriter(); try cookie.string("minecraft:token"); try cookie.boolean(false)
        XCTAssertEqual(state.bodies("login", 0x04), [cookie.bytes])
        XCTAssertEqual(rec.hashes, [])  // authenticate=false: no session join
        XCTAssertTrue(rec.events.contains(.encryptionEnabled(authenticated: false)))
        XCTAssertTrue(rec.events.contains(.loginPluginDeclined(channel: "neoforge:query")))
    }
    func testLoginDisconnectReason() async throws {
        var hooks = Hooks()
        hooks.afterLoginStart = { s in
            try await s.send(pkt(0x00) { try $0.string(#"{"translate":"multiplayer.disconnect.not_whitelisted"}"#) })
        }
        await expectFailure(makeServer(try RSAFixture(), ServerState(), hooks: hooks)) {
            XCTAssertEqual($0 as? JoinError, .serverDisconnect(phase: .login, reason: "multiplayer.disconnect.not_whitelisted"))
        }
    }
    func testUnencryptedLoginRejected() async throws {
        var hooks = Hooks()
        hooks.afterLoginStart = { s in
            try await s.send(Packet767.loginSuccess(uuid: JoinTests.profile.id, name: "Synthetic", properties: [], strict: true).encode())
        }
        await expectFailure(makeServer(try RSAFixture(), ServerState(), hooks: hooks)) {
            XCTAssertEqual($0 as? JoinError, .unsupported(phase: .login, feature: "unencrypted-login"))
        }
    }
    func testProfileMismatch() async throws {
        var hooks = Hooks()
        hooks.loginSuccessUUID = UUID(uuid: (9,9,9,9,9,9,9,9,9,9,9,9,9,9,9,9))
        await expectFailure(makeServer(try RSAFixture(), ServerState(), hooks: hooks)) {
            XCTAssertEqual($0 as? JoinError, .profileMismatch)
        }
    }
    func testConfigurationStopsOnUnknownOrUnsupported() async throws {
        let fixture = try RSAFixture()
        let cases: [([UInt8], JoinError)] = [
            (try pkt(0x30), .unexpectedPacket(phase: .config, id: 0x30)),
            (try pkt(0x0B) { w in try w.string("elsewhere.invalid"); try w.varInt(25565) }, .unsupported(phase: .config, feature: "transfer")),
            (try pkt(0x02) { try $0.write(try NBT.compound([.init(name: Array("text".utf8), value: .string(Array("Closed 10.0.0.1 now".utf8)))]).encode()) },
             .serverDisconnect(phase: .config, reason: "Closed <ip> now")),
            (try pkt(0x04) { try $0.fixed(Int32(1)) }, .malformedPacket(phase: .config, id: 0x04, .truncated)),
            (try pkt(0x05) { w in try w.fixed(Int32(1)); try w.fixed(UInt8(0)) }, .malformedPacket(phase: .config, id: 0x05, .malformed)),
        ]
        for (packet, expected) in cases {
            var hooks = Hooks()
            hooks.config = { s in try await s.send(packet) }
            await expectFailure(makeServer(fixture, ServerState(), hooks: hooks)) { XCTAssertEqual($0 as? JoinError, expected) }
        }
    }
    func testPlayDisconnectAndMalformedChunk() async throws {
        let fixture = try RSAFixture()
        var hooks = Hooks()
        hooks.play = { s in
            try await s.send(JoinTests.playLogin())
            try await s.send(pkt(0x1D) { try $0.write(try NBT.string(Array("Kicked: idle".utf8)).encode()) })
        }
        await expectFailure(makeServer(fixture, ServerState(), hooks: hooks)) {
            XCTAssertEqual($0 as? JoinError, .serverDisconnect(phase: .play, reason: "Kicked: idle"))
        }
        hooks.play = { s in
            try await s.send(JoinTests.playLogin())
            let chunk = try JoinTests.overworldChunk()
            try await s.send(pkt(0x27) { try $0.write(Array(chunk.dropLast(10))) })
        }
        await expectFailure(makeServer(fixture, ServerState(), hooks: hooks)) { error in
            guard case .malformedPacket(.play, 0x27, _)? = error as? JoinError else { return XCTFail("\(error)") }
        }
        // Chunk before Login (play) is refused rather than decoded with guessed dimensions.
        hooks.play = { s in try await s.send(pkt(0x27) { try $0.write(try JoinTests.overworldChunk()) }) }
        await expectFailure(makeServer(fixture, ServerState(), hooks: hooks)) {
            XCTAssertEqual($0 as? JoinError, .unexpectedPacket(phase: .play, id: 0x27))
        }
    }
    func testKeepAliveAnsweredThenIdleTimeout() async throws {
        let state = ServerState()
        var hooks = Hooks()
        hooks.play = { s in
            try await s.send(JoinTests.playLogin())
            try await s.send(pkt(0x26) { try $0.fixed(Int64(7)) })
        }
        let server = makeServer(try RSAFixture(), state, hooks: hooks)
        await expectFailure(server, configure: { $0.idleTimeout = 5 }) {
            XCTAssertEqual($0 as? JoinError, .timeout(phase: .play))
        }
        XCTAssertEqual(state.bodies("play", 0x18), [try be(Int64(7))])
        XCTAssertGreaterThan(server.clock, 5)
        XCTAssertLessThan(server.clock, 8)
    }
    func testDeadlineWithoutChunkDespiteKeepAlives() async throws {
        let state = ServerState()
        var hooks = Hooks()
        hooks.play = { s in
            try await s.send(JoinTests.playLogin())
            try await s.send(pkt(0x26) { try $0.fixed(Int64(1)) })
        }
        hooks.onPlayPacket = { s, id, body in
            if id == 0x18 { try await s.send(pkt(0x26) { try $0.write(body) }) }
        }
        let server = makeServer(try RSAFixture(), state, hooks: hooks)
        server.readStep = 1
        await expectFailure(server, configure: { $0.deadline = 10; $0.idleTimeout = 5 }) {
            XCTAssertEqual($0 as? JoinError, .noChunk)
        }
        XCTAssertGreaterThan(state.bodies("play", 0x18).count, 3)
    }
    func testFramingErrorsAndServerClose() async throws {
        let fixture = try RSAFixture()
        var hooks = Hooks()
        hooks.afterLoginStart = { s in s.raw([0xFF, 0xFF, 0xFF, 0x7F]) }
        await expectFailure(makeServer(fixture, ServerState(), hooks: hooks)) {
            XCTAssertEqual($0 as? JoinError, .malformedPacket(phase: .login, id: -1, .overflow))
        }
        hooks.afterLoginStart = { s in s.closeWhenDrained = true }
        await expectFailure(makeServer(fixture, ServerState(), hooks: hooks)) {
            XCTAssertEqual($0 as? TransportError, .closed)
        }
        hooks.afterLoginStart = { s in
            try await s.send(Packet767.encryptionRequest(serverID: "", publicKey: [0x30, 0x00], token: JoinTests.token, authenticate: true).encode())
        }
        await expectFailure(makeServer(fixture, ServerState(), hooks: hooks)) {
            XCTAssertEqual($0 as? HandshakeCryptoError, .invalidPublicKey)
        }
    }
    func testCompressionThresholdChangesMidStream() async throws {
        let serverWire = Loopback(), clientWire = Loopback()
        let server = PacketConnection(stream: serverWire), client = PacketConnection(stream: clientWire)
        clientWire.chunkLimit = 5
        let steps: [Int32?] = [nil, 0, 64, 1024, -1, 3]
        for (index, threshold) in steps.enumerated() {
            if let threshold { try server.setCompression(threshold); try client.setCompression(threshold) }
            if index == 3 {
                let secret = [UInt8](repeating: 0x42, count: 16)
                try server.enableEncryption(secret: secret); try client.enableEncryption(secret: secret)
            }
            if let threshold { XCTAssertEqual(client.compressionThreshold, threshold < 0 ? nil : Int(threshold)) }
            for size in [1, 63, 64, 65, 2000] {
                let payload = (0..<size).map { UInt8(($0 * 13 + index) % 256) }
                try await server.send(payload)
                clientWire.inbound += serverWire.outbound; serverWire.outbound.removeAll()
                let received = try await client.receive()
                XCTAssertEqual(received, payload)
            }
        }
        let idle = try await client.receive()
        XCTAssertNil(idle)
    }
    func testConnectionLimitsAndBufferedEncryptionSwitch() async throws {
        // Decompression bomb: declared size above the 1 MiB inflate cap.
        let bombWire = Loopback(), bomb = PacketConnection(stream: bombWire)
        try bomb.setCompression(0)
        var body = try WireWriter(); try body.varInt(1_048_577); try body.write([0x78, 0x9C])
        var frame = try WireWriter(); try frame.varInt(Int32(body.bytes.count)); try frame.write(body.bytes)
        bombWire.inbound = frame.bytes
        do { _ = try await bomb.receive(); XCTFail("bomb accepted") } catch { XCTAssertEqual(error as? ProtocolError, .limit) }
        do { _ = try await bomb.receive(); XCTFail("failed connection reused") } catch {}
        for raw: [UInt8] in [[0xFF, 0xFF, 0x7F], [0x00]] {
            let wire = Loopback(), connection = PacketConnection(stream: wire)
            wire.inbound = raw
            do { _ = try await connection.receive(); XCTFail("oversized/empty frame accepted") } catch {
                XCTAssertEqual(error as? ProtocolError, .limit)
            }
        }
        let wire = Loopback(), connection = PacketConnection(stream: wire)
        wire.inbound = try PacketFraming().encode([1]) + PacketFraming().encode([2])
        let first = try await connection.receive()
        XCTAssertEqual(first, [1])
        XCTAssertThrowsError(try connection.enableEncryption(secret: [UInt8](repeating: 1, count: 16)))
    }
    func testTextSanitizingAndEventLines() {
        XCTAssertEqual(TextComponent.sanitize("Hello 192.168.1.20 id 0123456789abcdef0123 \u{00E9}t\u{00E9}"), "Hello <ip> id <id> t")
        XCTAssertEqual(TextComponent.plain(json: "\"plain\""), "plain")
        XCTAssertEqual(TextComponent.plain(json: #"{"text":"A","extra":[{"text":"B"}]}"#), "A B")
        XCTAssertEqual(TextComponent.sanitize(String(repeating: "ab ", count: 200)).count, 160)
        XCTAssertEqual(JoinEvent.registry(id: "Bad Id", entries: 1, withData: 0).line, "config: registry <invalid-id> entries=1 data=0")
        XCTAssertEqual(JoinEvent.playLogin(dimension: "minecraft:overworld", sections: nil).line, "play: login dimension=minecraft:overworld sections=unknown")
        XCTAssertEqual(JoinEvent.keepAlive(.config).line, "config: keep-alive answered")
    }
}
