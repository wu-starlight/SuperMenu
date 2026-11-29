import AppKit

// MARK: - 带目录信息的子菜单

/// `NSMenu` 本身没有 `representedObject`，而懒加载时 `menuNeedsUpdate` 需要知道
/// 「这个菜单对应哪个目录」，所以用子类携带 `folderURL`。
final class FolderMenu: NSMenu {
    let folderURL: URL

    init(folderURL: URL) {
        self.folderURL = folderURL
        super.init(title: folderURL.lastPathComponent)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

// MARK: - 图标加载

/// 图标缓存 + 大目录异步加载。
/// 图标解码走独立串行队列，避免大目录在菜单首次展开时卡住主线程。
private enum IconLoader {
    static let cache = NSCache<NSString, NSImage>()
    static let queue = DispatchQueue(label: "SuperMenu.icon-loading", qos: .userInitiated)
    static let asyncThreshold = 80

    static func icon(for url: URL, side: CGFloat) -> NSImage {
        let key = "\(url.path)|\(Int(side))" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }

        let image = NSWorkspace.shared.icon(forFile: url.path)
        image.size = NSSize(width: side, height: side)
        cache.setObject(image, forKey: key)
        return image
    }
}

/// NSMenuItem 不是 Sendable，但它只在主线程被读写；
/// 用 @unchecked Sendable 包一层只用于跨队列传递引用。
private struct IconRequest: @unchecked Sendable {
    let item: NSMenuItem
    let url: URL
}

private struct LoadedIcon: @unchecked Sendable {
    let item: NSMenuItem
    let image: NSImage
}

// MARK: - 菜单构建

@MainActor
final class MenuManager: NSObject, NSMenuDelegate {
    struct ItemPayload {
        let url: URL
        let isFolder: Bool
    }

    private struct Entry {
        let original: URL
        let resolved: URL
        let broken: Bool
        let isFolder: Bool
        let title: String
    }

    /// 左键点击状态栏图标时显示的「文件列表」。
    let fileMenu: NSMenu
    /// 右键点击状态栏图标时显示的「其他操作」。
    let otherMenu: NSMenu

    private let settings = Settings.shared
    private static let hiddenExtensions: Set<String> = ["app", "webloc", "txt"]

    /// 按住鼠标操作修饰键时，临时摘掉文件夹的 submenu，让父项 action 能被触发。
    private var suppressedSubmenus: [(item: NSMenuItem, submenu: NSMenu)] = []

    init(fileMenu: NSMenu, otherMenu: NSMenu) {
        self.fileMenu = fileMenu
        self.otherMenu = otherMenu
        super.init()
        fileMenu.delegate = self
        otherMenu.delegate = self
    }

    // MARK: NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if menu === otherMenu {
            buildOtherMenu(menu)
            return
        }

        if let folderMenu = menu as? FolderMenu {
            populate(menu: folderMenu, directory: folderMenu.folderURL)
            return
        }

