import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import TestLensCore

struct TestLensCoreTests {
    @Test
    func calculatesCountsAndPassRateFromCases() {
        let run = TestRun(
            id: "run",
            name: "CI",
            sourceName: "CI.xcresult",
            status: .failed,
            suites: [
                TestSuite(
                    id: "suite",
                    name: "Checkout",
                    tests: [
                        TestCase(id: "1", name: "passes", status: .passed),
                        TestCase(id: "2", name: "fails", status: .failed),
                        TestCase(id: "3", name: "expected", status: .expectedFailure),
                        TestCase(id: "4", name: "skips", status: .skipped)
                    ]
                )
            ]
        )

        #expect(run.counts.total == 4)
        #expect(run.counts.passed == 1)
        #expect(run.counts.failed == 1)
        #expect(run.counts.passRate == 0.5)
    }

    @Test
    func screenshotOptimizerReducesBytesAndPixelDimensions() throws {
        let sourceData = try #require(
            makeNoisePNG(width: 1_200, height: 900)
        )
        let optimizedData = try #require(
            ImageAssetOptimizer.optimizedJPEG(
                from: sourceData,
                maxPixelDimension: 600,
                compressionQuality: 0.72
            )
        )
        let source = try #require(
            CGImageSourceCreateWithData(optimizedData as CFData, nil)
        )
        let properties = try #require(
            CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
                as? [CFString: Any]
        )
        let width = try #require(
            (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue
        )
        let height = try #require(
            (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue
        )

        #expect(optimizedData.count < sourceData.count)
        #expect(max(width, height) <= 600)
    }

    @Test
    func parsesModernXCResultPayloadAndRedactsSourcePath() throws {
        let summary = """
        {
          "title": "Synthetic Tests",
          "startTime": 1760000000,
          "finishTime": 1760000012.5,
          "environmentDescription": "Test Plan “CI” on iOS",
          "result": "Failed",
          "totalTestCount": 3,
          "passedTests": 1,
          "failedTests": 1,
          "skippedTests": 1,
          "expectedFailures": 0,
          "devicesAndConfigurations": {
            "device": {
              "deviceName": "iPhone 17 Pro",
              "architecture": "arm64",
              "modelName": "iPhone 17 Pro",
              "platform": "iOS Simulator",
              "osVersion": "26.0"
            },
            "testPlanConfiguration": { "configurationName": "CI" }
          },
          "testFailures": [{
            "testName": "testCheckout()",
            "targetName": "ShopUITests",
            "failureText": "/Users/someone/Private/CheckoutTests.swift:42: Expected confirmation",
            "testIdentifierString": "ShopUITests/CheckoutTests/testCheckout()"
          }]
        }
        """
        let tests = """
        {
          "testPlanConfigurations": [{ "configurationName": "CI" }],
          "devices": [{
            "deviceName": "iPhone 17 Pro",
            "architecture": "arm64",
            "modelName": "iPhone 17 Pro",
            "platform": "iOS Simulator",
            "osVersion": "26.0"
          }],
          "testNodes": [{
            "nodeType": "Test Plan",
            "name": "Synthetic",
            "children": [{
              "nodeIdentifier": "ShopUITests",
              "nodeType": "UI test bundle",
              "name": "ShopUITests",
              "children": [{
                "nodeIdentifier": "CheckoutTests",
                "nodeType": "Test Suite",
                "name": "CheckoutTests",
                "children": [
                  {
                    "nodeIdentifier": "ShopUITests/CheckoutTests/testCheckout()",
                    "nodeType": "Test Case",
                    "name": "testCheckout()",
                    "result": "Failed",
                    "durationInSeconds": 4.2,
                    "children": [{
                      "nodeType": "Source Code Reference",
                      "name": "/Users/someone/Private/CheckoutTests.swift:42:9"
                    }]
                  },
                  {
                    "nodeIdentifier": "ShopUITests/CheckoutTests/testReceipt()",
                    "nodeType": "Test Case",
                    "name": "testReceipt()",
                    "result": "Passed",
                    "durationInSeconds": 1.1
                  },
                  {
                    "nodeIdentifier": "ShopUITests/CheckoutTests/testCoupon()",
                    "nodeType": "Test Case",
                    "name": "testCoupon()",
                    "result": "Skipped"
                  }
                ]
              }]
            }]
          }]
        }
        """
        let payload = XCResultPayload(
            summary: Data(summary.utf8),
            tests: Data(tests.utf8)
        )

        let run = try XCResultParser().parse(
            payload: payload,
            sourceURL: URL(fileURLWithPath: "/tmp/Synthetic.xcresult")
        )

        #expect(run.name == "Synthetic Tests")
        #expect(run.counts.failed == 1)
        #expect(run.duration == 12.5)
        #expect(run.environment.deviceName == "iPhone 17 Pro")
        #expect(run.allTests.count == 3)
        #expect(run.allTests.first?.failure?.message == "CheckoutTests.swift:42: Expected confirmation")
        #expect(run.allTests.first?.failure?.sourceLocation?.filename == "CheckoutTests.swift")
        #expect(run.allTests.first?.failure?.sourceLocation?.line == 42)
    }

    @Test
    func generatedReportEscapesImportedContentAndSupportsNoJavaScript() {
        let run = TestRun(
            id: "run",
            name: "<script>alert('run')</script>",
            sourceName: "Synthetic.xcresult",
            status: .failed,
            suites: [
                TestSuite(
                    id: "suite",
                    name: "Payments & Billing",
                    tests: [
                        TestCase(
                            id: "test",
                            name: "test<Unsafe>",
                            status: .failed,
                            failure: TestFailure(message: "\"Nope\" & <bad>")
                        )
                    ]
                )
            ]
        )

        let bundle = HTMLReportGenerator().generate(for: run)
        let htmlData = bundle.files.first { $0.relativePath == "index.html" }?.contents
        let html = htmlData.flatMap { String(data: $0, encoding: .utf8) } ?? ""

        #expect(bundle.files.map(\.relativePath) == ["index.html", "report.css", "report.js"])
        #expect(html.contains("&lt;script&gt;alert(&#39;run&#39;)&lt;/script&gt;"))
        #expect(html.contains("test&lt;Unsafe&gt;"))
        #expect(!html.contains("<script>alert('run')</script>"))
        #expect(html.contains("<noscript>"))
        #expect(html.contains("Payments &amp; Billing"))
    }

    @Test
    func writerRejectsPathTraversal() async throws {
        let parent = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: parent) }

        let report = ReportBundle(
            files: [ReportFile(relativePath: "../outside.txt", contents: Data())]
        )

        await #expect(throws: ReportWritingError.self) {
            try await LocalReportWriter().write(
                report,
                to: parent,
                suggestedName: "Unsafe"
            )
        }
    }

    @Test
    func writerCreatesCompleteNonOverwritingWebsiteBundles() async throws {
        let parent = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: parent) }
        let report = ReportBundle(
            files: [
                ReportFile(relativePath: "index.html", contents: Data("report".utf8)),
                ReportFile(relativePath: "assets/report.css", contents: Data("css".utf8))
            ]
        )
        let writer = LocalReportWriter()

        let first = try await writer.write(report, to: parent, suggestedName: "CI / Report")
        let second = try await writer.write(report, to: parent, suggestedName: "CI / Report")

        #expect(first != second)
        #expect(FileManager.default.fileExists(atPath: first.appendingPathComponent("index.html").path))
        #expect(FileManager.default.fileExists(atPath: first.appendingPathComponent("assets/report.css").path))
    }

    @Test
    func malformedPayloadReturnsTypedError() {
        let payload = XCResultPayload(
            summary: Data("{not-json}".utf8),
            tests: Data("{}".utf8)
        )

        #expect(throws: XCResultError.self) {
            try XCResultParser().parse(
                payload: payload,
                sourceURL: URL(fileURLWithPath: "/tmp/Broken.xcresult")
            )
        }
    }

    @Test
    func enrichesFailedTestWithActivityHierarchyAndSafeAttachments() throws {
        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "TestLens-Attachments-\(UUID().uuidString)",
                isDirectory: true
            )
        let exportDirectory = temporaryDirectory
            .appendingPathComponent("Export", isDirectory: true)
        try FileManager.default.createDirectory(
            at: exportDirectory,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

        let screenshotURL = exportDirectory.appendingPathComponent("failure.png")
        let screenshotData = Data([0x89, 0x50, 0x4E, 0x47])
        try screenshotData.write(to: screenshotURL)
        let recordingURL = exportDirectory.appendingPathComponent("recording.mp4")
        let recordingData = Data("video".utf8)
        try recordingData.write(to: recordingURL)
        try Data("outside".utf8).write(
            to: temporaryDirectory.appendingPathComponent("outside.png")
        )

        let activities = """
        {
          "testIdentifier": "CheckoutTests/testCheckout()",
          "testName": "testCheckout()",
          "testRuns": {
            "activities": [{
              "title": "Complete checkout",
              "isAssociatedWithFailure": false,
              "childActivities": [{
                "title": "Wait for confirmation",
                "isAssociatedWithFailure": true,
                "attachments": [{ "name": "Failure screenshot" }]
              }]
            }]
          }
        }
        """
        let manifest = """
        [{
          "testIdentifier": "Xcode/variant/testCheckout()",
          "attachments": [
            {
              "exportedFileName": "failure.png",
              "suggestedHumanReadableName": "Failure screenshot",
              "isAssociatedWithFailure": true,
              "configurationName": "CI",
              "deviceName": "iPhone 17 Pro",
              "deviceId": "device"
            },
            {
              "exportedFileName": "recording.mp4",
              "suggestedHumanReadableName": "Screen recording",
              "isAssociatedWithFailure": true,
              "configurationName": "CI",
              "deviceName": "iPhone 17 Pro",
              "deviceId": "device"
            },
            {
              "exportedFileName": "../outside.png",
              "suggestedHumanReadableName": "Unsafe screenshot",
              "isAssociatedWithFailure": true,
              "configurationName": "CI",
              "deviceName": "iPhone 17 Pro",
              "deviceId": "device"
            }
          ]
        }]
        """
        let run = TestRun(
            id: "run",
            name: "Checkout",
            sourceName: "Checkout.xcresult",
            status: .failed,
            suites: [
                TestSuite(
                    id: "suite",
                    name: "CheckoutTests",
                    tests: [
                        TestCase(
                            id: "CheckoutTests/testCheckout()",
                            name: "testCheckout()",
                            status: .failed,
                            failure: TestFailure(message: "Confirmation missing")
                        )
                    ]
                )
            ]
        )
        let enrichment = XCResultEnrichment(
            activitiesByTestIdentifier: [
                "CheckoutTests/testCheckout()": Data(activities.utf8)
            ],
            attachmentExports: [
                XCResultAttachmentExport(
                    manifest: Data(manifest.utf8),
                    directory: exportDirectory,
                    testIdentifier: "CheckoutTests/testCheckout()"
                )
            ],
            temporaryDirectory: temporaryDirectory
        )

        let enriched = XCResultParser().enriching(run, with: enrichment)
        let test = try #require(enriched.allTests.first)

        #expect(test.activities.count == 1)
        #expect(test.activities.first?.children.first?.isAssociatedWithFailure == true)
        #expect(test.activities.first?.children.first?.attachmentNames == ["Failure screenshot"])
        #expect(test.attachments.count == 2)
        #expect(test.attachments.contains {
            $0.kind == .image
                && $0.fileURL == screenshotURL
                && $0.byteCount == screenshotData.count
        })
        #expect(test.attachments.contains {
            $0.kind == .video
                && $0.fileURL == recordingURL
                && $0.byteCount == recordingData.count
        })
        #expect(enriched.extractedAttachmentsDirectory == temporaryDirectory)
    }

    @Test
    func websiteReportIncludesFailureHierarchyAndScreenshotAsset() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let screenshotURL = directory.appendingPathComponent("Failure Screen.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: screenshotURL)
        let logURL = directory.appendingPathComponent("Failure.log")
        let logData = Data("<script>unsafe()</script>\nCheckout timed out".utf8)
        try logData.write(to: logURL)
        let videoURL = directory.appendingPathComponent("Screen Recording.mp4")
        let videoData = Data("synthetic video".utf8)
        try videoData.write(to: videoURL)
        let run = TestRun(
            id: "run",
            name: "UI Tests",
            sourceName: "UI.xcresult",
            status: .failed,
            suites: [
                TestSuite(
                    id: "suite",
                    name: "Checkout",
                    tests: [
                        TestCase(
                            id: "test",
                            name: "testCheckout",
                            status: .failed,
                            attachments: [
                                TestAttachment(
                                    id: "screenshot",
                                    name: "Failure screenshot",
                                    kind: .image,
                                    fileURL: screenshotURL,
                                    byteCount: 4,
                                    isAssociatedWithFailure: true
                                ),
                                TestAttachment(
                                    id: "screenshot-reference",
                                    name: "Failure screenshot reference",
                                    kind: .image,
                                    fileURL: screenshotURL,
                                    byteCount: 4,
                                    isAssociatedWithFailure: true
                                ),
                                TestAttachment(
                                    id: "log",
                                    name: "Failure log",
                                    kind: .text,
                                    fileURL: logURL,
                                    byteCount: logData.count,
                                    isAssociatedWithFailure: true
                                ),
                                TestAttachment(
                                    id: "video",
                                    name: "Screen recording",
                                    kind: .video,
                                    fileURL: videoURL,
                                    byteCount: videoData.count,
                                    isAssociatedWithFailure: true
                                )
                            ],
                            activities: [
                                TestActivity(
                                    id: "activity",
                                    title: "Wait for confirmation",
                                    isAssociatedWithFailure: true
                                )
                            ]
                        )
                    ]
                )
            ]
        )

        let report = HTMLReportGenerator().generate(for: run)
        let htmlData = try #require(
            report.files.first { $0.relativePath == "index.html" }?.contents
        )
        let html = String(decoding: htmlData, as: UTF8.self)
        let scriptData = try #require(
            report.files.first { $0.relativePath == "report.js" }?.contents
        )
        let script = String(decoding: scriptData, as: UTF8.self)

        #expect(report.files.contains { $0.relativePath.hasPrefix("assets/") })
        #expect(
            report.files.filter {
                $0.relativePath.hasPrefix("assets/")
            }.count == 3
        )
        #expect(html.contains("Wait for confirmation"))
        #expect(html.contains("Failed here"))
        #expect(html.contains("<img src=\"assets/"))
        #expect(html.contains("id=\"expand-all\""))
        #expect(html.contains("id=\"collapse-all\""))
        #expect(html.contains("Tab/Shift-Tab moves between tests"))
        #expect(html.contains("<details class=\"test-card\""))
        #expect(!html.contains("<details class=\"suite\" open"))
        #expect(html.contains("Text · Failure log"))
        #expect(html.contains("<video controls preload=\"metadata\">"))
        #expect(html.contains("Reveal in Finder"))
        #expect(html.contains("data-attachment-path=\"assets/"))
        #expect(script.contains("ArrowDown"))
        #expect(script.contains("ArrowRight"))
        #expect(script.contains("event.key === ' '"))
        #expect(script.contains("event.key === 'Tab'"))
        #expect(script.contains("visibleTestRows"))
        #expect(script.contains("event.shiftKey ? -1 : 1"))
        #expect(script.contains("isNavigableRow"))
        #expect(script.contains("scrollIntoView"))
        #expect(script.contains("candidate !== row"))
        #expect(script.contains("!test.hidden) test.open = false"))
        #expect(!script.contains("!test.hidden) test.open = true"))
        #expect(script.contains("testlens://reveal"))
        #expect(script.contains("window.location.protocol !== 'file:'"))
        #expect(!script.contains("getClientRects"))
        #expect(report.files.contains { $0.relativePath.hasSuffix(".mp4") })
        #expect(html.contains("&lt;script&gt;unsafe()&lt;/script&gt;"))
        #expect(!html.contains("<script>unsafe()</script>"))
        #expect(!html.contains(directory.path))
    }

    @Test
    func loaderRequestsEnrichmentOnlyForFailedTests() async throws {
        let summary = """
        {
          "title": "Loader Test",
          "result": "Failed",
          "totalTestCount": 2,
          "passedTests": 1,
          "failedTests": 1,
          "skippedTests": 0,
          "expectedFailures": 0,
          "environmentDescription": "",
          "testFailures": [],
          "devicesAndConfigurations": {
            "device": {
              "deviceName": "Mac",
              "architecture": "arm64",
              "modelName": "Mac",
              "osVersion": "14.0"
            },
            "testPlanConfiguration": { "configurationName": "CI" }
          }
        }
        """
        let tests = """
        {
          "testPlanConfigurations": [],
          "devices": [],
          "testNodes": [{
            "nodeType": "Test Suite",
            "name": "Suite",
            "children": [
              {
                "nodeIdentifier": "Suite/testFailed",
                "nodeType": "Test Case",
                "name": "testFailed",
                "result": "Failed"
              },
              {
                "nodeIdentifier": "Suite/testPassed",
                "nodeType": "Test Case",
                "name": "testPassed",
                "result": "Passed"
              }
            ]
          }]
        }
        """
        let recorder = FailureIdentifierRecorder()
        let provider = RecordingXCResultProvider(
            payload: XCResultPayload(
                summary: Data(summary.utf8),
                tests: Data(tests.utf8)
            ),
            recorder: recorder
        )

        _ = try await XCResultLoader(provider: provider).load(
            at: URL(fileURLWithPath: "/tmp/Loader.xcresult")
        )
        let identifiers = await recorder.recordedIdentifiers()

        #expect(identifiers == ["Suite/testFailed"])
    }

    @Test
    func providerExportsAllAttachmentsForEachFailedTest() async throws {
        let runner = AttachmentExportingProcessRunner()
        let provider = XCResultToolProvider(processRunner: runner)

        let enrichment = await provider.loadFailureDetails(
            for: ["Suite/testOne", "Suite/testTwo"],
            at: URL(fileURLWithPath: "/tmp/Fixture.xcresult")
        )
        defer {
            if let directory = enrichment.temporaryDirectory {
                try? FileManager.default.removeItem(at: directory)
            }
        }
        let invocations = await runner.recordedInvocations()
        let exportInvocations = invocations.filter { $0.contains("attachments") }

        #expect(enrichment.attachmentExports.count == 2)
        #expect(
            Set(enrichment.attachmentExports.compactMap(\.testIdentifier))
                == ["Suite/testOne", "Suite/testTwo"]
        )
        #expect(exportInvocations.count == 2)
        #expect(exportInvocations.allSatisfy { $0.contains("--test-id") })
        #expect(exportInvocations.allSatisfy { !$0.contains("--only-failures") })
    }
}

