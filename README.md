# Authenticator (macOS)

A native macOS two-factor authentication (2FA / TOTP) app built with SwiftUI, Vision, and CryptoKit.

## Features

- **QR Code Image Scanning**: Import `otpauth://totp/...` accounts from image files (`png`, `jpg`, `jpeg`, `webp`, `tiff`, `gif`) using Apple's Vision framework.
- **Drag & Drop**: Drop a QR code image anywhere on the main window or inside the add-account sheet.
- **Clipboard Import**: Scan QR images or paste `otpauth://` URIs directly from the clipboard (`Cmd+V`).
- **Menu Bar Quick Copy**: Access and copy one-time codes in a single click from the `MenuBarExtra` popover.
- **Keychain Storage**: Accounts and secrets are stored securely in the macOS Keychain (`kSecClassGenericPassword`).
- **Zero-Idle CPU**: Live countdown rings and TOTP codes are driven by `TimelineView(.periodic)` so updates only run while visible.
- **Clipboard Auto-Clear (30s)**: Copied codes are automatically cleared from the pasteboard after 30 seconds if unchanged.
- **Touch ID / Password Lock**: Optional app lock powered by `LocalAuthentication` (Touch ID with macOS password fallback, `Cmd+L`).
- **Duplicate Detection**: Checks normalized Base32 secrets before adding or importing accounts to prevent duplicates.
- **Encrypted Backup (`.macauthbackup`)**: Export and import password-protected backups encrypted with AES-GCM and PBKDF2-HMAC-SHA256 (100,000 iterations).
- **Manual Entry**: Add accounts manually with live Base32 validation and support for `SHA1`/`SHA256`/`SHA512`, `6`/`8` digits, and `30s`/`60s` periods.

## Requirements

- macOS 14.0 or later
- Swift 5.9 or later (Xcode or Command Line Tools)

## Development & Testing

```bash
# Run unit tests
swift test

# Run the app in development mode
make run
```

## Production Packaging (`.app` / `.dmg` / `/Applications`)

The release build strips local/debug symbols and generates an optimized `AppIcon.icns`, producing a compact **~1.2 MB** `MacAuthenticator.app` bundle (ad-hoc code signed with hardened runtime).

```bash
# Build release and package dist/MacAuthenticator.app
./scripts/build-app.sh
# or
make app

# Build .app and create dist/MacAuthenticator.dmg
make dmg

# Build .app and install to /Applications/MacAuthenticator.app
make install

# Optional architecture override (e.g., arm64, x86_64, universal)
./scripts/build-app.sh --arch arm64
```

## Clean

```bash
make clean
```
