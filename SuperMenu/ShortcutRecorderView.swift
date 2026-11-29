import AppKit
import Carbon

// MARK: - 快捷键显示

enum ShortcutFormatter {
    static func display(keyCode: UInt32, carbonModifiers: UInt32) -> String {
        displayModifiers(carbonModifiers) + keyName(for: keyCode)
    }

    static func displayModifiers(_ carbonModifiers: UInt32) -> String {
        var text = ""
        if carbonModifiers & UInt32(controlKey) != 0 { text += "⌃" }
        if carbonModifiers & UInt32(optionKey)  != 0 { text += "⌥" }
        if carbonModifiers & UInt32(shiftKey)   != 0 { text += "⇧" }
        if carbonModifiers & UInt32(cmdKey)     != 0 { text += "⌘" }
        return text
    }

    static func keyName(for keyCode: UInt32) -> String {
        keyNames[Int(keyCode)] ?? "Key\(keyCode)"
    }

    /// NSEvent 的修饰键 → Carbon `RegisterEventHotKey` / 自定义鼠标修饰键使用的位。
    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var mods: UInt32 = 0
        if flags.contains(.control) { mods |= UInt32(controlKey) }
        if flags.contains(.option)  { mods |= UInt32(optionKey) }
        if flags.contains(.shift)   { mods |= UInt32(shiftKey) }
        if flags.contains(.command) { mods |= UInt32(cmdKey) }
        return mods
    }

    static func hasRequiredModifier(_ flags: NSEvent.ModifierFlags) -> Bool {
        flags.contains(.command) || flags.contains(.option) || flags.contains(.control)
    }

    private static let keyNames: [Int: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9",
        26: "7", 27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[",
        34: "I", 35: "P", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\",
        43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 50: "`",
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "Esc",
        96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9",
        103: "F11", 109: "F10", 111: "F12", 115: "Home", 116: "PgUp",
        118: "F4", 119: "End", 120: "F2", 121: "PgDn", 122: "F1",
        123: "←", 124: "→", 125: "↓", 126: "↑"
    ]
}

// MARK: - 快捷键录制控件（修饰键 + 普通键）

/// 点击后进入录制状态，按下「修饰键 + 任意键」即写回。
/// 至少要带 ⌘/⌥/⌃ 之一，避免把单个字符注册成全局快捷键而干扰正常输入。
@MainActor
final class ShortcutRecorderView: NSView {
    var keyCode: UInt32 = Settings.defaultHotKeyCode {
        didSet { needsDisplay = true }
    }
    var carbonModifiers: UInt32 = Settings.defaultHotKeyModifiers {
        didSet { needsDisplay = true }
    }

    /// 录制完成时回调：(keyCode, carbonModifiers)
    var onChange: ((UInt32, UInt32) -> Void)?

    private var isRecording = false

    override var acceptsFirstResponder: Bool { true }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 150, height: 26)
    }

    override func draw(_ dirtyRect: NSRect) {
        RecorderChrome.drawBezel(in: bounds, isRecording: isRecording)

        let text = isRecording
            ? String(localized: "shortcut.recordingKey")
            : ShortcutFormatter.display(keyCode: keyCode, carbonModifiers: carbonModifiers)
        RecorderChrome.drawCentered(text, in: bounds)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
    }

    override func becomeFirstResponder() -> Bool {
        isRecording = true
        needsDisplay = true
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        isRecording = false
        needsDisplay = true
        return super.resignFirstResponder()
    }

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard ShortcutFormatter.hasRequiredModifier(flags) else {
            NSSound.beep()
            return
        }

        keyCode = UInt32(event.keyCode)
        carbonModifiers = ShortcutFormatter.carbonModifiers(from: flags)
        onChange?(keyCode, carbonModifiers)
        window?.makeFirstResponder(nil)
    }

    /// 录制期间吞掉所有按键组合。AppKit 会先处理主菜单的快捷键（例如 ⌘Q 退出），
    /// 再走第一响应者的 keyDown；不拦截的话，按 ⌘Q 会直接退出 App 而不是被录制。
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording else { return false }
        if event.type == .keyDown {
            keyDown(with: event)
        }
        return true
    }
}

// MARK: - 修饰键录制控件（只录修饰键，配合鼠标左键）

/// 用于「⌘ + 鼠标左键」这类操作：只录制修饰键，不录制普通按键。
/// 显示为「⌘ + 鼠标左键」。
@MainActor
final class ModifierRecorderView: NSView {
    var carbonModifiers: UInt32 = 0 {
        didSet { needsDisplay = true }
    }

    var onChange: ((UInt32) -> Void)?

    private var isRecording = false
    private var changedDuringFocus = false

    override var acceptsFirstResponder: Bool { true }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 220, height: 26)
    }

    override func draw(_ dirtyRect: NSRect) {
        RecorderChrome.drawBezel(in: bounds, isRecording: isRecording)

        let text: String
        if isRecording && !changedDuringFocus {
            text = String(localized: "shortcut.recordingModifiers")
        } else {
            text = String(
                format: String(localized: "shortcut.modifierClickFormat"),
                ShortcutFormatter.displayModifiers(carbonModifiers)
            )
        }
        RecorderChrome.drawCentered(text, in: bounds)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
    }

    override func becomeFirstResponder() -> Bool {
        isRecording = true
        changedDuringFocus = false
        needsDisplay = true
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        isRecording = false
        needsDisplay = true
        return super.resignFirstResponder()
    }

    override func flagsChanged(with event: NSEvent) {
        let modifiers = ShortcutFormatter.carbonModifiers(from: event.modifierFlags)
        guard modifiers != 0 else { return }

        changedDuringFocus = true
        carbonModifiers = modifiers
        onChange?(modifiers)
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            window?.makeFirstResponder(nil)
        }
    }
}

// MARK: - 录制控件的绘制

private enum RecorderChrome {
    @MainActor
    static func drawBezel(in bounds: NSRect, isRecording: Bool) {
        let path = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 1, dy: 1),
            xRadius: 6,
            yRadius: 6
        )
        NSColor.controlBackgroundColor.setFill()
        path.fill()
        (isRecording ? NSColor.controlAccentColor : NSColor.separatorColor).setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    @MainActor
    static func drawCentered(_ text: String, in bounds: NSRect) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13),
            .foregroundColor: NSColor.labelColor
        ]
        let nsText = text as NSString
        let size = nsText.size(withAttributes: attributes)
        let rect = NSRect(
            x: (bounds.width - size.width) / 2,
            y: (bounds.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
        nsText.draw(in: rect, withAttributes: attributes)
    }
}
