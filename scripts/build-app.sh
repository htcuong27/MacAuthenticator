#!/usr/bin/env bash
set -euo pipefail

APP_NAME="MacAuthenticator"
DISPLAY_NAME="Authenticator"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
DIST_DIR="$PROJECT_DIR/dist"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
INFO_PLIST_SRC="$PROJECT_DIR/Resources/Info.plist"
DMG_PATH="$DIST_DIR/${APP_NAME}.dmg"
INSTALL_PATH="/Applications/${APP_NAME}.app"

ARCH="${ARCH:-}"
BUILD_DMG=false
DO_INSTALL=false

usage() {
    cat <<EOF
Usage: $(basename "$0") [options]

Options:
  --arch <arch>   Target architecture (e.g., arm64, x86_64, universal).
                  Defaults to host architecture ($(uname -m)).
                  Can also be set via the ARCH environment variable.
  --dmg           Also create $DMG_PATH using hdiutil.
  --install       Also copy ${APP_NAME}.app to /Applications/.
  -h, --help      Show this help message.
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --arch)
            if [[ $# -lt 2 ]]; then
                echo "Error: --arch requires a value." >&2
                exit 1
            fi
            ARCH="$2"
            shift 2
            ;;
        --arch=*)
            ARCH="${1#*=}"
            shift
            ;;
        --dmg)
            BUILD_DMG=true
            shift
            ;;
        --install)
            DO_INSTALL=true
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Error: Unknown option '$1'" >&2
            usage >&2
            exit 1
            ;;
    esac
done

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/${APP_NAME}.build.XXXXXX")"
cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

cd "$PROJECT_DIR"

BUILD_ARGS=(-c release)
if [[ -n "$ARCH" ]]; then
    if [[ "$ARCH" == "universal" ]]; then
        BUILD_ARGS+=(--arch arm64 --arch x86_64)
    else
        BUILD_ARGS+=(--arch "$ARCH")
    fi
    echo "==> Building ${APP_NAME} (release, arch: ${ARCH})..."
else
    echo "==> Building ${APP_NAME} (release, host arch: $(uname -m))..."
fi

swift build "${BUILD_ARGS[@]}"

BIN_DIR="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)"
BIN_PATH="$BIN_DIR/$APP_NAME"

if [[ ! -x "$BIN_PATH" ]]; then
    echo "Error: Built executable not found at $BIN_PATH" >&2
    exit 1
fi

if [[ ! -f "$INFO_PLIST_SRC" ]]; then
    echo "Error: Info.plist not found at $INFO_PLIST_SRC" >&2
    exit 1
fi

echo "==> Creating app bundle at $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"
echo "==> Stripping local/debug symbols..."
strip -x "$MACOS_DIR/$APP_NAME"
cp "$INFO_PLIST_SRC" "$CONTENTS_DIR/Info.plist"

echo "==> Generating AppIcon.icns..."
ICONSET_DIR="$TMP_DIR/AppIcon.iconset"
ICON_SCRIPT="$TMP_DIR/generate_icon.swift"
mkdir -p "$ICONSET_DIR"

cat > "$ICON_SCRIPT" <<'SWIFT'
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: generate_icon.swift <iconset_dir>\n", stderr)
    exit(1)
}

let iconsetURL = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

