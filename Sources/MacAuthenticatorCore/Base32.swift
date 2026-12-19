import Foundation

public enum Base32 {
    private static let alphabet: [Character: UInt8] = {
        var map: [Character: UInt8] = [:]
        let chars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        for (index, char) in chars.enumerated() {
            map[char] = UInt8(index)
        }
        return map
    }()

    /// Strips spaces, whitespace, and hyphens, uppercases the string, and removes trailing `=` padding.
    public static func normalize(_ input: String) -> String {
        var cleaned = input
            .uppercased()
            .filter { !$0.isWhitespace && $0 != "-" }
        while cleaned.hasSuffix("=") {
            cleaned.removeLast()
        }
        return cleaned
    }

    /// Decodes a Base32-encoded string into `Data`.
    /// Ignores spaces, whitespace, and hyphens; case-insensitive; handles optional trailing `=` padding.
    public static func decode(_ input: String) -> Data? {
        let stripped = input
            .uppercased()
            .filter { !$0.isWhitespace && $0 != "-" }

        guard !stripped.isEmpty else {
            return nil
        }

        // Remove trailing '=' padding only; any '=' remaining inside is invalid.
        var unpadded = stripped
        while unpadded.hasSuffix("=") {
            unpadded.removeLast()
        }

        guard !unpadded.isEmpty, !unpadded.contains("=") else {
            return nil
        }

        // Valid unpadded RFC 4648 Base32 lengths modulo 8 are 0, 2, 4, 5, 7.
        let remainder = unpadded.count % 8
        if remainder == 1 || remainder == 3 || remainder == 6 {
            return nil
        }

        var buffer: UInt32 = 0
        var bitsLeft: Int = 0
        var output = Data()
        output.reserveCapacity((unpadded.count * 5) / 8)

        for char in unpadded {
            guard let value = alphabet[char] else {
                return nil
            }
            buffer = (buffer << 5) | UInt32(value)
            bitsLeft += 5
            if bitsLeft >= 8 {
                bitsLeft -= 8
                let byte = UInt8((buffer >> bitsLeft) & 0xFF)
                output.append(byte)
            }
        }

        return output
    }

    /// Returns `true` if the input is a valid non-empty Base32 string.
    public static func isValid(_ input: String) -> Bool {
        decode(input) != nil
    }
}
