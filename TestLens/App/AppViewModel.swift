import Combine
import Foundation
import TestLensCore

@MainActor
final class AppViewModel: ObservableObject {
    enum StatusFilter: String, CaseIterable, Identifiable {
        case all
        case failed
        case passed
        case skipped
        case expectedFailure
        case unknown

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: "All statuses"
            case .failed: "Failed"
            case .passed: "Passed"
            case .skipped: "Skipped"
            case .expectedFailure: "Expected failure"
            case .unknown: "Unknown"
            }
        }

        func includes(_ status: TestStatus) -> Bool {
            self == .all || rawValue == status.rawValue
        }
    }

    @Published private(set) var run: TestRun?
    @Published var selectedTestID: String?
    @Published var searchText = ""
    @Published var statusFilter: StatusFilter = .all
    @Published private(set) var isWorking = false
    @Published private(set) var workingMessage = ""
    @Published private(set) var errorMessage: String?
    @Published private(set) var lastExportURL: URL?

    private let loader: XCResultLoader
    private let reportGenerator: any ReportGenerating
    private let reportWriter: any ReportWriting
    private var importTask: Task<Void, Never>?
    private var exportTask: Task<Void, Never>?

    init(
        loader: XCResultLoader = XCResultLoader(),
        reportGenerator: any ReportGenerating = HTMLReportGenerator(),
        reportWriter: any ReportWriting = LocalReportWriter()
    ) {
        self.loader = loader
        self.reportGenerator = reportGenerator
        self.reportWriter = reportWriter
    }

    var filteredTests: [TestCase] {
        guard let run else { return [] }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return run.allTests.filter { test in
            statusFilter.includes(test.status)
                && (query.isEmpty || test.matches(query))
        }
    }

    var selectedTest: TestCase? {
        guard let selectedTestID else { return nil }
        return run?.allTests.first { $0.id == selectedTestID }
    }

    func importResult(at url: URL) {
        importTask?.cancel()
        exportTask?.cancel()
        lastExportURL = nil
        selectedTestID = nil
        errorMessage = nil
        isWorking = true
        workingMessage = "Reading \(url.lastPathComponent)…"

        importTask = Task { [weak self] in
            guard let self else { return }
            let hasSecurityScope = url.startAccessingSecurityScopedResource()
            defer {
                if hasSecurityScope {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            do {
                let parsedRun = try await loader.load(at: url)
                guard !Task.isCancelled else { return }
                removeExtractedAttachments(for: run)
                run = parsedRun
                searchText = ""
                statusFilter = .all
            } catch is CancellationError {
                return
            } catch {
                errorMessage = error.localizedDescription
            }
            isWorking = false
        }
    }

    func showSampleReport() {
        importTask?.cancel()
        exportTask?.cancel()
        removeExtractedAttachments(for: run)
        run = SampleTestRun.make()
        selectedTestID = nil
        searchText = ""
        statusFilter = .all
        errorMessage = nil
        lastExportURL = nil
        isWorking = false
    }

    func exportReport(to parentDirectory: URL) {
        guard let run else { return }
        exportTask?.cancel()
        lastExportURL = nil
        errorMessage = nil
        isWorking = true
        workingMessage = "Building the website report…"
        let generator = reportGenerator
        let writer = reportWriter

        exportTask = Task { [weak self] in
            guard let self else { return }
            let hasSecurityScope = parentDirectory.startAccessingSecurityScopedResource()
            defer {
                if hasSecurityScope {
                    parentDirectory.stopAccessingSecurityScopedResource()
                }
            }

            do {
                let report = await Task.detached(priority: .userInitiated) {
                    generator.generate(for: run)
                }.value
                try Task.checkCancellation()
                let destination = try await writer.write(
                    report,
                    to: parentDirectory,
                    suggestedName: "\(run.name) TestLens Report"
                )
                guard !Task.isCancelled else { return }
                lastExportURL = destination
            } catch is CancellationError {
                return
            } catch {
                errorMessage = error.localizedDescription
            }
            isWorking = false
        }
    }

    func showRunSummary() {
        selectedTestID = nil
    }

    func clearRun() {
        importTask?.cancel()
        exportTask?.cancel()
        removeExtractedAttachments(for: run)
        run = nil
        selectedTestID = nil
        searchText = ""
        statusFilter = .all
        errorMessage = nil
        lastExportURL = nil
        isWorking = false
    }

    func dismissError() {
        errorMessage = nil
    }

    func dismissExportConfirmation() {
        lastExportURL = nil
    }

    private func removeExtractedAttachments(for run: TestRun?) {
        guard let directory = run?.extractedAttachmentsDirectory else {
            return
        }
        let temporaryRoot = FileManager.default.temporaryDirectory
            .resolvingSymlinksInPath()
            .standardizedFileURL
        let resolvedDirectory = directory
            .resolvingSymlinksInPath()
            .standardizedFileURL
        let parent = resolvedDirectory.deletingLastPathComponent()
        guard parent == temporaryRoot,
              resolvedDirectory.lastPathComponent.hasPrefix("TestLens-Attachments-") else {
            return
        }
        try? FileManager.default.removeItem(at: resolvedDirectory)
    }
}

private extension TestCase {
    func matches(_ query: String) -> Bool {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        if name.range(of: query, options: options) != nil {
            return true
        }
        if failure?.message.range(of: query, options: options) != nil {
            return true
        }
        return tags.contains { $0.range(of: query, options: options) != nil }
    }
}
