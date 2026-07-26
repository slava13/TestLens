import Foundation

public protocol ReportWriting: Sendable {
    func write(
        _ report: ReportBundle,
        to parentDirectory: URL,
        suggestedName: String
    ) async throws -> URL
}

public enum ReportWritingError: LocalizedError, Equatable {
    case destinationNotDirectory
    case unsafeRelativePath(String)
    case couldNotCreateReport(String)

    public var errorDescription: String? {
        switch self {
        case .destinationNotDirectory:
            "Choose an existing folder for the exported report."
        case let .unsafeRelativePath(path):
            "The report contained an unsafe output path: \(path)."
        case let .couldNotCreateReport(message):
            "TestLens could not create the report. \(message)"
        }
    }
}

public actor LocalReportWriter: ReportWriting {
    private let fileManager: FileManager

    public init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    public func write(
        _ report: ReportBundle,
        to parentDirectory: URL,
        suggestedName: String
    ) async throws -> URL {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(
            atPath: parentDirectory.path,
            isDirectory: &isDirectory
        ), isDirectory.boolValue else {
            throw ReportWritingError.destinationNotDirectory
        }

        let folderName = SafeFilename.make(from: suggestedName, fallback: "TestLens Report")
        let reportDirectory = uniqueDirectory(
            in: parentDirectory,
            preferredName: folderName
        )

        do {
            try fileManager.createDirectory(
                at: reportDirectory,
                withIntermediateDirectories: false
            )

            for file in report.files {
                let destination = try safeDestination(
                    for: file.relativePath,
                    within: reportDirectory
                )
                try fileManager.createDirectory(
                    at: destination.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try file.contents.write(to: destination, options: .atomic)
            }
            return reportDirectory
        } catch let error as ReportWritingError {
            try? fileManager.removeItem(at: reportDirectory)
            throw error
        } catch {
            try? fileManager.removeItem(at: reportDirectory)
            throw ReportWritingError.couldNotCreateReport(error.localizedDescription)
        }
    }

    private func uniqueDirectory(in parent: URL, preferredName: String) -> URL {
        let firstChoice = parent.appendingPathComponent(preferredName, isDirectory: true)
        guard fileManager.fileExists(atPath: firstChoice.path) else {
            return firstChoice
        }

        for suffix in 2...999 {
            let candidate = parent.appendingPathComponent(
                "\(preferredName) \(suffix)",
                isDirectory: true
            )
            if !fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
        }

        return parent.appendingPathComponent(
            "\(preferredName) \(UUID().uuidString.prefix(8))",
            isDirectory: true
        )
    }

    private func safeDestination(
        for relativePath: String,
        within reportDirectory: URL
    ) throws -> URL {
        let path = NSString(string: relativePath)
        let components = path.pathComponents
        guard !path.isAbsolutePath,
              !components.isEmpty,
              !components.contains(".."),
              !components.contains("/") else {
            throw ReportWritingError.unsafeRelativePath(relativePath)
        }

        let destination = reportDirectory
            .appendingPathComponent(relativePath)
            .standardizedFileURL
        let rootPath = reportDirectory.standardizedFileURL.path + "/"
        guard destination.path.hasPrefix(rootPath) else {
            throw ReportWritingError.unsafeRelativePath(relativePath)
        }
        return destination
    }
}

public enum SafeFilename {
    public static func make(from value: String, fallback: String) -> String {
        let allowed = CharacterSet.alphanumerics
            .union(.whitespaces)
            .union(CharacterSet(charactersIn: "-_"))
        let filteredScalars = value.unicodeScalars.map { scalar -> Character in
            allowed.contains(scalar) ? Character(String(scalar)) : "-"
        }
        let filtered = String(filteredScalars)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ".- "))
        let truncated = String(filtered.prefix(80))
        return truncated.isEmpty ? fallback : truncated
    }
}
