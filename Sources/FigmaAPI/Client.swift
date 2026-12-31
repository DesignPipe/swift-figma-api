import Foundation
#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

public typealias APIResult<Value> = Swift.Result<Value, Error>

public protocol Client: Sendable {
    func request<T: Endpoint>(_ endpoint: T) async throws -> T.Content
}

/// HTTP error with status code and headers for rate limit handling.
public struct HTTPError: Error, Sendable {
    public let statusCode: Int
    public let retryAfter: TimeInterval?
    public let body: Data

    public var localizedDescription: String {
        "HTTP \(statusCode)"
    }
}

public class BaseClient: Client, @unchecked Sendable {
    private let baseURL: URL
    private let session: URLSession
    private let redirectGuard: RedirectGuardDelegate
    private let credentialHeaders: [String: String]

    /// Credential headers in `config.httpAdditionalHeaders` go to the host of `baseURL` only.
    ///
    /// `URLSession` adds session headers to each request after the redirect delegate.
    /// Thus the client removes the credential headers from the session and sets them on each request.
    public init(baseURL: URL, config: URLSessionConfiguration) {
        self.baseURL = baseURL
        redirectGuard = RedirectGuardDelegate()

        // swiftlint:disable:next force_cast
        let sessionConfig = config.copy() as! URLSessionConfiguration
        var credentialHeaders: [String: String] = [:]
        for (key, value) in config.httpAdditionalHeaders ?? [:] {
            guard let name = key as? String, let value = value as? String,
                  RedirectGuardDelegate.isSensitive(name) else { continue }
            credentialHeaders[name] = value
            sessionConfig.httpAdditionalHeaders?[key] = nil
        }
        self.credentialHeaders = credentialHeaders
        session = URLSession(configuration: sessionConfig, delegate: redirectGuard, delegateQueue: nil)
    }

    public func request<T: Endpoint>(_ endpoint: T) async throws -> T.Content {
        var request = try endpoint.makeRequest(baseURL: baseURL)
        for (name, value) in credentialHeaders where request.value(forHTTPHeaderField: name) == nil {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let (data, response) = try await session.data(for: request)

        // Check for HTTP errors (especially 429 rate limit)
        if let httpResponse = response as? HTTPURLResponse,
           !(200 ..< 300).contains(httpResponse.statusCode)
        {
            let retryAfter = extractRetryAfter(from: httpResponse)
            throw HTTPError(
                statusCode: httpResponse.statusCode,
                retryAfter: retryAfter,
                body: data
            )
        }

        return try endpoint.content(from: response, with: data)
    }

    private func extractRetryAfter(from response: HTTPURLResponse) -> TimeInterval? {
        guard let retryAfterString = response.value(forHTTPHeaderField: "Retry-After") else {
            return nil
        }
        // Try parsing as seconds
        if let seconds = Double(retryAfterString) {
            return seconds
        }
        // Try parsing as HTTP date
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        if let date = formatter.date(from: retryAfterString) {
            return date.timeIntervalSinceNow
        }
        return nil
    }
}

// MARK: - Redirect Guard

/// Strips sensitive authentication headers when a redirect changes the target host
/// or downgrades from HTTPS to HTTP.
/// Prevents token leakage if an API response redirects to an external domain.
/// Sets the headers again on other redirects, because `URLSession` removes `Authorization` on each redirect.
///
/// Fail-closed: if either host is nil, headers are stripped (safe default).
final class RedirectGuardDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    static let sensitiveHeaders = ["X-Figma-Token", "Authorization"]

    static func isSensitive(_ header: String) -> Bool {
        sensitiveHeaders.contains { $0.caseInsensitiveCompare(header) == .orderedSame }
    }

    func urlSession(
        _: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection _: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        var redirectRequest = request

        let originalHost = task.originalRequest?.url?.host?.lowercased()
        let redirectHost = request.url?.host?.lowercased()
        let originalScheme = task.originalRequest?.url?.scheme?.lowercased()
        let redirectScheme = request.url?.scheme?.lowercased()

        let hostChanged = originalHost != redirectHost
        let schemeDowngraded = originalScheme == "https" && redirectScheme != "https"

        // Fail-closed: nil hosts, changed host, or downgraded scheme → strip sensitive headers
        if originalHost == nil || redirectHost == nil || hostChanged || schemeDowngraded {
            for header in Self.sensitiveHeaders {
                redirectRequest.setValue(nil, forHTTPHeaderField: header)
            }
        } else {
            for header in Self.sensitiveHeaders {
                guard let value = task.originalRequest?.value(forHTTPHeaderField: header) else { continue }
                redirectRequest.setValue(value, forHTTPHeaderField: header)
            }
        }

        completionHandler(redirectRequest)
    }
}
