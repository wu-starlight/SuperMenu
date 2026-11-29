import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static let showPreferencesNotification = Notification.Name("SuperMenuShowPreferences")

    private let settings = Settings.shared
    private var statusItem: NSStatusItem!
    private var menuManager: MenuManager!
    private var preferencesController: PreferencesWindowController?

    // MARK: 生命周期

    func applicationDidFinishLaunching(_ notification: Notification) {
        settings.ensureItemsDirectory()
        setupMainMenu()
        setupStatusItem()

        menuManager = MenuManager(rootMenu: statusItem.menu!)

        updateStatusItemAppearance()
        registerHotKey()
        refreshLaunchAtLoginState()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSettingsChanged),
            name: Settings.didChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleShowPreferences(_:)),
            name: AppDelegate.showPreferencesNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleLaunchAtLoginChanged(_:)),
            name: Settings.launchAtLoginDidChangeNotification,
            object: nil
        )
    }

    // MARK: 状态栏

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        item.menu = menu
        statusItem = item
    }

    private func updateStatusItemAppearance() {
        guard let button = statusItem.button else { return }

        let customIcon = Bundle.main
            .url(forResource: "MenuBarIconTemplate", withExtension: "pdf")
            .flatMap { NSImage(contentsOf: $0) }
        let symbol = NSImage(
            systemSymbolName: "square.grid.2x2",
            accessibilityDescription: "SuperMenu"
        )
        let icon = customIcon ?? symbol
        icon?.isTemplate = true
        icon?.size = NSSize(width: 18, height: 18)

        switch settings.menuTitleStyle {
        case .iconOnly:
            button.image = icon
            button.title = ""
            button.imagePosition = .imageOnly
        case .textOnly:
            button.image = nil
            button.title = "SuperMenu"
        case .iconAndText:
            button.image = icon
            button.title = "SuperMenu"
            button.imagePosition = .imageLeading
        }
    }

    // MARK: 全局快捷键

    private func registerHotKey() {
        HotKeyManager.shared.onTrigger = { [weak self] in
            self?.showMenuAtCursor()
        }

        let ok = HotKeyManager.shared.register(
            keyCode: settings.hotKeyCode,
            modifiers: settings.hotKeyModifiers
        )
        if !ok {
            NSLog("SuperMenu: 全局快捷键注册失败，可能已被其他应用占用")
        }
    }

    /// 在鼠标当前位置弹出主菜单。
    func showMenuAtCursor() {
        NSApp.activate(ignoringOtherApps: true)
        guard let menu = statusItem.menu else { return }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    // MARK: 设置窗口

    @objc private func handleShowPreferences(_ note: Notification) {
        showPreferencesWindow()
    }

    private func showPreferencesWindow() {
        if preferencesController == nil {
            preferencesController = PreferencesWindowController()
        }
        NSApp.activate(ignoringOtherApps: true)
        preferencesController?.showWindow(nil)
        preferencesController?.window?.makeKeyAndOrderFront(nil)
    }

    // MARK: 设置变化

    @objc private func handleSettingsChanged() {
        updateStatusItemAppearance()
        registerHotKey()
    }

    @objc private func handleLaunchAtLoginChanged(_ note: Notification) {
        applyLaunchAtLoginState()
    }

    // MARK: 开机自启

    /// 仅在用户明确改动「开机自启」时调用。
    private func applyLaunchAtLoginState() {
        let wantEnabled = settings.launchAtLogin
        let service = SMAppService.mainApp

        do {
            if wantEnabled {
                if service.status != .enabled {
                    try service.register()
                }
            } else {
                if service.status == .enabled {
                    try service.unregister()
                }
            }
        } catch {
            NSLog("SuperMenu: 开机自启设置失败: \(error.localizedDescription)")
        }

        // 以系统真实状态回写，避免过期的 Bool 之后被再次当成「用户意图」。
        settings.reconcileLaunchAtLogin(service.status == .enabled)
    }

    /// 启动时只把系统真实状态同步进设置，不主动注册/注销。
    private func refreshLaunchAtLoginState() {
        settings.reconcileLaunchAtLogin(SMAppService.mainApp.status == .enabled)
    }

    // MARK: 最小主菜单（让 ⌘Q / ⌘W 在有窗口时可用）

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)

        let appMenu = NSMenu()
        appMenu.addItem(
            NSMenuItem(
                title: "关于 SuperMenu",
                action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                keyEquivalent: ""
            )
        )
        appMenu.addItem(.separator())
        appMenu.addItem(
            NSMenuItem(
                title: "退出 SuperMenu",
                action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q"
            )
        )
        appMenuItem.submenu = appMenu

        NSApp.mainMenu = mainMenu
    }
}
