# SuperMenu

一个极简、高响应的 macOS 原生菜单栏启动器（纯 Swift + AppKit）。把
`~/Library/Application Support/SuperMenu/Items` 目录树变成无限层级的多级菜单，
支持替身/软链接、修饰键增强操作与全局快捷键。

- 无 Dock 图标、无主窗口（`LSUIElement = YES`）
- 无 Storyboard、无 SwiftUI，纯代码 AppKit
- 无第三方依赖
- App Sandbox 关闭

## 目录结构

```
SuperMenu.xcodeproj/          手写的 Xcode 工程
SuperMenu/
├─ Main.swift                 @main 入口（@MainActor）
├─ AppDelegate.swift          状态栏、热键、设置窗口、开机自启
├─ MenuManager.swift          懒加载多级菜单、替身解析、图标与点击动作
├─ HotKeyManager.swift        Carbon RegisterEventHotKey
├─ Settings.swift             UserDefaults 偏好
├─ PreferencesWindowController.swift  设置面板
└─ ShortcutRecorderView.swift 快捷键录制控件
docs/superpowers/plans/       实现计划
```

## 构建与运行

命令行：

```bash
xcodebuild -project SuperMenu.xcodeproj -target SuperMenu -configuration Debug build
open build/Debug/SuperMenu.app
```

或直接用 Xcode 打开 `SuperMenu.xcodeproj`，选择 `SuperMenu` scheme 运行。
App 只出现在菜单栏，没有 Dock 图标。

> 退出：菜单最底部的「退出」，或若无窗口时用 `killall SuperMenu`。

## 从零手动新建 Xcode 工程（可选）

如果你想自己在 Xcode 里重建这个工程：

1. **New Project** → macOS → **App** → Product Name `SuperMenu`，Language **Swift**，
   Interface 选 **Storyboard**（我们随后会把界面文件删掉）。
2. 删除模板生成的 `Main.storyboard`、`ViewController.swift`、`SceneDelegate.swift`
   （macOS 模板通常只有 `Main.storyboard` 和 `AppDelegate.swift`）。
3. 在 **Project → Info** 里删除 `Main storyboard file base name`（`NSMainStoryboardFile`）
   与 `Application Scene Manifest` 中与界面相关的条目。
4. 把模板 `AppDelegate.swift` 里的 `@main` 与 `@NSApplicationMain` 去掉，
   或直接删除模板文件，改用本项目的 `Main.swift`：
   ```swift
   @main
   @MainActor
   struct SuperMenuMain {
       static func main() {
           let app = NSApplication.shared
           let delegate = AppDelegate()
           app.delegate = delegate
           app.setActivationPolicy(.accessory)
           app.run()
       }
   }
   ```
   ⚠️ 不要再保留一个 `main.swift` 顶层代码文件，否则 `@main` 会冲突。
5. **Info 标签页**：新增 `Application is agent (UIElement)` = **YES**（即 `LSUIElement`）。
6. **Signing & Capabilities**：不要添加 App Sandbox。若模板自动加了，
   点 **App Sandbox** 右侧的 × 删除，或删除 `*.entitlements` 文件并清空
   `CODE_SIGN_ENTITLEMENTS`。
7. **Build Settings**：`macOS Deployment Target` = 13.0；`Swift Language Version` = 5.0。
8. 把 `SuperMenu/` 下的 7 个 Swift 文件加入 target 的 Compile Sources。

## 使用

- **点击菜单栏图标**：展开 `Items` 目录。
- **点击普通文件/App/`.webloc`**：`NSWorkspace.open` 打开。
- **⌘ + 点击文件**：在 Finder 中定位并高亮该文件。
- **⌥ + 点击文件**：用配置的终端打开其所在目录。
- **文件夹**：悬停展开子菜单；子菜单顶部固定提供
  「在 Finder 中显示」与「在终端中打开」两项。
  > 说明：给菜单项挂了 `submenu` 后，AppKit 会把点击交给内部的 `submenuAction:`，
  父项自己的 action 不会被调用，所以 ⌘/⌥ 点击**文件夹行**无法生效；
  把这两个操作放进子菜单是稳定可靠的做法。
- **全局快捷键**（默认 `⌃⌥M`）：在鼠标当前位置弹出菜单。
- 菜单底部：打开配置文件夹 / 设置… / 退出。

## 配置目录

```
~/Library/Application Support/SuperMenu/Items
```

