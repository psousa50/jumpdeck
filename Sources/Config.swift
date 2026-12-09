import AppKit

// MARK: - File format

struct LinkConfig: Decodable {
    var name: String
    var url: String
    var app: String?
    /// Card icon instead of the app's: an image file, an app, or "sf:<symbol>". See `IconResolver`.
    var icon: String?
    var alias: String?
    var keywords: [String]?
    /// Reuse a browser tab whose address starts with this, instead of the link's own URL.
    var match: String?
    /// Always open a new tab, even when one with this address is already open.
    var newTab: Bool?
}

struct GroupConfig: Decodable {
    var name: String
    var app: String?
    /// Shown beside the group's heading. Same forms as a link's `icon`.
    var icon: String?
    var links: [LinkConfig]
}

struct Config: Decodable {
    var hotkey: String?
    var defaultApp: String?
    var columns: Int?
    /// Bundle IDs of apps that get the hotkey themselves while in front, e.g. a VM window.
    var disabledApps: [String]?
    var groups: [GroupConfig]
}

// MARK: - Resolved entries shown as cards

struct Entry {
    let name: String
    let group: String
    /// The group's own icon, shown beside its heading.
    let groupIcon: NSImage?
    let alias: String?
    let keywords: [String]
    let target: URL?
    let appURL: URL?
    let icon: NSImage
    let subtitle: String
    /// An open tab whose address starts with this is brought to the front instead of opening a new one.
    let tabPrefix: String?
    /// The browser to search for that tab.
    let browser: (kind: BrowserKind, bundleID: String)?
    /// Set when the link cannot be opened (bad URL, unknown app).
    let problem: String?
}

enum ConfigStore {
    static let defaultHotkey = "ctrl+opt+l"

    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/jumpdeck/config.json")

    static func ensureExists() throws {
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try sample.write(to: url, atomically: true, encoding: .utf8)
    }

    /// The real file when `url` is a symlink (e.g. into a git repo).
    static var resolvedURL: URL { url.resolvingSymlinksInPath() }

    static func modificationDate() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: resolvedURL.path))?[.modificationDate] as? Date
    }

    static func load() throws -> Config {
        let decoder = JSONDecoder()
        decoder.allowsJSON5 = true // comments, trailing commas, unquoted keys
        return try decoder.decode(Config.self, from: Data(contentsOf: url))
    }

    static func entries(from config: Config) -> [Entry] {
        config.groups.flatMap { group in
            let groupIcon = group.icon.flatMap { IconResolver.find($0) }
            return group.links.map { link in
                resolve(link, group: group.name, groupIcon: groupIcon,
                        appName: link.app ?? group.app ?? config.defaultApp, iconName: link.icon)
            }
        }
    }

    /// Group icons that can't be found; links report theirs on their own cards.
    static func groupIconProblems(in config: Config) -> [String] {
        config.groups.compactMap { group in
            guard let icon = group.icon, !icon.isEmpty, IconResolver.find(icon) == nil else { return nil }
            return "Group \"\(group.name)\": icon not found: \(icon)"
        }
    }

    private static func resolve(_ link: LinkConfig, group: String, groupIcon: NSImage?, appName: String?, iconName: String?) -> Entry {
        let target = parseTarget(link.url)
        var problem: String?
        var appURL: URL?
        if target == nil { problem = "Not a valid URL or path" }
        if let appName, !appName.isEmpty {
            appURL = AppResolver.find(appName)
            if appURL == nil { problem = problem ?? "App not found: \(appName)" }
        }
        let handler = appURL ?? target.flatMap { $0.isFileURL ? $0 : NSWorkspace.shared.urlForApplication(toOpen: $0) }
        let browser = handler.flatMap { Bundle(url: $0)?.bundleIdentifier }
            .flatMap { id in BrowserKind(bundleID: id).map { (kind: $0, bundleID: id) } }
        var icon = handler.map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSImage(systemSymbolName: "link", accessibilityDescription: nil)!
        if let iconName, !iconName.isEmpty {
            if let custom = IconResolver.find(iconName) { icon = custom } else { problem = problem ?? "Icon not found: \(iconName)" }
        }
        return Entry(
            name: link.name, group: group, groupIcon: groupIcon, alias: link.alias, keywords: link.keywords ?? [],
            target: target, appURL: appURL, icon: icon, subtitle: subtitle(for: target, raw: link.url),
            tabPrefix: browser == nil ? nil : TabMatcher.prefix(url: link.url, match: link.match, newTab: link.newTab ?? false),
            browser: browser, problem: problem)
    }

    static func parseTarget(_ raw: String) -> URL? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text.hasPrefix("/") || text.hasPrefix("~") {
            return URL(fileURLWithPath: (text as NSString).expandingTildeInPath)
        }
        if let url = URL(string: text), let scheme = url.scheme, !scheme.isEmpty { return url }
        return URL(string: "https://" + text) // allow "example.com/path" without a scheme
    }

    private static func subtitle(for url: URL?, raw: String) -> String {
        guard let url else { return raw }
        if url.isFileURL { return (url.path as NSString).abbreviatingWithTildeInPath }
        let web = url.scheme == "http" || url.scheme == "https"
        if let host = url.host(), !host.isEmpty { return web ? host : "\(url.scheme ?? "")://\(host)" }
        return url.scheme.map { "\($0)://" } ?? raw
    }

    /// Short, readable description of a decoding failure.
    static func describe(_ error: Error) -> String {
        func path(_ context: DecodingError.Context) -> String {
            let p = context.codingPath.map { $0.intValue.map { "[\($0)]" } ?? ".\($0.stringValue)" }.joined()
            return p.isEmpty ? "top level" : p
        }
        switch error as? DecodingError {
        case .dataCorrupted(let c)?:
            let detail = (c.underlyingError as NSError?)?.userInfo[NSDebugDescriptionErrorKey] as? String
            return "Invalid JSON: \(detail ?? c.debugDescription)"
        case .keyNotFound(let key, let c)?:
            return "Missing \"\(key.stringValue)\" at \(path(c))"
        case .typeMismatch(_, let c)?, .valueNotFound(_, let c)?:
            return "\(c.debugDescription) (at \(path(c)))"
        default:
            return error.localizedDescription
        }
    }

    static let sample = """
    {
      "hotkey": "\(defaultHotkey)",
      "defaultApp": "Safari",
      "columns": 3,
      "groups": [
        {
          "name": "Examples",
          "links": [
            { "name": "Apple", "url": "https://www.apple.com", "alias": "ap" },
            { "name": "GitHub in Chrome", "url": "https://github.com", "app": "Google Chrome", "alias": "gh" },
            { "name": "Slack", "url": "slack://open", "app": "Slack", "alias": "sl" },
            { "name": "Home folder in VS Code", "url": "~", "app": "Visual Studio Code", "keywords": ["files"] }
          ]
        }
      ]
    }

    """
}

