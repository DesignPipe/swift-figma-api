@testable import FigmaAPI
import XCTest

final class FigmaCredentialTests: XCTestCase {
    func testPersonalAccessTokenUsesFigmaHeader() {
        XCTAssertEqual(FigmaCredential.personalAccessToken("pat").header, ["X-Figma-Token": "pat"])
    }

    func testOAuthTokenUsesBearerHeader() {
        XCTAssertEqual(FigmaCredential.oauthToken("oauth").header, ["Authorization": "Bearer oauth"])
    }
}
