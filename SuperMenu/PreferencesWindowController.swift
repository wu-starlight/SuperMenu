import AppKit
import ServiceManagement
import UniformTypeIdentifiers

/// 用纯 AppKit 手工搭的设置窗口，分为「常规」和「快捷键」两个 tab。
/// 任何控件一改就立刻写入 `Settings`，由 AppDelegate 观察通知后即时生效。
@MainActor
final class PreferencesWindowController: NSWindowController {
    private let settings = Settings.shared

    private var shortcutView: ShortcutRecorderView!
    private var hotKeyStatusLabel: NSTextField!
    private var copyPathRecorder: ModifierRecorderView!
    private var terminalRecorder: ModifierRecorderView!
    private var modifierHintLabel: NSTextField!
    private var terminalPopup: NSPopUpButton!
    private var terminalHintLabel: NSTextField!
    private var customTerminalButton: NSButton!
    private var customTerminalLabel: NSTextField!
    private var launchCheckbox: NSButton!
    private var launchStatusLabel: NSTextField!

    private var tabControl: NSSegmentedControl!
    private var container: NSView!
    private var containerHeight: NSLayoutConstraint!
    private var generalView: NSView!
    private var shortcutsView: NSView!
    private var generalContentHeight: CGFloat = 0
    private var shortcutsContentHeight: CGFloat = 0

