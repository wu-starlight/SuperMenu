# SuperMenu

[English](README.md) | 简体中文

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
├─ ShortcutRecorderView.swift 快捷键录制控件
├─ Toast.swift                临时 HUD 提示
├─ Localizable.xcstrings      字符串目录（中/英）
├─ MenuBarIconTemplate.pdf    菜单栏模板图标
└─ Assets.xcassets/           App 图标（AppIcon）
scripts/install.sh            构建 + 签名 + 安装到 /Applications
docs/superpowers/plans/       实现计划
```

## 构建与运行

命令行（调试）：

```bash
xcodebuild -project SuperMenu.xcodeproj -target SuperMenu -configuration Debug build
open build/Debug/SuperMenu.app
```

正式安装（Release + 签名 + 放到 `/Applications`）：

```bash
./scripts/install.sh
```

脚本会自动选择本机第一个可用的代码签名身份（优先 Apple Development /
Developer ID Application），签名并安装到 `/Applications/SuperMenu.app`，
然后启动。`./scripts/install.sh --no-launch` 只安装不启动。

或直接用 Xcode 打开 `SuperMenu.xcodeproj`，选择 `SuperMenu` scheme 运行。
App 只出现在菜单栏，没有 Dock 图标。

> 退出：右键菜单里的「退出」，或 `killall SuperMenu`。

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
8. 把 `SuperMenu/` 下的 8 个 Swift 文件加入 target 的 Compile Sources。

## 使用

- **左键点击菜单栏图标**：弹出文件列表（`Items` 目录）。
- **右键点击菜单栏图标**：弹出其他操作（打开配置文件夹 / 设置 / 退出）。
- **点击普通文件/App/`.webloc`**：`NSWorkspace.open` 打开。
- **⌘ + 鼠标左键**（可在设置中改）：把该项的完整路径复制到剪贴板。
- **⌥ + 鼠标左键**（可在设置中改）：用配置的终端打开目录（文件则打开父目录）。
- **文件夹**：悬停展开子菜单。若要执行「显示/终端」操作，先按住对应修饰键再悬停或点击该文件夹，
  文件夹会临时变成可点击项。
- **全局快捷键**（默认 `⌃⌥M`）：在鼠标当前位置弹出文件列表。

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

设置窗口分为 **常规** 与 **快捷键** 两个 tab。

| 设置 | 所在 tab | 说明 |
|------|----------|------|
| 显示隐藏文件 | 常规 | 控制菜单是否列出 `.` 开头的文件 |
| 图标大小 | 常规 | 菜单项图标 16 / 32 pt（XMenu 的 Small / Big 效果） |
| 菜单栏标题 | 常规 | 图标 / 文字 / 图标 + 文字 |
| 排序 | 常规 | 文件夹在前 / 文件夹在后 / 仅按名称（`localizedStandardCompare`） |
| 终端 | 常规 | Terminal / iTerm / 自定义 `.app` |
| 开机自启 | 常规 | 通过 `SMAppService` 注册 |
| 显示菜单（全局快捷键） | 快捷键 | 默认 `⌃⌥M`，点击后按下新组合键即可 |
| 复制完整路径 | 快捷键 | 只录制修饰键，显示为「⌘ + 鼠标左键」，默认 ⌘ |
| 在终端中打开 | 快捷键 | 只录制修饰键，显示为「⌥ + 鼠标左键」，默认 ⌥ |

## 本地化

- 支持语言：**English**（开发/回退语言）、**简体中文**（`zh-Hans`）。
  中文系统显示中文，其它语言回退英文；缺失的 key 不会暴露给用户。
- 全部 UI 文案集中在 `SuperMenu/Localizable.xcstrings`（String Catalog），
  代码中通过 `String(localized: "语义 key")` 引用。
- 品牌名 `SuperMenu`、文件路径、快捷键、文件名不翻译。
- 新增语言：在 Xcode 中打开 String Catalog 添加语言并补翻译即可。
- 手动验证语言：

```bash
./build/Debug/SuperMenu.app/Contents/MacOS/SuperMenu -AppleLanguages '(en)'
./build/Debug/SuperMenu.app/Contents/MacOS/SuperMenu -AppleLanguages '(zh-Hans)'
```

## 体验细节

- **复制反馈**：⌘+点击复制路径后，鼠标附近会显示约 1 秒的「已复制路径」HUD。
- **终端提示**：iTerm 未安装、自定义终端路径失效时，设置页终端项下方会显示原因；
  菜单里触发时也会提示「未找到可用的终端」，不再只是静默失败。
- **开机自启实时回显**：设置页会显示系统真实状态（已启用 / 需要授权），
  注册失败时复选框会自动回弹。
- **图标缓存与异步加载**：菜单图标会缓存；超过 80 项的目录改为后台异步加载图标，
  避免首次展开时卡住主线程。

## 菜单栏图标

- 默认使用 SF Symbol `square.grid.2x2`。
- 想换自定义图标：把一个**模板图**（单色 + 透明）`MenuBarIconTemplate.pdf`
  放进 App bundle 的 `Resources`，代码会优先加载它。建议 18×18 pt 画布。
- PDF 矢量或 `@1x/@2x` PNG 均可；不要用彩色图标，菜单栏深色/高亮时会很脏。

## 已知限制

- **菜单项图标**：macOS 27 起 AppKit 默认会隐藏菜单项图标，代码里已显式设置
  `preferredImageVisibility = .visible`，因此图标会随「图标大小」一起缩放显示。
- **文件夹的修饰键点击**：AppKit 对挂了 `submenu` 的项会走内部的 `submenuAction:`，
  父项 action 不会触发。实现上会在 `willHighlight` 时临时摘掉 submenu，使修饰键点击生效；
  因此需要**先按住修饰键再悬停/点击该文件夹**。先展开子菜单再按修饰键不会追溯改变。
- **全局快捷键**：组合键被其他应用占用时注册会失败。设置面板会显示
  「⚠️ 注册失败」，并且**保留原来能用的快捷键**（不会把坏组合持久化）。
  应用本身不受影响，换一个组合键即可。
- **开机自启**：`SMAppService.mainApp` 要求 App 位于 `/Applications` 且已签名。
  用 `./scripts/install.sh` 安装后可正常注册（已实测状态 `.notFound(3)` →
  `.enabled(1)`；注销后回到 `.notRegistered(0)`）。从 Xcode 的 DerivedData
  直接运行时注册通常会失败。启动时以 `SMAppService` 的真实状态回写设置；
  如果你在「系统设置 → 登录项」里手动关闭了它，本应用不会在你改其他设置时又偷偷打开。
- **不可读目录**：菜单显示置灰的「无法读取」，而不是误报为空。
- **App 沙盒**：本工具需要访问任意本地目录、解析替身、调用外部应用，
  因此没有开启 Sandbox。若你启用沙盒，上述功能会被系统拦截。
- **辅助功能权限**：全局快捷键不需要辅助功能权限；但用脚本模拟按键
  （如 `osascript ... key code`）需要给运行脚本的程序授权。

## 验证记录

- `xcodebuild ... clean build` → **BUILD SUCCEEDED**，无编译警告（仅 AppIntents 元数据提示）。
- `LSUIElement = true`，`LSMinimumSystemVersion = 13.0`。
- 启动后进程常驻，自动创建 `Items` 目录。
- 菜单项图标运行时检查：`image=true`、`preferredImageVisibility=1`（macOS 27 显式可见），
  32 pt 时图标按 32×32 显示。
- 菜单结构：左键文件菜单不再包含文件夹操作项；右键菜单为
  「打开配置文件夹 / 设置… / 退出」。
- 设置窗口：2 个 tab（`常规`、`快捷键`）。
- **App 图标**：`Assets.xcassets/AppIcon` 含 16–1024 全部 10 个尺寸；
  构建后 `CFBundleIconName=AppIcon`，并生成 `AppIcon.icns` + `Assets.car`。
- **签名与安装**：`./scripts/install.sh` 使用本机 Apple Development 身份签名，
  `codesign --verify --deep --strict` 通过，安装到 `/Applications/SuperMenu.app` 并运行。
- **开机自启实测**：`SMAppService.mainApp` 注册成功（`.notFound(3)` → `.enabled(1)`），
  注销成功（→ `.notRegistered(0)`）。
- **体验打磨实测**：后台线程调用 `NSWorkspace.icon(forFile:)` 正常；
  100 项目录图标异步加载（初始无图标 → 1.5s 后全部就绪）；
  Toast 窗口正常构建并显示（117×38）；设置窗口仍为 452×468。
- **本地化实测**：`Localizable.xcstrings` 编译出 `en.lproj` 与 `zh-Hans.lproj`；
  分别以 `-AppleLanguages '(en)'` / `'(zh-Hans)'` 运行，菜单、枚举名、设置窗口
  标题与尺寸均正确。
- 冒烟测试（临时 DEBUG 钩子，已移除）覆盖文件夹、软链、破链、嵌套、无权限目录，
  以及 `.app` 作为叶子节点、文件夹排在前面、`.txt` 扩展名隐藏。
- 首轮独立代码审查发现的问题均已修复（开机自启重入、修饰键点击、不可读目录、
  热键回滚、⌘Q 录制、通知风暴）。

## 许可证

[MIT](LICENSE)
