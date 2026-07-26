import Foundation

public enum TestStatus: String, Codable, CaseIterable, Sendable {
    case passed
    case failed
    case skipped
    case expectedFailure
    case unknown

    public var displayName: String {
        switch self {
        case .passed: "Passed"
        case .failed: "Failed"
        case .skipped: "Skipped"
        case .expectedFailure: "Expected failure"
        case .unknown: "Unknown"
        }
    }
}

public struct TestCounts: Codable, Equatable, Sendable {
    public let passed: Int
    public let failed: Int
    public let skipped: Int
    public let expectedFailures: Int
    public let unknown: Int

    public init(
        passed: Int = 0,
        failed: Int = 0,
        skipped: Int = 0,
        expectedFailures: Int = 0,
        unknown: Int = 0
    ) {
        self.passed = passed
        self.failed = failed
        self.skipped = skipped
        self.expectedFailures = expectedFailures
        self.unknown = unknown
    }

    public var total: Int {
        passed + failed + skipped + expectedFailures + unknown
    }

    public var passRate: Double {
        guard total > 0 else { return 0 }
        return Double(passed + expectedFailures) / Double(total)
    }
}

public struct TestEnvironment: Codable, Equatable, Sendable {
    public let summary: String?
    public let deviceName: String?
    public let modelName: String?
    public let platform: String?
    public let osVersion: String?
    public let architecture: String?
    public let configurationName: String?

    public init(
        summary: String? = nil,
        deviceName: String? = nil,
        modelName: String? = nil,
        platform: String? = nil,
        osVersion: String? = nil,
        architecture: String? = nil,
        configurationName: String? = nil
    ) {
        self.summary = summary
        self.deviceName = deviceName
        self.modelName = modelName
        self.platform = platform
        self.osVersion = osVersion
        self.architecture = architecture
        self.configurationName = configurationName
    }
}

public struct SourceLocation: Codable, Equatable, Sendable {
    public let filename: String
    public let line: Int?
    public let column: Int?

    public init(filename: String, line: Int? = nil, column: Int? = nil) {
        self.filename = filename
        self.line = line
        self.column = column
    }
}

public struct TestFailure: Codable, Equatable, Sendable {
    public let message: String
    public let sourceLocation: SourceLocation?

    public init(message: String, sourceLocation: SourceLocation? = nil) {
        self.message = message
        self.sourceLocation = sourceLocation
    }
}

public enum TestAttachmentKind: String, Codable, Sendable {
    case image
    case text
    case video
    case other
}

public struct TestAttachment: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let details: String?
    public let kind: TestAttachmentKind
    public let fileURL: URL?
    public let byteCount: Int?
    public let isAssociatedWithFailure: Bool

    public init(
        id: String,
        name: String,
        details: String? = nil,
        kind: TestAttachmentKind = .other,
        fileURL: URL? = nil,
        byteCount: Int? = nil,
        isAssociatedWithFailure: Bool = false
    ) {
        self.id = id
        self.name = name
        self.details = details
        self.kind = kind
        self.fileURL = fileURL
        self.byteCount = byteCount
        self.isAssociatedWithFailure = isAssociatedWithFailure
    }
}

public struct TestActivity: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let startedAt: Date?
    public let isAssociatedWithFailure: Bool
    public let attachmentNames: [String]
    public let children: [TestActivity]

    public init(
        id: String,
        title: String,
        startedAt: Date? = nil,
        isAssociatedWithFailure: Bool = false,
        attachmentNames: [String] = [],
        children: [TestActivity] = []
    ) {
        self.id = id
        self.title = title
        self.startedAt = startedAt
        self.isAssociatedWithFailure = isAssociatedWithFailure
        self.attachmentNames = attachmentNames
        self.children = children
    }

    public var containsFailure: Bool {
        isAssociatedWithFailure || children.contains(where: \.containsFailure)
    }
}

public struct TestCase: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let status: TestStatus
    public let duration: TimeInterval
    public let failure: TestFailure?
    public let attachments: [TestAttachment]
    public let activities: [TestActivity]
    public let tags: [String]

    public init(
        id: String,
        name: String,
        status: TestStatus,
        duration: TimeInterval = 0,
        failure: TestFailure? = nil,
        attachments: [TestAttachment] = [],
        activities: [TestActivity] = [],
        tags: [String] = []
    ) {
        self.id = id
        self.name = name
        self.status = status
        self.duration = duration
        self.failure = failure
        self.attachments = attachments
        self.activities = activities
        self.tags = tags
    }
}

public struct TestSuite: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let tests: [TestCase]
    public let suites: [TestSuite]

    public init(
        id: String,
        name: String,
        tests: [TestCase] = [],
        suites: [TestSuite] = []
    ) {
        self.id = id
        self.name = name
        self.tests = tests
        self.suites = suites
    }

    public var allTests: [TestCase] {
        tests + suites.flatMap(\.allTests)
    }

    public var containsFailures: Bool {
        allTests.contains { $0.status == .failed }
    }
}

public struct TestRun: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let sourceName: String
    public let status: TestStatus
    public let startedAt: Date?
    public let finishedAt: Date?
    public let duration: TimeInterval
    public let environment: TestEnvironment
    public let suites: [TestSuite]
    public let reportedCounts: TestCounts?
    public let extractedAttachmentsDirectory: URL?

    public init(
        id: String,
        name: String,
        sourceName: String,
        status: TestStatus,
        startedAt: Date? = nil,
        finishedAt: Date? = nil,
        duration: TimeInterval = 0,
        environment: TestEnvironment = TestEnvironment(),
        suites: [TestSuite],
        reportedCounts: TestCounts? = nil,
        extractedAttachmentsDirectory: URL? = nil
    ) {
        self.id = id
        self.name = name
        self.sourceName = sourceName
        self.status = status
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.duration = duration
        self.environment = environment
        self.suites = suites
        self.reportedCounts = reportedCounts
        self.extractedAttachmentsDirectory = extractedAttachmentsDirectory
    }

    public var allTests: [TestCase] {
        suites.flatMap(\.allTests)
    }

    public var calculatedCounts: TestCounts {
        allTests.reduce(into: TestCountsAccumulator()) { counts, test in
            switch test.status {
            case .passed: counts.passed += 1
            case .failed: counts.failed += 1
            case .skipped: counts.skipped += 1
            case .expectedFailure: counts.expectedFailures += 1
            case .unknown: counts.unknown += 1
            }
        }.value
    }

    public var counts: TestCounts {
        guard let reportedCounts, reportedCounts.total > 0 else {
            return calculatedCounts
        }
        return reportedCounts
    }
}

private struct TestCountsAccumulator {
    var passed = 0
    var failed = 0
    var skipped = 0
    var expectedFailures = 0
    var unknown = 0

    var value: TestCounts {
        TestCounts(
            passed: passed,
            failed: failed,
            skipped: skipped,
            expectedFailures: expectedFailures,
            unknown: unknown
        )
    }
}
