# Jumpdeck

A small macOS launcher. Press a global shortcut, type a few letters, press Return, and the link opens in the app you chose for it (Safari, Chrome, Slack, VS Code, …).

## Build and install

```sh
./build.sh            # builds, installs to /Applications/Jumpdeck.app and starts it
./build.sh --no-install
./test.sh             # runs the tests
```

Needs the Xcode command-line tools (`swiftc`) and macOS 14 or later. The app runs on both Apple Silicon and Intel Macs. The app lives in the menu bar (link icon) and has no Dock icon. Turn on **Open at Login** from that menu. Starting the app doesn't show the panel; press the shortcut, or open the app again (Finder, Spotlight) while it is running.

## Using it

| Key | Action |
| --- | --- |
| `⌃⌥L` (configurable) | show / hide |
| type | filter by name, alias, group, host, keywords |
| `↩` | open the selected card |
| arrows, `⇥` | move the selection |
| `esc` | clear the search, then close |
| `⌘,` | edit the config file |
| `⌘R` | reload the config file |

Clicking a card opens it too. Give a link an `alias` (e.g. `b`) and `b` `↩` opens it straight away.

## Config file

Each account has its own: `~/.config/jumpdeck/config.json`. It isn't part of this repo; keep it wherever suits the account (for example a private repo or a dotfiles setup) and link it there. If the file doesn't exist, the app creates it with a few examples. The launcher re-reads it each time it opens, so just save and press the shortcut.

```json
{
  "hotkey": "ctrl+opt+l",
  "defaultApp": "Safari",
  "columns": 3,
  "groups": [
    {
      "name": "Project",
      "app": "Google Chrome",
      "links": [
        { "name": "Board", "url": "https://github.com/orgs/acme/projects/1", "alias": "b" },
        { "name": "Dashboard", "url": "https://grafana.example.com/d/abc123", "alias": "d" },
        { "name": "Team channel", "url": "slack://channel?team=T…&id=C…", "app": "Slack" },
        { "name": "Repo in VS Code", "url": "~/code/some-repo", "app": "Visual Studio Code" },
        { "name": "Repo on the web", "url": "https://github.com/acme/some-repo", "app": "Safari", "keywords": ["git"] }
      ]
    }
  ]
}
```

Top level:

- **`hotkey`**: the global shortcut. Modifiers `cmd`, `opt`, `ctrl`, `shift`, joined with `+`; keys `a`–`z`, `0`–`9`, `space`, `return`, `tab`, `f1`–`f19` and punctuation. Default `ctrl+opt+l`.
- **`defaultApp`**: the app for links whose link and group name none. Leave it out to use the system default for each link.
- **`columns`**: cards per row, 1–6. Default 3. Sets the panel's width on first launch and whenever you change it; after that, resize the panel (by dragging an edge or with a window manager) and the cards reflow to fit. Jumpdeck remembers the panel's size and position.
- **`disabledApps`**: bundle IDs of apps that should get the shortcut themselves while they are in front, for example `["com.github.cirruslabs.tart"]` so the key reaches a Tart VM running its own Jumpdeck. Find an app's ID with `osascript -e 'id of app "Tart"'`.
- **`groups`**: a list of groups, each with a `name`, an optional `app` for all its links, an optional `icon` for its heading, and `links`.

Each link:

- **`name`**: the card title, and what the search matches first.
- **`url`**: any URL (`https://…`, `slack://…`), or a file or folder path (`~/…` or `/…`).
- **`app`** (optional): an app name (`"Google Chrome"`), a bundle id (`"com.google.Chrome"`) or a path to a `.app`. The link's `app` wins over the group's, which wins over `defaultApp`.
- **`icon`** (optional): the card's icon, instead of the app's. One of:
  - an image file (PNG, JPEG, HEIC, ICNS, PDF, SVG…), as `~/…`, `/…`, or a path relative to the config folder, e.g. `"icons/nicholas.png"`;
  - an app name, bundle id or `.app` path, to borrow that app's icon, e.g. `"Jira"`;
  - `sf:` and an [SF Symbol](https://developer.apple.com/sf-symbols/) name, e.g. `"sf:person.2.fill"`.

  A group's `icon` (same forms) is shown beside the group's heading.
- **`alias`** (optional): a short code. Type it and press Return to open the link straight away.
- **`keywords`** (optional): extra words the search matches.
- **`match`** (optional): reuse an open tab whose address starts with this instead of the link's `url` (see below).
- **`newTab`** (optional): `true` to always open a new tab.

### Reusing open tabs

For web links that open in Safari, Chrome, Edge, Brave or Vivaldi, Jumpdeck first looks for an open tab whose address starts with the link's `url`, front window first. If it finds one, it brings that tab to the front; otherwise it opens a new tab. Apps like Slack and VS Code already reuse what's open, so this only applies to browsers.

Pages often add to their address as you use them (filters, ids). Matching on the start of the address covers that. When the link's `url` is more specific than the tabs you want to reuse, set `match` to a shorter prefix, e.g. the board's address without its query.

The first time, macOS asks whether Jumpdeck may control the browser. If you decline, Jumpdeck opens new tabs and says so once; change it in System Settings → Privacy & Security → Automation. Because the app is signed without a certificate, macOS may ask again after each rebuild.

Slack: `slack://channel?team=<team id>&id=<channel id>` opens a channel in the desktop app. To find both ids, open the channel in a browser: the address is `app.slack.com/client/<team id>/<channel id>`.

Problems (unknown app, bad URL, invalid JSON) show on the card or in a banner at the top of the launcher.
