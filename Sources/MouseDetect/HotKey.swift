import Carbon.HIToolbox

/// ⌃⌥⌘T 全域快速鍵。Carbon 熱鍵不需要「輔助使用」權限。
@MainActor
final class HotKey {
    private let action: () -> Void
    private var reference: EventHotKeyRef?

    var isRegistered: Bool { reference != nil }

    init(action: @escaping () -> Void) {
        self.action = action

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            let hotKey = Unmanaged<HotKey>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { hotKey.action() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)

        RegisterEventHotKey(
            UInt32(kVK_ANSI_T), UInt32(controlKey | optionKey | cmdKey),
            EventHotKeyID(signature: 0x4D44_4554 /* MDET */, id: 1),
            GetApplicationEventTarget(), 0, &reference
        )
    }
}
