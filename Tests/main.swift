import Foundation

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

print(failures == 0 ? "All tests passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
