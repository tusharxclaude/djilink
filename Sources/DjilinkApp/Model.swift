import AppKit
import DjilinkCore
import IOKit.hid
import Observation
import ServiceManagement
import SwiftUI

enum Choice: Hashable { case action(Action), record }

/// What the callout shows right after a press.
enum Feedback: Hashable { case sent(Action), notSent }

/// What the window is about.
enum Screen: Hashable { case normal, permission, oldVersion }

/// Hidden `--demo-state` argument: renders a UI state without HID, key sending or system queries.
enum DemoState: String { case ready, pressed, unplugged, permission, oldversion, recording }

func argument(_ name: String) -> String? {
    let a = CommandLine.arguments
    guard let i = a.firstIndex(of: name), i + 1 < a.count else { return nil }
    return a[i + 1]
}

@MainActor @Observable final class Model {
    static let shared = Model()

    let demo: DemoState? = CommandLine.arguments.contains("--demo-state")
        ? DemoState(rawValue: argument("--demo-state") ?? "") ?? .ready : nil

    private(set) var action = Action.fn
    var playSound = false { didSet { if demo == nil { defaults.set(playSound, forKey: "playSound") } } }

    private(set) var canListen = true
    private(set) var canPost = true
    private(set) var hasOldAgent = false
    private(set) var replaceError: String?
    private(set) var connection = ConnectionState.disconnected
    private(set) var feedback: Feedback?
    private(set) var isRecording = false
    private(set) var loginStatus = SMAppService.Status.notRegistered
    private(set) var loginError: String?

    /// Set by the menu bar label, which outlives the window.
    @ObservationIgnored var openWindow: () -> Void = {}

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let listener = HIDListener(opensDevices: false)
    @ObservationIgnored private let sender = KeySender()
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var feedbackEnd: Task<Void, Never>?
    @ObservationIgnored private var poll: Task<Void, Never>?

    private init() {
        if let demo {
            apply(demo)
            return
        }
        action = load("tapAction") ?? .fn
        playSound = defaults.bool(forKey: "playSound")
    }

    // MARK: Lifecycle

    func start() {
        guard demo == nil else { return }
        listener.onEvent = { [unowned self] in if $0.isLinkPress { perform() } }
        listener.onState = { [unowned self] in
            connection = $0
            pollIfNeeded()
        }
        refresh()
        listener.start()
    }

    func stop() {
        sender.releaseAll()
        listener.stop()
    }

    /// Re-reads everything that can change behind our back.
    func refresh() {
        guard demo == nil else { return }
        hasOldAgent = FileManager.default.fileExists(atPath: LegacyAgent.plistURL.path)
        canListen = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
        canPost = CGPreflightPostEventAccess()
        loginStatus = SMAppService.mainApp.status
        updateListener()
        listener.retry()
        pollIfNeeded()
    }

    private var needsPolling: Bool {
        if !canListen || !canPost { return true }
        switch connection {
        case .inUseByAnotherProcess, .notPermitted, .failed: return true
        case .connected, .disconnected: return false
        }
    }

    private func pollIfNeeded() {
        guard poll == nil, needsPolling else { return }
        poll = Task { [unowned self] in
            repeat {
                try? await Task.sleep(for: .seconds(2))
                refresh()
            } while needsPolling
            poll = nil
        }
    }

    /// The receiver is only seized when a press can lead to something.
    private func updateListener() {
        listener.opensDevices = !hasOldAgent && canListen && canPost && action != .off
    }

    // MARK: Presses

    private func perform() {
        let result: Feedback = sender.send(action) ? .sent(action) : .notSent
        if result == .notSent { refresh() }
        show(result)
    }

