import Carbon
import Foundation

/// Global hotkey (⌃⌥J) via Carbon RegisterEventHotKey — works without Accessibility permission.
@MainActor
final class GlobalHotKey {
    private static var handlerInstalled = false
    private static var action: (@MainActor () -> Void)?

    private var ref: EventHotKeyRef?
    private let keyCode: UInt32
    private let modifiers: UInt32

    /// Default: ⌃⌥J (kVK_ANSI_J = 38).
    init(keyCode: UInt32 = UInt32(kVK_ANSI_J), modifiers: UInt32 = UInt32(controlKey | optionKey)) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    func register(action: @escaping @MainActor () -> Void) {
        unregister()
        Self.action = action
        Self.installHandlerIfNeeded()
        var hotKeyRef: EventHotKeyRef?
        let id = EventHotKeyID(signature: 0x5357_524D, id: 1) // 'SWRM'
        if RegisterEventHotKey(keyCode, modifiers, id, GetApplicationEventTarget(), 0, &hotKeyRef) == noErr {
            ref = hotKeyRef
        }
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }

    private static func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ -> OSStatus in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { GlobalHotKey.action?() }
            }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
