import CommonCrypto
import CryptoKit
import Foundation
import Security

public enum BackupError: LocalizedError, Equatable, Sendable {
    case invalidFormat
    case unsupportedVersion(Int)
    case invalidPassword
    case emptyPassword
    case encryptionFailed
    case decryptionFailed

    public var errorDescription: String? {
        switch self {
        case .invalidFormat:
            return "The backup file format is invalid or corrupted."
        case .unsupportedVersion(let version):
            return "Unsupported backup format version: \(version)."
        case .invalidPassword:
            return "Incorrect password or the backup file has been tampered with."
        case .emptyPassword:
            return "Password cannot be empty."
        case .encryptionFailed:
            return "Failed to encrypt backup data."
        case .decryptionFailed:
            return "Failed to decrypt backup data."
        }
    }
}

public enum BackupCryptoService: Sendable {
    private static let currentVersion = 1
    private static let defaultIterations = 100_000
    private static let saltLength = 16
    private static let keyLength = 32

    private struct Envelope: Codable {
        let version: Int
        let iterations: Int
        let salt: String
        let combined: String
    }

    /// Encrypts an array of `OTPAccount` values into a versioned JSON envelope using PBKDF2-HMAC-SHA256 + AES-GCM.
    public static func encrypt(accounts: [OTPAccount], password: String) throws -> Data {
        guard !password.isEmpty else {
            throw BackupError.emptyPassword
        }

        let payloadData: Data
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            payloadData = try encoder.encode(accounts)
        } catch {
            throw BackupError.encryptionFailed
        }

        var salt = Data(count: saltLength)
        let randomStatus = salt.withUnsafeMutableBytes { ptr -> Int32 in
            guard let baseAddress = ptr.baseAddress else { return errSecAllocate }
            return SecRandomCopyBytes(kSecRandomDefault, saltLength, baseAddress)
        }
        guard randomStatus == errSecSuccess else {
            throw BackupError.encryptionFailed
        }

        let key = try deriveKey(password: password, salt: salt, iterations: defaultIterations)

        let combined: Data
        do {
            let sealedBox = try AES.GCM.seal(payloadData, using: key)
            guard let combinedData = sealedBox.combined else {
                throw BackupError.encryptionFailed
            }
            combined = combinedData
        } catch let error as BackupError {
            throw error
        } catch {
            throw BackupError.encryptionFailed
        }

        let envelope = Envelope(
            version: currentVersion,
            iterations: defaultIterations,
            salt: salt.base64EncodedString(),
            combined: combined.base64EncodedString()
        )

        do {
            let encoder = JSONEncoder()
            return try encoder.encode(envelope)
        } catch {
            throw BackupError.encryptionFailed
        }
    }

    /// Decrypts a versioned JSON backup envelope produced by `encrypt(accounts:password:)`.
    public static func decrypt(data: Data, password: String) throws -> [OTPAccount] {
        guard !password.isEmpty else {
            throw BackupError.emptyPassword
        }

        let envelope: Envelope
        do {
            envelope = try JSONDecoder().decode(Envelope.self, from: data)
        } catch {
            throw BackupError.invalidFormat
        }

        guard envelope.version == currentVersion else {
            throw BackupError.unsupportedVersion(envelope.version)
        }

        guard envelope.iterations > 0,
              let salt = Data(base64Encoded: envelope.salt),
              salt.count == saltLength,
              let combined = Data(base64Encoded: envelope.combined),
              !combined.isEmpty else {
            throw BackupError.invalidFormat
        }

        let key = try deriveKey(password: password, salt: salt, iterations: envelope.iterations)

        let plaintext: Data
        do {
            let sealedBox = try AES.GCM.SealedBox(combined: combined)
            plaintext = try AES.GCM.open(sealedBox, using: key)
        } catch CryptoKitError.authenticationFailure {
            throw BackupError.invalidPassword
        } catch {
            throw BackupError.decryptionFailed
        }

        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([OTPAccount].self, from: plaintext)
        } catch {
            throw BackupError.invalidFormat
        }
    }

    private static func deriveKey(password: String, salt: Data, iterations: Int) throws -> SymmetricKey {
        let passwordData = Data(password.utf8)
        var derivedKey = Data(count: keyLength)

        let status: CCCryptorStatus = derivedKey.withUnsafeMutableBytes { derivedBytes in
            guard let derivedPtr = derivedBytes.bindMemory(to: UInt8.self).baseAddress else {
                return CCCryptorStatus(kCCMemoryFailure)
            }
            return passwordData.withUnsafeBytes { passwordBytes in
                let passwordPtr = passwordBytes.bindMemory(to: Int8.self).baseAddress
                return salt.withUnsafeBytes { saltBytes in
                    guard let saltPtr = saltBytes.bindMemory(to: UInt8.self).baseAddress else {
                        return CCCryptorStatus(kCCParamError)
                    }
                    return CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordPtr,
                        passwordData.count,
                        saltPtr,
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        UInt32(iterations),
                        derivedPtr,
                        keyLength
                    )
                }
            }
        }

        guard status == kCCSuccess else {
            throw BackupError.encryptionFailed
        }

        return SymmetricKey(data: derivedKey)
    }
}