private func makeNoisePNG(width: Int, height: Int) -> Data? {
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    var seed: UInt32 = 0x1234ABCD
    for offset in stride(from: 0, to: pixels.count, by: 4) {
        seed = 1_664_525 &* seed &+ 1_013_904_223
        pixels[offset] = UInt8(truncatingIfNeeded: seed >> 24)
        seed = 1_664_525 &* seed &+ 1_013_904_223
        pixels[offset + 1] = UInt8(truncatingIfNeeded: seed >> 24)
        seed = 1_664_525 &* seed &+ 1_013_904_223
        pixels[offset + 2] = UInt8(truncatingIfNeeded: seed >> 24)
        pixels[offset + 3] = 255
    }

    let pixelData = Data(pixels)
    guard let provider = CGDataProvider(data: pixelData as CFData),
          let image = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(
                rawValue: CGImageAlphaInfo.last.rawValue
            ),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
          ) else {
        return nil
    }

    let output = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(
        output,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        return nil
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        return nil
    }
    return output as Data
}

private struct RecordingXCResultProvider: XCResultProviding {
    let payload: XCResultPayload
    let recorder: FailureIdentifierRecorder

    func loadResult(at bundleURL: URL) async throws -> XCResultPayload {
        payload
    }

    func loadFailureDetails(
        for testIdentifiers: [String],
        at bundleURL: URL
    ) async -> XCResultEnrichment {
        await recorder.record(testIdentifiers)
        return XCResultEnrichment()
    }
}

