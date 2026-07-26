import Testing
import TestLensCore
@testable import TestLens

@MainActor
struct TestLensTests {
    @Test
    func sampleReportSupportsFailureFiltering() {
        let model = AppViewModel()

        model.showSampleReport()
        model.statusFilter = .failed

        #expect(model.run?.allTests.count == 7)
        #expect(model.filteredTests.count == 1)
        #expect(model.filteredTests.first?.name == "testGuestCheckoutWithApplePay()")
    }

    @Test
    func selectionCanReturnToRunSummary() {
        let model = AppViewModel()
        model.showSampleReport()
        model.selectedTestID = model.run?.allTests.first?.id

        #expect(model.selectedTest != nil)

        model.showRunSummary()

        #expect(model.selectedTest == nil)
    }

    @Test
    func clearingRunReturnsToImportState() {
        let model = AppViewModel()
        model.showSampleReport()

        model.clearRun()

        #expect(model.run == nil)
        #expect(model.selectedTest == nil)
        #expect(model.searchText.isEmpty)
    }

    @Test
    func keyboardRowNavigationMovesAndClampsWithinVisibleRows() {
        let rows = [
            "suite:0",
            "suite:0.0",
            "test:0.0.0"
        ]

        #expect(
            KeyboardRowNavigator.destination(
                in: rows,
                from: "suite:0",
                offset: 1
            ) == "suite:0.0"
        )
        #expect(
            KeyboardRowNavigator.destination(
                in: rows,
                from: "test:0.0.0",
                offset: 1
            ) == "test:0.0.0"
        )
        #expect(
            KeyboardRowNavigator.destination(
                in: rows,
                from: "missing",
                offset: 1
            ) == "suite:0"
        )
    }

    @Test
    func reportAttachmentDeepLinkResolvesOnlyGeneratedReportAssets() throws {
        let fileManager = FileManager.default
        let reportDirectory = fileManager.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let assetsDirectory = reportDirectory
            .appendingPathComponent("assets", isDirectory: true)
        try fileManager.createDirectory(
            at: assetsDirectory,
            withIntermediateDirectories: true
        )
        defer { try? fileManager.removeItem(at: reportDirectory) }

        try Data("report".utf8).write(
            to: reportDirectory.appendingPathComponent("index.html")
        )
        try Data("script".utf8).write(
            to: reportDirectory.appendingPathComponent("report.js")
        )
        let attachmentURL = assetsDirectory.appendingPathComponent("failure.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: attachmentURL)

        let validDeepLink = try #require(deepLink(for: attachmentURL))
        #expect(
            ReportAttachmentDeepLink.attachmentURL(from: validDeepLink)
                == attachmentURL.standardizedFileURL
        )

        let outsideURL = reportDirectory.appendingPathComponent("outside.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: outsideURL)
        let invalidDeepLink = try #require(deepLink(for: outsideURL))
        #expect(
            ReportAttachmentDeepLink.attachmentURL(from: invalidDeepLink) == nil
        )
    }

    private func deepLink(for attachmentURL: URL) -> URL? {
        var components = URLComponents()
        components.scheme = "testlens"
        components.host = "reveal"
        components.queryItems = [
            URLQueryItem(name: "url", value: attachmentURL.absoluteString)
        ]
        return components.url
    }
}
