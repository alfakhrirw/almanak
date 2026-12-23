import Carbon.HIToolbox

/// System-wide shortcuts. Carbon's hot key API needs no Accessibility permission.
@MainActor
enum HotKeys {
    private static var references: [EventHotKeyRef?] = []
    private static var actions: [UInt32: () -> Void] = [:]
    private static var isInstalled = false

    /// Registers Control-Option plus each key. Returns false if another app already uses one of them.
    @discardableResult
    static func register(_ keys: [(code: Int, action: () -> Void)]) -> Bool {
        unregister()
        installHandler()
        var succeeded = true
        for (index, key) in keys.enumerated() {
            let id = EventHotKeyID(signature: 0x414C_4D4B, id: UInt32(index + 1))
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(key.code), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &reference)
            succeeded = succeeded && status == noErr
            references.append(reference)
            actions[id.id] = key.action
        }
        return succeeded
    }

    static func unregister() {
        for case let reference? in references { UnregisterEventHotKey(reference) }
        references = []
        actions = [:]
    }

    #if DEBUG
    /// Runs the handler as macOS would, without sending a key press to other apps.
    static func simulate(_ number: UInt32) {
        var event: EventRef?
        CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, 0, &event)
        guard let event else { return }
        var id = EventHotKeyID(signature: 0x414C_4D4B, id: number)
        SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), MemoryLayout<EventHotKeyID>.size, &id)
        SendEventToEventTarget(event, GetApplicationEventTarget())
        ReleaseEvent(event)
    }
    #endif

    private static func installHandler() {
        guard !isInstalled else { return }
        isInstalled = true
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let pressed = id.id
            DispatchQueue.main.async { MainActor.assumeIsolated { HotKeys.actions[pressed]?() } }
            return noErr
        }, 1, &type, nil, nil)
    }
}
