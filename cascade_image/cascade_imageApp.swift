import SwiftUI
import AppKit

@main
struct cascade_imageApp: App {
    @StateObject private var generationVM = GenerationViewModel()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("image_designed&created by Richard Hsiang", id: "main") {
            ContentView(viewModel: generationVM)
                .onAppear {
                    ModelManager.shared.initializeModelDirectories()
                }
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1000, height: 700)

        Settings {
            SettingsView(generationVM: generationVM)
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let bridge = ComfyUIBridge()
        if bridge.isServerRunning {
            let semaphore = DispatchSemaphore(value: 0)
            Task {
                await bridge.freeMemory()
                bridge.stopServer()
                semaphore.signal()
            }
            _ = semaphore.wait(timeout: .now() + 5)
        }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        let bridge = ComfyUIBridge()
        if bridge.isServerRunning {
            Task { await bridge.freeMemory(); bridge.stopServer() }
        }
    }
}
