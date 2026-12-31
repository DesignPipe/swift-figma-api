/// A credential for the Figma REST API. Figma expects each kind in its own header.
public enum FigmaCredential: Sendable, Equatable {
    /// Personal access token, sent as `X-Figma-Token`.
    case personalAccessToken(String)
    /// OAuth 2 access token, sent as `Authorization: Bearer`.
    case oauthToken(String)

    var header: [String: String] {
        switch self {
        case let .personalAccessToken(token): ["X-Figma-Token": token]
        case let .oauthToken(token): ["Authorization": "Bearer \(token)"]
        }
    }
}
