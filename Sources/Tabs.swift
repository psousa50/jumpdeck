import AppKit

/// Browsers whose tabs Jumpdeck can find and bring to the front.
enum BrowserKind: Equatable {
    case safari, chromium

    init?(bundleID: String) {
        switch bundleID {
        case "com.apple.Safari", "com.apple.SafariTechnologyPreview":
            self = .safari
        case "com.google.Chrome", "com.google.Chrome.beta", "com.microsoft.edgemac",
             "com.brave.Browser", "org.chromium.Chromium", "com.vivaldi.Vivaldi":
            self = .chromium
        default:
            return nil
        }
    }
}

/// Window and tab numbers as AppleScript counts them, from 1, front window first.
struct TabLocation: Equatable {
    let window: Int
    let tab: Int
}

enum TabMatcher {
    /// What an open tab's address must start with to be reused, or nil to always open a new tab.
    static func prefix(url: String, match: String?, newTab: Bool) -> String? {
        guard !newTab else { return nil }
        var text = (match ?? url).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasSuffix("/") { text.removeLast() }
        guard let scheme = URL(string: text)?.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return nil
        }
        return text
    }

    /// The first tab, front window first, whose address starts with `prefix`.
    static func find(_ prefix: String, in windows: [[String]]) -> TabLocation? {
        for (w, tabs) in windows.enumerated() {
            if let t = tabs.firstIndex(where: { $0.hasPrefix(prefix) }) {
                return TabLocation(window: w + 1, tab: t + 1)
            }
        }
        return nil
    }

    /// An AppleScript string literal.
    static func quoted(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}

enum TabFocusResult {
    case focused
    case notFound
    case notAllowed(String)
}

/// Talks to a running browser through AppleScript.
enum BrowserTabs {
    static func focus(prefix: String, browser: BrowserKind, bundleID: String) -> TabFocusResult {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty else {
            return .notFound // not running: a normal open starts it
        }
        let app = "application id \(TabMatcher.quoted(bundleID))"
        let list = """
            tell \(app)
              set out to {}
              repeat with w in windows
                try
                  set end of out to (URL of tabs of w)
                on error
                  set end of out to {}
                end try
              end repeat
              return out
            end tell
            """
        let windows: [[String]]
        switch run(list) {
        case .success(let descriptor): windows = urls(from: descriptor)
        case .failure(let error): return error.isNotAllowed ? .notAllowed(error.message) : .notFound
        }
        guard let location = TabMatcher.find(prefix, in: windows) else { return .notFound }

        let w = location.window, t = location.tab
        let select = browser == .safari
            ? "set current tab of window \(w) to tab \(t) of window \(w)"
            : "set active tab index of window \(w) to \(t)"
        let unminimise = browser == .safari
            ? "try\n set miniaturized of window \(w) to false\n end try"
            : "try\n set minimized of window \(w) to false\n end try"
        let focus = """
            tell \(app)
              \(select)
              \(unminimise)
              set index of window \(w) to 1
              activate
            end tell
            """
        switch run(focus) {
        case .success: return .focused
        case .failure(let error): return error.isNotAllowed ? .notAllowed(error.message) : .notFound
        }
    }

    struct ScriptError: Error {
        let number: Int
        let message: String
        /// -1743: the user has not allowed Jumpdeck to control this app.
        var isNotAllowed: Bool { number == -1743 }
    }

    private static func run(_ source: String) -> Result<NSAppleEventDescriptor, ScriptError> {
        var info: NSDictionary?
        guard let script = NSAppleScript(source: source) else {
            return .failure(ScriptError(number: 0, message: "Could not build the script"))
        }
        let result = script.executeAndReturnError(&info)
        if let info {
            return .failure(ScriptError(
                number: info[NSAppleScript.errorNumber] as? Int ?? 0,
                message: info[NSAppleScript.errorMessage] as? String ?? "AppleScript error"))
        }
        return .success(result)
    }

    private static func urls(from descriptor: NSAppleEventDescriptor) -> [[String]] {
        guard descriptor.numberOfItems > 0 else { return [] }
        return (1...descriptor.numberOfItems).map { i in
            guard let window = descriptor.atIndex(i), window.numberOfItems > 0 else { return [] }
            return (1...window.numberOfItems).map { window.atIndex($0)?.stringValue ?? "" }
        }
    }
}
