import Foundation

public struct XCResultPayload: Sendable {
    public let summary: Data
    public let tests: Data

    public init(summary: Data, tests: Data) {
        self.summary = summary
        self.tests = tests
    }
}

public struct XCResultEnrichment: Sendable {
    public let activitiesByTestIdentifier: [String: Data]
    public let attachmentManifest: Data?
    public let attachmentDirectory: URL?
    public let attachmentExports: [XCResultAttachmentExport]
    public let temporaryDirectory: URL?

    public init(
        activitiesByTestIdentifier: [String: Data] = [:],
        attachmentManifest: Data? = nil,
        attachmentDirectory: URL? = nil,
        attachmentExports: [XCResultAttachmentExport] = [],
        temporaryDirectory: URL? = nil
    ) {
        self.activitiesByTestIdentifier = activitiesByTestIdentifier
        self.attachmentManifest = attachmentManifest
        self.attachmentDirectory = attachmentDirectory
        if let attachmentManifest, let attachmentDirectory {
            self.attachmentExports = [
                XCResultAttachmentExport(
                    manifest: attachmentManifest,
                    directory: attachmentDirectory
                )
            ] + attachmentExports
        } else {
            self.attachmentExports = attachmentExports
        }
        self.temporaryDirectory = temporaryDirectory
    }
}

public struct XCResultAttachmentExport: Sendable {
    public let manifest: Data
    public let directory: URL
    public let testIdentifier: String?

    public init(
        manifest: Data,
        directory: URL,
        testIdentifier: String? = nil
    ) {
        self.manifest = manifest
        self.directory = directory
        self.testIdentifier = testIdentifier
    }
}

public protocol XCResultProviding: Sendable {
    func loadResult(at bundleURL: URL) async throws -> XCResultPayload
    func loadFailureDetails(
        for testIdentifiers: [String],
        at bundleURL: URL
    ) async -> XCResultEnrichment
}

public extension XCResultProviding {
    func loadFailureDetails(
        for testIdentifiers: [String],
        at bundleURL: URL
    ) async -> XCResultEnrichment {
        XCResultEnrichment()
    }
}

public enum XCResultError: LocalizedError, Equatable {
    case invalidExtension
    case bundleNotFound
    case unreadableBundle
    case toolFailed(command: String, message: String)
    case invalidResponse(String)
    case noTests

    public var errorDescription: String? {
        switch self {
        case .invalidExtension:
            "Choose an Xcode result bundle whose name ends in .xcresult."
        case .bundleNotFound:
            "The selected result bundle could not be found."
        case .unreadableBundle:
            "TestLens cannot read this result bundle. Check its file permissions and try again."
        case let .toolFailed(command, message):
            "\(command) failed. \(message)"
        case let .invalidResponse(reason):
            "The result bundle returned data TestLens could not understand. \(reason)"
        case .noTests:
            "The result bundle does not contain any test cases."
        }
    }
}

public struct XCResultToolProvider: XCResultProviding {
    private let processRunner: any ProcessRunning
    private let xcrunURL: URL

    public init(
        processRunner: any ProcessRunning = FoundationProcessRunner(),
        xcrunURL: URL = URL(fileURLWithPath: "/usr/bin/xcrun")
    ) {
        self.processRunner = processRunner
        self.xcrunURL = xcrunURL
    }

    public func loadResult(at bundleURL: URL) async throws -> XCResultPayload {
        try validate(bundleURL)

        async let summary = runXCResultTool(
            commandName: "Reading the test summary",
            arguments: [
                "xcresulttool", "get", "test-results", "summary",
                "--schema-version", "0.1.0",
                "--path", bundleURL.path,
                "--compact"
            ]
        )
        async let tests = runXCResultTool(
            commandName: "Reading the test hierarchy",
            arguments: [
                "xcresulttool", "get", "test-results", "tests",
                "--schema-version", "0.1.0",
                "--path", bundleURL.path,
                "--compact"
            ]
        )

        return try await XCResultPayload(summary: summary, tests: tests)
    }

    public func loadFailureDetails(
        for testIdentifiers: [String],
        at bundleURL: URL
    ) async -> XCResultEnrichment {
        guard !testIdentifiers.isEmpty else {
            return XCResultEnrichment()
        }

        async let activities = loadActivities(
            for: testIdentifiers,
            at: bundleURL
        )
        async let attachments = exportFailureAttachments(
            for: testIdentifiers,
            at: bundleURL
        )
        let (activityPayloads, attachmentExport) = await (activities, attachments)

        return XCResultEnrichment(
            activitiesByTestIdentifier: activityPayloads,
            attachmentExports: attachmentExport?.exports ?? [],
            temporaryDirectory: attachmentExport?.temporaryDirectory
        )
    }

