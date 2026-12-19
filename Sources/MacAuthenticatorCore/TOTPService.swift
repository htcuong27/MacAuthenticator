import CryptoKit
import Foundation

public enum TOTPService {
    /// Generates a TOTP code for the given account and date using RFC 6238 / RFC 4226.
    public static func generateCode(for account: OTPAccount, date: Date = Date()) -> String? {
        guard account.period > 0, account.digits > 0 else {
            return nil
        }
        guard let keyData = Base32.decode(account.secret) else {
            return nil
        }

        let timestamp = Int64(floor(date.timeIntervalSince1970))
        let period = Int64(account.period)
        guard timestamp >= 0 else {
            return nil
        }
        let counter = UInt64(timestamp / period)

        var bigEndianCounter = counter.bigEndian
        let counterData = Data(bytes: &bigEndianCounter, count: MemoryLayout<UInt64>.size)

        let key = SymmetricKey(data: keyData)
        let hashBytes: [UInt8]
        switch account.algorithm {
        case .sha1:
            hashBytes = Array(HMAC<Insecure.SHA1>.authenticationCode(for: counterData, using: key))
        case .sha256:
            hashBytes = Array(HMAC<SHA256>.authenticationCode(for: counterData, using: key))
        case .sha512:
            hashBytes = Array(HMAC<SHA512>.authenticationCode(for: counterData, using: key))
        }

        guard let lastByte = hashBytes.last else {
            return nil
        }
        let offset = Int(lastByte & 0x0F)
        guard offset + 3 < hashBytes.count else {
            return nil
        }

        let truncated: UInt32 =
            ((UInt32(hashBytes[offset]) & 0x7F) << 24) |
            ((UInt32(hashBytes[offset + 1]) & 0xFF) << 16) |
            ((UInt32(hashBytes[offset + 2]) & 0xFF) << 8) |
            (UInt32(hashBytes[offset + 3]) & 0xFF)

        var modulus: UInt64 = 1
        for _ in 0..<account.digits {
            modulus &*= 10
        }
        guard modulus > 1 else {
            return nil
        }

        let otp = UInt64(truncated) % modulus
        let raw = String(otp)
        if raw.count >= account.digits {
            return raw
        }
        return String(repeating: "0", count: account.digits - raw.count) + raw
    }

    /// Formats a numeric OTP code with a space in the middle (e.g. "123456" -> "123 456", "12345678" -> "1234 5678").
    public static func formattedCode(_ code: String) -> String {
        let count = code.count
        guard count >= 6 else {
            return code
        }
        let splitIndex = code.index(code.startIndex, offsetBy: count / 2)
        return "\(code[..<splitIndex]) \(code[splitIndex...])"
    }

    /// Returns the number of whole seconds remaining in the current TOTP period (1...period).
    public static func remainingSeconds(period: Int, date: Date = Date()) -> Int {
        guard period > 0 else {
            return 0
        }
        let raw = Int64(floor(date.timeIntervalSince1970)) % Int64(period)
        let elapsed = raw >= 0 ? Int(raw) : Int(raw) + period
        return period - elapsed
    }

    /// Returns the remaining fraction of the current TOTP period in `0.0...1.0`.
    public static func progress(period: Int, date: Date = Date()) -> Double {
        guard period > 0 else {
            return 0
        }
        let periodDouble = Double(period)
        let remainder = date.timeIntervalSince1970.truncatingRemainder(dividingBy: periodDouble)
        let elapsed = remainder >= 0 ? remainder : remainder + periodDouble
        let remaining = periodDouble - elapsed
        return max(0, min(1, remaining / periodDouble))
    }
}
