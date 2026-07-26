import AppKit
import UniformTypeIdentifiers

enum FilePanels {
    @MainActor
    static func chooseXCResult() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "Open Xcode Result Bundle"
        panel.message = "Choose one .xcresult bundle to inspect."
        panel.prompt = "Open Result"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = [
            UTType(filenameExtension: "xcresult") ?? .package
        ]
        return panel.runModal() == .OK ? panel.url : nil
    }

    @MainActor
    static func chooseExportDirectory() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "Export Website Report"
        panel.message = "Choose a folder. TestLens will create a new report folder inside it."
        panel.prompt = "Export Here"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url : nil
    }
}