    private func validate(_ url: URL) throws {
        guard url.pathExtension.lowercased() == "xcresult" else {
            throw XCResultError.invalidExtension
        }

        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            throw XCResultError.bundleNotFound
        }

        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw XCResultError.unreadableBundle
        }
    }

    private func runXCResultTool(
        commandName: String,
        arguments: [String],
        requiresOutput: Bool = true
    ) async throws -> Data {
        let result = try await processRunner.run(
            executableURL: xcrunURL,
            arguments: arguments
        )

        guard result.exitCode == 0 else {
            let message = String(data: result.standardError, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw XCResultError.toolFailed(
                command: commandName,
                message: message.flatMap { $0.isEmpty ? nil : $0 } ?? "xcresulttool exited with code \(result.exitCode)."
            )
        }

        guard !requiresOutput || !result.standardOutput.isEmpty else {
            throw XCResultError.invalidResponse("\(commandName) returned no data.")
        }
        return result.standardOutput
    }

    private func loadActivities(
        for testIdentifiers: [String],
        at bundleURL: URL
    ) async -> [String: Data] {
        var seen = Set<String>()
        let identifiers = testIdentifiers.filter { seen.insert($0).inserted }

        return await withTaskGroup(
            of: (String, Data?).self,
            returning: [String: Data].self
        ) { group in
            var iterator = identifiers.makeIterator()

            func addNext() {
                guard let identifier = iterator.next() else { return }
                group.addTask {
                    let data = try? await runXCResultTool(
                        commandName: "Reading activities for \(identifier)",
                        arguments: [
                            "xcresulttool", "get", "test-results", "activities",
                            "--schema-version", "0.1.0",
                            "--path", bundleURL.path,
                            "--test-id", identifier,
                            "--compact"
                        ]
                    )
                    return (identifier, data)
                }
            }

            for _ in 0..<min(4, identifiers.count) {
                addNext()
            }

            var payloads: [String: Data] = [:]
            while let (identifier, data) = await group.next() {
                if let data {
                    payloads[identifier] = data
                }
                addNext()
            }
            return payloads
        }
    }

    private func exportFailureAttachments(
        for testIdentifiers: [String],
        at bundleURL: URL
    ) async -> AttachmentExportCollection? {
        let fileManager = FileManager.default
        let temporaryDirectory = fileManager.temporaryDirectory
            .appendingPathComponent(
                "TestLens-Attachments-\(UUID().uuidString)",
                isDirectory: true
            )

        do {
            try fileManager.createDirectory(
                at: temporaryDirectory,
                withIntermediateDirectories: false
            )

            var seen = Set<String>()
            let identifiers = testIdentifiers
                .filter { seen.insert($0).inserted }
                .enumerated()
                .map { ($0.offset, $0.element) }
            let exports = await exportAttachments(
                for: identifiers,
                from: bundleURL,
                into: temporaryDirectory
            )
            guard !exports.isEmpty else {
                try? fileManager.removeItem(at: temporaryDirectory)
                return nil
            }

            return AttachmentExportCollection(
                exports: exports,
                temporaryDirectory: temporaryDirectory
            )
        } catch {
            try? fileManager.removeItem(at: temporaryDirectory)
            return nil
        }
    }

    private func exportAttachments(
        for indexedIdentifiers: [(Int, String)],
        from bundleURL: URL,
        into temporaryDirectory: URL
    ) async -> [XCResultAttachmentExport] {
        await withTaskGroup(
            of: XCResultAttachmentExport?.self,
            returning: [XCResultAttachmentExport].self
        ) { group in
            var iterator = indexedIdentifiers.makeIterator()

            func addNext() {
                guard let (index, identifier) = iterator.next() else { return }
                group.addTask {
                    await exportAttachments(
                        for: identifier,
                        index: index,
                        from: bundleURL,
                        into: temporaryDirectory
                    )
                }
            }

            for _ in 0..<min(2, indexedIdentifiers.count) {
                addNext()
            }

            var exports: [XCResultAttachmentExport] = []
            while let export = await group.next() {
                if let export {
                    exports.append(export)
                }
                addNext()
            }
            return exports
        }
    }

    private func exportAttachments(
        for testIdentifier: String,
        index: Int,
        from bundleURL: URL,
        into temporaryDirectory: URL
    ) async -> XCResultAttachmentExport? {
        let fileManager = FileManager.default
        let exportDirectory = temporaryDirectory
            .appendingPathComponent("Test-\(index)", isDirectory: true)

        do {
            _ = try await runXCResultTool(
                commandName: "Exporting attachments for \(testIdentifier)",
                arguments: [
                    "xcresulttool", "export", "attachments",
                    "--schema-version", "0.1.0",
                    "--path", bundleURL.path,
                    "--output-path", exportDirectory.path,
                    "--test-id", testIdentifier
                ],
                requiresOutput: false
            )

            let manifestURL = exportDirectory.appendingPathComponent("manifest.json")
            guard fileManager.fileExists(atPath: manifestURL.path),
                  let contents = try? fileManager.contentsOfDirectory(
                    at: exportDirectory,
                    includingPropertiesForKeys: nil
                  ),
                  contents.contains(where: { $0.lastPathComponent != "manifest.json" }) else {
                try? fileManager.removeItem(at: exportDirectory)
                return nil
            }

            return XCResultAttachmentExport(
                manifest: try Data(contentsOf: manifestURL),
                directory: exportDirectory,
                testIdentifier: testIdentifier
            )
        } catch {
            try? fileManager.removeItem(at: exportDirectory)
            return nil
        }
    }
}

private struct AttachmentExportCollection: Sendable {
    let exports: [XCResultAttachmentExport]
    let temporaryDirectory: URL
}
