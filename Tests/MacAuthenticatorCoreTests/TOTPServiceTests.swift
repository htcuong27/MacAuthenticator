import XCTest
@testable import MacAuthenticatorCore

final class TOTPServiceTests: XCTestCase {
    // Official RFC 6238 Appendix B test vectors (8 digits, period 30)
    private let sha1Secret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
    private let sha256Secret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZA"
    private let sha512Secret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNA"

    func testRFC6238Vectors() {
        let vectors: [(TimeInterval, OTPAlgorithm, String, String)] = [
            (59, .sha1, sha1Secret, "94287082"),
            (59, .sha256, sha256Secret, "46119246"),
            (59, .sha512, sha512Secret, "90693936"),

            (1_111_111_109, .sha1, sha1Secret, "07081804"),
            (1_111_111_109, .sha256, sha256Secret, "68084774"),
            (1_111_111_109, .sha512, sha512Secret, "25091201"),

            (1_111_111_111, .sha1, sha1Secret, "14050471"),
            (1_111_111_111, .sha256, sha256Secret, "67062674"),
            (1_111_111_111, .sha512, sha512Secret, "99943326"),

            (1_234_567_890, .sha1, sha1Secret, "89005924"),
            (1_234_567_890, .sha256, sha256Secret, "91819424"),
            (1_234_567_890, .sha512, sha512Secret, "93441116"),

            (2_000_000_000, .sha1, sha1Secret, "69279037"),
            (2_000_000_000, .sha256, sha256Secret, "90698825"),
            (2_000_000_000, .sha512, sha512Secret, "38618901"),

            (20_000_000_000, .sha1, sha1Secret, "65353130"),
            (20_000_000_000, .sha256, sha256Secret, "77737706"),
            (20_000_000_000, .sha512, sha512Secret, "47863826")
        ]

        for (timestamp, algorithm, secret, expected) in vectors {
            let account = OTPAccount(
                issuer: "RFC6238",
                label: "test@example.com",
                secret: secret,
                algorithm: algorithm,
                digits: 8,
                period: 30
            )
            let code = TOTPService.generateCode(for: account, date: Date(timeIntervalSince1970: timestamp))
            XCTAssertEqual(code, expected, "Mismatch for \(algorithm.rawValue) at t=\(timestamp)")
        }
    }

    func testSixDigitCodeAndInvalidSecret() {
        let validAccount = OTPAccount(issuer: "GitHub", label: "alice", secret: sha1Secret, digits: 6, period: 30)
        let code = TOTPService.generateCode(for: validAccount, date: Date(timeIntervalSince1970: 59))
        XCTAssertEqual(code, "287082")

        let invalidAccount = OTPAccount(issuer: "Bad", label: "bob", secret: "NOT-VALID-0189")
        XCTAssertNil(TOTPService.generateCode(for: invalidAccount, date: Date(timeIntervalSince1970: 59)))

        let zeroPeriodAccount = OTPAccount(issuer: "Bad", label: "bob", secret: sha1Secret, period: 0)
        XCTAssertNil(TOTPService.generateCode(for: zeroPeriodAccount, date: Date(timeIntervalSince1970: 59)))
    }

    func testFormattedCode() {
        XCTAssertEqual(TOTPService.formattedCode("123456"), "123 456")
        XCTAssertEqual(TOTPService.formattedCode("12345678"), "1234 5678")
        XCTAssertEqual(TOTPService.formattedCode("1234"), "1234")
    }

    func testRemainingSecondsAndProgress() {
        XCTAssertEqual(TOTPService.remainingSeconds(period: 30, date: Date(timeIntervalSince1970: 0)), 30)
        XCTAssertEqual(TOTPService.remainingSeconds(period: 30, date: Date(timeIntervalSince1970: 10)), 20)
        XCTAssertEqual(TOTPService.remainingSeconds(period: 30, date: Date(timeIntervalSince1970: 29)), 1)
        XCTAssertEqual(TOTPService.remainingSeconds(period: 30, date: Date(timeIntervalSince1970: 30)), 30)
        XCTAssertEqual(TOTPService.remainingSeconds(period: 0, date: Date(timeIntervalSince1970: 10)), 0)

        XCTAssertEqual(TOTPService.progress(period: 30, date: Date(timeIntervalSince1970: 0)), 1.0, accuracy: 0.0001)
        XCTAssertEqual(TOTPService.progress(period: 30, date: Date(timeIntervalSince1970: 15)), 0.5, accuracy: 0.0001)
        XCTAssertEqual(TOTPService.progress(period: 30, date: Date(timeIntervalSince1970: 29.5)), 0.5 / 30.0, accuracy: 0.0001)
        XCTAssertEqual(TOTPService.progress(period: 0, date: Date(timeIntervalSince1970: 10)), 0.0, accuracy: 0.0001)
    }
}
