import Foundation
import PokeCubeAuth
import Darwin

@main struct Login {
    static func main() async {
        setbuf(stdout, nil)
        func mask(_ value: String) {
            if ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true" {
                let escaped = value.replacingOccurrences(of: "%", with: "%25")
                    .replacingOccurrences(of: "\r", with: "%0D").replacingOccurrences(of: "\n", with: "%0A")
                print("::add-mask::" + escaped)
            }
        }
        guard let id = ProcessInfo.processInfo.environment["POKECUBE_ENTRA_CLIENT_ID"], !id.isEmpty else {
            print("login failed: missing configuration"); exit(1)
        }
        mask(id)
        do {
            let client = AuthClient(transport: SecureTransport(), mask: mask)
            let args = CommandLine.arguments
            guard args.count == 3, args[1] == "--refresh-token-env",
                  let refresh = ProcessInfo.processInfo.environment[args[2]], !refresh.isEmpty else {
                print("login failed: missing configuration"); exit(1)
            }
            let tokens = try await client.refresh(clientID: id, refreshToken: refresh)
            let prefix = try await client.minecraft(tokens.accessToken)

            print("profile ok: " + prefix)
        } catch {
            // Never render upstream messages, URLs, response bodies or arbitrary Error descriptions.
            if let error = error as? AuthError {
                switch error {
                case .xsts(let code): print("login failed: XSTS " + String(code))
                case .http(let code): print("login failed: HTTP " + String(code))
                case .noEntitlement: print("entitlement no")
                case .expired: print("login failed: expired")
                case .denied: print("login failed: denied")
                default: print("login failed: invalid response or transport")
                }
            } else { print("login failed") }
            exit(1)
        }
    }
}
