import Cocoa

// 纯代码入口：不依赖 Storyboard，也不使用 SwiftUI。
// 标注 @MainActor，保证 AppDelegate 在主线程构造；LSUIElement 在工程设置中开启。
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
