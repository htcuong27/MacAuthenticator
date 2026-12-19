import XCTest
@testable import MacAuthenticatorCore

final class Base32Tests: XCTestCase {
    func testRFC4648Vectors() {
        let vectors: [(String, String)] = [
            ("MY======", "f"),
            ("MZXQ====", "fo"),
            ("MZXW6===", "foo"),
            ("MZXW6YQ=", "foob"),
            ("MZXW6YTB", "fooba"),
            ("MZXW6YTBOI======", "foobar")
        ]

        for (encoded, expected) in vectors {
            let decoded = Base32.decode(encoded)
            XCTAssertEqual(decoded, Data(expected.utf8), "Failed decoding \(encoded)")
            XCTAssertTrue(Base32.isValid(encoded))
        }
    }

    func testOptionalPaddingCaseInsensitiveSpacesAndHyphens() {
        let variants = [
            "mzxw6ytboi",
            "MZXW 6YTB OI",
            "mzxw-6ytb-oi==",
            "  MZXW 6YTB-OI ======  "
        ]

        for input in variants {
            XCTAssertEqual(Base32.decode(input), Data("foobar".utf8), "Failed for variant: \(input)")
            XCTAssertTrue(Base32.isValid(input))
        }
    }

    func testInvalidInputs() {
        let invalid = [
            "",
            "   ",
            "---",
            "=====",
            "INVALID1", // '1' is not in Base32 alphabet
            "INVALID8", // '8' is not in Base32 alphabet
            "INVALID9", // '9' is not in Base32 alphabet
            "INVALID0", // '0' is not in Base32 alphabet
            "MZ=XW6",   // '=' in the middle
            "M",        // invalid unpadded length (1 % 8)
            "MZX",      // invalid unpadded length (3 % 8)
            "MZXW6Y"    // invalid unpadded length (6 % 8)
        ]

        for input in invalid {
            XCTAssertNil(Base32.decode(input), "Expected nil for invalid input: \(input)")
            XCTAssertFalse(Base32.isValid(input), "Expected false for invalid input: \(input)")
        }
    }
}
