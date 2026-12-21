// 설정 창 (S6 중 Dock 탭). 값을 바꾸면 미리보기와 실제 Dock이 동시에 바뀐다.
import SwiftUI
import AppKit

struct DockPreview: View {
    @ObservedObject var st = DockSettings.shared
    @ObservedObject var model = DockModel.shared
    private let gap: CGFloat = 6

    var body: some View {
        let paths = Array(model.allPinnedList.prefix(8))
        let base = CGFloat(st.iconSize)
        let n = CGFloat(max(paths.count, 1))
        let size = base * min(1, 420 / (n * (base + gap)))
        ZStack {
            RoundedRectangle(cornerRadius: 12).fill(Color.gray.opacity(0.18))
            HStack(spacing: gap) {
                ForEach(Array(paths.enumerated()), id: \.offset) { _, p in
                    Image(nsImage: IconCache.icon(p)).resizable().frame(width: size, height: size)
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16).fill(.ultraThinMaterial))
        }
        .frame(height: size + 60)
    }
}

struct SettingsView: View {
    let onRestore: () -> Void
    var body: some View {
        TabView {
            DockTab().tabItem { Label("Dock", systemImage: "dock.rectangle") }
            WidgetsTab().tabItem { Label("위젯", systemImage: "square.grid.2x2") }
            ProfilesTab().tabItem { Label("프로필", systemImage: "person.2") }
            GeneralTab(onRestore: onRestore).tabItem { Label("일반", systemImage: "gearshape") }
        }
        .frame(width: 500, height: 560)
    }
}

struct DockTab: View {
    @ObservedObject var st = DockSettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            DockPreview()
            Form {
                Picker("위치", selection: $st.position) {
                    ForEach(DockPosition.allCases) { Text($0.label).tag($0) }
                }.pickerStyle(.segmented)
                Picker("레이아웃", selection: $st.layout) {
                    ForEach(DockLayoutStyle.allCases) { Text($0.label).tag($0) }
                }.pickerStyle(.segmented)
                Toggle("자동 숨김", isOn: $st.autoHide)
                Toggle("주 모니터에만 Dock 표시", isOn: $st.primaryOnly)
                Toggle("화면 공유·녹화·스크린샷에서 숨김", isOn: $st.hideFromSharing)
                if st.layout == .fixed && !st.autoHide {
                    Text("고정 + 자동 숨김 끔: 최대화한 창이 Dock 자리를 피합니다(창이 열리거나 크기가 바뀔 때).")
                        .font(.caption).foregroundStyle(.secondary)
                }
                LabeledContent("크기 \(Int(st.iconSize))pt") {
                    Slider(value: $st.iconSize, in: 32...128, step: 1)
                }
                LabeledContent("Dock 투명도 \(Int(((1 - st.dockOpacity) * 100).rounded()))%") {
                    Slider(value: Binding(get: { 1 - st.dockOpacity }, set: { st.dockOpacity = 1 - $0 }), in: 0...0.85)
                }
            }
            .formStyle(.columns)
        }
        .padding(20)
    }
}

struct WidgetsTab: View {
    @ObservedObject var st = DockSettings.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("켜 둔 위젯은 프로필에 함께 저장됩니다.").font(.caption).foregroundStyle(.secondary)
            ForEach(WidgetKind.allCases) { k in
                Toggle(k.label, isOn: Binding(get: { st.isOn(k) }, set: { st.set(k, $0) }))
            }
            Divider()
            Text("• 지금 재생: 클릭 재생/일시정지, 옆으로 쓸기 이전/다음\n• 다음 일정: 켤 때 캘린더 허용을 묻습니다(읽기만)\n• 개발 서버: 열린 localhost 포트가 있을 때만 보입니다\n• 사용량 패널: 화면 오른쪽 가장자리(Dock이 오른쪽이면 왼쪽) 가운데에 커서를 0.3초 대면 나옵니다")
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
        }
        .padding(20)
    }
}

