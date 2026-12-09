import AppKit
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let model = Model()
    var panel: Panel!
    var statusItem: NSStatusItem!
    var openItem: NSMenuItem!
    var loginItem: NSMenuItem!
    var hotKey: HotKey?
    var hotKeySpec: HotKeySpec?
    /// While one of these apps is in front, the hotkey is unregistered so the key reaches that app.
    var disabledApps = Set<String>()
    var loadedModificationDate: Date?
    /// `columns` from the config as last applied; changing it in the config resizes the panel to fit.
    var configColumns: Int?
    /// Whether the panel has a position to return to, so `show()` doesn't re-centre it.
    var hasSavedFrame = false
    /// Browsers we have already told the user Jumpdeck may not control, this run.
    var warnedNotAllowed = Set<String>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        buildMainMenu()
        buildStatusItem()
        buildPanel()
        installKeyMonitor()
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.applyHotKey() }
        model.onOpen = { [weak self] entry in self?.open(entry) }
        reload(force: true)
    }

    /// Opening the app again (Finder, Spotlight, Dock) while it is running shows the panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return false
    }

    // MARK: Config

    func reload(force: Bool = false) {
        do {
            try ConfigStore.ensureExists()
            let modified = ConfigStore.modificationDate()
            guard force || modified != loadedModificationDate else { return }
            let config = try ConfigStore.load()
            loadedModificationDate = modified
            model.entries = ConfigStore.entries(from: config)
            applyConfigColumns(max(1, min(6, config.columns ?? 3)))
            let iconProblems = ConfigStore.groupIconProblems(in: config)
            model.error = iconProblems.isEmpty ? nil : iconProblems.joined(separator: "\n")
            disabledApps = Set(config.disabledApps ?? [])
            registerHotKey(config.hotkey ?? ConfigStore.defaultHotkey)
        } catch {
            loadedModificationDate = nil // retry on next open
            model.error = "\(ConfigStore.url.path): \(ConfigStore.describe(error))"
            if hotKeySpec == nil { registerHotKey(ConfigStore.defaultHotkey) }
        }
    }

    /// Sizes the panel for `columns` on first launch and whenever the config value changes,
    /// but leaves a saved size alone at startup.
    func applyConfigColumns(_ columns: Int) {
        guard columns != configColumns else { return }
        let firstLoad = configColumns == nil
        configColumns = columns
        if firstLoad && hasSavedFrame { return }
        let height = panel.contentView?.bounds.height ?? 480
        panel.setContentSize(NSSize(width: Self.width(columns: columns), height: height))
        updateColumns()
    }

    func registerHotKey(_ text: String) {
        guard let spec = HotKeySpec(text) else {
            model.error = "Unknown hotkey \"\(text)\". Example: \"ctrl+opt+l\"."
            if hotKeySpec == nil, text != ConfigStore.defaultHotkey { registerHotKey(ConfigStore.defaultHotkey) }
            return
        }
        if spec != hotKeySpec {
            hotKey = nil
            hotKeySpec = spec
            model.hotkeyDisplay = spec.display
            openItem.title = "Open Jumpdeck   \(spec.display)"
        }
        applyHotKey()
    }

    /// Registers the hotkey, or unregisters it while an app in `disabledApps` is in front.
    func applyHotKey() {
        guard let spec = hotKeySpec else { return }
        if let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, disabledApps.contains(front) {
            hotKey = nil
            return
        }
        guard hotKey == nil else { return }
        hotKey = HotKey(spec) { [weak self] in self?.toggle() }
        if hotKey == nil { model.error = "Could not register the hotkey \(spec.display); another app may own it." }
    }

    // MARK: Panel

    func buildPanel() {
        panel = Panel(
            contentRect: NSRect(x: 0, y: 0, width: 748, height: 480),
            styleMask: [.titled, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.isMovableByWindowBackground = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        let hosting = NSHostingController(rootView: LauncherView(model: model))
        hosting.sizingOptions = [.minSize] // the window's size is the user's, not the view's
        panel.contentViewController = hosting
        // Size and position persist across opens and restarts; macOS saves them on every move or resize.
        hasSavedFrame = panel.setFrameUsingName("Jumpdeck")
        panel.setFrameAutosaveName("Jumpdeck")
        updateColumns()
    }

    /// As many cards per row as fit the panel's current width.
    func updateColumns() {
        let width = panel.contentView?.bounds.width ?? Self.width(columns: 3)
        let columns = max(1, Int((width - 20) / Self.columnWidth))
        if columns != model.columns { model.columns = columns }
    }

    static let columnWidth: CGFloat = 240
    static func width(columns: Int) -> CGFloat { CGFloat(columns) * columnWidth + 28 }

    func windowDidResize(_ notification: Notification) {
        updateColumns()
    }

    func toggle() {
        if panel.isVisible && panel.isKeyWindow { dismiss() } else { show() }
    }

    func show() {
        reload()
        model.query = ""
        model.selection = 0
        panel.layoutIfNeeded()
        let mouse = NSEvent.mouseLocation
        let onScreen = NSScreen.screens.contains { $0.visibleFrame.intersects(panel.frame) }
        if !hasSavedFrame || !onScreen,
           let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main {
            let f = screen.visibleFrame
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: f.midX - size.width / 2, y: f.minY + f.height * 0.6 - size.height / 2))
            hasSavedFrame = true
        }
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        model.focusTick += 1
    }

    /// Hide and give focus back to the previous app.
    func dismiss() {
        panel.orderOut(nil)
        NSApp.hide(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        panel.orderOut(nil)
    }

    func installKeyMonitor() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.panel else { return event }
            let cmd = event.modifierFlags.contains(.command)
            switch Int(event.keyCode) {
            case kVK_Escape:
                if self.model.query.isEmpty { self.dismiss() } else { self.model.query = "" }
            case kVK_Return, kVK_ANSI_KeypadEnter: self.model.openSelected()
            case kVK_DownArrow: self.model.move(rows: 1)
            case kVK_UpArrow: self.model.move(rows: -1)
            case kVK_RightArrow: self.model.move(by: 1)
            case kVK_LeftArrow: self.model.move(by: -1)
            case kVK_Tab: self.model.move(by: event.modifierFlags.contains(.shift) ? -1 : 1)
            case kVK_ANSI_Comma where cmd: self.editConfig()
            case kVK_ANSI_W where cmd: self.dismiss()
            case kVK_ANSI_R where cmd: self.reload(force: true)
            default: return event
            }
            return nil
        }
    }

    // MARK: Opening links

    func open(_ entry: Entry) {
        guard let url = entry.target, entry.problem == nil else {
            NSSound.beep()
            return
        }
        panel.orderOut(nil)
        if let prefix = entry.tabPrefix, let browser = entry.browser {
            switch BrowserTabs.focus(prefix: prefix, browser: browser.kind, bundleID: browser.bundleID) {
            case .focused:
                return
            case .notFound:
                break
            case .notAllowed:
                if warnedNotAllowed.insert(browser.bundleID).inserted {
                    let name = entry.appURL?.deletingPathExtension().lastPathComponent ?? "the browser"
                    DispatchQueue.main.async {
                        NSApp.activate()
                        let alert = NSAlert()
                        alert.messageText = "Jumpdeck can't switch to open \(name) tabs"
                        alert.informativeText = "It opened a new tab instead. To reuse open tabs, allow Jumpdeck under \(name) in System Settings → Privacy & Security → Automation."
                        alert.runModal()
                    }
                }
            }
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        let completion: (NSRunningApplication?, Error?) -> Void = { _, error in
            guard let error else { return }
            DispatchQueue.main.async {
                NSApp.activate()
                let alert = NSAlert(error: error)
                alert.messageText = "Could not open \(entry.name)"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
        if let app = entry.appURL {
            NSWorkspace.shared.open([url], withApplicationAt: app, configuration: configuration, completionHandler: completion)
        } else {
            NSWorkspace.shared.open(url, configuration: configuration, completionHandler: completion)
        }
    }

    // MARK: Menus

    func buildMainMenu() {
        // Needed so ⌘C, ⌘V, ⌘A and undo work in the search field.
        let main = NSMenu()
        let appItem = NSMenuItem()
        appItem.submenu = NSMenu()
        main.addItem(appItem)
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }

    func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "link", accessibilityDescription: "Jumpdeck")
        let menu = NSMenu()
        menu.delegate = self
        openItem = menu.addItem(withTitle: "Open Jumpdeck", action: #selector(showFromMenu), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Edit Config…", action: #selector(editConfig), keyEquivalent: "")
        menu.addItem(withTitle: "Show Config File in Finder", action: #selector(revealConfig), keyEquivalent: "")
        menu.addItem(withTitle: "Reload", action: #selector(reloadFromMenu), keyEquivalent: "")
        loginItem = menu.addItem(withTitle: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Jumpdeck", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) { item.target = self }
        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc func showFromMenu() { show() }

    @objc func reloadFromMenu() { reload(force: true) }

    @objc func editConfig() {
        try? ConfigStore.ensureExists()
        let url = ConfigStore.resolvedURL
        panel.orderOut(nil)
        if NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
            NSWorkspace.shared.open(url)
        } else if let textEdit = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.TextEdit") {
            NSWorkspace.shared.open([url], withApplicationAt: textEdit, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    @objc func revealConfig() {
        try? ConfigStore.ensureExists()
        NSWorkspace.shared.activateFileViewerSelecting([ConfigStore.resolvedURL])
    }

    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
