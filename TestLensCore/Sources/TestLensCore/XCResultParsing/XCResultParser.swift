import Foundation

public struct XCResultParser: Sendable {
    public init() {}

    public func parse(payload: XCResultPayload, sourceURL: URL) throws -> TestRun {
        let decoder = JSONDecoder()
        let summary: SummaryDTO
        let tests: TestsDTO

        do {
            summary = try decoder.decode(SummaryDTO.self, from: payload.summary)
            tests = try decoder.decode(TestsDTO.self, from: payload.tests)
        } catch {
            throw XCResultError.invalidResponse(error.localizedDescription)
        }

        let failures = FailureLookup(summary.testFailures?.elements ?? [])
        let extraction = extractNodes(
            tests.testNodes,
            context: sourceURL.deletingPathExtension().lastPathComponent,
            failures: failures
        )

        var suites = extraction.suites
        if !extraction.tests.isEmpty {
            suites.append(
                TestSuite(
                    id: "\(sourceURL.lastPathComponent)/ungrouped",
                    name: "Ungrouped tests",
                    tests: extraction.tests
                )
            )
        }

        guard !suites.flatMap(\.allTests).isEmpty else {
            throw XCResultError.noTests
        }

        let startedAt = summary.startTime.map(Date.init(timeIntervalSince1970:))
        let finishedAt = summary.finishTime.map(Date.init(timeIntervalSince1970:))
        let duration = durationBetween(startedAt, finishedAt)
            ?? suites.flatMap(\.allTests).reduce(0) { $0 + $1.duration }
        let deviceSummary = summary.devicesAndConfigurations?.elements.first
        let device = deviceSummary?.device ?? tests.devices.first
        let configuration = deviceSummary?.testPlanConfiguration
            ?? tests.testPlanConfigurations.first
        let sourceName = sourceURL.lastPathComponent

        return TestRun(
            id: sourceName,
            name: summary.title.nilIfEmpty ?? sourceURL.deletingPathExtension().lastPathComponent,
            sourceName: sourceName,
            status: TestStatus(xcresultValue: summary.result),
            startedAt: startedAt,
            finishedAt: finishedAt,
            duration: duration,
            environment: TestEnvironment(
                summary: summary.environmentDescription.nilIfEmpty.map(ImportedTextSanitizer.redact),
                deviceName: device?.deviceName.nilIfEmpty,
                modelName: device?.modelName.nilIfEmpty,
                platform: device?.platform?.nilIfEmpty,
                osVersion: device?.osVersion.nilIfEmpty,
                architecture: device?.architecture.nilIfEmpty,
                configurationName: configuration?.configurationName.nilIfEmpty
            ),
            suites: suites,
            reportedCounts: TestCounts(
                passed: summary.passedTests ?? 0,
                failed: summary.failedTests ?? 0,
                skipped: summary.skippedTests ?? 0,
                expectedFailures: summary.expectedFailures ?? 0,
                unknown: max(
                    0,
                    (summary.totalTestCount ?? 0)
                        - (summary.passedTests ?? 0)
                        - (summary.failedTests ?? 0)
                        - (summary.skippedTests ?? 0)
                        - (summary.expectedFailures ?? 0)
                )
            )
        )
    }

    public func enriching(
        _ run: TestRun,
        with enrichment: XCResultEnrichment
    ) -> TestRun {
        let activities = parseActivities(
            enrichment.activitiesByTestIdentifier
        )
        let attachments = parseAttachments(enrichment.attachmentExports)
        let enrichedSuites = run.suites.map {
            enrich(
                suite: $0,
                activities: activities,
                attachments: attachments
            )
        }

        return TestRun(
            id: run.id,
            name: run.name,
            sourceName: run.sourceName,
            status: run.status,
            startedAt: run.startedAt,
            finishedAt: run.finishedAt,
            duration: run.duration,
            environment: run.environment,
            suites: enrichedSuites,
            reportedCounts: run.reportedCounts,
            extractedAttachmentsDirectory: enrichment.temporaryDirectory
        )
    }

