import Foundation
import Darwin
import PokeCubeAuth
import PokeCubeProtocol

/// pokecube-join --refresh-token-env NAME
/// Env: POKECUBE_ENTRA_CLIENT_ID, POKECUBE_SERVER_HOST, POKECUBE_SERVER_PORT and the named
/// refresh-token variable. Prints only fixed-format lines; never host, IP, tokens or full UUID.
@main struct JoinCommand {
    static func mask(_ value: String) {
        guard ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true", !value.isEmpty else { return }
        let escaped = value.replacingOccurrences(of: "%", with: "%25")
            .replacingOccurrences(of: "\r", with: "%0D").replacingOccurrences(of: "\n", with: "%0A")
        print("::add-mask::" + escaped)
    }
    static func fail(_ reason: String) -> Never {
        print("join failed: " + reason)
        exit(1)
    }

    static func main() async {
        setbuf(stdout, nil)
        let env = ProcessInfo.processInfo.environment
        let args = CommandLine.arguments
        guard let clientID = env["POKECUBE_ENTRA_CLIENT_ID"], !clientID.isEmpty,
              args.count == 3, args[1] == "--refresh-token-env",
              let refresh = env[args[2]], !refresh.isEmpty,
              let host = env["POKECUBE_SERVER_HOST"], !host.isEmpty, host.utf8.count <= 255,
              host.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              let portText = env["POKECUBE_SERVER_PORT"], let port = UInt16(portText), port > 0 else {
            fail("missing configuration")
        }
        mask(clientID); mask(refresh); mask(host); mask(portText)
        let auth = AuthClient(transport: SecureTransport(), mask: mask)
        let session: MinecraftSession
        do {
            let tokens = try await auth.refresh(clientID: clientID, refreshToken: refresh)
            session = try await auth.minecraftSession(tokens.accessToken)
        } catch { fail(describe(error)) }
        mask(session.accessToken); mask(session.profileID); mask(session.name)
        guard let uuid = session.uuid, session.hasValidName else { fail("invalid profile") }
        mask(uuid.uuidString); mask(uuid.uuidString.lowercased())
        print("profile ok: " + session.shortID)

        let stream: TCPStream
        do { stream = try TCPStream(host: host, port: port) } catch { fail(describe(error)) }
        print("join: connected")
        var options = JoinOptions(host: host, port: port)
        options.linger = 20 // stay long enough to answer at least one keep-alive
        let client = JoinClient(
            connection: PacketConnection(stream: stream), options: options,
            profile: JoinProfile(name: session.name, id: uuid),
            authenticate: { hash in
                try await auth.joinServer(accessToken: session.accessToken, profileID: session.profileID, serverHash: hash)
            },
            now: { ProcessInfo.processInfo.systemUptime },
            events: { print($0.line) })
        do {
            let column = try await client.run()
            for line in column.summaryLines { print(line) }
            stream.close()
            print("join: disconnected cleanly")
        } catch {
            stream.close()
            fail(describe(error))
        }
    }

    /// Typed, non-sensitive failure descriptions only; never `String(describing: error)`.
    static func describe(_ error: Error) -> String {
        switch error {
        case let e as JoinError:
            switch e {
            case let .serverDisconnect(phase, reason): return "server disconnect (" + phase.rawValue + "): " + reason
            case let .unexpectedPacket(phase, id): return "unexpected packet " + phase.rawValue + " " + hex(id)
            case let .malformedPacket(phase, id, cause): return "malformed packet " + phase.rawValue + " " + hex(id) + " " + String(describing: cause)
            case let .unsupported(phase, feature): return "unsupported " + phase.rawValue + " " + feature
            case .profileMismatch: return "profile mismatch"
            case let .timeout(phase): return "timeout " + phase.rawValue
            case .noChunk: return "no chunk before deadline"
            }
        case let e as TransportError: return "transport " + String(describing: e)
        case let e as HandshakeCryptoError: return "encryption " + String(describing: e)
        case let e as SessionJoinError:
            switch e {
            case .http(let code): return "session join HTTP " + String(code)
            default: return "session join " + String(describing: e)
            }
        case let e as AuthError:
            switch e {
            case .xsts(let code): return "XSTS " + String(code)
            case .http(let code): return "HTTP " + String(code)
            case .invalidGrant: return "refresh token rejected"
            case .noJavaProfile: return "no Java profile"
            default: return "invalid response or transport"
            }
        case let e as ProtocolError: return "protocol " + String(describing: e)
        default: return "internal"
        }
    }
    static func hex(_ id: Int32) -> String { id < 0 ? "framing" : "0x" + String(id, radix: 16) }
}
