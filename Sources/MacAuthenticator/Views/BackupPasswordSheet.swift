import SwiftUI

enum BackupSheetMode: Identifiable {
    case export
    case `import`(url: URL)

    var id: String {
        switch self {
        case .export:
            return "export"
        case .import(let url):
            return "import-\(url.path)"
        }
    }

    var title: String {
        switch self {
        case .export:
            return "Export Encrypted Backup"
        case .import:
            return "Import Encrypted Backup"
        }
    }

    var subtitle: String {
        switch self {
        case .export:
            return "Protect your exported .macauthbackup file with a strong password (AES-256-GCM + PBKDF2)."
        case .import(let url):
            return "Enter the password to decrypt “\(url.lastPathComponent)”. Duplicate accounts will be skipped automatically."
        }
    }

    var actionTitle: String {
        switch self {
        case .export:
            return "Export Backup…"
        case .import:
            return "Import Backup"
        }
    }

    var isExport: Bool {
        if case .export = self { return true }
        return false
    }
}

struct BackupPasswordSheet: View {
    let mode: BackupSheetMode
    let onSubmit: (String) -> String?

    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var errorMessage: String?

    private var canSubmit: Bool {
        guard !password.isEmpty else { return false }
        if mode.isExport {
            return password == confirmPassword
        }
        return true
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: mode.isExport ? "lock.doc" : "lock.open.doc")
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                    Text(mode.title)
                        .font(.headline)
                }

                Text(mode.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 14)

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Password")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    SecureField("Enter password", text: $password)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit {
                            if canSubmit { submit() }
                        }
                }

                if mode.isExport {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Confirm Password")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        SecureField("Re-enter password", text: $confirmPassword)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit {
                                if canSubmit { submit() }
                            }
                    }

                    if !confirmPassword.isEmpty && password != confirmPassword {
                        Label("Passwords do not match.", systemImage: "exclamationmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                if let errorMessage {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.red.opacity(0.10))
                    )
                }
            }
            .padding(20)

            Divider()

            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button(mode.actionTitle) {
                    submit()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!canSubmit)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 410)
    }

    private func submit() {
        errorMessage = nil
        if mode.isExport && password != confirmPassword {
            errorMessage = "Passwords do not match."
            return
        }
        if let error = onSubmit(password) {
            errorMessage = error
        } else {
            dismiss()
        }
    }
}