    private func extractNodes(
        _ nodes: [TestNodeDTO],
        context: String,
        failures: FailureLookup
    ) -> NodeExtraction {
        nodes.reduce(into: NodeExtraction()) { result, node in
            let nodeContext = "\(context)/\(node.name)"

            switch node.nodeType {
            case "Unit test bundle", "UI test bundle", "Test Suite":
                let children = extractNodes(
                    node.children ?? [],
                    context: nodeContext,
                    failures: failures
                )
                result.suites.append(
                    TestSuite(
                        id: node.nodeIdentifier.nilIfEmpty ?? nodeContext,
                        name: node.name,
                        tests: children.tests,
                        suites: children.suites
                    )
                )
            case "Test Case":
                result.tests.append(
                    makeTestCase(
                        from: node,
                        context: nodeContext,
                        failures: failures
                    )
                )
            default:
                let children = extractNodes(
                    node.children ?? [],
                    context: nodeContext,
                    failures: failures
                )
                result.suites.append(contentsOf: children.suites)
                result.tests.append(contentsOf: children.tests)
            }
        }
    }

    private func makeTestCase(
        from node: TestNodeDTO,
        context: String,
        failures: FailureLookup
    ) -> TestCase {
        let identifier = node.nodeIdentifier.nilIfEmpty ?? context
        let nestedFailureMessage = node.firstDescendant(ofType: "Failure Message")
            .flatMap { $0.details.nilIfEmpty ?? $0.name.nilIfEmpty }
        let summarizedFailure = failures.failure(
            identifier: node.nodeIdentifier,
            testName: node.name
        )
        let sourceNode = node.firstDescendant(ofType: "Source Code Reference")
        let sourceLocation = sourceNode.flatMap {
            SourceLocationParser.parse($0.details.nilIfEmpty ?? $0.name)
        }
        let failureMessage = (
            nestedFailureMessage ?? summarizedFailure?.failureText.nilIfEmpty
        ).map(ImportedTextSanitizer.redact)
        let status = TestStatus(xcresultValue: node.result)

        return TestCase(
            id: identifier,
            name: node.name,
            status: status == .unknown && failureMessage != nil ? .failed : status,
            duration: node.durationInSeconds ?? 0,
            failure: failureMessage.map {
                TestFailure(message: $0, sourceLocation: sourceLocation)
            },
            attachments: node.descendants(ofType: "Attachment").enumerated().map { index, attachment in
                TestAttachment(
                    id: attachment.nodeIdentifier.nilIfEmpty ?? "\(identifier)/attachment-\(index)",
                    name: attachment.name,
                    details: attachment.details.nilIfEmpty.map(ImportedTextSanitizer.redact)
                )
            },
            tags: node.tags ?? []
        )
    }

    private func durationBetween(_ start: Date?, _ finish: Date?) -> TimeInterval? {
        guard let start, let finish else { return nil }
        return max(0, finish.timeIntervalSince(start))
    }

    private func enrich(
        suite: TestSuite,
        activities: [String: [TestActivity]],
        attachments: [String: [TestAttachment]]
    ) -> TestSuite {
        TestSuite(
            id: suite.id,
            name: suite.name,
            tests: suite.tests.map { test in
                let exportedAttachments = attachments[test.id] ?? []
                let exportedNames = Set(
                    exportedAttachments.map { $0.name.lowercased() }
                )
                let metadataOnlyAttachments = test.attachments.filter {
                    !exportedNames.contains($0.name.lowercased())
                }

                return TestCase(
                    id: test.id,
                    name: test.name,
                    status: test.status,
                    duration: test.duration,
                    failure: test.failure,
                    attachments: exportedAttachments + metadataOnlyAttachments,
                    activities: activities[test.id] ?? [],
                    tags: test.tags
                )
            },
            suites: suite.suites.map {
                enrich(
                    suite: $0,
                    activities: activities,
                    attachments: attachments
                )
            }
        )
    }

