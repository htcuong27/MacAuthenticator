import XCTest
@testable import MacAuthenticatorCore

final class OTPAuthParserTests: XCTestCase {
    func testParseStandardURI() throws {
        let uri = "otpauth://totp/GitHub:alice@example.com?secret=JBSWY3DPEHPK3PXP&issuer=GitHub&algorithm=SHA256&digits=8&period=60"
        let account = try OTPAuthParser.parse(uri: uri)

        XCTAssertEqual(account.issuer, "GitHub")
        XCTAssertEqual(account.label, "alice@example.com")
        XCTAssertEqual(account.secret, "JBSWY3DPEHPK3PXP")
        XCTAssertEqual(account.algorithm, .sha256)
        XCTAssertEqual(account.digits, 8)
        XCTAssertEqual(account.period, 60)
    }

    func testParseMinimalURIWithDefaultsAndLowercaseSecret() throws {
        let uri = "otpauth://totp/Google%3Auser%40gmail.com?secret=jbsw-y3dp%20ehpk-3pxp"
        let account = try OTPAuthParser.parse(uri: uri)

        XCTAssertEqual(account.issuer, "Google")
        XCTAssertEqual(account.label, "user@gmail.com")
        XCTAssertEqual(account.secret, "JBSWY3DPEHPK3PXP")
        XCTAssertEqual(account.algorithm, .sha1)
        XCTAssertEqual(account.digits, 6)
        XCTAssertEqual(account.period, 30)
    }

    func testParseQueryIssuerOverridesPathIssuer() throws {
        let uri = "otpauth://totp/OldIssuer:bob@example.com?secret=JBSWY3DPEHPK3PXP&issuer=NewIssuer&algorithm=SHA512"
        let account = try OTPAuthParser.parse(uri: uri)

        XCTAssertEqual(account.issuer, "NewIssuer")
        XCTAssertEqual(account.label, "bob@example.com")
        XCTAssertEqual(account.algorithm, .sha512)
    }

    func testParseInvalidURIs() {
        XCTAssertThrowsError(try OTPAuthParser.parse(uri: "not-a-url")) { error in
            XCTAssertEqual(error as? OTPAuthError, .invalidURL)
        }

        XCTAssertThrowsError(try OTPAuthParser.parse(uri: "https://example.com?secret=JBSWY3DPEHPK3PXP")) { error in
            XCTAssertEqual(error as? OTPAuthError, .invalidURL)
        }

        XCTAssertThrowsError(try OTPAuthParser.parse(uri: "otpauth://hotp/Test:bob?secret=JBSWY3DPEHPK3PXP&counter=1")) { error in
            XCTAssertEqual(error as? OTPAuthError, .unsupportedType("hotp"))
        }

        XCTAssertThrowsError(try OTPAuthParser.parse(uri: "otpauth://totp/Test:bob")) { error in
            XCTAssertEqual(error as? OTPAuthError, .missingSecret)
        }

        XCTAssertThrowsError(try OTPAuthParser.parse(uri: "otpauth://totp/Test:bob?secret=INVALID0189")) { error in
            XCTAssertEqual(error as? OTPAuthError, .invalidSecret)
        }

        XCTAssertThrowsError(try OTPAuthParser.parse(uri: "otpauth://totp/Test:bob?secret=JBSWY3DPEHPK3PXP&period=0")) { error in
            XCTAssertEqual(error as? OTPAuthError, .invalidURL)
        }

        XCTAssertThrowsError(try OTPAuthParser.parse(uri: "otpauth://totp/Test:bob?secret=JBSWY3DPEHPK3PXP&digits=2")) { error in
            XCTAssertEqual(error as? OTPAuthError, .invalidURL)
        }

        XCTAssertThrowsError(try OTPAuthParser.parse(uri: "otpauth://totp/Test:bob?secret=JBSWY3DPEHPK3PXP&algorithm=MD5")) { error in
            XCTAssertEqual(error as? OTPAuthError, .invalidURL)
        }
    }
}
