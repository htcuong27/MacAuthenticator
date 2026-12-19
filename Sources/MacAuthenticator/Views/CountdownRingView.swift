import MacAuthenticatorCore
import SwiftUI

struct CountdownRingView: View {
    let period: Int
    let date: Date
    var size: CGFloat = 26
    var lineWidth: CGFloat = 2.75

    private var remaining: Int {
        TOTPService.remainingSeconds(period: period, date: date)
    }

    private var progress: Double {
        TOTPService.progress(period: period, date: date)
    }

    private var ringColor: Color {
        if remaining <= 3 {
            return .red
        } else if remaining <= 5 {
            return .orange
        } else {
            return .accentColor
        }
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(ringColor.opacity(0.18), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(
                    ringColor,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.9), value: progress)

            Text("\(remaining)")
                .font(.system(size: max(size * 0.38, 9), weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(remaining <= 5 ? ringColor : .secondary)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("\(remaining) seconds remaining")
    }
}
