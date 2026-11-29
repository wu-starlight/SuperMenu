import AppKit

/// 一个很轻的临时提示（HUD）：显示约 1 秒后在鼠标附近淡出。
/// 用于「已复制路径」这类不需要打断用户操作的反馈。
@MainActor
final class ToastPresenter {
    static let shared = ToastPresenter()

    private var window: NSWindow?
    private var hideWorkItem: DispatchWorkItem?

    private init() {}

    func show(_ message: String) {
        hideWorkItem?.cancel()
        self.window?.orderOut(nil)

        let window = makeWindow(message: message)
        self.window = window

        position(window)
        window.alphaValue = 0
        window.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            window.animator().alphaValue = 1
        }

        let workItem = DispatchWorkItem { [weak self, weak window] in
            guard let window else { return }
            Task { @MainActor in
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    NSAnimationContext.runAnimationGroup({ context in
                        context.duration = 0.22
                        window.animator().alphaValue = 0
                    }, completionHandler: {
                        continuation.resume()
                    })
                }
                window.orderOut(nil)
                if self?.window === window {
                    self?.window = nil
                }
            }
        }
        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1, execute: workItem)
    }

    // MARK: - 构建

    private func makeWindow(message: String) -> NSWindow {
        let label = NSTextField(labelWithString: message)
        label.font = .systemFont(ofSize: 13, weight: .medium)

        let icon = NSImageView()
        icon.image = NSImage(
            systemSymbolName: "checkmark.circle.fill",
            accessibilityDescription: nil
        )
        icon.contentTintColor = .systemGreen
        icon.imageScaling = .scaleProportionallyDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 16),
            icon.heightAnchor.constraint(equalToConstant: 16)
        ])

        let stack = NSStackView(views: [icon, label])
        stack.orientation = .horizontal
        stack.spacing = 8
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false

        let stackSize = stack.fittingSize
        let size = NSSize(width: stackSize.width + 28, height: stackSize.height + 22)

        let content = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        content.material = .hudWindow
        content.blendingMode = .behindWindow
        content.state = .active
        content.wantsLayer = true
        content.layer?.cornerRadius = 10
        content.layer?.masksToBounds = true
        content.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: content.centerYAnchor)
        ])

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .floating
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .transient, .fullScreenAuxiliary]
        window.contentView = content
        return window
    }

    private func position(_ window: NSWindow) {
        let mouse = NSEvent.mouseLocation
        let size = window.frame.size
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main

        var origin = NSPoint(
            x: mouse.x - size.width / 2,
            y: mouse.y - size.height - 16
        )

        if let visible = screen?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
            origin.y = min(max(origin.y, visible.minY + 8), visible.maxY - size.height - 8)
        }

        window.setFrameOrigin(origin)
    }
}
