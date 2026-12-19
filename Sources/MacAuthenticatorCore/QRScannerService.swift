import AppKit
import CoreImage
import Foundation
import ImageIO
import Vision

public enum QRScannerService {
    /// Scans an image file at `url` and returns the decoded QR code payload string.
    public static func scanImage(at url: URL) throws -> String {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw OTPAuthError.imageLoadFailed
        }
        return try scanImage(data: data)
    }

    /// Scans image `data` using Vision (with CoreImage fallback) and returns the decoded QR code payload string.
    public static func scanImage(data: Data) throws -> String {
        guard !data.isEmpty else {
            throw OTPAuthError.imageLoadFailed
        }

        let cgImage = makeCGImage(from: data)
        let ciImage = CIImage(data: data)

        guard cgImage != nil || ciImage != nil else {
            throw OTPAuthError.imageLoadFailed
        }

        // Primary: Vision framework VNDetectBarcodesRequest
        if let cgImage = cgImage {
            if let payload = detectWithVision(cgImage: cgImage) {
                return payload
            }
        }

        // Fallback: CoreImage CIDetector
        if let ciImage = ciImage {
            if let payload = detectWithCoreImage(ciImage: ciImage) {
                return payload
            }
        }

        throw OTPAuthError.noQRCodeFound
    }

    /// Scans the system pasteboard for a QR image (or image file URL, or raw `otpauth://` URI text).
    public static func scanPasteboard() throws -> String {
        let pasteboard = NSPasteboard.general

        // 1. Direct image data (PNG / TIFF / NSImage)
        if let pngData = pasteboard.data(forType: .png), !pngData.isEmpty {
            return try scanImage(data: pngData)
        }
        if let tiffData = pasteboard.data(forType: .tiff), !tiffData.isEmpty {
            return try scanImage(data: tiffData)
        }
        if let image = NSImage(pasteboard: pasteboard),
           let tiffData = image.tiffRepresentation {
            return try scanImage(data: tiffData)
        }

        // 2. Copied image file URLs
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self]) as? [URL] {
            for url in urls where url.isFileURL {
                if let payload = try? scanImage(at: url) {
                    return payload
                }
            }
        }

        // 3. Raw otpauth:// URI string copied to clipboard
        if let text = pasteboard.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           text.lowercased().hasPrefix("otpauth://") {
            return text
        }

        throw OTPAuthError.noQRCodeFound
    }

    /// Scans an image file at `url` and parses the QR payload into an `OTPAccount`.
    public static func scanAndParse(url: URL) throws -> OTPAccount {
        let payload = try scanImage(at: url)
        return try OTPAuthParser.parse(uri: payload)
    }

    /// Scans image `data` and parses the QR payload into an `OTPAccount`.
    public static func scanAndParse(data: Data) throws -> OTPAccount {
        let payload = try scanImage(data: data)
        return try OTPAuthParser.parse(uri: payload)
    }

    /// Scans the system pasteboard and parses the payload into an `OTPAccount`.
    public static func scanAndParsePasteboard() throws -> OTPAccount {
        let payload = try scanPasteboard()
        return try OTPAuthParser.parse(uri: payload)
    }

    // MARK: - Private Helpers

    private static func makeCGImage(from data: Data) -> CGImage? {
        if let source = CGImageSourceCreateWithData(data as CFData, nil),
           let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            return cgImage
        }
        if let nsImage = NSImage(data: data),
           let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return cgImage
        }
        return nil
    }

    private static func detectWithVision(cgImage: CGImage) -> String? {
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }

        let payloads = (request.results ?? [])
            .compactMap { $0.payloadStringValue?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if let otpPayload = payloads.first(where: { $0.lowercased().hasPrefix("otpauth://") }) {
            return otpPayload
        }
        return payloads.first
    }

    private static func detectWithCoreImage(ciImage: CIImage) -> String? {
        let context = CIContext(options: nil)
        guard let detector = CIDetector(
            ofType: CIDetectorTypeQRCode,
            context: context,
            options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        ) else {
            return nil
        }

        let features = detector.features(in: ciImage)
        let payloads = features
            .compactMap { ($0 as? CIQRCodeFeature)?.messageString?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if let otpPayload = payloads.first(where: { $0.lowercased().hasPrefix("otpauth://") }) {
            return otpPayload
        }
        return payloads.first
    }
}
