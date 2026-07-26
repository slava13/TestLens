import SwiftUI
import TestLensCore

struct ImportView: View {
    @ObservedObject var model: AppViewModel
    @State private var isDropTarget = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.08, blue: 0.18),
                    Color(red: 0.15, green: 0.17, blue: 0.42),
                    Color(red: 0.06, green: 0.30, blue: 0.38)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            Circle()
                .fill(.cyan.opacity(0.12))
                .frame(width: 460, height: 460)
                .blur(radius: 2)
                .offset(x: 420, y: -250)

            VStack(spacing: 32) {
                brand
                importCard
                privacyNote
            }
            .padding(40)
            .frame(maxWidth: 760)
        }
    }

    private var brand: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 20)
                    .fill(.white.opacity(0.12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(.white.opacity(0.25))
                    }
                Image(systemName: "scope")
                    .font(.system(size: 36, weight: .medium))
                    .foregroundStyle(.white)
            }
            .frame(width: 72, height: 72)

            Text("TestLens")
                .font(.system(size: 42, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("Turn Xcode test results into reports your whole team can read.")
                .font(.title3)
                .foregroundStyle(.white.opacity(0.74))
                .multilineTextAlignment(.center)
        }
    }

    private var importCard: some View {
        VStack(spacing: 20) {
            ZStack {
                RoundedRectangle(cornerRadius: 18)
                    .stroke(
                        isDropTarget ? Color.accentColor : .white.opacity(0.24),
                        style: StrokeStyle(lineWidth: 2, dash: [7, 6])
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 18)
                            .fill(isDropTarget ? Color.accentColor.opacity(0.11) : .white.opacity(0.06))
                    )

                VStack(spacing: 12) {
                    Image(systemName: isDropTarget ? "arrow.down.doc.fill" : "shippingbox")
                        .font(.system(size: 32, weight: .medium))
                        .foregroundStyle(isDropTarget ? Color.accentColor : .white.opacity(0.92))
                    Text(isDropTarget ? "Drop to inspect" : "Drop an .xcresult bundle here")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("TestLens reads the bundle locally and never uploads test data.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.62))
                        .multilineTextAlignment(.center)
                }
                .padding(32)
            }
            .frame(height: 180)
            .dropDestination(for: URL.self) { urls, _ in
                guard let result = urls.first else { return false }
                model.importResult(at: result)
                return true
            } isTargeted: { isTargeted in
                withAnimation(.easeOut(duration: 0.15)) {
                    isDropTarget = isTargeted
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Drop an Xcode result bundle here")

            HStack(spacing: 12) {
                Button {
                    guard let url = FilePanels.chooseXCResult() else { return }
                    model.importResult(at: url)
                } label: {
                    Label("Choose .xcresult", systemImage: "folder")
                        .frame(minWidth: 140)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("chooseResultButton")

                Button {
                    model.showSampleReport()
                } label: {
                    Text("Explore Sample")
                        .frame(minWidth: 120)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .tint(.white)
                .accessibilityIdentifier("sampleReportButton")
            }
        }
        .padding(22)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24)
                .stroke(.white.opacity(0.16))
        }
        .shadow(color: .black.opacity(0.22), radius: 36, y: 18)
    }

    private var privacyNote: some View {
        Label(
            "Local-first · schema-versioned xcresulttool · safe HTML output",
            systemImage: "lock.shield"
        )
        .font(.caption)
        .foregroundStyle(.white.opacity(0.55))
    }
}
