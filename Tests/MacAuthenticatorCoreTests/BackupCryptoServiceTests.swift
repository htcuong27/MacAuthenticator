import XCTest
@testable import MacAuthenticatorCore

final class BackupCryptoServiceTests: XCTestCase {
    private let sampleAccounts: [OTPAccount] = [
        OTPAccount(
            id: UUID(),
            issuer: "GitHub",
            label: "alice@example.com",
            secret: "JBSWY3DPEHPK3PXP",
            algorithm: .sha1,
            digits: 6,
            period: 30,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000)
        ),
        OTPAccount(
            id: UUID(),
            issuer: "Cloudflare",
            label: "ops@example.com",
            secret: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ",
            algorithm: .sha256,
            digits: 8,
            period: 60,
            createdAt: Date(timeIntervalSince1970: 1_700_001_000)
        )
    ]

    func testEncryptDecryptRoundTripAndEnvelopeFormat() throws {
        let encrypted = try BackupCryptoService.encrypt(accounts: sampleAccounts, password: "correct-horse-battery-staple")

        // Verify JSON envelope structure
        let jsonObject = try XCTUnwrap(JSONSerialization.jsonObject(with: encrypted) as? [String: Any])
        XCTAssertEqual(jsonObject["version"] as? Int, 1)
        XCTAssertEqual(jsonObject["iterations"] as? Int, 100_000)
        XCTAssertNotNil(jsonObject["salt"] as? String)
        XCTAssertNotNil(jsonObject["combined"] as? String)

        let decrypted = try BackupCryptoService.decrypt(data: encrypted, password: "correct-horse-battery-staple")
        XCTAssertEqual(decrypted, sampleAccounts)
    }

    func testWrongPasswordThrowsInvalidPassword() throws {
        let encrypted = try BackupCryptoService.encrypt(accounts: sampleAccounts, password: "right-password")

        XCTAssertThrowsError(try BackupCryptoService.decrypt(data: encrypted, password: "wrong-password")) { error in
            XCTAssertEqual(error as? BackupError, .invalidPassword)
        }
    }

    func testEmptyPasswordThrowsEmptyPassword() throws {
        XCTAssertThrowsError(try BackupCryptoService.encrypt(accounts: sampleAccounts, password: "")) { error in
            XCTAssertEqual(error as? BackupError, .emptyPassword)
        }

        let encrypted = try BackupCryptoService.encrypt(accounts: sampleAccounts, password: "secret")
        XCTAssertThrowsError(try BackupCryptoService.decrypt(data: encrypted, password: "")) { error in
            XCTAssertEqual(error as? BackupError, .emptyPassword)
        }
    }

    func testCorruptedDataAndUnsupportedVersion() throws {
        XCTAssertThrowsError(try BackupCryptoService.decrypt(data: Data("not-json".utf8), password: "secret")) { error in
            XCTAssertEqual(error as? BackupError, .invalidFormat)
        }

        let unsupported = Data(#"{"version":2,"iterations":100000,"salt":"AAAAAAAAAAAAAAAAAAAAAA==","combined":"AQID"}"#.utf8)
        XCTAssertThrowsError(try BackupCryptoService.decrypt(data: unsupported, password: "secret")) { error in
            XCTAssertEqual(error as? BackupError, .unsupportedVersion(2))
        }
    }

    func testDuplicateMatching() {
        let a = OTPAccount(issuer: "GitHub", label: "alice", secret: "JBSWY3DPEHPK3PXP")
        let b = OTPAccount(issuer: "GitHub Mirror", label: "alice2", secret: "jbsw-y3dp ehpk-3pxp==")
        let c = OTPAccount(issuer: "Google", label: "alice", secret: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ")
        let empty1 = OTPAccount(issuer: "Empty", label: "a", secret: "   ")
        let empty2 = OTPAccount(issuer: "Empty", label: "b", secret: "")

        XCTAssertTrue(a.matchesDuplicate(b))
        XCTAssertTrue(b.matchesDuplicate(a))
        XCTAssertFalse(a.matchesDuplicate(c))
        XCTAssertFalse(empty1.matchesDuplicate(empty2))
    }
}