首次启动自动创建。往里放文件、文件夹、替身（alias）或软链接（symlink）：

- 指向文件夹的替身/软链会变成可展开的子菜单，支持无限层级（按需读取）。
- 指向文件/App/`.webloc` 的替身/软链作为可点击叶子节点。
- 目标已失效的替身显示为「名字（无效）」，且不可点击。
- 隐藏文件默认不显示，可在设置中开启。

## 设置项

| 设置 | 说明 |
|------|------|
| 显示隐藏文件 | 控制菜单是否列出 `.` 开头的文件 |
| 图标大小 | 菜单项图标 16 / 32 pt |
| 菜单栏标题 | 图标 / 文字 / 图标 + 文字 |
| 排序 | 文件夹在前 / 文件夹在后 / 仅按名称（`localizedStandardCompare`） |
| 终端 | Terminal / iTerm / 自定义 `.app` |
| 全局快捷键 | 点击后按下新组合键即可；默认 `⌃⌥M`，需含 ⌘/⌥/⌃ |
| 开机自启 | 通过 `SMAppService` 注册 |

## 菜单栏图标

- 默认使用 SF Symbol `square.grid.2x2`。
- 想换自定义图标：把一个**模板图**（单色 + 透明）`MenuBarIconTemplate.pdf`
  放进 App bundle 的 `Resources`，代码会优先加载它。建议 18×18 pt 画布。
- PDF 矢量或 `@1x/@2x` PNG 均可；不要用彩色图标，菜单栏深色/高亮时会很脏。

## 已知限制

- **全局快捷键**：组合键被其他应用占用时注册会失败。设置面板会显示
  「⚠️ 注册失败」，并且**保留原来能用的快捷键**（不会把坏组合持久化）。
  应用本身不受影响，换一个组合键即可。
- **文件夹的 ⌘/⌥ 点击**：见上文，操作放在文件夹子菜单顶部，而不是文件夹行本身。
- **开机自启**：`SMAppService.mainApp` 要求 App 位于 `/Applications` 且已签名。
  从 Xcode 的 DerivedData 直接运行时，注册通常会失败（控制台会记录错误）。
  正式使用请把 `SuperMenu.app` 拷到 `/Applications` 并至少做 ad-hoc 签名后运行。
  启动时以 `SMAppService` 的真实状态回写设置；如果你在「系统设置 → 登录项」里
  手动关闭了它，本应用不会在你改其他设置时又偷偷打开。
- **不可读目录**：菜单显示置灰的「无法读取」，而不是误报为空。
- **App 沙盒**：本工具需要访问任意本地目录、解析替身、调用外部应用，
  因此没有开启 Sandbox。若你启用沙盒，上述功能会被系统拦截。
- **辅助功能权限**：全局快捷键不需要辅助功能权限；但用脚本模拟按键
  （如 `osascript ... key code`）需要给运行脚本的程序授权。

## 验证记录

- `xcodebuild ... clean build` → **BUILD SUCCEEDED**，无编译警告（仅 AppIntents 元数据提示）。
- `LSUIElement = true`，`LSMinimumSystemVersion = 13.0`。
- 启动后进程常驻，自动创建 `Items` 目录。
- 冒烟测试（临时 DEBUG 钩子，已移除）覆盖文件夹、软链、破链、嵌套、无权限目录：

```
01_Folder [enabled=true, submenu=true]
    在 Finder 中显示 [enabled=true, submenu=false]
    在终端中打开 [enabled=true, submenu=false]
    Nested [enabled=true, submenu=true]
        在 Finder 中显示 [enabled=true, submenu=false]
        在终端中打开 [enabled=true, submenu=false]
        deep [enabled=true, submenu=false]
link_to_folder [enabled=true, submenu=true]
    ...
locked [enabled=true, submenu=true]
    ...
    无法读取 [enabled=false, submenu=false]
broken_link（无效） [enabled=false, submenu=false]
Notes [enabled=true, submenu=false]
打开配置文件夹 [enabled=true, submenu=false]
设置… [enabled=true, submenu=false]
退出 [enabled=true, submenu=false]
```

- 设置窗口可正常构建（frame 460×712）。
- 首轮独立代码审查发现并已修复：开机自启被无关设置反复触发、文件夹上的
  ⌘/⌥ 点击被 submenu 拦截、不可读目录误报为空、热键失败丢失旧快捷键、
  录制 ⌘Q 会退出 App、终端切换重复通知。
