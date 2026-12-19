import AppKit
import MacAuthenticatorCore
import SwiftUI
import UniformTypeIdentifiers

struct AddAccountSheet: View {
    @ObservedObject var viewModel: AuthenticatorViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: AddAccountTab
    @State private var isDropTargeted = false
    @State private var inlineError: String?
    @State private var uriInput = ""

    // Manual entry fields
    @State private var issuer = ""
    @State private var label = ""
    @State private var secret = ""
    @State private var algorithm: OTPAlgorithm = .sha1
    @State private var digits: Int = 6
    @State private var period: Int = 30

    private static let allowedImageTypes: [UTType] = [
        .png, .jpeg, .webP, .tiff, .gif
    ]

    init(viewModel: AuthenticatorViewModel, initialTab: AddAccountTab = .qr) {
        self.viewModel = viewModel
        _selectedTab = State(initialValue: initialTab)
    }

    private var normalizedSecret: String {
        secret
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .uppercased()
    }

    private var isSecretValid: Bool {
        !normalizedSecret.isEmpty && Base32.isValid(normalizedSecret)
    }

    private var canAddManual: Bool {
        isSecretValid
    }

    private var previewAccount: OTPAccount? {
        guard isSecretValid else { return nil }
        return OTPAccount(
            issuer: issuer.trimmingCharacters(in: .whitespacesAndNewlines),
            label: label.trimmingCharacters(in: .whitespacesAndNewlines),
            secret: normalizedSecret,
            algorithm: algorithm,
            digits: digits,
            period: period
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerSection

            Divider()

            ScrollView {
                VStack(spacing: 16) {
                    if selectedTab == .qr {
                        qrTabContent
                    } else {
                        manualTabContent
                    }

                    if let inlineError {
                        errorBox(message: inlineError)
                    }
                }
                .padding(20)
            }

            Divider()

            footerSection
        }
        .frame(width: 460, height: 500)
        .onChange(of: selectedTab) { _, _ in
            inlineError = nil
        }
    }

