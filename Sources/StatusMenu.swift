import AppKit
import ServiceManagement

/// Text in the language macOS chose for the app (Resources/*.lproj). The key is the English text.
private func localized(_ text: String) -> String {
    Bundle.main.localizedString(forKey: text, value: nil, table: nil)
}

/// Menu bar icon and its menu. The menu is rebuilt each time it opens so it always shows current state.
final class StatusMenu: NSObject, NSMenuDelegate {
    private static let autosaveName = "NotchFit"
    private let item: NSStatusItem
    private let settings: Settings
    private let onChange: (String) -> Void

    init(settings: Settings, onChange: @escaping (String) -> Void) {
        self.settings = settings
        self.onChange = onChange
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = Self.autosaveName
        super.init()
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "menubar.rectangle", accessibilityDescription: "NotchFit")
            button.image?.isTemplate = true
        }
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        menu.addItem(toggle("Enabled", settings.enabled) { [unowned self] in
            settings.enabled.toggle(); onChange("enabled=\(settings.enabled)")
        })
        menu.addItem(toggle("Fit Wallpaper Below Menu Bar", settings.fitBelowMenuBar) { [unowned self] in
            settings.fitBelowMenuBar.toggle(); onChange("fitBelowMenuBar=\(settings.fitBelowMenuBar)")
        })

        let colorMenu = NSMenu()
        colorMenu.addItem(toggle("Black", settings.barColorMode == .black) { [unowned self] in
            settings.barColorMode = .black; onChange("barColor=black")
        })
        colorMenu.addItem(toggle("Wallpaper Fill Color (System Settings)", settings.barColorMode == .followFill) { [unowned self] in
            settings.barColorMode = .followFill; onChange("barColor=followFill")
        })
        menu.addItem(submenu("Menu Bar Color", colorMenu))

        menu.addItem(toggle("Rounded Corners", settings.roundCorners) { [unowned self] in
            settings.roundCorners.toggle(); onChange("roundCorners=\(settings.roundCorners)")
        })

        let screensMenu = NSMenu()
        screensMenu.addItem(toggle("MacBook Screen Only", settings.displayScope == .builtInOnly) { [unowned self] in
            settings.displayScope = .builtInOnly; onChange("displayScope=builtInOnly")
        })
        screensMenu.addItem(toggle("All Screens", settings.displayScope == .all) { [unowned self] in
            settings.displayScope = .all; onChange("displayScope=all")
        })
        menu.addItem(submenu("Screens", screensMenu))

        menu.addItem(.separator())
        menu.addItem(toggle("Launch at Login", SMAppService.mainApp.status == .enabled) {
            do {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                } else {
                    try SMAppService.mainApp.register()
                }
                Log.info("login item status: \(SMAppService.mainApp.status.rawValue)")
            } catch {
                Log.error("login item change failed: \(error)")
                let alert = NSAlert()
                alert.messageText = localized("Couldn't change Launch at Login")
                alert.informativeText = error.localizedDescription + "\n\n"
                    + localized("You can add NotchFit yourself in System Settings > General > Login Items & Extensions.")
                alert.runModal()
            }
        })

        menu.addItem(.separator())
        let quit = NSMenuItem(title: localized("Quit NotchFit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
    }

    // MARK: - Helpers

    private final class Action: NSObject {
        let run: () -> Void
        init(_ run: @escaping () -> Void) { self.run = run }
        @objc func fire(_ sender: Any?) { run() }
    }

    private func toggle(_ title: String, _ on: Bool, _ run: @escaping () -> Void) -> NSMenuItem {
        let action = Action(run)
        let mi = NSMenuItem(title: localized(title), action: #selector(Action.fire(_:)), keyEquivalent: "")
        mi.target = action
        mi.representedObject = action   // keeps the target alive as long as the item
        mi.state = on ? .on : .off
        return mi
    }

    private func submenu(_ title: String, _ menu: NSMenu) -> NSMenuItem {
        let mi = NSMenuItem(title: localized(title), action: nil, keyEquivalent: "")
        mi.submenu = menu
        return mi
    }
}
