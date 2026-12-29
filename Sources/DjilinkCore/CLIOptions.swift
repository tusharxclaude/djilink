import CoreGraphics

public struct CLIOptions: Equatable, Sendable {
    public var keyCode: UInt16 = 49  // space
    public var flags: CGEventFlags.RawValue = CGEventFlags.maskAlternate.rawValue  // option
    public var productID = DJI.productID
    public var seize = true
    public var list = false
    public var logEvents = false

    public var action: Action { .custom(keyCode: keyCode, modifiers: flags) }

    /// `arguments` without the program name. Unknown arguments are ignored.
    public init(_ arguments: some Sequence<String> = [String]()) {
        var args = arguments.makeIterator()
        while let a = args.next() {
            switch a {
            case "--keycode": keyCode = args.next().flatMap { UInt16($0) } ?? 49
            case "--flags":
                var f: CGEventFlags = []
                for name in (args.next() ?? "").split(separator: ",") {
                    switch name {
                    case "option": f.insert(.maskAlternate)
                    case "command": f.insert(.maskCommand)
                    case "control": f.insert(.maskControl)
                    case "shift": f.insert(.maskShift)
                    default: break
                    }
                }
                flags = f.rawValue
            case "--no-seize": seize = false
            case "--product":
                let s = args.next() ?? ""
                productID = (s.hasPrefix("0x") ? Int(s.dropFirst(2), radix: 16) : Int(s)) ?? productID
            case "--list": list = true
            case "--log-events": logEvents = true
            default: break
            }
        }
    }
}