        populate(menu: menu, directory: settings.itemsDirectory)
    }

    /// 鼠标悬停到某个菜单项时调用。
    /// 如果按住的是「复制完整路径」或「在终端中打开」的修饰键，
    /// 就把文件夹的 submenu 临时移除，使其变成可点击的叶子节点。
    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        restoreSuppressedSubmenus()

        guard let item,
              let payload = item.representedObject as? ItemPayload,
              payload.isFolder,
              let submenu = item.submenu else {
            return
        }

        let flags = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let carbon = ShortcutFormatter.carbonModifiers(from: flags)
        guard settings.clickAction(for: carbon) != nil else { return }

        suppressedSubmenus.append((item, submenu))
        item.submenu = nil
    }

    func menuDidClose(_ menu: NSMenu) {
        restoreSuppressedSubmenus()
    }

    private func restoreSuppressedSubmenus() {
        for entry in suppressedSubmenus {
            entry.item.submenu = entry.submenu
        }
        suppressedSubmenus.removeAll()
    }

    // MARK: 右键菜单

    private func buildOtherMenu(_ menu: NSMenu) {
        let openFolder = NSMenuItem(
            title: String(localized: "menu.openItemsFolder"),
            action: #selector(openItemsFolder),
            keyEquivalent: ""
        )
        openFolder.target = self
        menu.addItem(openFolder)

        let preferences = NSMenuItem(
            title: String(localized: "menu.preferences"),
            action: #selector(openPreferences),
            keyEquivalent: ","
        )
        preferences.target = self
        menu.addItem(preferences)

        menu.addItem(.separator())

        let quit = NSMenuItem(
            title: String(localized: "menu.quit"),
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quit.target = self
        menu.addItem(quit)
    }

    // MARK: 填充

    private func populate(menu: NSMenu, directory: URL) {
        guard let entries = entries(in: directory) else {
            let errorItem = NSMenuItem(
                title: String(localized: "menu.unreadable"),
                action: nil,
                keyEquivalent: ""
            )
            errorItem.isEnabled = false
            menu.addItem(errorItem)
            return
        }

        guard !entries.isEmpty else {
            let empty = NSMenuItem(
                title: String(localized: "menu.empty"),
                action: nil,
                keyEquivalent: ""
            )
            empty.isEnabled = false
            menu.addItem(empty)
            return
        }

        let side = CGFloat(settings.iconSize.rawValue)
        let useAsyncIcons = entries.count > IconLoader.asyncThreshold
        var pendingIcons: [IconRequest] = []

        for entry in entries {
            let title = entry.broken
                ? String(format: String(localized: "menu.invalidFormat"), entry.title)
                : entry.title

            let item = NSMenuItem(
                title: title,
                action: entry.broken ? nil : #selector(itemClicked(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.isEnabled = !entry.broken
            item.representedObject = ItemPayload(url: entry.resolved, isFolder: entry.isFolder)

            if useAsyncIcons {
                pendingIcons.append(IconRequest(item: item, url: entry.resolved))
            } else {
                MenuManager.applyImage(IconLoader.icon(for: entry.resolved, side: side), to: item)
            }

            if entry.isFolder {
                let submenu = FolderMenu(folderURL: entry.resolved)
                submenu.delegate = self
                item.submenu = submenu
            }

            menu.addItem(item)
        }

        if !pendingIcons.isEmpty {
            loadIconsAsync(pendingIcons, side: side)
        }
    }

    private static func applyImage(_ image: NSImage, to item: NSMenuItem) {
        item.image = image
        // macOS 27 起 AppKit 默认会隐藏菜单项图标，必须显式要求显示。
        if #available(macOS 27.0, *) {
            item.preferredImageVisibility = .visible
        }
    }

    private func loadIconsAsync(_ requests: [IconRequest], side: CGFloat) {
        IconLoader.queue.async {
            let loaded: [LoadedIcon] = requests.map { request in
                LoadedIcon(
                    item: request.item,
                    image: IconLoader.icon(for: request.url, side: side)
                )
            }
            Task { @MainActor in
                for entry in loaded {
                    MenuManager.applyImage(entry.image, to: entry.item)
                }
            }
        }
    }

    private func entries(in directory: URL) -> [Entry]? {
        var options: FileManager.DirectoryEnumerationOptions = []
        if !settings.showHiddenFiles {
            options.insert(.skipsHiddenFiles)
        }

        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .isHiddenKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: keys,
            options: options
        ) else {
            // 目录不存在、没有权限等：与「空目录」区分开。
            return nil
        }

        let entries = urls.map(makeEntry)

        switch settings.sortMode {
        case .nameOnly:
            return entries.sorted { compareName($0, $1) }
        case .foldersFirst:
            return entries.sorted {
                if $0.isFolder != $1.isFolder { return $0.isFolder }
                return compareName($0, $1)
            }
        case .foldersLast:
            return entries.sorted {
                if $0.isFolder != $1.isFolder { return !$0.isFolder }
                return compareName($0, $1)
            }
        }
    }

    private func compareName(_ lhs: Entry, _ rhs: Entry) -> Bool {
        lhs.original.lastPathComponent.localizedStandardCompare(rhs.original.lastPathComponent)
            == .orderedAscending
    }

    private func makeEntry(_ url: URL) -> Entry {
        let resolution = resolve(url)

        var isFolder = false
        if !resolution.broken,
           let values = try? resolution.url.resourceValues(
                forKeys: [.isDirectoryKey, .isPackageKey]
           ) {
            let isDirectory = values.isDirectory ?? false
            let isPackage = values.isPackage ?? false
            // .app 等 bundle 在磁盘上是目录，但应该作为可点击的叶子节点。
            isFolder = isDirectory && !isPackage
        }

        return Entry(
            original: url,
            resolved: resolution.url,
            broken: resolution.broken,
            isFolder: isFolder,
            title: displayTitle(for: url)
        )
    }

    /// 解析替身（alias）和符号链接（symlink），并判断目标是否仍然存在。
    private func resolve(_ url: URL) -> (url: URL, broken: Bool) {
        let values = try? url.resourceValues(forKeys: [.isAliasFileKey, .isSymbolicLinkKey])
        let isAlias = values?.isAliasFile ?? false
        let isSymlink = values?.isSymbolicLink ?? false

        if isAlias {
            do {
                let resolved = try URL(resolvingAliasFileAt: url, options: [.withoutUI])
                    .resolvingSymlinksInPath()
                return (resolved, !FileManager.default.fileExists(atPath: resolved.path))
            } catch {
                return (url, true)
            }
        }

        if isSymlink {
            let resolved = url.resolvingSymlinksInPath()
            return (resolved, !FileManager.default.fileExists(atPath: resolved.path))
        }

        return (url, false)
    }

    private func displayTitle(for url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        if MenuManager.hiddenExtensions.contains(ext) {
            return url.deletingPathExtension().lastPathComponent
        }
        return url.lastPathComponent
    }

    // MARK: 点击动作

    @objc private func itemClicked(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? ItemPayload else { return }

        let flags = NSApp.currentEvent?
            .modifierFlags
            .intersection(.deviceIndependentFlagsMask) ?? []
        let carbon = ShortcutFormatter.carbonModifiers(from: flags)

        switch settings.clickAction(for: carbon) {
        case .copyPath:
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(payload.url.path, forType: .string)
            ToastPresenter.shared.show(String(localized: "toast.copiedPath"))
        case .terminal:
            let directory = payload.isFolder
                ? payload.url
                : payload.url.deletingLastPathComponent()
            openTerminal(at: directory)
        case .none:
            NSWorkspace.shared.open(payload.url)
        }
    }

    private func openTerminal(at directory: URL) {
        guard let appURL = terminalApplicationURL() else {
            ToastPresenter.shared.show(String(localized: "toast.terminalNotFound"))
            return
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true

        NSWorkspace.shared.open(
            [directory],
            withApplicationAt: appURL,
            configuration: configuration
        ) { _, error in
            if let error = error {
                NSLog("SuperMenu: 打开终端失败: \(error.localizedDescription)")
            }
        }
    }

    private func terminalApplicationURL() -> URL? {
        switch settings.terminal {
        case .terminal:
            return URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
        case .iTerm:
            return NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: "com.googlecode.iterm2"
            )
        case .custom:
            guard let path = settings.customTerminalPath,
                  !path.isEmpty,
                  FileManager.default.fileExists(atPath: path) else { return nil }
            return URL(fileURLWithPath: path)
        }
    }

    // MARK: 固定操作

    @objc private func openItemsFolder() {
        NSWorkspace.shared.open(settings.itemsDirectory)
    }

    @objc private func openPreferences() {
        NotificationCenter.default.post(
            name: AppDelegate.showPreferencesNotification,
            object: nil
        )
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
