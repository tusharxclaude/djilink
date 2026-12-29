import Foundation

/// The login agent installed by the command-line version.
public enum LegacyAgent {
    public static let label = "com.djilink"

    public static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/LaunchAgents/\(label).plist")
    }

    /// The options the agent runs with, or nil if this is not a readable agent plist.
    public static func options(plist data: Data) -> CLIOptions? {
        guard let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let arguments = root["ProgramArguments"] as? [String], !arguments.isEmpty else { return nil }
        return CLIOptions(arguments.dropFirst())
    }
}
