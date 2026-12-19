import MacAuthenticatorCore
import SwiftUI

struct AccountRowView: View {
    let account: OTPAccount
    let date: Date
    let onCopy: () -> Void
    let onCopyIdentifier: () -> Void
    let onDelete: () -> Void

    @State private var isHovering = false

    private var remaining: Int {
        TOTPService.remainingSeconds(period: account.period, date: date)
    }

    private var formattedCode: String {
        guard let code = TOTPService.generateCode(for: account, date: date) else {
            return String(repeating: "•", count: max(account.digits, 6))
        }
        return TOTPService.formattedCode(code)
    }

    private var displayIssuer: String {
        let issuer = account.issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        return issuer.isEmpty ? "Account" : issuer
    }

    private var displayLabel: String {
        account.label.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var badgeLetter: String {
        let source = !displayIssuer.isEmpty ? displayIssuer : displayLabel
        return source.first.map { String($0).uppercased() } ?? "?"
    }

    private var badgeColor: Color {
        let palette: [Color] = [.blue, .indigo, .purple, .teal, .mint, .cyan, .orange]
        let hash = abs(displayIssuer.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) })
        return palette[hash % palette.count]
    }

    private var codeColor: Color {
        if remaining <= 3 {
            return .red
        } else if remaining <= 5 {
            return .orange
        } else {
            return .primary
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(badgeColor.gradient.opacity(0.2))
                Text(badgeLetter)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(badgeColor)
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 2) {
                Text(displayIssuer)
                    .font(.headline)
                    .lineLimit(1)

                if !displayLabel.isEmpty {
                    Text(displayLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            Button(action: onCopy) {
                HStack(spacing: 10) {
                    Text(formattedCode)
                        .font(.system(size: 24, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(codeColor)
                        .contentTransition(.numericText())

                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 13))
                        .foregroundStyle(isHovering ? .secondary : .tertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isHovering ? Color.accentColor.opacity(0.08) : Color.clear)
                )
            }
            .buttonStyle(.plain)
            .help("Click to copy code")
            .accessibilityLabel("Copy code \(formattedCode) for \(displayIssuer)")

            CountdownRingView(period: account.period, date: date, size: 28, lineWidth: 2.75)

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .opacity(isHovering ? 1 : 0)
            .allowsHitTesting(isHovering)
            .help("Delete account")
            .accessibilityLabel("Delete \(displayIssuer)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    isHovering ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.08),
                    lineWidth: 1
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.14)) {
                isHovering = hovering
            }
        }
        .onTapGesture {
            onCopy()
        }
        .contextMenu {
            Button {
                onCopy()
            } label: {
                Label("Copy Code", systemImage: "doc.on.doc")
            }

            Button {
                onCopyIdentifier()
            } label: {
                Label("Copy Issuer & Account", systemImage: "person.text.rectangle")
            }

            Divider()

            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("Delete Account…", systemImage: "trash")
            }
        }
    }
}