// MARK: - Custom card icons

enum IconResolver {
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "gif", "tif", "tiff", "icns", "pdf", "svg", "webp"]

    /// `sf:<name>` for an SF Symbol; an image file, as an absolute path, `~/…`, or relative to the config folder;
    /// or anything `AppResolver` finds (app name, bundle ID, path to a .app), for that app's icon.
    static func find(_ raw: String) -> NSImage? {
        let spec = raw.trimmingCharacters(in: .whitespaces)
        if spec.hasPrefix("sf:") {
            return NSImage(systemSymbolName: String(spec.dropFirst(3)), accessibilityDescription: nil)
        }
        if imageExtensions.contains((spec as NSString).pathExtension.lowercased()) {
            let path = spec.hasPrefix("/") || spec.hasPrefix("~")
                ? (spec as NSString).expandingTildeInPath
                : ConfigStore.url.deletingLastPathComponent().appendingPathComponent(spec).path
            return NSImage(contentsOfFile: path)
        }
        return AppResolver.find(spec).map { NSWorkspace.shared.icon(forFile: $0.path) }
    }
}

// MARK: - Finding apps by name, bundle id or path

enum AppResolver {
    static func find(_ raw: String) -> URL? {
        let name = raw.trimmingCharacters(in: .whitespaces)
        let fm = FileManager.default
        if name.hasPrefix("/") || name.hasPrefix("~") {
            let path = (name as NSString).expandingTildeInPath
            return fm.fileExists(atPath: path) ? URL(fileURLWithPath: path) : nil
        }
        // Bundle identifier, e.g. com.google.Chrome
        if !name.contains(" "), name.contains("."), !name.hasSuffix(".app"),
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: name) {
            return url
        }
        let file = name.hasSuffix(".app") ? name : name + ".app"
        let home = NSHomeDirectory()
        let dirs = [
            "/Applications", "/Applications/Utilities", "/System/Applications",
            "/System/Applications/Utilities", "/System/Cryptexes/App/System/Applications",
            "\(home)/Applications", "/Applications/Nix Apps", "\(home)/Applications/Home Manager Apps",
        ]
        for dir in dirs where fm.fileExists(atPath: "\(dir)/\(file)") {
            return URL(fileURLWithPath: "\(dir)/\(file)")
        }
        return NSWorkspace.shared.fullPath(forApplication: name).map { URL(fileURLWithPath: $0) }
    }
}
