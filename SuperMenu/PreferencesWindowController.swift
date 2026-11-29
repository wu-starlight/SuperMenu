import AppKit
import UniformTypeIdentifiers

/// 用纯 AppKit 手工搭的设置窗口。任何控件一改就立刻写入 `Settings`，
/// 由 AppDelegate 观察通知后即时生效，没有「确定 / 应用」按钮。
@MainActor
final class PreferencesWindowController: NSWindowController {
    private let settings = Settings.shared

    private var shortcutView: ShortcutRecorderView!
    private var hotKeyStatusLabel: NSTextField!
    private var terminalPopup: NSPopUpButton!
    private var customTerminalButton: NSButton!
    private var customTerminalLabel: NSTextField!

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 680),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "SuperMenu 设置"
        window.isReleasedWhenClosed = false
        window.center()

        self.init(window: window)
        buildUI()
    }

    // MARK: - 界面

    private func buildUI() {
        guard let content = window?.contentView else { return }

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -22),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 20)
        ])

        // 显示
        stack.addArrangedSubview(section("显示"))
        let hiddenCheckbox = NSButton(
            checkboxWithTitle: "显示隐藏文件",
            target: self,
            action: #selector(toggleHiddenFiles(_:))
        )
        hiddenCheckbox.state = settings.showHiddenFiles ? .on : .off
        stack.addArrangedSubview(hiddenCheckbox)

        // 图标大小
        stack.addArrangedSubview(section("图标大小"))
        stack.addArrangedSubview(radioRow(
            [
                (IconSize.small.localizedName, IconSize.small.rawValue),
                (IconSize.large.localizedName, IconSize.large.rawValue)
            ],
            selected: settings.iconSize.rawValue,
            action: #selector(iconSizeChanged(_:))
        ))

        // 菜单栏标题
        stack.addArrangedSubview(section("菜单栏标题"))
        stack.addArrangedSubview(radioRow(
            [
                (MenuTitleStyle.iconOnly.localizedName, MenuTitleStyle.iconOnly.rawValue),
                (MenuTitleStyle.textOnly.localizedName, MenuTitleStyle.textOnly.rawValue),
                (MenuTitleStyle.iconAndText.localizedName, MenuTitleStyle.iconAndText.rawValue)
            ],
            selected: settings.menuTitleStyle.rawValue,
            action: #selector(titleStyleChanged(_:))
        ))

        // 排序
        stack.addArrangedSubview(section("排序"))
        stack.addArrangedSubview(radioRow(
            [
                (SortMode.foldersFirst.localizedName, SortMode.foldersFirst.rawValue),
                (SortMode.foldersLast.localizedName, SortMode.foldersLast.rawValue),
                (SortMode.nameOnly.localizedName, SortMode.nameOnly.rawValue)
            ],
            selected: settings.sortMode.rawValue,
            action: #selector(sortModeChanged(_:))
        ))

        // 终端
        stack.addArrangedSubview(section("终端"))
        terminalPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        terminalPopup.addItems(withTitles: TerminalApp.allCases.map { $0.localizedName })
        terminalPopup.selectItem(at: settings.terminal.rawValue)
        terminalPopup.target = self
        terminalPopup.action = #selector(terminalChanged(_:))
        stack.addArrangedSubview(terminalPopup)

        customTerminalLabel = NSTextField(labelWithString: "")
        customTerminalLabel.lineBreakMode = .byTruncatingMiddle
        customTerminalLabel.textColor = .secondaryLabelColor
        customTerminalLabel.font = .systemFont(ofSize: 11)
        stack.addArrangedSubview(customTerminalLabel)

        customTerminalButton = NSButton(
            title: "选择自定义终端…",
            target: self,
            action: #selector(chooseCustomTerminal(_:))
        )
        customTerminalButton.bezelStyle = .rounded
        stack.addArrangedSubview(customTerminalButton)

        // 全局快捷键
        stack.addArrangedSubview(section("全局快捷键"))
        let shortcutRow = NSStackView()
        shortcutRow.orientation = .horizontal
        shortcutRow.spacing = 10

        shortcutView = ShortcutRecorderView()
        shortcutView.keyCode = settings.hotKeyCode
        shortcutView.carbonModifiers = settings.hotKeyModifiers
        shortcutView.onChange = { [weak self] code, modifiers in
            self?.applyShortcut(code: code, modifiers: modifiers)
        }
        shortcutView.translatesAutoresizingMaskIntoConstraints = false
        shortcutView.widthAnchor.constraint(equalToConstant: 150).isActive = true
        shortcutView.heightAnchor.constraint(equalToConstant: 26).isActive = true

        let restoreButton = NSButton(
            title: "恢复默认",
            target: self,
            action: #selector(restoreDefaultShortcut(_:))
        )
        restoreButton.bezelStyle = .rounded
        shortcutRow.addArrangedSubview(shortcutView)
        shortcutRow.addArrangedSubview(restoreButton)
        stack.addArrangedSubview(shortcutRow)

        hotKeyStatusLabel = NSTextField(labelWithString: "")
        hotKeyStatusLabel.font = .systemFont(ofSize: 11)
        stack.addArrangedSubview(hotKeyStatusLabel)

        // 启动
        stack.addArrangedSubview(section("启动"))
        let launchCheckbox = NSButton(
            checkboxWithTitle: "开机时自动启动",
            target: self,
            action: #selector(toggleLaunchAtLogin(_:))
        )
        launchCheckbox.state = settings.launchAtLogin ? .on : .off
        stack.addArrangedSubview(launchCheckbox)

        // 底部
        let openButton = NSButton(
            title: "打开配置文件夹",
            target: self,
            action: #selector(openItemsFolder(_:))
        )
        openButton.bezelStyle = .rounded
        stack.addArrangedSubview(openButton)

        updateCustomTerminalUI()
        refreshHotKeyStatus()
    }

    private func section(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = .boldSystemFont(ofSize: 12)
        label.textColor = .secondaryLabelColor
        return label
    }

    private func radioRow(
        _ items: [(String, Int)],
        selected: Int,
        action: Selector
    ) -> NSStackView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 18

        for (title, tag) in items {
            let button = NSButton(radioButtonWithTitle: title, target: self, action: action)
            button.tag = tag
            button.state = tag == selected ? .on : .off
            row.addArrangedSubview(button)
        }

        return row
    }

    // MARK: - 控件动作

    @objc private func toggleHiddenFiles(_ sender: NSButton) {
        settings.showHiddenFiles = sender.state == .on
    }

    @objc private func iconSizeChanged(_ sender: NSButton) {
        settings.iconSize = IconSize(rawValue: sender.tag) ?? .small
    }

    @objc private func titleStyleChanged(_ sender: NSButton) {
        settings.menuTitleStyle = MenuTitleStyle(rawValue: sender.tag) ?? .iconOnly
    }

    @objc private func sortModeChanged(_ sender: NSButton) {
        settings.sortMode = SortMode(rawValue: sender.tag) ?? .foldersFirst
    }

    @objc private func terminalChanged(_ sender: NSPopUpButton) {
        let terminal = TerminalApp(rawValue: sender.indexOfSelectedItem) ?? .terminal
        settings.setTerminal(terminal, customPath: settings.customTerminalPath)
        updateCustomTerminalUI()

        if terminal == .custom && (settings.customTerminalPath ?? "").isEmpty {
            chooseCustomTerminal(nil)
        }
    }

    @objc private func chooseCustomTerminal(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.message = "选择用于打开目录的终端应用"

        if panel.runModal() == .OK, let url = panel.url {
            settings.setTerminal(.custom, customPath: url.path)
            terminalPopup.selectItem(at: TerminalApp.custom.rawValue)
            updateCustomTerminalUI()
        } else if (settings.customTerminalPath ?? "").isEmpty {
            // 取消且没有已保存的路径：回退到 Terminal
            settings.setTerminal(.terminal, customPath: nil)
            terminalPopup.selectItem(at: TerminalApp.terminal.rawValue)
            updateCustomTerminalUI()
        }
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSButton) {
        settings.launchAtLogin = sender.state == .on
    }

    @objc private func openItemsFolder(_ sender: Any?) {
        NSWorkspace.shared.open(settings.itemsDirectory)
    }

    @objc private func restoreDefaultShortcut(_ sender: Any?) {
        shortcutView.keyCode = Settings.defaultHotKeyCode
        shortcutView.carbonModifiers = Settings.defaultHotKeyModifiers
        applyShortcut(
            code: Settings.defaultHotKeyCode,
            modifiers: Settings.defaultHotKeyModifiers
        )
    }

    // MARK: - 辅助

    private func applyShortcut(code: UInt32, modifiers: UInt32) {
        if HotKeyManager.shared.register(keyCode: code, modifiers: modifiers) {
            settings.setHotKey(code: code, modifiers: modifiers)
        } else {
            // 注册失败：保留原来的快捷键，把录制控件恢复成原值。
            shortcutView.keyCode = settings.hotKeyCode
            shortcutView.carbonModifiers = settings.hotKeyModifiers
            NSSound.beep()
        }
        refreshHotKeyStatus()
    }

    private func refreshHotKeyStatus() {
        let ok = HotKeyManager.shared.isRegistered
        hotKeyStatusLabel.stringValue = ok
            ? "快捷键已生效"
            : "⚠️ 注册失败，可能已被其他应用占用"
        hotKeyStatusLabel.textColor = ok ? .secondaryLabelColor : .systemRed
    }

    private func updateCustomTerminalUI() {
        let isCustom = settings.terminal == .custom
        let path = settings.customTerminalPath ?? ""

        customTerminalButton.isHidden = !isCustom
        customTerminalLabel.isHidden = !isCustom

        if isCustom {
            customTerminalLabel.stringValue = path.isEmpty ? "尚未选择终端" : path
        } else {
            customTerminalLabel.stringValue = ""
        }
    }
}