struct ProfilesTab: View {
    @ObservedObject var model = DockModel.shared
    @State private var selected: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("프로필은 앱 줄·앱 그룹·위치·크기를 한 묶음으로 저장합니다. 단축키 ⌃⌥1~9로 전환합니다.")
                .font(.caption).foregroundStyle(.secondary)
            List(selection: $selected) {
                ForEach(Array(model.profiles.enumerated()), id: \.element.id) { i, p in
                    HStack {
                        Image(systemName: p.id == model.activeID ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(p.id == model.activeID ? Color.accentColor : .secondary)
                        Text(p.name)
                        Spacer()
                        if i < 9 { Text("⌃⌥\(i + 1)").font(.caption).foregroundStyle(.secondary) }
                    }
                    .tag(p.id)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { model.switchProfile(p.id) }
                }
            }
            HStack {
                Button("전환") { if let s = selected { model.switchProfile(s) } }.disabled(selected == nil || selected == model.activeID)
                Button("새로 만들기…") {
                    if let n = Prompt.text("새 프로필 이름(현재 상태를 복사합니다)", initial: "프로필 \(model.profiles.count + 1)") { model.newProfile(name: n); selected = model.activeID }
                }
                Button("이름 바꾸기…") {
                    if let s = selected, let cur = model.profiles.first(where: { $0.id == s }),
                       let n = Prompt.text("프로필 이름", initial: cur.name) { model.renameProfile(s, to: n) }
                }.disabled(selected == nil)
                Spacer()
                Button("삭제", role: .destructive) {
                    if let s = selected, Prompt.confirm("프로필을 삭제할까요?", "되돌릴 수 없습니다.", ok: "삭제") { model.deleteProfile(s); selected = nil }
                }.disabled(selected == nil || model.profiles.count <= 1)
            }
        }
        .padding(20)
    }
}

struct GeneralTab: View {
    @State private var accessibility = AXIsProcessTrusted()
    @State private var screenRec = CGPreflightScreenCaptureAccess()
    let onRestore: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("권한").font(.headline)
            HStack {
                Label(accessibility ? "손쉬운 사용 허용됨" : "손쉬운 사용 허용 필요",
                      systemImage: accessibility ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(accessibility ? .green : .orange)
                if !accessibility {
                    Button("설정 열기") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                    }
                }
            }
            Text("창 복원·배지·창 자리 피하기에 필요합니다.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Label(screenRec ? "화면 기록 허용됨" : "화면 기록 허용 필요(선택)",
                      systemImage: screenRec ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(screenRec ? .green : .orange)
                if !screenRec {
                    Button("허용 요청") {
                        if !CGRequestScreenCaptureAccess() {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
                        }
                    }
                }
            }
            Text("창 미리보기에서 창 이미지를 보이는 데만 씁니다. 허용하지 않으면 창 제목만 보입니다.").font(.caption).foregroundStyle(.secondary)
            Divider()
            Text("단축키").font(.headline)
            Text("⌃⌥1~9  프로필 전환\n⌃⌥D  Dock 보이기/숨기기").font(.callout)
            Divider()
            Button("순정 Dock 복구 (DockMine 종료)", action: onRestore)
            Spacer()
        }
        .padding(20)
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in accessibility = AXIsProcessTrusted(); screenRec = CGPreflightScreenCaptureAccess() }
    }
}

final class SettingsWindowController {
    private var window: NSWindow?
    private var observer: Any?

    func open(onRestore: @escaping () -> Void) {
        if let w = window { NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil); return }
        let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(onRestore: onRestore)))
        w.title = "Ledge 설정"
        w.styleMask = [.titled, .closable]
        w.isReleasedWhenClosed = false
        w.center()
        window = w
        DockModel.shared.uiLocks += 1          // 설정 중에는 Dock이 숨지 않아 바뀌는 모습을 볼 수 있다
        NotificationCenter.default.post(name: .dockShowRequest, object: nil)
        observer = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
            DockModel.shared.uiLocks -= 1
            self?.window = nil
            if let o = self?.observer { NotificationCenter.default.removeObserver(o) }
        }
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }
}

extension Notification.Name { static let dockShowRequest = Notification.Name("DockMineShowRequest") }
