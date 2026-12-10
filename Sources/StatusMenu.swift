import AppKit
import ServiceManagement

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

    /// Shows the same menu at the mouse pointer. Used when the app is opened again while running, so the
    /// menu stays reachable even if the icon is hidden (menu bar managers, notch, crowded menu bar).
    func popUpAtMouse() {
        guard let menu = item.menu else { return }
        Log.info("menu opened from re-launch")
        NSApp.activate()
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        menu.addItem(toggle("啟用", settings.enabled) { [unowned self] in
            settings.enabled.toggle(); onChange("enabled=\(settings.enabled)")
        })
        menu.addItem(toggle("桌面圖片符合選單列下緣", settings.fitBelowMenuBar) { [unowned self] in
            settings.fitBelowMenuBar.toggle(); onChange("fitBelowMenuBar=\(settings.fitBelowMenuBar)")
        })

        let colorMenu = NSMenu()
        colorMenu.addItem(toggle("黑色", settings.barColorMode == .black) { [unowned self] in
            settings.barColorMode = .black; onChange("barColor=black")
        })
        colorMenu.addItem(toggle("跟隨系統設定的填充色", settings.barColorMode == .followFill) { [unowned self] in
            settings.barColorMode = .followFill; onChange("barColor=followFill")
        })
        let colorItem = NSMenuItem(title: "頂端色條顏色", action: nil, keyEquivalent: "")
        colorItem.submenu = colorMenu
        menu.addItem(colorItem)

        menu.addItem(toggle("圓角", settings.roundCorners) { [unowned self] in
            settings.roundCorners.toggle(); onChange("roundCorners=\(settings.roundCorners)")
        })

        let screensMenu = NSMenu()
        for screen in NSScreen.screens {
            guard let id = Screens.displayID(screen), let uuid = Screens.uuid(id) else { continue }
            let on = !settings.disabledDisplays.contains(uuid)
            screensMenu.addItem(toggle(screen.localizedName, on) { [unowned self] in
                var d = settings.disabledDisplays
                if on { d.insert(uuid) } else { d.remove(uuid) }
                settings.disabledDisplays = d
                onChange("display \(screen.localizedName) enabled=\(!on)")
            })
        }
        let screensItem = NSMenuItem(title: "螢幕", action: nil, keyEquivalent: "")
        screensItem.submenu = screensMenu
        menu.addItem(screensItem)

        menu.addItem(toggle("登入時自動啟動", SMAppService.mainApp.status == .enabled) {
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
                alert.messageText = "無法變更登入時自動啟動"
                alert.informativeText = "\(error.localizedDescription)\n\n可以到「系統設定 > 一般 > 登入項目與延伸功能」手動加入 NotchFit。"
                alert.runModal()
            }
        })

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "結束 NotchFit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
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
        let mi = NSMenuItem(title: title, action: #selector(Action.fire(_:)), keyEquivalent: "")
        mi.target = action
        mi.representedObject = action   // keeps the target alive as long as the item
        mi.state = on ? .on : .off
        return mi
    }
}
