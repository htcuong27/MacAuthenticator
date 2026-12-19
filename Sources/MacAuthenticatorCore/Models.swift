import Foundation

public enum OTPAlgorithm: String, Codable, CaseIterable, Sendable {
    case sha1 = "SHA1"
    case sha256 = "SHA256"
    case sha512 = "SHA512"
}

public struct OTPAccount: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var issuer: String
    public var label: String
    public var secret: String
    public var algorithm: OTPAlgorithm
    public var digits: Int
    public var period: Int
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        issuer: String,
        label: String,
        secret: String,
        algorithm: OTPAlgorithm = .sha1,
        digits: Int = 6,
        period: Int = 30,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.issuer = issuer
        self.label = label
        self.secret = secret
        self.algorithm = algorithm
        self.digits = digits
        self.period = period
        self.createdAt = createdAt
    }

    /// Returns `true` if both accounts share the same normalized Base32 secret.
    public func matchesDuplicate(_ other: OTPAccount) -> Bool {
        let lhs = Base32.normalize(secret)
        let rhs = Base32.normalize(other.secret)
        guard !lhs.isEmpty, !rhs.isEmpty else {
            return false
        }
        return lhs == rhs
    }
}

public enum OTPAuthError: LocalizedError, Equatable, Sendable {
    case invalidURL
    case unsupportedType(String)
    case missingSecret
    case invalidSecret
    case noQRCodeFound
    case imageLoadFailed

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid otpauth:// URL."
        case .unsupportedType(let type):
            return "Unsupported OTP type: \(type). Only TOTP is supported."
        case .missingSecret:
            return "Missing secret parameter in otpauth:// URL."
        case .invalidSecret:
            return "The secret key is not valid Base32."
        case .noQRCodeFound:
            return "No QR code found in the image."
        case .imageLoadFailed:
            return "Failed to load the image data."
        }
    }
}