    private var headerSection: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Add Account")
                    .font(.headline)
                Spacer()
            }

            Picker("Add Method", selection: $selectedTab) {
                ForEach(AddAccountTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 14)
    }

    private var qrTabContent: some View {
        VStack(spacing: 16) {
            VStack(spacing: 10) {
                Image(systemName: isDropTargeted ? "arrow.down.doc.fill" : "qrcode.viewfinder")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(isDropTargeted ? Color.accentColor : .secondary)
                    .symbolEffect(.bounce, value: isDropTargeted)

                Text(isDropTargeted ? "Release to scan QR image" : "Drop QR code image here")
                    .font(.headline)

                Text("Supports PNG, JPG, JPEG, WebP, TIFF, and GIF")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 158)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        isDropTargeted
                            ? Color.accentColor.opacity(0.10)
                            : Color(nsColor: .controlBackgroundColor)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.35),
                        style: StrokeStyle(lineWidth: isDropTargeted ? 2 : 1.5, dash: [6, 5])
                    )
            )
            .onDrop(of: [.fileURL, .image, .png, .tiff], isTargeted: $isDropTargeted) { providers in
                handleDrop(providers: providers)
            }

            HStack(spacing: 10) {
                Button {
                    chooseImageFile()
                } label: {
                    Label("Choose Image File…", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)

                Button {
                    pasteFromClipboard()
                } label: {
                    Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
            }

            Text("Tip: Press ⌘V inside the URI field or use Paste from Clipboard to import a QR image or otpauth:// link.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            VStack(alignment: .leading, spacing: 6) {
                Text("Or paste an otpauth:// URI")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    TextField("otpauth://totp/Issuer:user@example.com?secret=…", text: $uriInput)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit {
                            importURIInput()
                        }

                    Button("Import") {
                        importURIInput()
                    }
                    .disabled(uriInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(.top, 4)
        }
    }

    private var manualTabContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Issuer (Service)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("e.g. GitHub, Google, AWS", text: $issuer)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("Account / Label")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("e.g. user@example.com", text: $label)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("Base32 Secret Key")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !normalizedSecret.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: isSecretValid ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            Text(isSecretValid ? "Valid Base32" : "Invalid Base32")
                        }
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(isSecretValid ? .green : .red)
                    }
                }

                TextField("JBSWY3DPEHPK3PXP", text: $secret)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .autocorrectionDisabled()
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Algorithm")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Picker("Algorithm", selection: $algorithm) {
                        ForEach(OTPAlgorithm.allCases, id: \.self) { algo in
                            Text(algo.rawValue).tag(algo)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("Digits")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Picker("Digits", selection: $digits) {
                        Text("6").tag(6)
                        Text("8").tag(8)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("Period")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Picker("Period", selection: $period) {
                        Text("30s").tag(30)
                        Text("60s").tag(60)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
            }

            if let previewAccount {
                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Live Preview")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text(
                                TOTPService.generateCode(for: previewAccount, date: context.date)
                                    .map { TOTPService.formattedCode($0) } ?? "—"
                            )
                            .font(.system(size: 22, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                        }
                        Spacer()
                        CountdownRingView(period: period, date: context.date, size: 28)
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.accentColor.opacity(0.08))
                    )
                }
            }
        }
    }

    private func errorBox(message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .padding(.top, 1)
            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.red.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.red.opacity(0.25), lineWidth: 1)
        )
    }

    private var footerSection: some View {
        HStack {
            Button("Cancel") {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)

            Spacer()

            if selectedTab == .manual {
                Button("Add Account") {
                    addManualAccount()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!canAddManual)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func chooseImageFile() {
        inlineError = nil
        let panel = NSOpenPanel()
        panel.title = "Choose a QR Code Image"
        panel.message = "Select an image file containing a 2FA QR code."
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = Self.allowedImageTypes

        if panel.runModal() == .OK, let url = panel.url {
            importFromURL(url)
        }
    }

    private func pasteFromClipboard() {
        inlineError = nil
        switch viewModel.importFromPasteboard() {
        case .success(let account):
            if viewModel.addAccount(account) {
                dismiss()
            } else {
                inlineError = viewModel.errorMessage ?? "Failed to save account."
            }
        case .failure(let error):
            inlineError = error.localizedDescription
        }
    }

    private func importURIInput() {
        inlineError = nil
        let trimmed = uriInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        switch viewModel.importFromURI(trimmed) {
        case .success(let account):
            if viewModel.addAccount(account) {
                dismiss()
            } else {
                inlineError = viewModel.errorMessage ?? "Failed to save account."
            }
        case .failure(let error):
            inlineError = error.localizedDescription
        }
    }

    private func importFromURL(_ url: URL) {
        inlineError = nil
        guard AuthenticatorViewModel.isSupportedImageURL(url) else {
            inlineError = "Unsupported file format. Please choose a PNG, JPG, JPEG, WebP, TIFF, or GIF image."
            return
        }

        switch viewModel.importQR(from: url) {
        case .success(let account):
            if viewModel.addAccount(account) {
                dismiss()
            } else {
                inlineError = viewModel.errorMessage ?? "Failed to save account."
            }
        case .failure(let error):
            inlineError = error.localizedDescription
        }
    }

    private func addManualAccount() {
        inlineError = nil
        guard isSecretValid else {
            inlineError = "Please enter a valid Base32 secret key."
            return
        }

        let trimmedIssuer = issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)

        let account = OTPAccount(
            issuer: trimmedIssuer.isEmpty ? trimmedLabel : trimmedIssuer,
            label: trimmedLabel,
            secret: normalizedSecret,
            algorithm: algorithm,
            digits: digits,
            period: period
        )

        if viewModel.addAccount(account) {
            dismiss()
        } else {
            inlineError = viewModel.errorMessage ?? "Failed to save account."
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        inlineError = nil
        guard let provider = providers.first else { return false }

        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, error in
                let resolvedURL: URL?
                if let data = item as? Data {
                    resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                } else if let url = item as? URL {
                    resolvedURL = url
                } else {
                    resolvedURL = nil
                }

                Task { @MainActor in
                    if let error {
                        self.inlineError = error.localizedDescription
                    } else if let url = resolvedURL {
                        self.importFromURL(url)
                    } else {
                        self.inlineError = "Could not read the dropped file."
                    }
                }
            }
            return true
        }

        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                Task { @MainActor in
                    if let error {
                        self.inlineError = error.localizedDescription
                    } else if let data {
                        switch self.viewModel.importQR(from: data) {
                        case .success(let account):
                            if self.viewModel.addAccount(account) {
                                self.dismiss()
                            } else {
                                self.inlineError = self.viewModel.errorMessage ?? "Failed to save account."
                            }
                        case .failure(let scanError):
                            self.inlineError = scanError.localizedDescription
                        }
                    } else {
                        self.inlineError = "Could not read the dropped image."
                    }
                }
            }
            return true
        }

        return false
    }
}
