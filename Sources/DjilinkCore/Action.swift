import Carbon.HIToolbox
import CoreGraphics

/// What a press of the Link button does.
public enum Action: Codable, Hashable, Sendable {
    case fn, rightCommand, rightControl, rightShift
    /// `modifiers` is a `CGEventFlags` raw value.
    case custom(keyCode: UInt16, modifiers: UInt64)
    case off

    @MainActor public var title: String {
        switch self {
        case .fn: "Fn (Globe)"
        case .rightCommand: "Right Command"
        case .rightControl: "Right Control"
        case .rightShift: "Right Shift"
        case .off: "Off"
        case .custom(let code, let modifiers): KeyName.shortcut(keyCode: code, modifiers: modifiers)
        }
    }

    /// The keyboard events that perform this action: press first, release second.
    public var events: [KeyEventSpec] {
        switch self {
        case .fn: KeyEventSpec.loneModifier(63, 0x800000)
        case .rightCommand: KeyEventSpec.loneModifier(54, 0x100010)
        case .rightControl: KeyEventSpec.loneModifier(62, 0x42000)
        case .rightShift: KeyEventSpec.loneModifier(60, 0x20004)
        case .custom(let code, let modifiers): KeyEventSpec.combo(code, modifiers)
        case .off: []
        }
    }
}

public struct KeyEventSpec: Equatable, Sendable {
    public var keyCode: UInt16
    public var keyDown: Bool
    /// A lone modifier is posted as `flagsChanged`, not as key down/up.
    public var flagsChanged: Bool
    public var flags: UInt64

    static func loneModifier(_ code: UInt16, _ flags: UInt64) -> [KeyEventSpec] {
        [KeyEventSpec(keyCode: code, keyDown: true, flagsChanged: true, flags: flags),
         KeyEventSpec(keyCode: code, keyDown: false, flagsChanged: true, flags: 0)]
    }

    static func combo(_ code: UInt16, _ flags: UInt64) -> [KeyEventSpec] {
        [true, false].map { KeyEventSpec(keyCode: code, keyDown: $0, flagsChanged: false, flags: flags) }
    }
}

public enum KeyName {
    private static let named: [UInt16: String] = [
        36: "Return", 48: "Tab", 49: "Space", 51: "Delete", 53: "Esc", 71: "Clear", 76: "Enter",
        115: "Home", 116: "Page Up", 117: "Forward Delete", 119: "End", 121: "Page Down",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
        106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]

    @MainActor public static func shortcut(keyCode: UInt16, modifiers: UInt64) -> String {
        let flags = CGEventFlags(rawValue: modifiers)
        let symbols = [(CGEventFlags.maskControl, "⌃"), (.maskAlternate, "⌥"), (.maskShift, "⇧"), (.maskCommand, "⌘")]
            .filter { flags.contains($0.0) }.map(\.1).joined()
        return symbols + (named[keyCode] ?? character(keyCode) ?? "Key \(keyCode)")
    }

    /// The character the key types on the current ASCII-capable layout.
    @MainActor private static func character(_ keyCode: UInt16) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { bytes in
            UCKeyTranslate(bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress!, keyCode,
                           UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                           OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, chars.count, &length, &chars)
        }
        guard status == noErr, length > 0 else { return nil }
        let s = String(utf16CodeUnits: chars, count: length).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        return s.isEmpty ? nil : s.uppercased()
    }
}
