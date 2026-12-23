// 키보드 잠금: 키보드 닦을 때 쓴다. 키보드 입력만 막고 트랙패드·마우스는 그대로 된다.
// 독의 잠금 칸을 눌러 켜고 끈다. 안전장치로 3분 뒤 자동으로 풀린다. 전원 버튼은 막지 않는다.
import AppKit
import SwiftUI

final class KeyboardLock: ObservableObject {
    static let shared = KeyboardLock()
    static let limit = 180
    @Published private(set) var locked = false
    @Published private(set) var remaining = 0
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var timer: Timer?
    private var overlay: NSPanel?

    /// 독의 칸은 잠글 때만 쓴다. 풀 때는 화면 가운데 "키보드 잠금 해제" 버튼을 눌러야 한다(닦다가 실수로 풀리지 않게).
    func toggle() { if !locked { lock() } }

    private func showOverlay() {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 150), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.worksWhenModal = true     // 확인 대화상자가 떠 있어도 해제 버튼이 눌리게
        p.contentView = NSHostingView(rootView: KeyboardUnlockView())
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true
        p.level = .screenSaver
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.hidesOnDeactivate = false
        if let f = NSScreen.main?.frame { p.setFrameOrigin(NSPoint(x: f.midX - 150, y: f.midY - 75)) }
        p.orderFrontRegardless()
        overlay = p
    }

    func lock() {
        guard !locked else { return }
        // 키 누름·뗌·보조키·미디어키(시스템 이벤트 14)를 모두 버린다
        let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue) | (1 << 14)
        let cb: CGEventTapCallBack = { _, type, event, _ in
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let t = KeyboardLock.shared.tap { CGEvent.tapEnable(tap: t, enable: true) }
                return Unmanaged.passUnretained(event)
            }
            return nil
        }
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: mask, callback: cb, userInfo: nil) else {
            NSApp.activate(ignoringOtherApps: true)
            let a = NSAlert()
            a.messageText = "키보드를 잠글 수 없습니다"
            a.informativeText = "손쉬운 사용 허용이 필요합니다. 시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용에서 Ledge를 켜 주세요."
            a.runModal()
            return
        }
        tap = t
        source = CFMachPortCreateRunLoopSource(nil, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        locked = true
        showOverlay()
        remaining = Self.limit
        DockModel.shared.uiLocks += 1                 // 잠긴 동안 독이 숨지 않게(해제 칸이 보이도록)
        // 메뉴·모달이 열려 있어도 자동 해제가 멈추지 않게 common 모드에 넣는다
        let deadline = Date().addingTimeInterval(TimeInterval(Self.limit))
        let t1 = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.remaining = max(0, Int(deadline.timeIntervalSinceNow.rounded(.up)))
            if self.remaining == 0 { self.unlock() }
        }
        RunLoop.main.add(t1, forMode: .common)
        timer = t1
    }

    func unlock() {
        guard locked else { return }
        timer?.invalidate(); timer = nil
        if let t = tap { CGEvent.tapEnable(tap: t, enable: false) }
        if let s = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes) }
        tap = nil; source = nil
        locked = false
        overlay?.orderOut(nil); overlay = nil
        DockModel.shared.uiLocks -= 1
    }
}

struct KeyboardUnlockView: View {
    @ObservedObject var kb = KeyboardLock.shared
    var body: some View {
        VStack(spacing: 12) {
            Label("키보드 잠금 중", systemImage: "lock.fill").font(.system(size: 15, weight: .semibold))
            Text(String(format: "%d:%02d 뒤 자동으로 풀립니다", kb.remaining / 60, kb.remaining % 60))
                .font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary)
            Button { kb.unlock() } label: {
                Text("키보드 잠금 해제").font(.system(size: 14, weight: .semibold)).frame(width: 200, height: 34)
            }.buttonStyle(.borderedProminent).tint(.red)
        }
        .padding(22)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(8)
    }
}

struct KeyboardLockTile: View {
    @ObservedObject var kb = KeyboardLock.shared
    @ObservedObject var model = DockModel.shared
    var body: some View {
        DockTile {
            ZStack {
                RoundedRectangle(cornerRadius: model.iconSize * 0.22, style: .continuous)
                    .fill(kb.locked ? Color.red.opacity(0.85) : Color.primary.opacity(0.1))
                VStack(spacing: 0) {
                    Image(systemName: kb.locked ? "lock.fill" : "keyboard").font(.system(size: model.iconSize * (kb.locked ? 0.34 : 0.42)))
                        .foregroundStyle(kb.locked ? .white : .secondary)
                    if kb.locked {
                        Text(String(format: "%d:%02d", kb.remaining / 60, kb.remaining % 60))
                            .font(.system(size: model.iconSize * 0.2, weight: .semibold).monospacedDigit()).foregroundStyle(.white)
                    }
                }
            }
            .frame(width: model.iconSize, height: model.iconSize)
        }
        .contentShape(Rectangle())
        .help(kb.locked ? "키보드 잠금 중 — 화면 가운데 버튼으로 해제" : "키보드 잠금(닦을 때) — 트랙패드는 계속 됩니다")
        .accessibilityElement(children: .ignore).accessibilityLabel(kb.locked ? "키보드 잠금 중" : "키보드 잠금").accessibilityAddTraits(.isButton)
        .accessibilityAction { kb.toggle() }
        .onTapGesture { kb.toggle() }
    }
}
