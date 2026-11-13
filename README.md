# Links

A small macOS launcher. Press a global shortcut, type a few letters, press Return, and the link opens in the app you chose for it (Safari, Chrome, Slack, VS Code, …).

## Build and install

```sh
./build.sh            # builds, installs to ~/Applications/Links.app and starts it
./build.sh --no-install
```

Needs the Xcode command-line tools (`swiftc`), macOS 14 or later. The app lives in the menu bar (link icon) and has no Dock icon. Turn on **Open at Login** from that menu.

## Using it

| Key | Action |
| --- | --- |
| `⌃⌥L` (configurable) | show / hide |
| type | filter by name, alias, group, host, keywords |
| `↩` | open the selected card |
| arrows, `⇥` | move the selection |
| `esc` | clear the search, then close |
| `⌘,` | edit the links file |
| `⌘R` | reload the links file |

Clicking a card opens it too. Give a link an `alias` (e.g. `b`) and `b` `↩` opens it straight away.

## Links file

`links.json` in this repo, plain JSON. The app reads `~/.config/links/links.json`, which `build.sh` turns into a symlink to the repo copy. If there's no `links.json` in the repo yet, `build.sh` moves the existing `~/.config` file in. On a fresh machine with neither, the app creates `~/.config/links/links.json` with examples, and the next `./build.sh` moves it into the repo. The launcher re-reads the file each time it opens, so just save and press the shortcut.

```json
{
  "hotkey": "ctrl+opt+l",
  "defaultApp": "Safari",
  "columns": 3,
  "groups": [
    {
      "name": "Delivery",
      "app": "Google Chrome",
      "links": [
        { "name": "Board", "url": "https://dev.azure.com/…", "alias": "b" },
        { "name": "Funnel query", "url": "https://adb-….azuredatabricks.net/…", "alias": "q" },
        { "name": "Team channel", "url": "slack://channel?team=T…&id=C…", "app": "Slack" },
        { "name": "Repo in VS Code", "url": "~/work/code/some-repo", "app": "Visual Studio Code" },
        { "name": "Repo on the web", "url": "https://dev.azure.com/…/_git/…", "app": "Safari", "keywords": ["git"] }
      ]
    }
  ]
}
```

Top level:

- **`hotkey`**: the global shortcut. Modifiers `cmd`, `opt`, `ctrl`, `shift`, joined with `+`; keys `a`–`z`, `0`–`9`, `space`, `return`, `tab`, `f1`–`f19` and punctuation. Default `ctrl+opt+l`.
- **`defaultApp`**: the app for links whose link and group name none. Leave it out to use the system default for each link.
- **`columns`**: cards per row, 1–6. Default 3.
- **`groups`**: a list of groups, each with a `name`, an optional `app` for all its links, and `links`.

Each link:

- **`name`**: the card title, and what the search matches first.
- **`url`**: any URL (`https://…`, `slack://…`), or a file or folder path (`~/…` or `/…`).
- **`app`** (optional): an app name (`"Google Chrome"`), a bundle id (`"com.google.Chrome"`) or a path to a `.app`. The link's `app` wins over the group's, which wins over `defaultApp`.
- **`alias`** (optional): a short code. Type it and press Return to open the link straight away.
- **`keywords`** (optional): extra words the search matches.

Slack: `slack://channel?team=<team id>&id=<channel id>` opens a channel in the desktop app. To find both ids, open the channel in a browser: the address is `app.slack.com/client/<team id>/<channel id>`.

Problems (unknown app, bad URL, invalid JSON) show on the card or in a banner at the top of the launcher.