    private func parseActivities(
        _ payloads: [String: Data]
    ) -> [String: [TestActivity]] {
        let decoder = JSONDecoder()

        return payloads.reduce(into: [:]) { result, entry in
            guard let payload = try? decoder.decode(
                ActivitiesDTO.self,
                from: entry.value
            ) else {
                return
            }

            result[entry.key] = payload.testRuns.elements.enumerated().flatMap {
                runIndex,
                testRun in
                testRun.activities.enumerated().map { activityIndex, activity in
                    makeActivity(
                        activity,
                        context: "\(entry.key)/run-\(runIndex)/activity-\(activityIndex)"
                    )
                }
            }
        }
    }

    private func makeActivity(
        _ activity: ActivityNodeDTO,
        context: String
    ) -> TestActivity {
        TestActivity(
            id: context,
            title: ImportedTextSanitizer.redact(activity.title),
            startedAt: activity.startTime.map(Date.init(timeIntervalSince1970:)),
            isAssociatedWithFailure: activity.isAssociatedWithFailure,
            attachmentNames: (activity.attachments ?? []).map {
                ImportedTextSanitizer.redact($0.name)
            },
            children: (activity.childActivities ?? []).enumerated().map {
                index,
                child in
                makeActivity(child, context: "\(context)/\(index)")
            }
        )
    }

    private func parseAttachments(
        _ exports: [XCResultAttachmentExport]
    ) -> [String: [TestAttachment]] {
        exports.reduce(into: [:]) { result, export in
            let parsed = parseAttachments(
                manifest: export.manifest,
                directory: export.directory
            )
            if let requestedIdentifier = export.testIdentifier,
               parsed[requestedIdentifier] == nil {
                result[requestedIdentifier, default: []].append(
                    contentsOf: parsed.values.flatMap { $0 }
                )
                return
            }
            for (identifier, attachments) in parsed {
                result[identifier, default: []].append(contentsOf: attachments)
            }
        }
    }

    private func parseAttachments(
        manifest: Data?,
        directory: URL?
    ) -> [String: [TestAttachment]] {
        guard let manifest,
              let directory,
              let entries = try? JSONDecoder().decode(
                [AttachmentManifestEntryDTO].self,
                from: manifest
              ) else {
            return [:]
        }

        let fileManager = FileManager.default
        let standardizedRoot = directory.standardizedFileURL
        let rootPath = standardizedRoot.path + "/"
        var result: [String: [TestAttachment]] = [:]

        for entry in entries {
            for attachment in entry.attachments.elements {
                let fileURL = standardizedRoot
                    .appendingPathComponent(attachment.exportedFileName)
                    .standardizedFileURL
                var isDirectory: ObjCBool = false
                guard fileURL.path.hasPrefix(rootPath),
                      fileManager.fileExists(
                        atPath: fileURL.path,
                        isDirectory: &isDirectory
                      ),
                      !isDirectory.boolValue else {
                    continue
                }

                let attributes = try? fileManager.attributesOfItem(
                    atPath: fileURL.path
                )
                let byteCount = (attributes?[.size] as? NSNumber)?.intValue
                let sanitizedName = ImportedTextSanitizer.redact(
                    attachment.suggestedHumanReadableName
                )
                let testAttachment = TestAttachment(
                    id: "\(entry.testIdentifier)/\(attachment.exportedFileName)",
                    name: sanitizedName.nilIfEmpty ?? fileURL.lastPathComponent,
                    details: attachmentDescription(attachment),
                    kind: AttachmentKindDetector.kind(for: fileURL),
                    fileURL: fileURL,
                    byteCount: byteCount,
                    isAssociatedWithFailure: attachment.isAssociatedWithFailure
                )
                result[entry.testIdentifier, default: []].append(testAttachment)
            }
        }
        return result
    }

