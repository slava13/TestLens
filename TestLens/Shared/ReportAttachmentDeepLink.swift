import AppKit
import Foundation

enum ReportAttachmentDeepLink {
    private static let scheme = "testlens"
    private static let host = "reveal"

    static func handle(_ deepLink: URL) {
        guard let attachmentURL = attachmentURL(from: deepLink) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([attachmentURL])
    }

    static func attachmentURL(
        from deepLink: URL,
        fileManager: FileManager = .default
    ) -> URL? {
        guard deepLink.scheme?.lowercased() == scheme,
              deepLink.host?.lowercased() == host,
              let components = URLComponents(
                url: deepLink,
                resolvingAgainstBaseURL: false
              ),
              let value = components.queryItems?.first(
                where: { $0.name == "url" }
              )?.value,
              let requestedURL = URL(string: value),
              requestedURL.isFileURL else {
            return nil
        }

        let attachmentURL = requestedURL
            .standardizedFileURL
            .resolvingSymlinksInPath()
        let assetsDirectory = attachmentURL.deletingLastPathComponent()
        guard assetsDirectory.lastPathComponent == "assets" else {
            return nil
        }

        let reportDirectory = assetsDirectory.deletingLastPathComponent()
        guard isRegularFile(
            reportDirectory.appendingPathComponent("index.html"),
            fileManager: fileManager
        ), isRegularFile(
            reportDirectory.appendingPathComponent("report.js"),
            fileManager: fileManager
        ), isRegularFile(attachmentURL, fileManager: fileManager) else {
            return nil
        }

        let resolvedAssetsDirectory = reportDirectory
            .appendingPathComponent("assets", isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
        let assetPrefix = resolvedAssetsDirectory.path + "/"
        guard attachmentURL.path.hasPrefix(assetPrefix) else {
            return nil
        }

        return attachmentURL
    }

    private static func isRegularFile(
        _ url: URL,
        fileManager: FileManager
    ) -> Bool {
        var isDirectory: ObjCBool = false
        return fileManager.fileExists(
            atPath: url.path,
            isDirectory: &isDirectory
        ) && !isDirectory.boolValue
    }
}
