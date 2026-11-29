# SuperMenu

English | [简体中文](README.zh-CN.md)

A minimal, highly responsive native macOS menu bar launcher written in pure
Swift + AppKit. It turns the directory tree at
`~/Library/Application Support/SuperMenu/Items` into an unlimited-depth,
multi-level menu, with alias/symlink resolution, modifier-key actions, and a
global hotkey.

- No Dock icon, no main window (`LSUIElement = YES`)
- No Storyboard, no SwiftUI — 100% code-driven AppKit
- No third-party dependencies
- App Sandbox disabled

## Project structure

```
SuperMenu.xcodeproj/          Hand-written Xcode project
SuperMenu/
├─ Main.swift                 @main entry point (@MainActor)
├─ AppDelegate.swift          Status item, hotkey, settings window, launch at login
├─ MenuManager.swift          Lazy multi-level menus, alias resolution, icons, click actions
├─ HotKeyManager.swift        Carbon RegisterEventHotKey
├─ Settings.swift             UserDefaults-backed preferences
├─ PreferencesWindowController.swift  Settings panel
├─ ShortcutRecorderView.swift Shortcut recorders
├─ Toast.swift                Transient HUD feedback
├─ Localizable.xcstrings      String Catalog (English + Simplified Chinese)
├─ MenuBarIconTemplate.pdf    Menu bar template icon
└─ Assets.xcassets/           App icon (AppIcon)
scripts/install.sh            Build + sign + install to /Applications
docs/superpowers/plans/       Implementation plan
```

## Build and run

Debug from the command line:

```bash
xcodebuild -project SuperMenu.xcodeproj -target SuperMenu -configuration Debug build
open build/Debug/SuperMenu.app
```

Release install (build + sign + install to `/Applications`):

```bash
./scripts/install.sh
```

The script picks the first available code-signing identity on the machine
(preferring Apple Development / Developer ID Application), signs the app,
installs it to `/Applications/SuperMenu.app`, and launches it. Use
`./scripts/install.sh --no-launch` to install without launching.

Alternatively, open `SuperMenu.xcodeproj` in Xcode and run the `SuperMenu`
scheme. The app only appears in the menu bar; there is no Dock icon.

> To quit: choose Quit from the right-click menu, or run `killall SuperMenu`.

## Creating the Xcode project from scratch (optional)

If you want to rebuild the project in Xcode yourself:

1. **New Project** → macOS → **App** → Product Name `SuperMenu`, Language **Swift**,
   Interface **Storyboard** (we will delete the UI files next).
2. Delete the generated `Main.storyboard`, `ViewController.swift`, and
   `SceneDelegate.swift` (the macOS template usually only has `Main.storyboard`
   and `AppDelegate.swift`).
3. In **Project → Info**, remove `Main storyboard file base name`
   (`NSMainStoryboardFile`) and any UI-related entries in
   `Application Scene Manifest`.
4. Remove `@main` / `@NSApplicationMain` from the template `AppDelegate.swift`,
   or delete the template file and use this project's `Main.swift`:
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
   ⚠️ Do not keep a top-level `main.swift` file as well, or `@main` will conflict.
5. **Info tab**: add `Application is agent (UIElement)` = **YES** (`LSUIElement`).
6. **Signing & Capabilities**: do not add App Sandbox. If the template added it
   automatically, click the × next to **App Sandbox**, or delete the
   `*.entitlements` file and clear `CODE_SIGN_ENTITLEMENTS`.
7. **Build Settings**: `macOS Deployment Target` = 13.0;
   `Swift Language Version` = 5.0.
8. Add the 8 Swift files under `SuperMenu/` to the target's Compile Sources.

## Usage

- **Left-click the menu bar icon**: show the file list (the `Items` directory).
- **Right-click the menu bar icon**: show other actions (Open Items Folder /
  Settings / Quit).