    private func attachmentDescription(
        _ attachment: ExportedAttachmentDTO
    ) -> String? {
        let values = [
            attachment.deviceName.nilIfEmpty,
            attachment.configurationName.nilIfEmpty
        ].compactMap { $0 }
        return values.isEmpty ? nil : values.joined(separator: " · ")
    }
}

public struct XCResultLoader: Sendable {
    private let provider: any XCResultProviding
    private let parser: XCResultParser

    public init(
        provider: any XCResultProviding = XCResultToolProvider(),
        parser: XCResultParser = XCResultParser()
    ) {
        self.provider = provider
        self.parser = parser
    }

    public func load(at bundleURL: URL) async throws -> TestRun {
        let payload = try await provider.loadResult(at: bundleURL)
        try Task.checkCancellation()
        let run = try parser.parse(payload: payload, sourceURL: bundleURL)
        let failedIdentifiers = run.allTests
            .filter { $0.status == .failed }
            .map(\.id)
        let enrichment = await provider.loadFailureDetails(
            for: failedIdentifiers,
            at: bundleURL
        )
        do {
            try Task.checkCancellation()
        } catch {
            removeTemporaryDirectory(enrichment.temporaryDirectory)
            throw error
        }
        return parser.enriching(run, with: enrichment)
    }

    private func removeTemporaryDirectory(_ directory: URL?) {
        guard let directory else { return }
        let temporaryRoot = FileManager.default.temporaryDirectory
            .resolvingSymlinksInPath()
            .standardizedFileURL
        let resolvedDirectory = directory
            .resolvingSymlinksInPath()
            .standardizedFileURL
        guard resolvedDirectory.deletingLastPathComponent() == temporaryRoot,
              resolvedDirectory.lastPathComponent.hasPrefix(
                "TestLens-Attachments-"
              ) else {
            return
        }
        try? FileManager.default.removeItem(at: resolvedDirectory)
    }
}

private struct NodeExtraction {
    var suites: [TestSuite] = []
    var tests: [TestCase] = []
}

private struct FailureLookup {
    private let byIdentifier: [String: TestFailureDTO]
    private let byName: [String: TestFailureDTO]

