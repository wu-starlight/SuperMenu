import Carbon

/// 全局快捷键，基于 Carbon 的 `RegisterEventHotKey`，不依赖任何第三方库。
///
/// 注意：Carbon 的事件回调是 C 函数，不能标记为 `@MainActor`；回调里只做一件事——
/// 把触发动作送回主线程。
final class HotKeyManager {
    static let shared = HotKeyManager()

    var onTrigger: (() -> Void)?
    private(set) var isRegistered = false

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private var registeredKeyCode: UInt32?
    private var registeredModifiers: UInt32?
    private var nextHotKeyID: UInt32 = 1

    private init() {}

    /// 注册（或替换）一个全局快捷键。返回是否成功；失败通常意味着组合键已被别的应用占用。
    ///
    /// 关键点：**先注册新的，成功后再释放旧的**。这样即使新组合键被占用，
    /// 原来能用的快捷键也不会丢。
    @discardableResult
    func register(keyCode: UInt32, modifiers: UInt32) -> Bool {
        installHandlerIfNeeded()

        // 组合键没变：沿用现有注册，避免 Carbon 把我们自己的重复注册当成冲突。
        if hotKeyRef != nil,
           registeredKeyCode == keyCode,
           registeredModifiers == modifiers {
            isRegistered = true
            return true
        }

        let hotKeyID = EventHotKeyID(signature: OSType(0x534D4E55), id: nextHotKeyID) // 'SMNU'
        nextHotKeyID &+= 1

        var newRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &newRef
        )

        guard status == noErr, let ref = newRef else {
            // 注册失败：保留旧注册。
            isRegistered = (hotKeyRef != nil)
            return false
        }

        if let old = hotKeyRef {
            UnregisterEventHotKey(old)
        }

        hotKeyRef = ref
        registeredKeyCode = keyCode
        registeredModifiers = modifiers
        isRegistered = true
        return true
    }

    func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
        }
        hotKeyRef = nil
        registeredKeyCode = nil
        registeredModifiers = nil
        isRegistered = false
    }

    private func installHandlerIfNeeded() {
        guard eventHandler == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        // 这个闭包不捕获任何上下文，因此可以转换为 @convention(c) 的函数指针。
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, _ in
                DispatchQueue.main.async {
                    HotKeyManager.shared.onTrigger?()
                }
                return noErr
            },
            1,
            &eventType,
            nil,
            &eventHandler
        )
    }
}