func renderIcon(pixelSize: Int) -> Data? {
    let s = CGFloat(pixelSize)
    guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
          let cg = CGContext(
              data: nil,
              width: pixelSize,
              height: pixelSize,
              bitsPerComponent: 8,
              bytesPerRow: pixelSize * 4,
              space: cs,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          ) else {
        return nil
    }

    cg.setAllowsAntialiasing(true)
    cg.setShouldAntialias(true)
    cg.interpolationQuality = .high

    // macOS icon safe inset & squircle rounded rect
    let inset = s * 0.08
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = cardRect.width * 0.225
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Subtle outer shadow
    cg.saveGState()
    cg.setShadow(
        offset: CGSize(width: 0, height: -s * 0.02),
        blur: s * 0.04,
        color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.28)
    )
    cg.setFillColor(CGColor(red: 0.12, green: 0.22, blue: 0.62, alpha: 1.0))
    cg.addPath(cardPath)
    cg.fillPath()
    cg.restoreGState()

    // Background blue -> indigo gradient
    cg.saveGState()
    cg.addPath(cardPath)
    cg.clip()
    let bgColors = [
        CGColor(red: 0.15, green: 0.45, blue: 0.98, alpha: 1.0), // vibrant blue
        CGColor(red: 0.24, green: 0.25, blue: 0.85, alpha: 1.0), // indigo
        CGColor(red: 0.18, green: 0.12, blue: 0.56, alpha: 1.0), // deep indigo
    ] as CFArray
    let bgGradient = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 0.52, 1.0])!
    cg.drawLinearGradient(
        bgGradient,
        start: CGPoint(x: cardRect.minX, y: cardRect.maxY),
        end: CGPoint(x: cardRect.maxX, y: cardRect.minY),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    // Subtle radial top glow
    let glowColors = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.24),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0),
    ] as CFArray
    let glowGrad = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0.0, 1.0])!
    let glowCenter = CGPoint(x: s * 0.34, y: s * 0.80)
    cg.drawRadialGradient(
        glowGrad,
        startCenter: glowCenter,
        startRadius: 0,
        endCenter: glowCenter,
        endRadius: s * 0.55,
        options: []
    )

    // Subtle decorative QR-like corner finder squares in background
    if pixelSize >= 64 {
        let qrMargin = cardRect.minX + cardRect.width * 0.12
        let qrBox = cardRect.width * 0.12
        let qrStroke = max(1.0, s * 0.012)
        cg.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.11))
        cg.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.11))
        cg.setLineWidth(qrStroke)

        func drawFinder(x: CGFloat, y: CGFloat) {
            let rect = CGRect(x: x, y: y, width: qrBox, height: qrBox)
            cg.addPath(CGPath(roundedRect: rect, cornerWidth: qrBox * 0.18, cornerHeight: qrBox * 0.18, transform: nil))
            cg.strokePath()
            let inner = rect.insetBy(dx: qrBox * 0.28, dy: qrBox * 0.28)
            cg.addPath(CGPath(roundedRect: inner, cornerWidth: qrBox * 0.10, cornerHeight: qrBox * 0.10, transform: nil))
            cg.fillPath()
        }

        drawFinder(x: qrMargin, y: cardRect.maxY - cardRect.width * 0.12 - qrBox)
        drawFinder(x: cardRect.maxX - cardRect.width * 0.12 - qrBox, y: cardRect.maxY - cardRect.width * 0.12 - qrBox)
        drawFinder(x: qrMargin, y: cardRect.minY + cardRect.width * 0.12)
    }
    cg.restoreGState()

    // Crisp inner rim highlight
    let rimInset = max(0.5, s * 0.008)
    cg.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.24))
    cg.setLineWidth(max(0.8, s * 0.012))
    cg.addPath(CGPath(roundedRect: cardRect.insetBy(dx: rimInset, dy: rimInset), cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil))
    cg.strokePath()

    // Shield silhouette
    let cx = s * 0.5
    let shieldTop = s * 0.785
    let shieldBottom = s * 0.205
    let shieldHalfW = s * 0.26
    let shieldShoulderY = s * 0.675
    let shieldMidY = s * 0.45

    let shield = CGMutablePath()
    shield.move(to: CGPoint(x: cx, y: shieldTop))
    shield.addCurve(
        to: CGPoint(x: cx + shieldHalfW, y: shieldShoulderY),
        control1: CGPoint(x: cx + shieldHalfW * 0.48, y: shieldTop - s * 0.012),
        control2: CGPoint(x: cx + shieldHalfW * 0.85, y: shieldShoulderY + s * 0.032)
    )
    shield.addLine(to: CGPoint(x: cx + shieldHalfW, y: shieldMidY))
    shield.addCurve(
        to: CGPoint(x: cx, y: shieldBottom),
        control1: CGPoint(x: cx + shieldHalfW, y: s * 0.305),
        control2: CGPoint(x: cx + shieldHalfW * 0.42, y: shieldBottom + s * 0.04)
    )
    shield.addCurve(
        to: CGPoint(x: cx - shieldHalfW, y: shieldMidY),
        control1: CGPoint(x: cx - shieldHalfW * 0.42, y: shieldBottom + s * 0.04),
        control2: CGPoint(x: cx - shieldHalfW, y: s * 0.305)
    )
    shield.addLine(to: CGPoint(x: cx - shieldHalfW, y: shieldShoulderY))
    shield.addCurve(
        to: CGPoint(x: cx, y: shieldTop),
        control1: CGPoint(x: cx - shieldHalfW * 0.85, y: shieldShoulderY + s * 0.032),
        control2: CGPoint(x: cx - shieldHalfW * 0.48, y: shieldTop - s * 0.012)
    )
    shield.closeSubpath()

    cg.saveGState()
    cg.setShadow(
        offset: CGSize(width: 0, height: -s * 0.018),
        blur: s * 0.035,
        color: CGColor(red: 0.05, green: 0.08, blue: 0.30, alpha: 0.38)
    )
    cg.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
    cg.addPath(shield)
    cg.fillPath()
    cg.restoreGState()

    cg.saveGState()
    cg.addPath(shield)
    cg.clip()
    let shieldColors = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0),
        CGColor(red: 0.88, green: 0.93, blue: 1.0, alpha: 1.0),
    ] as CFArray
    let shieldGrad = CGGradient(colorsSpace: cs, colors: shieldColors, locations: [0.0, 1.0])!
    cg.drawLinearGradient(
        shieldGrad,
        start: CGPoint(x: cx, y: shieldTop),
        end: CGPoint(x: cx, y: shieldBottom),
        options: []
    )
    cg.restoreGState()

    // Key motif inside shield (indigo gradient)
    let keyCenter = CGPoint(x: cx, y: s * 0.545)
    let keyOuterR = s * 0.095
    let keyInnerR = s * 0.042
    let keyPath = CGMutablePath()

    // Circular head
    keyPath.addEllipse(in: CGRect(
        x: keyCenter.x - keyOuterR,
        y: keyCenter.y - keyOuterR,
        width: keyOuterR * 2,
        height: keyOuterR * 2
    ))
    // Shaft
    let shaftW = s * 0.052
    let shaftTop = keyCenter.y - keyOuterR * 0.65
    let shaftBottom = s * 0.345
    keyPath.addRoundedRect(
        in: CGRect(x: cx - shaftW / 2, y: shaftBottom, width: shaftW, height: shaftTop - shaftBottom),
        cornerWidth: shaftW * 0.35,
        cornerHeight: shaftW * 0.35
    )
    // Key teeth
    let toothW = s * 0.068
    let toothH = s * 0.036
    keyPath.addRoundedRect(
        in: CGRect(x: cx, y: shaftBottom + s * 0.02, width: toothW, height: toothH),
        cornerWidth: toothH * 0.35,
        cornerHeight: toothH * 0.35
    )
    keyPath.addRoundedRect(
        in: CGRect(x: cx, y: shaftBottom + s * 0.072, width: toothW * 0.72, height: toothH * 0.9),
        cornerWidth: toothH * 0.35,
        cornerHeight: toothH * 0.35
    )
    // Punch out keyhole inside the head
    keyPath.addEllipse(in: CGRect(
        x: keyCenter.x - keyInnerR,
        y: keyCenter.y - keyInnerR,
        width: keyInnerR * 2,
        height: keyInnerR * 2
    ))

    cg.saveGState()
    cg.addPath(keyPath)
    cg.clip(using: .evenOdd)
    let keyColors = [
        CGColor(red: 0.16, green: 0.38, blue: 0.92, alpha: 1.0),
        CGColor(red: 0.25, green: 0.20, blue: 0.78, alpha: 1.0),
    ] as CFArray
    let keyGrad = CGGradient(colorsSpace: cs, colors: keyColors, locations: [0.0, 1.0])!
    cg.drawLinearGradient(
        keyGrad,
        start: CGPoint(x: cx, y: keyCenter.y + keyOuterR),
        end: CGPoint(x: cx, y: shaftBottom),
        options: []
    )
    cg.restoreGState()

    // Compact PNG size for large icons by rounding opaque RGB to 6-bit precision
    // (reduces gradient dithering noise significantly while staying visually crisp).
    if pixelSize >= 256, let raw = cg.data {
        let count = pixelSize * pixelSize * 4
        let ptr = raw.bindMemory(to: UInt8.self, capacity: count)
        for i in stride(from: 0, to: count, by: 4) {
            let a = ptr[i + 3]
            if a == 255 {
                ptr[i]     = UInt8(min(255, ((Int(ptr[i])     + 2) / 4) * 4))
                ptr[i + 1] = UInt8(min(255, ((Int(ptr[i + 1]) + 2) / 4) * 4))
                ptr[i + 2] = UInt8(min(255, ((Int(ptr[i + 2]) + 2) / 4) * 4))
            }
        }
    }

    guard let image = cg.makeImage() else { return nil }
    let data = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
        return nil
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { return nil }
    return data as Data
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (filename, size) in specs {
    guard let data = renderIcon(pixelSize: size) else {
        fputs("Failed to render \(filename)\n", stderr)
        exit(1)
    }
    try data.write(to: iconsetURL.appendingPathComponent(filename))
}
SWIFT

