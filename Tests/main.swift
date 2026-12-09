import AppKit

var failures = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
}

// Which address prefix a link reuses
check(TabMatcher.prefix(url: "https://a.com/x/", match: nil, newTab: false) == "https://a.com/x", "trailing slash dropped")
check(TabMatcher.prefix(url: "https://a.com/x?q=1", match: nil, newTab: false) == "https://a.com/x?q=1", "query kept")
check(TabMatcher.prefix(url: "https://a.com/x?q=1", match: "https://a.com/x", newTab: false) == "https://a.com/x", "match overrides url")
check(TabMatcher.prefix(url: "https://a.com/x", match: nil, newTab: true) == nil, "newTab disables reuse")
check(TabMatcher.prefix(url: "slack://open", match: nil, newTab: false) == nil, "only web links reuse tabs")
check(TabMatcher.prefix(url: "~/code", match: nil, newTab: false) == nil, "paths don't reuse tabs")

// Finding the tab, front window first
let windows = [["https://b.com", "https://a.com/x?filter=1"], ["https://a.com/x"]]
check(TabMatcher.find("https://a.com/x", in: windows) == TabLocation(window: 1, tab: 2), "first match in front window")
check(TabMatcher.find("https://c.com", in: windows) == nil, "no match")
check(TabMatcher.find("https://a.com/x", in: [[], ["", "https://a.com/x/y"]]) == TabLocation(window: 2, tab: 2), "skips windows without tabs")

// AppleScript string literal
check(TabMatcher.quoted(#"a"b\c"#) == #""a\"b\\c""#, "quotes and backslashes escaped")

// Browsers
check(BrowserKind(bundleID: "com.apple.Safari") == .safari, "Safari")
check(BrowserKind(bundleID: "com.google.Chrome") == .chromium, "Chrome")
check(BrowserKind(bundleID: "com.tinyspeck.slackmacgap") == nil, "Slack is not a browser")

// Config: new fields, and which links get a tab prefix
let json = """
{ "defaultApp": "Safari", "disabledApps": ["com.github.cirruslabs.tart"], "groups": [ { "name": "G", "links": [
  { "name": "web", "url": "https://a.com/x/" },
  { "name": "own", "url": "https://a.com/x", "match": "https://a.com" },
  { "name": "fresh", "url": "https://a.com/x", "newTab": true },
  { "name": "slack", "url": "slack://open", "app": "Slack" }
] } ] }
"""
let config = try! JSONDecoder().decode(Config.self, from: Data(json.utf8))
let entries = ConfigStore.entries(from: config)
check(entries[0].tabPrefix == "https://a.com/x", "web link reuses tabs")
check(entries[0].browser?.kind == .safari, "Safari link searches Safari")
check(entries[1].tabPrefix == "https://a.com", "match field used")
check(entries[2].tabPrefix == nil, "newTab field used")
check(entries[3].tabPrefix == nil && entries[3].browser == nil, "Slack link opens normally")
check(config.disabledApps == ["com.github.cirruslabs.tart"], "disabledApps read")

// Custom icons: links have their own, groups have one for their heading; unknown icons are reported
let iconJSON = """
{ "groups": [ { "name": "G", "icon": "sf:star", "links": [
  { "name": "group", "url": "https://a.com" },
  { "name": "own", "url": "https://a.com", "icon": "sf:folder" },
  { "name": "bad", "url": "https://a.com", "icon": "sf:no.such.symbol" },
  { "name": "missing file", "url": "https://a.com", "icon": "/no/such/file.png" }
] } ] }
"""
let iconEntries = ConfigStore.entries(from: try! JSONDecoder().decode(Config.self, from: Data(iconJSON.utf8)))
let star = NSImage(systemSymbolName: "star", accessibilityDescription: nil)!.tiffRepresentation
let folder = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)!.tiffRepresentation
check(iconEntries[0].groupIcon?.tiffRepresentation == star && iconEntries[0].problem == nil, "group icon resolved")
check(iconEntries[0].icon.tiffRepresentation != star, "group icon doesn't replace link icons")
check(iconEntries[1].icon.tiffRepresentation == folder, "link icon used")
check(iconEntries[2].problem == "Icon not found: sf:no.such.symbol", "unknown symbol reported")
check(iconEntries[3].problem == "Icon not found: /no/such/file.png", "missing image file reported")
check(IconResolver.find("com.apple.finder") != nil, "app icon by bundle ID")
let badGroup = try! JSONDecoder().decode(Config.self, from: Data(#"{ "groups": [ { "name": "G", "icon": "sf:nope.nope", "links": [] } ] }"#.utf8))
check(ConfigStore.groupIconProblems(in: badGroup) == [#"Group "G": icon not found: sf:nope.nope"#], "unknown group icon reported")

print(failures == 0 ? "All tests passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
