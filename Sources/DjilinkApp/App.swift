import AppKit
import SwiftUI

struct MenuContent: View {
    let model: Model
    var body: some View {
        Text(model.headline)
        Divider()
        ActionPicker(model: model)
            .disabled(model.screen != .normal)
        Divider()
        Button("Open djilink…") { model.showWindow() }
        Divider()
        Button("Quit djilink") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

struct MenuLabel: View {
    let model: Model
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Image(systemName: "mic")
            .accessibilityLabel("djilink")
            .onAppear { model.openWindow = { openWindow(id: "main") } }
    }
}

@MainActor final class Delegate: NSObject, NSApplicationDelegate {
    private var observers: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ n: Notification) {
        let model = Model.shared
        if model.demo != nil {
            switch argument("--appearance") {
            case "light": NSApp.appearance = NSAppearance(named: .aqua)
            case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
            default: break
            }
        }
        observe(NSWindow.didBecomeKeyNotification) { note in
            if Self.isMain(note) { NSApp.setActivationPolicy(.regular) }
        }
        // Without a window the app lives in the menu bar only.
        observe(NSWindow.willCloseNotification) { note in
            guard Self.isMain(note) else { return }
            model.finishRecording(nil)
            NSApp.setActivationPolicy(.accessory)
        }
        model.start()

        let event = NSAppleEventManager.shared().currentAppleEvent
        if event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem {
            Self.mainWindow?.close()
        } else {
            model.showWindow()
        }
    }

    func applicationDidBecomeActive(_ n: Notification) { Model.shared.refresh() }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        Model.shared.showWindow()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ n: Notification) { Model.shared.stop() }

    private func observe(_ name: Notification.Name, _ body: @escaping @MainActor (Notification) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { note in
            nonisolated(unsafe) let note = note
            MainActor.assumeIsolated { body(note) }
        })
    }

    private static var mainWindow: NSWindow? { NSApp.windows.first { $0.title == "djilink" } }

    private static func isMain(_ note: Notification) -> Bool { (note.object as? NSWindow)?.title == "djilink" }
}

struct DjilinkApplication: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    @State private var model = Model.shared

    var body: some Scene {
        Window("djilink", id: "main") { ContentView(model: model) }
            .windowResizability(.contentSize)
            .windowBackgroundDragBehavior(.enabled)
            .restorationBehavior(.disabled)
            .defaultLaunchBehavior(.presented)
        MenuBarExtra {
            MenuContent(model: model)
        } label: {
            MenuLabel(model: model)
        }
    }
}
