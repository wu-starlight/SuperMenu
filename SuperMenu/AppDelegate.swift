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

        menuManager = MenuManager(fileMenu: NSMenu(), otherMenu: NSMenu())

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

        if let button = item.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        statusItem = item
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp
            || (event?.modifierFlags.contains(.control) ?? false)

        let menu = isRightClick ? menuManager.otherMenu : menuManager.fileMenu
        popUpMenu(menu, below: sender)
    }

    /// 把菜单锚定在状态栏图标正下方，而不是鼠标位置——
    /// 点击图标时鼠标就在菜单栏上，用鼠标位置会把菜单盖到菜单栏上。
    private func popUpMenu(_ menu: NSMenu, below button: NSStatusBarButton) {
        NSApp.activate(ignoringOtherApps: true)
        guard let window = button.window else { return }

        let buttonInWindow = button.convert(button.bounds, to: nil)
        let buttonOnScreen = window.convertToScreen(buttonInWindow)

        // 状态栏窗口占满整个菜单栏高度，而按钮在其中上下各内缩几个点。
        // 因此 y 取窗口底边（= 菜单栏底边），而不是按钮底边；再留 1pt 间隙。
        let origin = NSPoint(x: buttonOnScreen.minX, y: window.frame.minY - 1)
        menu.popUp(positioning: nil, at: origin, in: nil)
    }

    private func popUpMenuAtCursor(_ menu: NSMenu) {
        NSApp.activate(ignoringOtherApps: true)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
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
        // 菜单栏图标按 22pt 渲染（QQ / 微信等第三方图标通常就是这个尺寸）。
        // 用 min(厚度, 22) 兼顾旧系统 24pt 的菜单栏，避免图标被裁掉。
        let side = min(NSStatusBar.system.thickness, 22)
        icon?.size = NSSize(width: side, height: side)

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

    /// 快捷键触发时，在鼠标当前位置弹出文件列表。
    func showMenuAtCursor() {
        popUpMenuAtCursor(menuManager.fileMenu)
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
                title: String(localized: "menu.about"),
                action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                keyEquivalent: ""
            )
        )
        appMenu.addItem(.separator())
        appMenu.addItem(
            NSMenuItem(
                title: String(localized: "menu.quitApp"),
                action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q"
            )
        )
        appMenuItem.submenu = appMenu

        NSApp.mainMenu = mainMenu
    }
}