private actor FailureIdentifierRecorder {
    private var identifiers: [String] = []

    func record(_ identifiers: [String]) {
        self.identifiers = identifiers
    }

    func recordedIdentifiers() -> [String] {
        identifiers
    }
}

private actor AttachmentExportingProcessRunner: ProcessRunning {
    private var invocations: [[String]] = []

    func run(
        executableURL: URL,
        arguments: [String]
    ) async throws -> ProcessResult {
        invocations.append(arguments)

        guard arguments.contains("attachments") else {
            return ProcessResult(
                standardOutput: Data("{}".utf8),
                standardError: Data(),
                exitCode: 0
            )
        }

        let outputPath = try #require(argument(after: "--output-path", in: arguments))
        let testIdentifier = try #require(argument(after: "--test-id", in: arguments))
        let outputURL = URL(fileURLWithPath: outputPath, isDirectory: true)
        try FileManager.default.createDirectory(
            at: outputURL,
            withIntermediateDirectories: true
        )
        try Data([0x89, 0x50, 0x4E, 0x47]).write(
            to: outputURL.appendingPathComponent("failure.png")
        )
        let manifest: [[String: Any]] = [[
            "testIdentifier": testIdentifier,
            "attachments": [[
                "exportedFileName": "failure.png",
                "suggestedHumanReadableName": "Failure screenshot",
                "isAssociatedWithFailure": false,
                "configurationName": "CI",
                "deviceName": "iPhone",
                "deviceId": "device"
            ]]
        ]]
        try JSONSerialization.data(withJSONObject: manifest).write(
            to: outputURL.appendingPathComponent("manifest.json")
        )

        return ProcessResult(
            standardOutput: Data(),
            standardError: Data(),
            exitCode: 0
        )
    }

    func recordedInvocations() -> [[String]] {
        invocations
    }

    private func argument(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag),
              arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1]
    }
}
