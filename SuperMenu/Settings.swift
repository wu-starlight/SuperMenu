import Foundation

// MARK: - 排序方式

enum SortMode: Int, CaseIterable {
    case foldersFirst = 0
    case foldersLast
    case nameOnly

    var localizedName: String {
        switch self {
        case .foldersFirst: return String(localized: "sort.foldersFirst")
        case .foldersLast:  return String(localized: "sort.foldersLast")
        case .nameOnly:     return String(localized: "sort.nameOnly")
        }
    }
}

// MARK: - 终端

enum TerminalApp: Int, CaseIterable {
    case terminal = 0
    case iTerm
    case custom

    var localizedName: String {
        switch self {
        case .terminal: return String(localized: "terminal.system")
        case .iTerm:    return "iTerm"
        case .custom:   return String(localized: "terminal.custom")
        }
    }
}

// MARK: - 菜单栏标题样式

enum MenuTitleStyle: Int, CaseIterable {
    case iconOnly = 0
    case textOnly
    case iconAndText

    var localizedName: String {
        switch self {
        case .iconOnly:     return String(localized: "titleStyle.icon")
        case .textOnly:     return String(localized: "titleStyle.text")
        case .iconAndText:  return String(localized: "titleStyle.iconAndText")
        }
    }
}

// MARK: - 图标大小

enum IconSize: Int, CaseIterable {
    case small = 16
    case large = 32

    var localizedName: String {
        self == .small
            ? String(localized: "iconSize.small")
            : String(localized: "iconSize.large")
    }
}

// MARK: - 鼠标点击触发的操作

enum ClickAction {
    case copyPath
    case terminal
}

// MARK: - 偏好设置

/// 全部偏好都存放在 UserDefaults。任何一次 set 都会立即持久化并广播
/// `didChangeNotification`，由 AppDelegate 负责刷新状态栏图标、重新注册快捷键等。
final class Settings {
    static let shared = Settings()

    static let didChangeNotification = Notification.Name("SuperMenuSettingsDidChange")

    /// 只在「开机自启」这一项被用户改动时广播，避免每次任意设置变化都去碰 SMAppService。
    static let launchAtLoginDidChangeNotification =
        Notification.Name("SuperMenuLaunchAtLoginDidChange")

    /// 默认快捷键：⌃⌥M —— Carbon keyCode 46 = m，controlKey(4096) | optionKey(2048)。
    static let defaultHotKeyCode: UInt32 = 46
    static let defaultHotKeyModifiers: UInt32 = 4096 | 2048

    /// 默认「复制完整路径」= ⌘ + 鼠标左键（cmdKey = 256）。
    static let defaultCopyPathModifiers: UInt32 = 256

    /// 默认「在终端中打开」= ⌥ + 鼠标左键（optionKey = 2048）。
    static let defaultTerminalModifiers: UInt32 = 2048

    private let defaults: UserDefaults

