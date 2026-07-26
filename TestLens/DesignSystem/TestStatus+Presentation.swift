import SwiftUI
import TestLensCore

extension TestStatus {
    var color: Color {
        switch self {
        case .passed: .green
        case .failed: .red
        case .skipped: .orange
        case .expectedFailure: .yellow
        case .unknown: .secondary
        }
    }

    var systemImage: String {
        switch self {
        case .passed: "checkmark.circle.fill"
        case .failed: "xmark.circle.fill"
        case .skipped: "forward.circle.fill"
        case .expectedFailure: "exclamationmark.circle.fill"
        case .unknown: "questionmark.circle.fill"
        }
    }
}

struct StatusBadge: View {
    let status: TestStatus

    var body: some View {
        Label(status.displayName, systemImage: status.systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(status.color)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(status.color.opacity(0.11), in: Capsule())
            .accessibilityLabel("Status: \(status.displayName)")
    }
}

enum TestLensFormatters {
    static func duration(_ duration: TimeInterval) -> String {
        guard duration.isFinite, duration >= 0 else { return "—" }
        if duration < 1 {
            return String(format: "%.0f ms", duration * 1_000)
        }
        if duration < 60 {
            return String(format: duration < 10 ? "%.2f s" : "%.1f s", duration)
        }
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return "\(minutes)m \(seconds)s"
    }

    static func percentage(_ value: Double) -> String {
        String(format: "%.1f%%", value * 100)
    }

    static let runDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}

struct TestLensPanel<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(20)
            .background(.background, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(.quaternary, lineWidth: 1)
            }
    }
}
