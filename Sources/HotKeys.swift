// 전역 단축키 (F3.3): ⌃⌥1~9 프로필 전환, ⌃⌥D Dock 보이기/숨기기. 권한이 필요 없는 Carbon 방식.
import Carbon
import AppKit

enum HotKeys {
    nonisolated(unsafe) private static var actions: [UInt32: () -> Void] = [:]
    nonisolated(unsafe) private static var refs: [EventHotKeyRef] = []
    nonisolated(unsafe) private static var installed = false

    static func register(key: UInt32, id: UInt32, action: @escaping () -> Void) {
        if !installed {
            installed = true
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var hk = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                  MemoryLayout<EventHotKeyID>.size, nil, &hk)
                DispatchQueue.main.async { HotKeys.actions[hk.id]?() }
                return noErr
            }, 1, &spec, nil, nil)
        }
        actions[id] = action
        var ref: EventHotKeyRef?
        let hkID = EventHotKeyID(signature: OSType(0x444D4B31), id: id)   // 'DMK1'
        if RegisterEventHotKey(key, UInt32(controlKey | optionKey), hkID, GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
            refs.append(ref)
        }
    }

    /// 숫자 1~9의 가상 키 코드
    static let digitCodes: [UInt32] = [18, 19, 20, 21, 23, 22, 26, 28, 25]
    static let keyD: UInt32 = 2
}
