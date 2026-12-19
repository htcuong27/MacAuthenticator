import AppKit
import Foundation
import LocalAuthentication
import MacAuthenticatorCore
import UniformTypeIdentifiers

public enum AddAccountTab: String, CaseIterable, Identifiable, Sendable {
    case qr
    case manual

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .qr:
            return "Scan QR Image"
        case .manual:
            return "Manual Entry"
        }
    }
}

@MainActor
final class AuthenticatorViewModel: ObservableObject {
    private static let lockEnabledDefaultsKey = "macAuthenticator.isLockEnabled"
    private static let clipboardClearDelaySeconds: UInt64 = 30

    @Published private(set) var accounts: [OTPAccount] = []
    @Published var searchText: String = ""
    @Published var toastMessage: String?
    @Published var errorMessage: String?
    @Published var unlockErrorMessage: String?
    @Published var isShowingAddSheet: Bool = false
    @Published var addSheetInitialTab: AddAccountTab = .qr
    @Published var accountPendingDeletion: OTPAccount?
    @Published var isShowingDeleteConfirmation: Bool = false
    @Published var backupSheetMode: BackupSheetMode?
    @Published var isLocked: Bool = false
    @Published var isLockEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isLockEnabled, forKey: Self.lockEnabledDefaultsKey)
            if !isLockEnabled {
                isLocked = false
                unlockErrorMessage = nil
            }
        }
    }

    private let store: AccountStoreProtocol
    private var toastDismissTask: Task<Void, Never>?
    private var clipboardClearTask: Task<Void, Never>?
    private var isAuthenticating = false

    init(store: AccountStoreProtocol = KeychainAccountStore()) {
        self.store = store
        let lockEnabled = UserDefaults.standard.bool(forKey: Self.lockEnabledDefaultsKey)
        self.isLockEnabled = lockEnabled
        self.isLocked = lockEnabled
        loadAccounts()
    }

    deinit {
        toastDismissTask?.cancel()
        clipboardClearTask?.cancel()
    }

    var filteredAccounts: [OTPAccount] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return accounts }
        let lowered = query.lowercased()
        return accounts.filter { account in
            account.issuer.lowercased().contains(lowered)
                || account.label.lowercased().contains(lowered)
        }
    }

    func loadAccounts() {
        do {
            accounts = try store.loadAccounts()
        } catch {
            errorMessage = "Failed to load accounts from Keychain: \(error.localizedDescription)"
        }
    }

    @discardableResult
    private func saveAccounts() -> Bool {
        do {
            try store.saveAccounts(accounts)
            return true
        } catch {
            errorMessage = "Failed to save accounts to Keychain: \(error.localizedDescription)"
            return false
        }
    }

    func showAddSheet(tab: AddAccountTab) {
        addSheetInitialTab = tab
        isShowingAddSheet = true
    }

    func duplicateAccount(matching account: OTPAccount) -> OTPAccount? {
        accounts.first { $0.matchesDuplicate(account) }
    }

    @discardableResult
    func addAccount(_ account: OTPAccount) -> Bool {
        if let existing = duplicateAccount(matching: account) {
            errorMessage = "This account already exists (\(displayName(for: existing))). Duplicate secret keys are not allowed."
            return false
        }

        let previous = accounts
        accounts.append(account)
        if saveAccounts() {
            showToast("Added \(displayName(for: account))")
            return true
        } else {
            accounts = previous
            return false
        }
    }

    func requestDelete(_ account: OTPAccount) {
        accountPendingDeletion = account
        isShowingDeleteConfirmation = true
    }

    func confirmDelete() {
        guard let target = accountPendingDeletion else { return }
        let previous = accounts
        accounts.removeAll { $0.id == target.id }
        accountPendingDeletion = nil
        isShowingDeleteConfirmation = false

        if saveAccounts() {
            showToast("Deleted \(displayName(for: target))")
        } else {
            accounts = previous
        }
    }

    func cancelDelete() {
        accountPendingDeletion = nil
        isShowingDeleteConfirmation = false
    }

    func copyCode(for account: OTPAccount, date: Date = Date()) {
        guard let rawCode = TOTPService.generateCode(for: account, date: date) else {
            errorMessage = "Unable to generate code for \(displayName(for: account)). Please verify the secret key."
            return
        }

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(rawCode, forType: .string)
        let expectedChangeCount = pasteboard.changeCount

        scheduleClipboardClear(expectedChangeCount: expectedChangeCount)

        let formatted = TOTPService.formattedCode(rawCode)
        showToast("Copied \(formatted) (auto-clears in 30s)")
    }

    func copyText(_ text: String, toast: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        showToast(toast)
    }

    private func scheduleClipboardClear(expectedChangeCount: Int) {
        clipboardClearTask?.cancel()
        clipboardClearTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.clipboardClearDelaySeconds))
            guard !Task.isCancelled else { return }
            let pasteboard = NSPasteboard.general
            if pasteboard.changeCount == expectedChangeCount {
                pasteboard.clearContents()
            }
        }
    }

    func lockNow() {
        unlockErrorMessage = nil
        isLocked = true
    }

    func unlock() {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        unlockErrorMessage = nil

        let context = LAContext()
        var policyError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &policyError) else {
            isAuthenticating = false
            unlockErrorMessage = policyError?.localizedDescription ?? "Authentication is unavailable on this Mac."
            return
        }

        context.evaluatePolicy(
            .deviceOwnerAuthentication,
            localizedReason: "Unlock Authenticator to view your 2FA codes."
        ) { [weak self] success, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isAuthenticating = false
                if success {
                    self.isLocked = false
                    self.unlockErrorMessage = nil
                } else if let error = error as? LAError, error.code == .userCancel || error.code == .appCancel {
                    self.unlockErrorMessage = nil
                } else if let error {
                    self.unlockErrorMessage = error.localizedDescription
                }
            }
        }
    }

    func beginExportBackup() {
        backupSheetMode = .export
    }

    func beginImportBackup() {
        let panel = NSOpenPanel()
        panel.title = "Import Encrypted Backup"
        panel.message = "Select a .macauthbackup file to restore."
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        var allowed: [UTType] = [.json, .data]
        if let custom = UTType(filenameExtension: "macauthbackup") {
            allowed.insert(custom, at: 0)
        }
        panel.allowedContentTypes = allowed

        if panel.runModal() == .OK, let url = panel.url {
            backupSheetMode = .import(url: url)
        }
    }

    func exportBackup(password: String) -> String? {
        let data: Data
        do {
            data = try BackupCryptoService.encrypt(accounts: accounts, password: password)
        } catch {
            return error.localizedDescription
        }

        let panel = NSSavePanel()
        panel.title = "Save Encrypted Backup"
        panel.nameFieldStringValue = "authenticator-backup.macauthbackup"
        if let custom = UTType(filenameExtension: "macauthbackup") {
            panel.allowedContentTypes = [custom]
        }

        guard panel.runModal() == .OK, let url = panel.url else {
            return nil
        }

        do {
            try data.write(to: url, options: .atomic)
            showToast("Exported \(accounts.count) \(accounts.count == 1 ? "account" : "accounts")")
            return nil
        } catch {
            return "Failed to save backup file: \(error.localizedDescription)"
        }
    }

    func importBackup(from url: URL, password: String) -> String? {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }

        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            return "Could not read backup file: \(error.localizedDescription)"
        }

        let importedAccounts: [OTPAccount]
        do {
            importedAccounts = try BackupCryptoService.decrypt(data: data, password: password)
        } catch {
            return error.localizedDescription
        }

        let previous = accounts
        var addedCount = 0
        var skippedCount = 0

        for candidate in importedAccounts {
            if accounts.contains(where: { $0.matchesDuplicate(candidate) }) {
                skippedCount += 1
            } else {
                accounts.append(candidate)
                addedCount += 1
            }
        }

        if addedCount > 0 && !saveAccounts() {
            accounts = previous
            return errorMessage ?? "Failed to save imported accounts."
        }

        if addedCount == 0 && skippedCount > 0 {
            showToast("No new accounts (\(skippedCount) duplicate\(skippedCount == 1 ? "" : "s") skipped)")
        } else if skippedCount > 0 {
            showToast("Imported \(addedCount) (\(skippedCount) duplicate\(skippedCount == 1 ? "" : "s") skipped)")
        } else {
            showToast("Imported \(addedCount) \(addedCount == 1 ? "account" : "accounts")")
        }
        return nil
    }

    func importQR(from url: URL) -> Result<OTPAccount, Error> {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let account = try QRScannerService.scanAndParse(url: url)
            return .success(account)
        } catch {
            return .failure(error)
        }
    }

    func importQR(from data: Data) -> Result<OTPAccount, Error> {
        do {
            let account = try QRScannerService.scanAndParse(data: data)
            return .success(account)
        } catch {
            return .failure(error)
        }
    }

    func importFromPasteboard() -> Result<OTPAccount, Error> {
        do {
            let account = try QRScannerService.scanAndParsePasteboard()
            return .success(account)
        } catch let scanError {
            if let text = NSPasteboard.general.string(forType: .string)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               text.lowercased().hasPrefix("otpauth://")
            {
                return importFromURI(text)
            }
            return .failure(scanError)
        }
    }

    func importFromURI(_ raw: String) -> Result<OTPAccount, Error> {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let account = try OTPAuthParser.parse(uri: trimmed)
            return .success(account)
        } catch {
            return .failure(error)
        }
    }

    func handleWindowDrop(urls: [URL]) {
        guard let url = urls.first else { return }
        switch importQR(from: url) {
        case .success(let account):
            addAccount(account)
        case .failure(let error):
            errorMessage = "Could not import QR image: \(error.localizedDescription)"
        }
    }

    func handleWindowDrop(imageData: Data) {
        switch importQR(from: imageData) {
        case .success(let account):
            addAccount(account)
        case .failure(let error):
            errorMessage = "Could not import QR image: \(error.localizedDescription)"
        }
    }

    func clearError() {
        errorMessage = nil
    }

    func showToast(_ message: String) {
        toastDismissTask?.cancel()
        toastMessage = message

        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }

    func displayName(for account: OTPAccount) -> String {
        let trimmedIssuer = account.issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedIssuer.isEmpty {
            return trimmedIssuer
        }
        let trimmedLabel = account.label.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedLabel.isEmpty {
            return trimmedLabel
        }
        return "Account"
    }

    static let supportedImageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "webp", "tiff", "tif", "gif"
    ]

    static func isSupportedImageURL(_ url: URL) -> Bool {
        supportedImageExtensions.contains(url.pathExtension.lowercased())
    }
}