    init(_ failures: [TestFailureDTO]) {
        byIdentifier = Dictionary(
            failures.compactMap { failure in
                failure.testIdentifierString.nilIfEmpty.map { ($0, failure) }
            },
            uniquingKeysWith: { first, _ in first }
        )
        byName = Dictionary(
            failures.map { ($0.testName, $0) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    func failure(identifier: String?, testName: String) -> TestFailureDTO? {
        if let identifier, let match = byIdentifier[identifier] {
            return match
        }
        return byName[testName]
    }
}

private enum SourceLocationParser {
    static func parse(_ value: String) -> SourceLocation? {
        let pattern = #"(?m)(?:file://)?(.+?):(\d+)(?::(\d+))?\s*$"#
        guard let expression = try? NSRegularExpression(pattern: pattern),
              let match = expression.firstMatch(
                in: value,
                range: NSRange(value.startIndex..., in: value)
              ),
              let fileRange = Range(match.range(at: 1), in: value),
              let lineRange = Range(match.range(at: 2), in: value) else {
            return nil
        }

        let originalPath = String(value[fileRange])
        let filename = URL(fileURLWithPath: originalPath).lastPathComponent
        let line = Int(value[lineRange])
        let column: Int?
        if match.range(at: 3).location != NSNotFound,
           let columnRange = Range(match.range(at: 3), in: value) {
            column = Int(value[columnRange])
        } else {
            column = nil
        }
        return SourceLocation(filename: filename, line: line, column: column)
    }
}

private enum ImportedTextSanitizer {
    static func redact(_ value: String) -> String {
        let pattern = #"(?<![A-Za-z0-9])(?:file://)?/(?:[^/\s:]+/)+([^/\s:]+\.[A-Za-z0-9]+)(:\d+(?::\d+)?)?"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else {
            return value
        }
        let range = NSRange(value.startIndex..., in: value)
        return expression.stringByReplacingMatches(
            in: value,
            range: range,
            withTemplate: "$1$2"
        )
    }
}

private extension TestStatus {
    init(xcresultValue: String?) {
        switch xcresultValue?.lowercased() {
        case "passed": self = .passed
        case "failed": self = .failed
        case "skipped": self = .skipped
        case "expected failure": self = .expectedFailure
        default: self = .unknown
        }
    }
}

private extension TestNodeDTO {
    func firstDescendant(ofType type: String) -> TestNodeDTO? {
        if nodeType == type {
            return self
        }
        return children?.lazy.compactMap { $0.firstDescendant(ofType: type) }.first
    }

    func descendants(ofType type: String) -> [TestNodeDTO] {
        let current = nodeType == type ? [self] : []
        return current + (children ?? []).flatMap { $0.descendants(ofType: type) }
    }
}

private extension Optional where Wrapped == String {
    var nilIfEmpty: String? {
        self?.nilIfEmpty
    }
}

private extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private struct OneOrMany<Element: Decodable>: Decodable {
    let elements: [Element]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let array = try? container.decode([Element].self) {
            elements = array
        } else {
            elements = [try container.decode(Element.self)]
        }
    }
}

private struct SummaryDTO: Decodable {
    let title: String?
    let startTime: Double?
    let finishTime: Double?
    let environmentDescription: String?
    let result: String?
    let totalTestCount: Int?
    let passedTests: Int?
    let failedTests: Int?
    let skippedTests: Int?
    let expectedFailures: Int?
    let devicesAndConfigurations: OneOrMany<DeviceConfigurationDTO>?
    let testFailures: OneOrMany<TestFailureDTO>?
}

private struct TestsDTO: Decodable {
    let testPlanConfigurations: [ConfigurationDTO]
    let devices: [DeviceDTO]
    let testNodes: [TestNodeDTO]
}

private struct DeviceConfigurationDTO: Decodable {
    let device: DeviceDTO?
    let testPlanConfiguration: ConfigurationDTO?
}

private struct DeviceDTO: Decodable {
    let deviceName: String
    let architecture: String
    let modelName: String
    let platform: String?
    let osVersion: String
}

private struct ConfigurationDTO: Decodable {
    let configurationName: String
}

private struct TestFailureDTO: Decodable {
    let testName: String
    let targetName: String?
    let failureText: String
    let testIdentifierString: String?
}

private struct TestNodeDTO: Decodable {
    let nodeIdentifier: String?
    let nodeType: String
    let name: String
    let details: String?
    let durationInSeconds: Double?
    let result: String?
    let tags: [String]?
    let children: [TestNodeDTO]?
}

private struct ActivitiesDTO: Decodable {
    let testIdentifier: String
    let testRuns: OneOrMany<ActivityRunDTO>
}

private struct ActivityRunDTO: Decodable {
    let activities: [ActivityNodeDTO]
}

private struct ActivityNodeDTO: Decodable {
    let title: String
    let startTime: Double?
    let attachments: [ActivityAttachmentDTO]?
    let isAssociatedWithFailure: Bool
    let childActivities: [ActivityNodeDTO]?
}

private struct ActivityAttachmentDTO: Decodable {
    let name: String
}

private struct AttachmentManifestEntryDTO: Decodable {
    let testIdentifier: String
    let attachments: OneOrMany<ExportedAttachmentDTO>
}

private struct ExportedAttachmentDTO: Decodable {
    let exportedFileName: String
    let suggestedHumanReadableName: String
    let isAssociatedWithFailure: Bool
    let configurationName: String
    let deviceName: String
}

private enum AttachmentKindDetector {
    static func kind(for url: URL) -> TestAttachmentKind {
        switch url.pathExtension.lowercased() {
        case "png", "jpg", "jpeg", "heic", "heif", "gif", "tif", "tiff":
            .image
        case "txt", "log", "json", "xml", "csv", "md", "html":
            .text
        case "mov", "mp4", "m4v":
            .video
        default:
            .other
        }
    }
}
