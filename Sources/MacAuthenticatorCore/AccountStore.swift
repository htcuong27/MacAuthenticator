import Foundation
import Security

public protocol AccountStoreProtocol: Sendable {
    func loadAccounts() throws -> [OTPAccount]
    func saveAccounts(_ accounts: [OTPAccount]) throws
}

public enum KeychainStoreError: LocalizedError, Sendable {
    case unexpectedStatus(OSStatus)
    case invalidData

    public var errorDescription: String? {
        switch self {
        case .unexpectedStatus(let status):
            if let message = SecCopyErrorMessageString(status, nil) as String? {
                return "Keychain error (\(status)): \(message)"
            }
            return "Keychain error (\(status))."
        case .invalidData:
            return "Stored Keychain data is corrupted or invalid."
        }
    }
}

public final class KeychainAccountStore: AccountStoreProtocol, Sendable {
    private let service: String
    private let account: String

    public init(
        service: String = "com.personal.MacAuthenticator",
        account: String = "otp_accounts"
    ) {
        self.service = service
        self.account = account
    }

    public func loadAccounts() throws -> [OTPAccount] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)

        if status == errSecItemNotFound {
            return []
        }
        guard status == errSecSuccess else {
            throw KeychainStoreError.unexpectedStatus(status)
        }
        guard let data = item as? Data else {
            throw KeychainStoreError.invalidData
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([OTPAccount].self, from: data)
    }

    public func saveAccounts(_ accounts: [OTPAccount]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(accounts)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributesToUpdate as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }

        if updateStatus == errSecItemNotFound {
            var newItem = query
            newItem[kSecValueData as String] = data
            newItem[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(newItem as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainStoreError.unexpectedStatus(addStatus)
            }
            return
        }

        throw KeychainStoreError.unexpectedStatus(updateStatus)
    }
}

public final class InMemoryAccountStore: AccountStoreProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var accounts: [OTPAccount]

    public init(accounts: [OTPAccount] = []) {
        self.accounts = accounts
    }

    public func loadAccounts() throws -> [OTPAccount] {
        lock.lock()
        defer { lock.unlock() }
        return accounts
    }

    public func saveAccounts(_ accounts: [OTPAccount]) throws {
        lock.lock()
        defer { lock.unlock() }
        self.accounts = accounts
    }
}
