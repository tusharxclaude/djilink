import CoreGraphics
import Foundation
import IOKit
import Testing
@testable import DjilinkCore

@MainActor final class FakeScheduler: Scheduler {
    private var now: Duration = .zero
    private var jobs: [(due: Duration, body: @MainActor () -> Void)] = []

    func schedule(after delay: Duration, _ body: @escaping @MainActor () -> Void) {
        jobs.append((now + delay, body))
    }

    func advance(_ ms: Int) {
        now += .milliseconds(ms)
        let due = jobs.filter { $0.due <= now }
        jobs.removeAll { $0.due <= now }
        due.forEach { $0.body() }
    }
}

struct ActionTests {
    @Test(arguments: [Action.fn, .rightCommand, .rightControl, .rightShift,
                      .custom(keyCode: 49, modifiers: 0x80000), .off])
    func coding(action: Action) throws {
        let data = try JSONEncoder().encode(action)
        #expect(try JSONDecoder().decode(Action.self, from: data) == action)
    }

    @Test(arguments: [(Action.fn, UInt16(63), UInt64(0x800000)), (.rightCommand, 54, 0x100010),
                      (.rightControl, 62, 0x42000), (.rightShift, 60, 0x20004)])
    func loneModifiers(action: Action, code: UInt16, flags: UInt64) {
        #expect(action.events == [
            KeyEventSpec(keyCode: code, keyDown: true, flagsChanged: true, flags: flags),
            KeyEventSpec(keyCode: code, keyDown: false, flagsChanged: true, flags: 0),
        ])
    }

    @Test func combosKeepTheirFlagsOnBothEvents() {
        let events = Action.custom(keyCode: 49, modifiers: 0x80000).events
        #expect(events.map(\.keyDown) == [true, false])
        #expect(events.allSatisfy { !$0.flagsChanged && $0.flags == 0x80000 && $0.keyCode == 49 })
        #expect(Action.off.events == [])
    }

    @MainActor @Test func titles() {
        #expect(Action.custom(keyCode: 49, modifiers: CGEventFlags.maskAlternate.rawValue).title == "⌥Space")
        #expect(Action.custom(keyCode: 105, modifiers: 0).title == "F13")
        #expect(Action.custom(keyCode: 36, modifiers: 0).title == "Return")
    }
}

/// Uses a fake `post`: no event ever reaches the system.
@MainActor struct KeySenderTests {
    final class Posted { var events: [(type: CGEventType, code: Int64)] = [] }
    let clock = FakeScheduler()
    let posted = Posted()

    func sender(allowed: Bool = true) -> KeySender {
        KeySender(scheduler: clock, canPost: { allowed }, post: { [posted] in
            posted.events.append(($0.type, $0.getIntegerValueField(.keyboardEventKeycode)))
        })
    }

    @Test func modifierIsReleasedAfter50ms() {
        let s = sender()
        #expect(s.send(.fn))
        #expect(posted.events.count == 1)
        clock.advance(49)
        #expect(posted.events.count == 1)
        clock.advance(1)
        #expect(posted.events.map(\.type) == [.flagsChanged, .flagsChanged])
    }

    @Test func releaseAllSendsTheUpExactlyOnce() {
        let s = sender()
        s.send(.rightCommand)
        s.releaseAll()
        clock.advance(100)
        #expect(posted.events.count == 2)
    }

    @Test func nextSendReleasesAHeldModifierFirst() {
        let s = sender()
        s.send(.fn)
        s.send(.custom(keyCode: 36, modifiers: 0))
        #expect(posted.events.map(\.code) == [63, 63, 36, 36])
    }

    @Test func reportsFailureWithoutPermission() {
        #expect(!sender(allowed: false).send(.fn))
        #expect(posted.events.isEmpty)
    }
}

struct CLIOptionsTests {
    @Test func defaults() {
        let o = CLIOptions()
        #expect(o.keyCode == 49 && o.flags == CGEventFlags.maskAlternate.rawValue)
        #expect(o.productID == 0x4011 && o.seize && !o.list && !o.logEvents)
    }

    @Test func allFlags() {
        let o = CLIOptions(["--keycode", "105", "--flags", "command,shift", "--product", "0x4012", "--no-seize", "--list", "--log-events"])
        #expect(o.keyCode == 105 && o.productID == 0x4012 && !o.seize && o.list && o.logEvents)
        #expect(CGEventFlags(rawValue: o.flags) == [.maskCommand, .maskShift])
    }

    @Test func emptyAndInvalidValues() {
        let o = CLIOptions(["--flags", "", "--keycode", "x", "--product", "zz", "--bogus"])
        #expect(o.flags == 0 && o.keyCode == 49 && o.productID == 0x4011)
        #expect(CLIOptions(["--product", "16402"]).productID == 16402)
    }
}

struct LegacyAgentTests {
    func plist(_ arguments: [String]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: ["Label": "com.djilink", "ProgramArguments": arguments],
                                           format: .xml, options: 0)
    }

    @Test func importsTheShortcut() throws {
        let o = try #require(LegacyAgent.options(plist: plist(["/x/djilink", "--keycode", "105", "--flags", ""])))
        #expect(o.action == .custom(keyCode: 105, modifiers: 0))
    }

    @Test func bareProgramUsesDefaults() throws {
        let o = try #require(LegacyAgent.options(plist: plist(["/x/djilink"])))
        #expect(o.action == .custom(keyCode: 49, modifiers: CGEventFlags.maskAlternate.rawValue))
    }

    @Test func rejectsOtherFiles() throws {
        #expect(LegacyAgent.options(plist: Data("nope".utf8)) == nil)
        #expect(try LegacyAgent.options(plist: plist([])) == nil)
    }
}

struct ConnectionStateTests {
    @Test func combining() {
        #expect(ConnectionState.combining([]) == .disconnected)
        #expect(ConnectionState.combining([nil]) == .connected)
        #expect(ConnectionState.combining([kIOReturnSuccess, kIOReturnExclusiveAccess]) == .inUseByAnotherProcess)
        #expect(ConnectionState.combining([kIOReturnNotPermitted]) == .notPermitted)
        #expect(ConnectionState.combining([kIOReturnError]) == .failed(kIOReturnError))
    }
}