    private let contentWidth: CGFloat = 420

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 452, height: 300),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = String(localized: "prefs.title")
        window.isReleasedWhenClosed = false

        self.init(window: window)
        buildUI()
        window.center()
    }

    // MARK: - 界面

    private func buildUI() {
        guard let content = window?.contentView else { return }

        tabControl = NSSegmentedControl(
            labels: [
                String(localized: "prefs.tab.general"),
                String(localized: "prefs.tab.shortcuts")
            ],
            trackingMode: .selectOne,
            target: self,
            action: #selector(tabChanged(_:))
        )
        tabControl.selectedSegment = 0
        tabControl.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(tabControl)

        container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(container)

        containerHeight = container.heightAnchor.constraint(equalToConstant: 100)

        NSLayoutConstraint.activate([
            tabControl.topAnchor.constraint(equalTo: content.topAnchor, constant: 14),
            tabControl.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            container.topAnchor.constraint(equalTo: tabControl.bottomAnchor, constant: 12),
            container.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            container.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            containerHeight
        ])

        generalView = makeGeneralView()
        shortcutsView = makeShortcutView()
        applyFixedSize()
        selectTab(0)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(settingsDidChange(_:)),
            name: Settings.didChangeNotification,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        // 打开设置时以系统真实状态刷新「开机自启」，避免显示过期状态。
        settings.reconcileLaunchAtLogin(SMAppService.mainApp.status == .enabled)
        refreshLaunchAtLoginUI()
        refreshHotKeyStatus()
        updateCustomTerminalUI()
    }

    @objc private func settingsDidChange(_ note: Notification) {
        refreshLaunchAtLoginUI()
        refreshHotKeyStatus()
        updateCustomTerminalUI()
    }

    /// 窗口高度固定为两个 tab 中较高者，切换时不再改变窗口大小。
    private func applyFixedSize() {
        let contentHeight = max(generalContentHeight, shortcutsContentHeight)
        containerHeight.constant = contentHeight

        let total = 14 + tabControl.fittingSize.height + 12 + contentHeight + 16
        window?.setContentSize(NSSize(width: contentWidth + 32, height: total))
    }

    @objc private func tabChanged(_ sender: NSSegmentedControl) {
        selectTab(sender.selectedSegment)
    }

    /// 切换 tab 时只替换内容视图。
    private func selectTab(_ index: Int) {
        container.subviews.forEach { $0.removeFromSuperview() }

        let view = index == 1 ? shortcutsView! : generalView!
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            view.topAnchor.constraint(equalTo: container.topAnchor),
            view.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
    }

    private func makeGeneralView() -> NSView {
        let view = NSView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
        let stack = makeStack(in: view)

        // 显示
        stack.addArrangedSubview(section(String(localized: "prefs.section.display")))
        let hiddenCheckbox = NSButton(
            checkboxWithTitle: String(localized: "prefs.showHiddenFiles"),
            target: self,
            action: #selector(toggleHiddenFiles(_:))
        )
        hiddenCheckbox.state = settings.showHiddenFiles ? .on : .off
        stack.addArrangedSubview(hiddenCheckbox)

        // 图标大小
        stack.addArrangedSubview(section(String(localized: "prefs.section.iconSize")))
        stack.addArrangedSubview(radioRow(
            [
                (IconSize.small.localizedName, IconSize.small.rawValue),
                (IconSize.large.localizedName, IconSize.large.rawValue)
            ],
            selected: settings.iconSize.rawValue,
            action: #selector(iconSizeChanged(_:))
        ))

        // 菜单栏标题
        stack.addArrangedSubview(section(String(localized: "prefs.section.menuTitle")))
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
        stack.addArrangedSubview(section(String(localized: "prefs.section.sort")))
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
        stack.addArrangedSubview(section(String(localized: "prefs.section.terminal")))
        terminalPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        terminalPopup.addItems(withTitles: TerminalApp.allCases.map { $0.localizedName })
        terminalPopup.selectItem(at: settings.terminal.rawValue)
        terminalPopup.target = self
        terminalPopup.action = #selector(terminalChanged(_:))
        stack.addArrangedSubview(terminalPopup)

        terminalHintLabel = NSTextField(labelWithString: "")
        terminalHintLabel.font = .systemFont(ofSize: 11)
        terminalHintLabel.textColor = .systemOrange
        terminalHintLabel.lineBreakMode = .byWordWrapping
        terminalHintLabel.maximumNumberOfLines = 2
        terminalHintLabel.preferredMaxLayoutWidth = contentWidth - 32
        stack.addArrangedSubview(terminalHintLabel)

        customTerminalLabel = NSTextField(labelWithString: "")
        customTerminalLabel.lineBreakMode = .byTruncatingMiddle
        customTerminalLabel.textColor = .secondaryLabelColor
        customTerminalLabel.font = .systemFont(ofSize: 11)
        stack.addArrangedSubview(customTerminalLabel)

        customTerminalButton = NSButton(
            title: String(localized: "prefs.chooseCustomTerminal"),
            target: self,
            action: #selector(chooseCustomTerminal(_:))
        )
        customTerminalButton.bezelStyle = .rounded
        stack.addArrangedSubview(customTerminalButton)

        // 启动
        stack.addArrangedSubview(section(String(localized: "prefs.section.launch")))
        launchCheckbox = NSButton(
            checkboxWithTitle: String(localized: "prefs.launchAtLogin"),
            target: self,
            action: #selector(toggleLaunchAtLogin(_:))
        )
        launchCheckbox.state = settings.launchAtLogin ? .on : .off
        stack.addArrangedSubview(launchCheckbox)

        launchStatusLabel = NSTextField(labelWithString: "")
        launchStatusLabel.font = .systemFont(ofSize: 11)
        launchStatusLabel.textColor = .secondaryLabelColor
        launchStatusLabel.lineBreakMode = .byWordWrapping
        launchStatusLabel.maximumNumberOfLines = 2
        launchStatusLabel.preferredMaxLayoutWidth = contentWidth - 32
        stack.addArrangedSubview(launchStatusLabel)

        // 底部
        let openButton = NSButton(
            title: String(localized: "menu.openItemsFolder"),
            target: self,
            action: #selector(openItemsFolder(_:))
        )
        openButton.bezelStyle = .rounded
        stack.addArrangedSubview(openButton)

        updateCustomTerminalUI()
        refreshLaunchAtLoginUI()
        view.layoutSubtreeIfNeeded()
        generalContentHeight = stack.fittingSize.height + 32
        return view
    }

    private func makeShortcutView() -> NSView {
        let view = NSView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
        let stack = makeStack(in: view)

        // 全局快捷键：显示文件列表
        stack.addArrangedSubview(section(String(localized: "prefs.section.globalHotKey")))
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
            title: String(localized: "prefs.restoreDefault"),
            target: self,
            action: #selector(restoreDefaultShortcut(_:))
        )
        restoreButton.bezelStyle = .rounded

        hotKeyRow.addArrangedSubview(shortcutView)
        hotKeyRow.addArrangedSubview(restoreButton)
        stack.addArrangedSubview(hotKeyRow)

        hotKeyStatusLabel = NSTextField(labelWithString: "")
        hotKeyStatusLabel.font = .systemFont(ofSize: 11)
        hotKeyStatusLabel.lineBreakMode = .byWordWrapping
        hotKeyStatusLabel.maximumNumberOfLines = 2
        hotKeyStatusLabel.preferredMaxLayoutWidth = contentWidth - 32
        stack.addArrangedSubview(hotKeyStatusLabel)
        stack.addArrangedSubview(hint(String(localized: "prefs.hint.globalHotKey")))

        // 复制完整路径
        stack.addArrangedSubview(section(String(localized: "prefs.section.copyPath")))
        copyPathRecorder = ModifierRecorderView()
        copyPathRecorder.carbonModifiers = settings.copyPathModifiers
        copyPathRecorder.onChange = { [weak self] modifiers in
            Settings.shared.copyPathModifiers = modifiers
            self?.updateModifierHint()
        }
        copyPathRecorder.translatesAutoresizingMaskIntoConstraints = false
        copyPathRecorder.widthAnchor.constraint(equalToConstant: 220).isActive = true
        copyPathRecorder.heightAnchor.constraint(equalToConstant: 26).isActive = true
        stack.addArrangedSubview(copyPathRecorder)
        stack.addArrangedSubview(hint(String(localized: "prefs.hint.copyPath")))

        // 在终端中打开
        stack.addArrangedSubview(section(String(localized: "prefs.section.openInTerminal")))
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
        stack.addArrangedSubview(hint(String(localized: "prefs.hint.openInTerminal")))

        modifierHintLabel = NSTextField(labelWithString: "")
        modifierHintLabel.font = .systemFont(ofSize: 11)
        modifierHintLabel.textColor = .systemOrange
        modifierHintLabel.lineBreakMode = .byWordWrapping
        modifierHintLabel.maximumNumberOfLines = 2
        modifierHintLabel.preferredMaxLayoutWidth = contentWidth - 32
        stack.addArrangedSubview(modifierHintLabel)

        refreshHotKeyStatus()
        updateModifierHint()
        view.layoutSubtreeIfNeeded()
        shortcutsContentHeight = stack.fittingSize.height + 32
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
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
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
        label.preferredMaxLayoutWidth = contentWidth - 32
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
        panel.message = String(localized: "prefs.chooseCustomTerminalMessage")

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
            ? String(localized: "prefs.hotKeyOK")
            : String(localized: "prefs.hotKeyFailed")
        hotKeyStatusLabel.textColor = ok ? .secondaryLabelColor : .systemRed
    }

    // MARK: - 辅助

    private func updateModifierHint() {
        let conflict = settings.copyPathModifiers == settings.terminalModifiers
        modifierHintLabel.stringValue = conflict
            ? String(localized: "prefs.modifierConflict")
            : ""
    }

    private func updateCustomTerminalUI() {
        let isCustom = settings.terminal == .custom
        let path = settings.customTerminalPath ?? ""

        customTerminalButton.isHidden = !isCustom
        customTerminalLabel.isHidden = !isCustom

        if isCustom {
            customTerminalLabel.stringValue = path.isEmpty
                ? String(localized: "prefs.noTerminalSelected")
                : path
        } else {
            customTerminalLabel.stringValue = ""
        }

        var hint = ""
        if settings.terminal == .iTerm,
           NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.googlecode.iterm2") == nil {
            hint = String(localized: "prefs.iTermMissing")
        } else if isCustom {
            if path.isEmpty {
                hint = String(localized: "prefs.customTerminalMissing")
            } else if !FileManager.default.fileExists(atPath: path) {
                hint = String(
                    format: String(localized: "prefs.customTerminalNotFound"),
                    path
                )
            }
        }

        terminalHintLabel.stringValue = hint
        terminalHintLabel.isHidden = hint.isEmpty
    }

    private func refreshLaunchAtLoginUI() {
        guard launchCheckbox != nil, launchStatusLabel != nil else { return }
        launchCheckbox.state = settings.launchAtLogin ? .on : .off

        switch SMAppService.mainApp.status {
        case .enabled:
            launchStatusLabel.stringValue = String(localized: "prefs.loginEnabled")
            launchStatusLabel.textColor = .secondaryLabelColor
            launchStatusLabel.isHidden = false
        case .requiresApproval:
            launchStatusLabel.stringValue = String(localized: "prefs.loginRequiresApproval")
            launchStatusLabel.textColor = .systemOrange
            launchStatusLabel.isHidden = false
        case .notRegistered, .notFound:
            launchStatusLabel.stringValue = ""
            launchStatusLabel.isHidden = true
        @unknown default:
            launchStatusLabel.stringValue = ""
            launchStatusLabel.isHidden = true
        }
    }
}
