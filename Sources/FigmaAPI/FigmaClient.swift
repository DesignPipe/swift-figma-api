import Foundation
#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

public final class FigmaClient: BaseClient, @unchecked Sendable {
    // swiftlint:disable:next force_unwrapping
    public static let baseURL = URL(string: "https://api.figma.com/")!

    /// Creates a client that authenticates with a personal access token.
    public convenience init(accessToken: String, timeout: TimeInterval?) {
        self.init(credential: .personalAccessToken(accessToken), timeout: timeout)
    }

    public init(credential: FigmaCredential, timeout: TimeInterval?) {
        let config = URLSessionConfiguration.ephemeral
        config.httpAdditionalHeaders = credential.header
        config.timeoutIntervalForRequest = timeout ?? 30
        super.init(baseURL: Self.baseURL, config: config)
    }
}
