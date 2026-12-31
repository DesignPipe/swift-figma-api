@testable import FigmaAPI
import Foundation
#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif
import XCTest

/// Sends real requests, because `URLSession` adds session headers after the redirect delegate.
final class RedirectCredentialTests: XCTestCase {
    private static let credentials: [FigmaCredential] = [.personalAccessToken("secret"), .oauthToken("secret")]

    private var server: LoopbackHTTPServer!

    override func setUpWithError() throws {
        try super.setUpWithError()
        server = try LoopbackHTTPServer()
    }

    override func tearDown() {
        server.stop()
        super.tearDown()
    }

    func testSendsCredentialWithoutRedirect() async throws {
        for credential in Self.credentials {
            let headers = try await receivedHeaders(credential, path: "echo")
            XCTAssertTrue(headers.contains("secret"), "\(credential): \(headers)")
        }
    }

    func testKeepsCredentialOnSameHostRedirect() async throws {
        for credential in Self.credentials {
            let headers = try await receivedHeaders(credential, path: "redirect?http://127.0.0.1:\(server.port)/echo")
            XCTAssertTrue(headers.contains("secret"), "\(credential): \(headers)")
        }
    }

    func testRemovesCredentialOnCrossHostRedirect() async throws {
        for credential in Self.credentials {
            let headers = try await receivedHeaders(credential, path: "redirect?http://localhost:\(server.port)/echo")
            XCTAssertTrue(headers.hasPrefix("GET /echo"), headers)
            XCTAssertFalse(headers.contains("secret"), "\(credential): \(headers)")
        }
    }

    /// Returns the request head that the last server in the redirect chain receives.
    private func receivedHeaders(_ credential: FigmaCredential, path: String) async throws -> String {
        let config = URLSessionConfiguration.ephemeral
        config.httpAdditionalHeaders = credential.header
        config.timeoutIntervalForRequest = 10
        let baseURL = try XCTUnwrap(URL(string: "http://127.0.0.1:\(server.port)/"))
        return try await BaseClient(baseURL: baseURL, config: config).request(EchoEndpoint(path: path))
    }
}

private struct EchoEndpoint: Endpoint {
    typealias Content = String

    let path: String

    func makeRequest(baseURL: URL) throws -> URLRequest {
        try URLRequest(url: XCTUnwrap(URL(string: path, relativeTo: baseURL)))
    }

    func content(from _: URLResponse?, with body: Data) throws -> String {
        String(decoding: body, as: UTF8.self)
    }
}