    private func show(_ result: Feedback) {
        feedbackEnd?.cancel()
        feedback = result
        AccessibilityNotification.Announcement(Self.text(result)).post()
        if playSound { NSSound(named: "Tink")?.play() }
        feedbackEnd = Task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { feedback = nil }
        }
    }

    static func text(_ feedback: Feedback) -> String {
        switch feedback {
        case .notSent: "Not Sent"
        case .sent(let action):
            switch action {
            case .fn: "Sent fn"
            case .rightCommand: "Sent Right ⌘"
            case .rightControl: "Sent Right ⌃"
            case .rightShift: "Sent Right ⇧"
            default: "Sent \(action.title)"
            }
        }
    }

    // MARK: Text

    var screen: Screen {
        // Permissions come first, so the older version keeps working until this one can take over.
        if !canListen || !canPost || connection == .notPermitted { .permission }
        else if hasOldAgent { .oldVersion }
        else { .normal }
    }

    /// Whether the picture is shown in colour with its Link callout.
    var showsDevice: Bool { screen != .normal || connection == .connected }

    var headline: String {
        switch screen {
        case .oldVersion: return "Older Version Running"
        case .permission: return "Permission Needed"
        case .normal: break
        }
        return switch connection {
        case .connected: "DJI Mic Mini 2"
        case .disconnected: "Receiver Not Connected"
        case .inUseByAnotherProcess: "Receiver In Use"
        case .notPermitted, .failed: "Receiver Unavailable"
        }
    }

    var status: String {
        switch screen {
        case .oldVersion: return "Replace the command-line version to use this app."
        case .permission:
            return canListen && canPost ? "Quit and reopen djilink to finish allowing access."
                : "Allow djilink in Privacy & Security to use the Link button."
        case .normal: break
        }
        return switch connection {
        case .connected:
            action == .off ? "Off. Link changes the volume." : "Receiver connected"
        case .disconnected: "Plug the receiver into your Mac to use the Link button."
        case .inUseByAnotherProcess: "Quit the other app that is using the receiver."
        case .notPermitted: "macOS did not allow access to the receiver."
        case .failed(let code): "Could not open it (error 0x\(String(UInt32(bitPattern: code), radix: 16)))."
        }
    }

    // MARK: Settings

    var choice: Choice {
        get { .action(action) }
        set {
            switch newValue {
            case .record: record()
            case .action(let new): set(new)
            }
        }
    }

    private func set(_ new: Action) {
        action = new
        guard demo == nil else { return }
        defaults.set(try? JSONEncoder().encode(new), forKey: "tapAction")
        updateListener()
    }

    private func load(_ key: String) -> Action? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Action.self, from: $0) }
    }

    // MARK: Recorder

    private func record() {
        finishRecording(nil)
        isRecording = true
        // Only sees events sent to this app.
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [unowned self] e in
            if e.modifierFlags.contains(.command), e.charactersIgnoringModifiers == "q" { return e }
            let code = e.keyCode
            var flags: CGEventFlags = []
            if e.modifierFlags.contains(.control) { flags.insert(.maskControl) }
            if e.modifierFlags.contains(.option) { flags.insert(.maskAlternate) }
            if e.modifierFlags.contains(.shift) { flags.insert(.maskShift) }
            if e.modifierFlags.contains(.command) { flags.insert(.maskCommand) }
            let modifiers = flags.rawValue
            MainActor.assumeIsolated {
                finishRecording(code == 53 ? nil : .custom(keyCode: code, modifiers: modifiers))
            }
            return nil
        }
        showWindow()
    }

    func finishRecording(_ new: Action?) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let new, isRecording { set(new) }
        isRecording = false
    }

    func showWindow() {
        NSApp.setActivationPolicy(.regular)
        openWindow()
        // Plain activate() is refused for a menu bar app, leaving the window behind others.
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: System

    func requestInputMonitoring() {
        guard demo == nil else { return }
        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        openSettings("Privacy_ListenEvent")
    }

    func requestAccessibility() {
        guard demo == nil else { return }
        _ = CGRequestPostEventAccess()
        openSettings("Privacy_Accessibility")
    }

    private func openSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    var openAtLogin: Bool {
        get { loginStatus == .enabled || loginStatus == .requiresApproval }
        set {
            guard demo == nil else { return }
            loginError = nil
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                loginError = error.localizedDescription
            }
            loginStatus = SMAppService.mainApp.status
        }
    }

    /// Stops the command-line login agent, moves its plist to the Trash and takes over its shortcut.
    func replaceOldAgent() {
        guard demo == nil else { return }
        replaceError = nil
        let url = LegacyAgent.plistURL
        let options = (try? Data(contentsOf: url)).flatMap(LegacyAgent.options)
        let service = "gui/\(getuid())/\(LegacyAgent.label)"
        launchctl("bootout", service)   // fails harmlessly if it is not loaded
        guard launchctl("print", service) != 0 else {
            replaceError = "The older version could not be stopped."
            return
        }
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        } catch {
            replaceError = "Stopped, but its file could not be moved to the Trash."
            return
        }
        hasOldAgent = false
        if let options { set(options.action) }
        refresh()
    }

    @discardableResult private func launchctl(_ arguments: String...) -> Int32 {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/launchctl")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return -1 }
        process.waitUntilExit()
        return process.terminationStatus
    }

    // MARK: Demo

    private func apply(_ demo: DemoState) {
        connection = .connected
        switch demo {
        case .ready: break
        case .pressed: feedback = .sent(.fn)
        case .unplugged: connection = .disconnected
        case .permission: canListen = false; canPost = false
        case .oldversion: hasOldAgent = true
        case .recording: isRecording = true
        }
    }
}