- **Click a file / app / `.webloc`**: open it with `NSWorkspace.open`.
- **⌘ + left-click** (configurable in Settings): copy the item's full path to
  the clipboard.
- **⌥ + left-click** (configurable in Settings): open the folder in the
  configured terminal (for files, open the parent folder).
- **Folders**: hover to expand a submenu. To run the copy-path / terminal action
  on a folder, hold the modifier first and then hover or click the folder; the
  folder temporarily becomes a clickable item.
- **Global hotkey** (default `⌃⌥M`): show the file list at the current mouse
  location.

## Configuration directory

```
~/Library/Application Support/SuperMenu/Items
```

Created automatically on first launch. Put files, folders, aliases, or symlinks
inside:

- Aliases/symlinks to folders become expandable submenus with unlimited depth
  (loaded on demand).
- Aliases/symlinks to files, apps, or `.webloc` bookmarks become clickable leaf
  items.
- Aliases with missing targets appear as "name (Invalid)" and are disabled.
- Hidden files are hidden by default; enable them in Settings.

## Settings

The settings window has two tabs: **General** and **Shortcuts**.

| Setting | Tab | Description |
|---------|-----|-------------|
| Show Hidden Files | General | Whether entries starting with `.` are listed |
| Icon Size | General | Menu item icons at 16 / 32 pt (like XMenu's Small / Big) |
| Menu Bar Title | General | Icon / Text / Icon + Text |
| Sort | General | Folders first / Folders last / Name only (`localizedStandardCompare`) |
| Terminal | General | Terminal / iTerm / custom `.app` |
| Start at Login | General | Registered via `SMAppService` |
| Show Menu (Global Hotkey) | Shortcuts | Default `⌃⌥M`; click the recorder and press a new combo |
| Copy Full Path | Shortcuts | Modifier-only; displayed as "⌘ + Left Click" (default ⌘) |
| Open in Terminal | Shortcuts | Modifier-only; displayed as "⌥ + Left Click" (default ⌥) |

## Localization

- Languages: **English** (development/fallback) and **Simplified Chinese**
  (`zh-Hans`). Chinese systems show Chinese; other languages fall back to
  English, so missing keys are never shown to users.
- All UI copy lives in `SuperMenu/Localizable.xcstrings` (String Catalog) and is
  referenced in code via `String(localized: "semantic key")`.
- The brand name `SuperMenu`, file paths, shortcuts, and file names are not
  translated.
- To add a language, open the String Catalog in Xcode, add the language, and
  translate the keys.
- Verify languages manually:

```bash
./build/Debug/SuperMenu.app/Contents/MacOS/SuperMenu -AppleLanguages '(en)'
./build/Debug/SuperMenu.app/Contents/MacOS/SuperMenu -AppleLanguages '(zh-Hans)'
```

## UX details

- **Copy feedback**: after ⌘+click copies a path, a "Path Copied" HUD appears
  near the mouse for about 1 second.
- **Terminal hints**: if iTerm is missing or a custom terminal path is invalid,
  the Settings window explains why under the Terminal row; triggering it from
  the menu shows "No Terminal Available" instead of failing silently.
- **Live launch-at-login status**: Settings shows the real system state
  (Enabled / needs approval); the checkbox reverts automatically if registration
  fails.
- **Icon cache and async loading**: menu icons are cached; folders with more
  than 80 items load icons asynchronously to keep the first expansion
  responsive.

## Menu bar icon

- Uses the SF Symbol `square.grid.2x2` by default.
- To use a custom icon, add a **template image** (single color + alpha) named
  `MenuBarIconTemplate.pdf` to the app bundle's `Resources`; the code prefers it.
  An 18×18 pt canvas is recommended.
- PDF vector or `@1x/@2x` PNG both work; avoid color icons, which look bad in
  dark/highlighted menu bars.

## Known limitations

- **Menu item icons**: starting with macOS 27, AppKit hides menu item images by
  default. The code explicitly sets `preferredImageVisibility = .visible`, so
  icons render and scale with the icon size setting.
- **Modifier-click on folders**: AppKit routes an item with a `submenu` through
  its internal `submenuAction:`, so the parent's action never fires. The
  implementation temporarily removes the submenu in `willHighlight` to make
  modifier-click work; therefore you must **hold the modifier before
  hovering/clicking the folder**. Pressing the modifier after the submenu is
  already open does not retroactively change it.
- **Global hotkey**: registration fails if another app owns the combination.
  Settings shows "⚠️ Registration failed" and **keeps the previously working
  shortcut** (the bad combination is not persisted). The app itself keeps
  working; choose another combination.
- **Launch at login**: `SMAppService.mainApp` requires the app to live in
  `/Applications` and be signed. Installing with `./scripts/install.sh`
  registers successfully (verified: `.notFound(3)` → `.enabled(1)`, and
  `.notRegistered(0)` after unregistering). Registering from an Xcode
  DerivedData build usually fails. On launch, the stored setting is reconciled
  with the real `SMAppService` status; if you disable it in
  System Settings → Login Items, the app will not silently re-enable it when
  other settings change.
- **Unreadable directories**: the menu shows a disabled "Cannot Read" item
  instead of falsely reporting an empty folder.
- **App Sandbox**: this tool needs to access arbitrary local directories,
  resolve aliases, and launch external apps, so the sandbox is disabled.
  Enabling it will block those features.
- **Accessibility permission**: the global hotkey does not require Accessibility
  permission; simulating keystrokes from scripts (e.g. `osascript ... key code`)
  does require granting permission to the script runner.

## Verification notes

- `xcodebuild ... clean build` → **BUILD SUCCEEDED**, no compiler warnings (only
  the AppIntents metadata notice).
- `LSUIElement = true`, `LSMinimumSystemVersion = 13.0`.
- The process stays resident after launch and creates the `Items` directory
  automatically.
- Runtime check of menu item icons: `image=true`, `preferredImageVisibility=1`
  (explicitly visible on macOS 27); at 32 pt icons render at 32×32.
- Menu structure: the left-click file menu no longer contains folder action
  items; the right-click menu is "Open Items Folder / Settings… / Quit".
- Settings window: 2 tabs (`General`, `Shortcuts`).
- **App icon**: `Assets.xcassets/AppIcon` contains all 10 sizes from 16 to 1024;
  the build sets `CFBundleIconName=AppIcon` and produces `AppIcon.icns` +
  `Assets.car`.
- **Signing and install**: `./scripts/install.sh` signs with the machine's Apple
  Development identity, passes `codesign --verify --deep --strict`, installs to
  `/Applications/SuperMenu.app`, and launches it.
- **Launch at login verified**: `SMAppService.mainApp` registers
  (`.notFound(3)` → `.enabled(1)`) and unregisters (→ `.notRegistered(0)`).
- **UX polish verified**: `NSWorkspace.icon(forFile:)` works on a background
  thread; a 100-item folder loads icons asynchronously (none initially → all
  present after 1.5s); the Toast window builds and appears (117×38); the
  Settings window remains 452×468.
- **Localization verified**: `Localizable.xcstrings` compiles to `en.lproj` and
  `zh-Hans.lproj`; running with `-AppleLanguages '(en)'` / `'(zh-Hans)'`
  localizes menus, enum names, and the Settings window title and size correctly.
- Smoke tests (with temporary DEBUG hooks, since removed) covered folders,
  symlinks, broken links, nesting, and unreadable directories, as well as `.app`
  leaf handling, folders-first sorting, and `.txt` extension hiding.
- All findings from the first independent code review were fixed (launch-at-login
  re-entry, modifier-click, unreadable directories, hotkey rollback, ⌘Q
  recording, notification storms).

## License

[MIT](LICENSE)
