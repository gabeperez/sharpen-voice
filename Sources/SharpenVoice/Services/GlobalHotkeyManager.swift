import Carbon
import Foundation

@MainActor
final class GlobalHotkeyManager {
    private var eventHandlerRef: EventHandlerRef?
    private var voiceHotKeyRef: EventHotKeyRef?
    private var selectionHotKeyRef: EventHotKeyRef?

    var onVoiceHotkey: (() -> Void)?
    var onSelectionHotkey: (() -> Void)?

    private static let signature: OSType = 0x53485643 // "SHVC"
    private static let voiceID: UInt32 = 1
    private static let selectionID: UInt32 = 2

    init() {
        installHandler()
    }

    func register(voice: VoiceHotkeyPreset, selection: SelectionHotkeyPreset) {
        unregisterAll()

        let voiceHotKeyID = EventHotKeyID(signature: Self.signature, id: Self.voiceID)
        RegisterEventHotKey(
            voice.keyCode,
            voice.modifiers,
            voiceHotKeyID,
            GetApplicationEventTarget(),
            0,
            &voiceHotKeyRef
        )

        let selectionHotKeyID = EventHotKeyID(signature: Self.signature, id: Self.selectionID)
        RegisterEventHotKey(
            selection.keyCode,
            selection.modifiers,
            selectionHotKeyID,
            GetApplicationEventTarget(),
            0,
            &selectionHotKeyRef
        )
    }

    func unregisterAll() {
        if let ref = voiceHotKeyRef {
            UnregisterEventHotKey(ref)
            voiceHotKeyRef = nil
        }
        if let ref = selectionHotKeyRef {
            UnregisterEventHotKey(ref)
            selectionHotKeyRef = nil
        }
    }

    private func installHandler() {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else { return noErr }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr else { return status }

                let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                let id = hotKeyID.id
                Task { @MainActor in
                    if id == GlobalHotkeyManager.voiceID {
                        manager.onVoiceHotkey?()
                    } else if id == GlobalHotkeyManager.selectionID {
                        manager.onSelectionHotkey?()
                    }
                }
                return noErr
            },
            1,
            &eventSpec,
            selfPtr,
            &eventHandlerRef
        )
    }
}
