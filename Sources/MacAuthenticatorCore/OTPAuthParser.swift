import Foundation

public enum OTPAuthParser {
    /// Parses an `otpauth://totp/...` URI into an `OTPAccount`.
    public static func parse(uri: String) throws -> OTPAccount {
        let trimmed = uri.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let components = URLComponents(string: trimmed) else {
            throw OTPAuthError.invalidURL
        }

        guard components.scheme?.lowercased() == "otpauth" else {
            throw OTPAuthError.invalidURL
        }

        guard let host = components.host?.lowercased(), !host.isEmpty else {
            throw OTPAuthError.invalidURL
        }

        guard host == "totp" else {
            throw OTPAuthError.unsupportedType(host)
        }

        // Parse path: /<issuer>:<label> or /<label>
        var rawPath = components.path
        if rawPath.hasPrefix("/") {
            rawPath.removeFirst()
        }

        let pathIssuer: String
        let pathLabel: String
        if let colonIndex = rawPath.firstIndex(of: ":") {
            pathIssuer = String(rawPath[..<colonIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
            let afterColon = rawPath.index(after: colonIndex)
            pathLabel = String(rawPath[afterColon...]).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            pathIssuer = ""
            pathLabel = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // Build case-insensitive query lookup.
        var queryMap: [String: String] = [:]
        if let items = components.queryItems {
            for item in items {
                queryMap[item.name.lowercased()] = item.value ?? ""
            }
        }

        guard let rawSecret = queryMap["secret"], !rawSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OTPAuthError.missingSecret
        }

        guard Base32.isValid(rawSecret) else {
            throw OTPAuthError.invalidSecret
        }
        let normalizedSecret = Base32.normalize(rawSecret)

        let queryIssuer = queryMap["issuer"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let issuer = queryIssuer.isEmpty ? pathIssuer : queryIssuer
        let label = pathLabel.isEmpty ? issuer : pathLabel

        var algorithm: OTPAlgorithm = .sha1
        if let rawAlgo = queryMap["algorithm"]?.trimmingCharacters(in: .whitespacesAndNewlines), !rawAlgo.isEmpty {
            let normalizedAlgo = rawAlgo.uppercased().replacingOccurrences(of: "-", with: "")
            guard let parsed = OTPAlgorithm(rawValue: normalizedAlgo) else {
                throw OTPAuthError.invalidURL
            }
            algorithm = parsed
        }

        var digits = 6
        if let rawDigits = queryMap["digits"]?.trimmingCharacters(in: .whitespacesAndNewlines), !rawDigits.isEmpty {
            guard let parsed = Int(rawDigits), (4...10).contains(parsed) else {
                throw OTPAuthError.invalidURL
            }
            digits = parsed
        }

        var period = 30
        if let rawPeriod = queryMap["period"]?.trimmingCharacters(in: .whitespacesAndNewlines), !rawPeriod.isEmpty {
            guard let parsed = Int(rawPeriod), parsed > 0 else {
                throw OTPAuthError.invalidURL
            }
            period = parsed
        }

        return OTPAccount(
            issuer: issuer,
            label: label,
            secret: normalizedSecret,
            algorithm: algorithm,
            digits: digits,
            period: period
        )
    }
}
