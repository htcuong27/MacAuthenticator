import MacAuthenticatorCore
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var viewModel: AuthenticatorViewModel
    @State private var isWindowDropTargeted = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            ZStack {
                mainContent(date: context.date)
                    .blur(radius: viewModel.isLocked ? 12 : 0)
                    .allowsHitTesting(!viewModel.isLocked)

                if viewModel.isLocked {
                    LockedOverlayView(
                        onUnlock: {
                            viewModel.unlock()
                        },
                        errorMessage: viewModel.unlockErrorMessage
                    )
                    .transition(.opacity)
                }

                if isWindowDropTargeted && !viewModel.isLocked {
                    dropOverlay
                        .transition(.opacity)
                }

                if let toastMessage = viewModel.toastMessage, !viewModel.isLocked {
                    toastOverlay(message: toastMessage)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.18), value: isWindowDropTargeted)
            .animation(.easeInOut(duration: 0.2), value: viewModel.isLocked)
            .animation(.spring(response: 0.28, dampingFraction: 0.85), value: viewModel.toastMessage)
        }
        .frame(minWidth: 440, minHeight: 560)
        .searchable(
            text: $viewModel.searchText,
            placement: .toolbar,
            prompt: "Search accounts"
        )
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    viewModel.showAddSheet(tab: .qr)
                } label: {
                    Label("Scan QR", systemImage: "qrcode.viewfinder")
                }
                .disabled(viewModel.isLocked)
                .help("Import a QR code image or paste from clipboard")

                Button {
                    viewModel.showAddSheet(tab: .manual)
                } label: {
                    Label("Add Account", systemImage: "plus")
                }
                .disabled(viewModel.isLocked)
                .help("Add an account manually")

                if viewModel.isLockEnabled && !viewModel.isLocked {
                    Button {
                        viewModel.lockNow()
                    } label: {
                        Label("Lock", systemImage: "lock")
                    }
                    .help("Lock Authenticator now")
                }

                Menu {
                    Toggle("Require Touch ID / Password", isOn: $viewModel.isLockEnabled)

                    if viewModel.isLockEnabled && !viewModel.isLocked {
                        Button {
                            viewModel.lockNow()
                        } label: {
                            Label("Lock Now", systemImage: "lock.fill")
                        }
                    }

                    Divider()

                    Button {
                        viewModel.beginExportBackup()
                    } label: {
                        Label("Export Encrypted Backup…", systemImage: "square.and.arrow.up")
                    }
                    .disabled(viewModel.isLocked || viewModel.accounts.isEmpty)

                    Button {
                        viewModel.beginImportBackup()
                    } label: {
                        Label("Import Encrypted Backup…", systemImage: "square.and.arrow.down")
                    }
                    .disabled(viewModel.isLocked)
                } label: {
                    Label("More Options", systemImage: "ellipsis.circle")
                }
                .help("Security and backup options")
            }
        }
        .onDrop(of: [.fileURL, .image], isTargeted: $isWindowDropTargeted) { providers in
            guard !viewModel.isLocked else { return false }
            return handleWindowDrop(providers: providers)
        }
        .sheet(isPresented: $viewModel.isShowingAddSheet) {
            AddAccountSheet(
                viewModel: viewModel,
                initialTab: viewModel.addSheetInitialTab
            )
        }
        .sheet(item: $viewModel.backupSheetMode) { mode in
            BackupPasswordSheet(mode: mode) { password in
                switch mode {
                case .export:
                    return viewModel.exportBackup(password: password)
                case .import(let url):
                    return viewModel.importBackup(from: url, password: password)
                }
            }
        }
        .confirmationDialog(
            deleteDialogTitle,
            isPresented: $viewModel.isShowingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                viewModel.confirmDelete()
            }
            Button("Cancel", role: .cancel) {
                viewModel.cancelDelete()
            }
        } message: {
            Text("This will permanently remove the account and its secret key from your Mac Keychain.")
        }
    }

    private var deleteDialogTitle: String {
        guard let account = viewModel.accountPendingDeletion else {
            return "Delete account?"
        }
        return "Delete “\(viewModel.displayName(for: account))”?"
    }

    @ViewBuilder
    private func mainContent(date: Date) -> some View {
        VStack(spacing: 0) {
            if let errorMessage = viewModel.errorMessage {
                errorBanner(message: errorMessage)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            if viewModel.accounts.isEmpty {
                emptyStateView
            } else if viewModel.filteredAccounts.isEmpty {
                ContentUnavailableView.search(text: viewModel.searchText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(viewModel.filteredAccounts) { account in
                            AccountRowView(
                                account: account,
                                date: date,
                                onCopy: {
                                    viewModel.copyCode(for: account, date: date)
                                },
                                onCopyIdentifier: {
                                    let text = [account.issuer, account.label]
                                        .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                                        .joined(separator: " - ")
                                    viewModel.copyText(text, toast: "Copied account info")
                                },
                                onDelete: {
                                    viewModel.requestDelete(account)
                                }
                            )
                        }
                    }
                    .padding(16)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var emptyStateView: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.12))
                    .frame(width: 84, height: 84)
                Image(systemName: "lock.shield")
                    .font(.system(size: 38, weight: .medium))
                    .foregroundStyle(Color.accentColor)
            }

            VStack(spacing: 6) {
                Text("No 2FA Accounts Yet")
                    .font(.title2.weight(.semibold))

                Text("Import a QR code image, drag and drop a screenshot anywhere in this window, or add a secret key manually.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }

            HStack(spacing: 12) {
                Button {
                    viewModel.showAddSheet(tab: .qr)
                } label: {
                    Label("Import QR Image", systemImage: "qrcode.viewfinder")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button {
                    viewModel.showAddSheet(tab: .manual)
                } label: {
                    Label("Add Manually", systemImage: "keyboard")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
            .padding(.top, 4)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorBanner(message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .padding(.top, 1)

            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            Button {
                viewModel.clearError()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Dismiss")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.red.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.red.opacity(0.28), lineWidth: 1)
        )
    }

    private var dropOverlay: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)

            VStack(spacing: 12) {
                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 52, weight: .light))
                    .foregroundStyle(Color.accentColor)
                Text("Drop QR Image to Add Account")
                    .font(.title3.weight(.semibold))
                Text("PNG, JPG, JPEG, WebP, TIFF, or GIF")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(28)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        Color.accentColor,
                        style: StrokeStyle(lineWidth: 2.5, dash: [8, 6])
                    )
            )
            .padding(20)
        }
        .allowsHitTesting(false)
    }

    private func toastOverlay(message: String) -> some View {
        VStack {
            Spacer()

            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text(message)
                    .font(.callout.weight(.medium))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(.regularMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
            )
            .shadow(color: .black.opacity(0.16), radius: 10, x: 0, y: 4)
            .padding(.bottom, 18)
        }
        .allowsHitTesting(false)
    }

    private func handleWindowDrop(providers: [NSItemProvider]) -> Bool {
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
                        viewModel.errorMessage = "Could not load dropped file: \(error.localizedDescription)"
                    } else if let url = resolvedURL {
                        guard AuthenticatorViewModel.isSupportedImageURL(url) else {
                            viewModel.errorMessage = "Unsupported image format. Drop a PNG, JPG, JPEG, WebP, TIFF, or GIF file."
                            return
                        }
                        viewModel.handleWindowDrop(urls: [url])
                    } else {
                        viewModel.errorMessage = "Could not read the dropped file."
                    }
                }
            }
            return true
        }

        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                Task { @MainActor in
                    if let error {
                        viewModel.errorMessage = "Could not load dropped image: \(error.localizedDescription)"
                    } else if let data {
                        viewModel.handleWindowDrop(imageData: data)
                    } else {
                        viewModel.errorMessage = "Could not read the dropped image."
                    }
                }
            }
            return true
        }

        return false
    }
}
