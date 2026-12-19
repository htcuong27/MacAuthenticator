import XCTest
@testable import MacAuthenticatorCore

final class AccountStoreTests: XCTestCase {
    func testInMemoryStoreSaveAndLoad() throws {
        let initial = OTPAccount(
            issuer: "GitHub",
            label: "alice",
            secret: "JBSWY3DPEHPK3PXP"
        )
        let store = InMemoryAccountStore(accounts: [initial])

        let loaded1 = try store.loadAccounts()
        XCTAssertEqual(loaded1, [initial])

        let second = OTPAccount(
            issuer: "Google",
            label: "alice@gmail.com",
            secret: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ",
            algorithm: .sha256,
            digits: 8,
            period: 60
        )
        try store.saveAccounts([initial, second])

        let loaded2 = try store.loadAccounts()
        XCTAssertEqual(loaded2, [initial, second])

        try store.saveAccounts([])
        XCTAssertTrue(try store.loadAccounts().isEmpty)
    }

    func testAccountCodableRoundTrip() throws {
        let account = OTPAccount(
            id: UUID(),
            issuer: "Cloudflare",
            label: "ops@example.com",
            secret: "JBSWY3DPEHPK3PXP",
            algorithm: .sha512,
            digits: 8,
            period: 60,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000)
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode([account])

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode([OTPAccount].self, from: data)

        XCTAssertEqual(decoded, [account])
    }
}
