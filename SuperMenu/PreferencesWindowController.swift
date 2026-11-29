import AppKit
import UniformTypeIdentifiers

/// 用纯 AppKit 手工搭的设置窗口，分为「常规」和「快捷键」两个 tab。
/// 任何控件一改就立刻写入 `Settings`，由 AppDelegate 观察通知后即时生效。
@MainActor
final class PreferencesWindowController: NSWindowController {
    private let settings = Settings.shared

    private var shortcutView: ShortcutRecorderView!
    private var hotKeyStatusLabel: NSTextField!
    private var revealRecorder: ModifierRecorderView!
    private var terminalRecorder: ModifierRecorderView!
    private var modifierHintLabel: NSTextField!
    private var terminalPopup: NSPopUpButton!
    private var customTerminalButton: NSButton!
    private var customTerminalLabel: NSTextField!

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 600),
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

        let tabView = NSTabView()
        tabView.translatesAutoresizingMaskIntoConstraints = false
        tabView.tabViewType = .topTabsBezelBorder
        content.addSubview(tabView)

        NSLayoutConstraint.activate([
            tabView.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            tabView.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            tabView.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            tabView.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12)
        ])

        let generalItem = NSTabViewItem(identifier: "general")
        generalItem.label = "常规"
        generalItem.view = makeGeneralView()
        tabView.addTabViewItem(generalItem)

        let shortcutItem = NSTabViewItem(identifier: "shortcut")
        shortcutItem.label = "快捷键"
        shortcutItem.view = makeShortcutView()
        tabView.addTabViewItem(shortcutItem)
    }

    private func makeGeneralView() -> NSView {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 440, height: 520))
        let stack = makeStack(in: view)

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
        return view
    }

    private func makeShortcutView() -> NSView {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 440, height: 520))
        let stack = makeStack(in: view)

        // 全局快捷键：显示文件列表
        stack.addArrangedSubview(section("显示菜单（全局快捷键）"))
        let hotKeyRow = NSStackView()
        hotKeyRow.orientation = .horizontal
        hotKeyRow.spacing = 10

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

        hotKeyRow.addArrangedSubview(shortcutView)
        hotKeyRow.addArrangedSubview(restoreButton)
        stack.addArrangedSubview(hotKeyRow)

        hotKeyStatusLabel = NSTextField(labelWithString: "")
        hotKeyStatusLabel.font = .systemFont(ofSize: 11)
        stack.addArrangedSubview(hotKeyStatusLabel)
        stack.addArrangedSubview(hint("按下全局快捷键，在鼠标位置弹出文件列表。"))

        // 在 Finder 中显示
        stack.addArrangedSubview(section("在 Finder 中显示"))
        revealRecorder = ModifierRecorderView()
        revealRecorder.carbonModifiers = settings.revealModifiers
        revealRecorder.onChange = { [weak self] modifiers in
            Settings.shared.revealModifiers = modifiers
            self?.updateModifierHint()
        }
        revealRecorder.translatesAutoresizingMaskIntoConstraints = false
        revealRecorder.widthAnchor.constraint(equalToConstant: 220).isActive = true
        revealRecorder.heightAnchor.constraint(equalToConstant: 26).isActive = true
        stack.addArrangedSubview(revealRecorder)
        stack.addArrangedSubview(hint("按住上述修饰键，左键点击菜单项即可在 Finder 中定位。"))

        // 在终端中打开
        stack.addArrangedSubview(section("在终端中打开"))
        terminalRecorder = ModifierRecorderView()
        terminalRecorder.carbonModifiers = settings.terminalModifiers
        terminalRecorder.onChange = { [weak self] modifiers in
            Settings.shared.terminalModifiers = modifiers
            self?.updateModifierHint()
        }
        terminalRecorder.translatesAutoresizingMaskIntoConstraints = false
        terminalRecorder.widthAnchor.constraint(equalToConstant: 220).isActive = true
        terminalRecorder.heightAnchor.constraint(equalToConstant: 26).isActive = true
        stack.addArrangedSubview(terminalRecorder)
        stack.addArrangedSubview(hint("按住上述修饰键，左键点击菜单项即可用终端打开其目录。"))

        modifierHintLabel = NSTextField(labelWithString: "")
        modifierHintLabel.font = .systemFont(ofSize: 11)
        modifierHintLabel.textColor = .systemOrange
        stack.addArrangedSubview(modifierHintLabel)

        refreshHotKeyStatus()
        updateModifierHint()
        return view
    }

    // MARK: - 布局辅助

    private func makeStack(in view: NSView) -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 16)
        ])
        return stack
    }

    private func section(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = .boldSystemFont(ofSize: 12)
        label.textColor = .secondaryLabelColor
        return label
    }

    private func hint(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 11)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byWordWrapping
        label.maximumNumberOfLines = 2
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

    // MARK: - 常规 tab 动作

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

    // MARK: - 快捷键 tab 动作

    @objc private func restoreDefaultShortcut(_ sender: Any?) {
        shortcutView.keyCode = Settings.defaultHotKeyCode
        shortcutView.carbonModifiers = Settings.defaultHotKeyModifiers
        applyShortcut(
            code: Settings.defaultHotKeyCode,
            modifiers: Settings.defaultHotKeyModifiers
        )
    }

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

    // MARK: - 辅助

    private func updateModifierHint() {
        let conflict = settings.revealModifiers == settings.terminalModifiers
        modifierHintLabel.stringValue = conflict
            ? "⚠️ 两个操作使用了相同的修饰键，将优先执行「在 Finder 中显示」。"
            : ""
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
