import AppKit
import CoreImage
import XCTest
@testable import MacAuthenticatorCore

final class QRScannerServiceTests: XCTestCase {
    private func makeQRCodePNGData(for payload: String) throws -> Data {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else {
            XCTFail("CIQRCodeGenerator unavailable")
            throw OTPAuthError.imageLoadFailed
        }
        filter.setValue(Data(payload.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")

        guard let outputImage = filter.outputImage else {
            XCTFail("Failed to generate QR CIImage")
            throw OTPAuthError.imageLoadFailed
        }

        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let paddedRect = scaled.extent.insetBy(dx: -40, dy: -40)

        let whiteBackground = CIImage(color: .white).cropped(to: paddedRect)
        let composited = scaled.composited(over: whiteBackground)

        let context = CIContext()
        guard let cgImage = context.createCGImage(composited, from: paddedRect) else {
            XCTFail("Failed to render CGImage")
            throw OTPAuthError.imageLoadFailed
        }

        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
            XCTFail("Failed to encode PNG")
            throw OTPAuthError.imageLoadFailed
        }
        return pngData
    }

    func testQRCodeRoundTripDataAndFileURL() throws {
        let uri = "otpauth://totp/Example:alice@example.com?secret=JBSWY3DPEHPK3PXP&issuer=Example&algorithm=SHA1&digits=6&period=30"
        let pngData = try makeQRCodePNGData(for: uri)

        let scannedPayload = try QRScannerService.scanImage(data: pngData)
        XCTAssertEqual(scannedPayload, uri)

        let parsedFromData = try QRScannerService.scanAndParse(data: pngData)
        XCTAssertEqual(parsedFromData.issuer, "Example")
        XCTAssertEqual(parsedFromData.label, "alice@example.com")
        XCTAssertEqual(parsedFromData.secret, "JBSWY3DPEHPK3PXP")
        XCTAssertEqual(parsedFromData.algorithm, .sha1)
        XCTAssertEqual(parsedFromData.digits, 6)
        XCTAssertEqual(parsedFromData.period, 30)

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mac-auth-qr-test-\(UUID().uuidString).png")
        try pngData.write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let parsedFromURL = try QRScannerService.scanAndParse(url: tempURL)
        XCTAssertEqual(parsedFromURL.issuer, "Example")
        XCTAssertEqual(parsedFromURL.label, "alice@example.com")
        XCTAssertEqual(parsedFromURL.secret, "JBSWY3DPEHPK3PXP")
    }

    func testBlankImageReturnsNoQRCodeFound() throws {
        let rect = CGRect(x: 0, y: 0, width: 200, height: 200)
        let white = CIImage(color: .white).cropped(to: rect)
        let context = CIContext()
        let cgImage = try XCTUnwrap(context.createCGImage(white, from: rect))
        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        let pngData = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))

        XCTAssertThrowsError(try QRScannerService.scanImage(data: pngData)) { error in
            XCTAssertEqual(error as? OTPAuthError, .noQRCodeFound)
        }
    }

    func testInvalidDataReturnsImageLoadFailed() {
        XCTAssertThrowsError(try QRScannerService.scanImage(data: Data("not an image".utf8))) { error in
            XCTAssertEqual(error as? OTPAuthError, .imageLoadFailed)
        }
        XCTAssertThrowsError(try QRScannerService.scanImage(data: Data())) { error in
            XCTAssertEqual(error as? OTPAuthError, .imageLoadFailed)
        }
    }
}