swift "$ICON_SCRIPT" "$ICONSET_DIR"
iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"

echo "==> Ad-hoc code signing $APP_BUNDLE..."
if codesign --force --deep --sign - --options runtime "$APP_BUNDLE" 2>/dev/null; then
    SIGN_MODE="ad-hoc (hardened runtime)"
else
    codesign --force --deep --sign - "$APP_BUNDLE"
    SIGN_MODE="ad-hoc"
fi

echo "==> Verifying bundle..."
plutil -lint "$CONTENTS_DIR/Info.plist"
codesign --verify --deep --strict "$APP_BUNDLE"

if [[ "$BUILD_DMG" == true ]]; then
    echo "==> Creating DMG at $DMG_PATH..."
    DMG_STAGE="$TMP_DIR/dmg_stage"
    mkdir -p "$DMG_STAGE"
    cp -R "$APP_BUNDLE" "$DMG_STAGE/"
    ln -s /Applications "$DMG_STAGE/Applications"
    rm -f "$DMG_PATH"
    hdiutil create \
        -volname "$DISPLAY_NAME" \
        -srcfolder "$DMG_STAGE" \
        -ov \
        -format UDZO \
        "$DMG_PATH" >/dev/null
fi

if [[ "$DO_INSTALL" == true ]]; then
    echo "==> Installing to $INSTALL_PATH..."
    rm -rf "$INSTALL_PATH"
    ditto "$APP_BUNDLE" "$INSTALL_PATH"
fi

echo ""
echo "Build succeeded!"
echo "  App bundle:   $APP_BUNDLE"
echo "  Executable:   $MACOS_DIR/$APP_NAME"
echo "  Icon:         $RESOURCES_DIR/AppIcon.icns"
echo "  Info.plist:   $CONTENTS_DIR/Info.plist"
echo "  Signing:      $SIGN_MODE (verified)"
if [[ "$BUILD_DMG" == true ]]; then
    echo "  DMG image:    $DMG_PATH"
fi
if [[ "$DO_INSTALL" == true ]]; then
    echo "  Installed to: $INSTALL_PATH"
fi
