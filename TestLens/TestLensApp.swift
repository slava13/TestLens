import SwiftUI

@main
struct TestLensApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
        }
        .defaultSize(width: 1180, height: 760)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Open Result Bundle…") {
                    guard let url = FilePanels.chooseXCResult() else { return }
                    model.importResult(at: url)
                }
                .keyboardShortcut("o")
            }
        }
    }
}
