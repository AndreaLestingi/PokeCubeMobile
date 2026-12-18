import Foundation

/// Minecraft session obtained from the Xbox chain. Never persisted or printed.
public struct MinecraftSession {
    public let accessToken: String
    /// 32 lowercase hex digits (no dashes).
    public let profileID: String
    public let name: String
    public var shortID: String { String(profileID.prefix(8)) }
    /// Dashed form for the protocol UUID field.
    public var uuid: UUID? {
        guard profileID.count == 32 else { return nil }
        let c = Array(profileID)
        let dashed = String(c[0..<8]) + "-" + String(c[8..<12]) + "-" + String(c[12..<16]) + "-"
            + String(c[16..<20]) + "-" + String(c[20..<32])
        return UUID(uuidString: dashed)
    }
    /// Protocol login names are 1...16 characters of [A-Za-z0-9_].
    public var hasValidName: Bool { name.range(of: "^[A-Za-z0-9_]{1,16}$", options: .regularExpression) != nil }
    public init(accessToken: String, profileID: String, name: String) {
        self.accessToken = accessToken; self.profileID = profileID; self.name = name
    }
}

/// Session-server join failures. Only allowlisted error kinds are surfaced.
public enum SessionJoinError: Error, Equatable {
    /// Account multiplayer privileges missing/disabled (InsufficientPrivilegesException).
    case insufficientPrivileges
    /// Account banned from multiplayer (UserBannedException).
    case banned
    /// Token rejected (ForbiddenOperationException or HTTP 401/403 without known kind).
    case forbidden
    case http(Int)
    case invalidInput
}

extension AuthClient {
    public static let sessionJoin = "https://sessionserver.mojang.com/session/minecraft/join"

    /// Announces the join to the session server before the Encryption Response is sent.
    /// Success is any 2xx (204 No Content is the documented response).
    public func joinServer(accessToken: String, profileID: String, serverHash: String) async throws {
        guard profileID.range(of: "^[a-f0-9]{32}$", options: .regularExpression) != nil,
              serverHash.range(of: "^-?[a-f0-9]{1,40}$", options: .regularExpression) != nil,
              !accessToken.isEmpty else { throw SessionJoinError.invalidInput }
        mask(accessToken)
        let reply = try await exchange(request(Self.sessionJoin,
            ["accessToken": accessToken, "selectedProfile": profileID, "serverId": serverHash]))
        if (200...299).contains(reply.status) { return }
        let kind = (try? Self.object(reply))?["error"] as? String
        switch kind {
        case "InsufficientPrivilegesException": throw SessionJoinError.insufficientPrivileges
        case "UserBannedException": throw SessionJoinError.banned
        case "ForbiddenOperationException": throw SessionJoinError.forbidden
        default:
            if reply.status == 401 || reply.status == 403 { throw SessionJoinError.forbidden }
            throw SessionJoinError.http(reply.status)
        }
    }
}