    private enum Key {
        static let showHiddenFiles    = "showHiddenFiles"
        static let sortMode           = "sortMode"
        static let terminal           = "terminal"
        static let customTerminalPath = "customTerminalPath"
        static let iconSize           = "iconSize"
        static let menuTitleStyle     = "menuTitleStyle"
        static let launchAtLogin      = "launchAtLogin"
        static let hotKeyCode         = "hotKeyCode"
        static let hotKeyModifiers    = "hotKeyModifiers"
        static let copyPathModifiers  = "copyPathModifiers"
        static let terminalModifiers  = "terminalModifiers"
    }

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.showHiddenFiles:    false,
            Key.sortMode:           SortMode.foldersFirst.rawValue,
            Key.terminal:           TerminalApp.terminal.rawValue,
            Key.iconSize:           IconSize.small.rawValue,
            Key.menuTitleStyle:     MenuTitleStyle.iconOnly.rawValue,
            Key.launchAtLogin:      false,
            Key.hotKeyCode:         Int(Settings.defaultHotKeyCode),
            Key.hotKeyModifiers:    Int(Settings.defaultHotKeyModifiers),
            Key.copyPathModifiers:  Int(Settings.defaultCopyPathModifiers),
            Key.terminalModifiers:  Int(Settings.defaultTerminalModifiers)
        ])
    }

    private func changed() {
        NotificationCenter.default.post(name: Settings.didChangeNotification, object: self)
    }

    var showHiddenFiles: Bool {
        get { defaults.bool(forKey: Key.showHiddenFiles) }
        set { defaults.set(newValue, forKey: Key.showHiddenFiles); changed() }
    }

    var sortMode: SortMode {
        get { SortMode(rawValue: defaults.integer(forKey: Key.sortMode)) ?? .foldersFirst }
        set { defaults.set(newValue.rawValue, forKey: Key.sortMode); changed() }
    }

    var terminal: TerminalApp {
        get { TerminalApp(rawValue: defaults.integer(forKey: Key.terminal)) ?? .terminal }
        set { defaults.set(newValue.rawValue, forKey: Key.terminal); changed() }
    }

    var customTerminalPath: String? {
        get { defaults.string(forKey: Key.customTerminalPath) }
        set { defaults.set(newValue, forKey: Key.customTerminalPath); changed() }
    }

    var iconSize: IconSize {
        get { IconSize(rawValue: defaults.integer(forKey: Key.iconSize)) ?? .small }
        set { defaults.set(newValue.rawValue, forKey: Key.iconSize); changed() }
    }

    var menuTitleStyle: MenuTitleStyle {
        get { MenuTitleStyle(rawValue: defaults.integer(forKey: Key.menuTitleStyle)) ?? .iconOnly }
        set { defaults.set(newValue.rawValue, forKey: Key.menuTitleStyle); changed() }
    }

    var launchAtLogin: Bool {
        get { defaults.bool(forKey: Key.launchAtLogin) }
        set {
            defaults.set(newValue, forKey: Key.launchAtLogin)
            changed()
            NotificationCenter.default.post(
                name: Settings.launchAtLoginDidChangeNotification,
                object: self
            )
        }
    }

    /// 由 AppDelegate 依据 `SMAppService` 的真实状态回写，不广播通知，
    /// 避免「回写 → 通知 → 再次应用」的循环。
    func reconcileLaunchAtLogin(_ enabled: Bool) {
        guard defaults.bool(forKey: Key.launchAtLogin) != enabled else { return }
        defaults.set(enabled, forKey: Key.launchAtLogin)
        changed()
    }

    var hotKeyCode: UInt32 {
        get { UInt32(defaults.integer(forKey: Key.hotKeyCode)) }
        set { defaults.set(Int(newValue), forKey: Key.hotKeyCode); changed() }
    }

    var hotKeyModifiers: UInt32 {
        get { UInt32(defaults.integer(forKey: Key.hotKeyModifiers)) }
        set { defaults.set(Int(newValue), forKey: Key.hotKeyModifiers); changed() }
    }

    /// 「复制完整路径」的鼠标修饰键（Carbon 位）。
    var copyPathModifiers: UInt32 {
        get { UInt32(defaults.integer(forKey: Key.copyPathModifiers)) }
        set { defaults.set(Int(newValue), forKey: Key.copyPathModifiers); changed() }
    }

    /// 「在终端中打开」的鼠标修饰键（Carbon 位）。
    var terminalModifiers: UInt32 {
        get { UInt32(defaults.integer(forKey: Key.terminalModifiers)) }
        set { defaults.set(Int(newValue), forKey: Key.terminalModifiers); changed() }
    }

    /// 一次性写入快捷键的键码和修饰键，只广播一次变更（避免重新注册两次）。
    func setHotKey(code: UInt32, modifiers: UInt32) {
        defaults.set(Int(code), forKey: Key.hotKeyCode)
        defaults.set(Int(modifiers), forKey: Key.hotKeyModifiers)
        changed()
    }

    /// 一次性写入终端类型与自定义路径，只广播一次变更。
    func setTerminal(_ terminal: TerminalApp, customPath: String?) {
        defaults.set(terminal.rawValue, forKey: Key.terminal)
        defaults.set(customPath, forKey: Key.customTerminalPath)
        changed()
    }

    // MARK: 目录

    /// `~/Library/Application Support/SuperMenu/Items`
    var itemsDirectory: URL {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("SuperMenu/Items", isDirectory: true)
    }

    func ensureItemsDirectory() {
        let url = itemsDirectory
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }
}

extension Settings {
    /// 根据当前按住的修饰键判断应该执行哪个点击操作。
    /// 只有与设置完全一致时才触发，避免普通点击误判。
    func clickAction(for carbonModifiers: UInt32) -> ClickAction? {
        guard carbonModifiers != 0 else { return nil }
        if carbonModifiers == copyPathModifiers { return .copyPath }
        if carbonModifiers == terminalModifiers { return .terminal }
        return nil
    }
}
