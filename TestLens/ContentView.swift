import AppKit
import SwiftUI
import TestLensCore

struct ContentView: View {
    @ObservedObject var model: AppViewModel

    var body: some View {
        Group {
            if model.run == nil {
                ImportView(model: model)
            } else {
                ResultsWorkspaceView(model: model)
            }
        }
        .frame(minWidth: 900, minHeight: 620)
        .overlay {
            if model.isWorking {
                WorkingOverlay(message: model.workingMessage)
            }
        }
        .alert(
            "TestLens couldn’t continue",
            isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.dismissError() } }
            )
        ) {
            Button("OK") { model.dismissError() }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

private struct ResultsWorkspaceView: View {
    @ObservedObject var model: AppViewModel

    var body: some View {
        NavigationSplitView {
            TestSidebar(model: model)
                .navigationSplitViewColumnWidth(min: 250, ideal: 290, max: 360)
        } detail: {
            if let selectedTest = model.selectedTest {
                TestDetailView(test: selectedTest)
            } else if let run = model.run {
                RunSummaryView(run: run) { test in
                    model.selectedTestID = test.id
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    chooseResult()
                } label: {
                    Label("Open Result Bundle", systemImage: "folder")
                }
                .help("Open another .xcresult bundle")
                .accessibilityIdentifier("openResultButton")

                Button {
                    model.clearRun()
                } label: {
                    Label("Close Result", systemImage: "xmark.circle")
                }
                .help("Close this result and return to the import screen")
                .accessibilityIdentifier("closeResultButton")

                Button {
                    chooseExportFolder()
                } label: {
                    Label("Export Website", systemImage: "square.and.arrow.up")
                }
                .disabled(model.run == nil || model.isWorking)
                .help("Export a website report")
                .accessibilityIdentifier("exportReportButton")
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let exportedURL = model.lastExportURL {
                ExportSuccessBar(url: exportedURL) {
                    NSWorkspace.shared.open(
                        exportedURL.appendingPathComponent("index.html")
                    )
                } dismiss: {
                    model.dismissExportConfirmation()
                }
            }
        }
    }

    private func chooseResult() {
        guard let url = FilePanels.chooseXCResult() else { return }
        model.importResult(at: url)
    }

    private func chooseExportFolder() {
        guard let url = FilePanels.chooseExportDirectory() else { return }
        model.exportReport(to: url)
    }
}

private struct WorkingOverlay: View {
    let message: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.18)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.large)
                Text(message)
                    .font(.headline)
            }
            .padding(.horizontal, 34)
            .padding(.vertical, 26)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
            .shadow(color: .black.opacity(0.16), radius: 24, y: 10)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(message)
        }
    }
}

private struct ExportSuccessBar: View {
    let url: URL
    let open: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            VStack(alignment: .leading, spacing: 2) {
                Text("Website report exported")
                    .font(.subheadline.weight(.semibold))
                Text(url.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Button("Open Report", action: open)
                .buttonStyle(.borderedProminent)
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.plain)
            .help("Dismiss")
        }
        .padding(12)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}
