import AppKit
import MacAuthenticatorCore
import SwiftUI

@main
struct MacAuthenticatorApp: App {
    @StateObject private var viewModel = AuthenticatorViewModel()

    var body: some Scene {
        WindowGroup("Authenticator", id: "main") {
            ContentView(viewModel: viewModel)
        }
        .defaultSize(width: 500, height: 640)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add / Scan Account…") {
                    viewModel.showAddSheet(tab: .qr)
                }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(viewModel.isLocked)

                Button("Add Account Manually…") {
                    viewModel.showAddSheet(tab: .manual)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(viewModel.isLocked)

                if viewModel.isLockEnabled {
                    Divider()
                    Button("Lock Authenticator") {
                        viewModel.lockNow()
                    }
                    .keyboardShortcut("l", modifiers: .command)
                    .disabled(viewModel.isLocked)
                }
            }
        }

        MenuBarExtra("Authenticator", systemImage: "key.fill") {
            MenuBarContentView(viewModel: viewModel)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarContentView: View {
    @ObservedObject var viewModel: AuthenticatorViewModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Label("Authenticator", systemImage: "key.fill")
                        .font(.headline)
                    Spacer()
                    if let toast = viewModel.toastMessage, !viewModel.isLocked {
                        Text(toast)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.green)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Divider()

                if viewModel.isLocked {
                    VStack(spacing: 10) {
                        Image(systemName: "lock.fill")
                            .font(.title2)
                            .foregroundStyle(Color.accentColor)
                        Text("Authenticator is Locked")
                            .font(.callout.weight(.medium))
                        Button {
                            NSApp.activate(ignoringOtherApps: true)
                            viewModel.unlock()
                        } label: {
                            Label("Unlock", systemImage: "touchid")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
                } else if viewModel.accounts.isEmpty {
                    VStack(spacing: 8) {
                        Text("No 2FA accounts")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Button("Add Account…") {
                            NSApp.activate(ignoringOtherApps: true)
                            viewModel.showAddSheet(tab: .qr)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
                } else {
                    ScrollView {
                        VStack(spacing: 4) {
                            ForEach(viewModel.accounts) { account in
                                menuRow(for: account, date: context.date)
                            }
                        }
                        .padding(8)
                    }
                    .frame(maxHeight: 320)
                }

                Divider()

                HStack {
                    Button("Open Window") {
                        openWindow(id: "main")
                        NSApp.activate(ignoringOtherApps: true)
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)

                    Spacer()

                    if viewModel.isLockEnabled && !viewModel.isLocked {
                        Button("Lock") {
                            viewModel.lockNow()
                        }
                        .buttonStyle(.borderless)
                        .font(.caption)
                    }

                    Button("Quit") {
                        NSApp.terminate(nil)
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            .frame(width: 300)
        }
    }

    private func menuRow(for account: OTPAccount, date: Date) -> some View {
        let code = TOTPService.generateCode(for: account, date: date)
            .map { TOTPService.formattedCode($0) } ?? "••••••"
        let remaining = TOTPService.remainingSeconds(period: account.period, date: date)

        return Button {
            viewModel.copyCode(for: account, date: date)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(viewModel.displayName(for: account))
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    if !account.label.isEmpty {
                        Text(account.label)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                Text(code)
                    .font(.system(.callout, design: .monospaced).weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(remaining <= 3 ? .red : (remaining <= 5 ? .orange : .primary))

                CountdownRingView(period: account.period, date: date, size: 20, lineWidth: 2)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.03))
        )
    }
}
