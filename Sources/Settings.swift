// 외형 설정 (F2.1~F2.4). 값은 UserDefaults에 저장한다.
import AppKit
import SwiftUI

enum DockPosition: String, CaseIterable, Identifiable {
    case bottom, top, left, right
    var id: String { rawValue }
    var label: String { ["bottom": "아래", "top": "위", "left": "왼쪽", "right": "오른쪽"][rawValue]! }
    var vertical: Bool { self == .left || self == .right }
    /// 확대할 때 커지는 방향의 반대(= 화면 가장자리 쪽) 기준점
    var anchor: UnitPoint { [.bottom: .bottom, .top: .top, .left: .leading, .right: .trailing][self]! }
    var popoverEdge: Edge { [.bottom: .top, .top: .bottom, .left: .trailing, .right: .leading][self]! }
    /// 튀어 오르는 방향(화면 안쪽)
    var bounce: CGSize {
        switch self {
        case .bottom: return CGSize(width: 0, height: -14)
        case .top: return CGSize(width: 0, height: 14)
        case .left: return CGSize(width: 14, height: 0)
        case .right: return CGSize(width: -14, height: 0)
        }
    }
}

enum DockLayoutStyle: String, CaseIterable, Identifiable {
    case floating, fixed
    var id: String { rawValue }
    var label: String { self == .floating ? "떠 있음" : "고정" }
}

final class DockSettings: ObservableObject {
    static let shared = DockSettings()
    private let d = UserDefaults.standard

    @Published var position: DockPosition { didSet { d.set(position.rawValue, forKey: "position") } }
    @Published var layout: DockLayoutStyle { didSet { d.set(layout.rawValue, forKey: "layout") } }
    @Published var autoHide: Bool { didSet { d.set(autoHide, forKey: "autoHide") } }
    /// Dock 배경 유리의 불투명도(0.15~1). 아이콘은 그대로 보인다.
    @Published var dockOpacity: Double { didSet { d.set(dockOpacity, forKey: "dockOpacity") } }
    @Published var iconSize: Double { didSet { d.set(iconSize, forKey: "iconSize") } }
    // 확대 효과는 제거했다. 프로필 파일 호환을 위해 값만 남기고 쓰지 않는다.
    var magnification: Bool { get { false } set {} }
    var magSize: Double = 80
    /// 켜 둔 위젯 (프로필에 함께 저장)
    @Published var widgets: Set<String> { didSet { d.set(Array(widgets).sorted(), forKey: "widgets") } }
    func isOn(_ k: WidgetKind) -> Bool { widgets.contains(k.rawValue) }
    func set(_ k: WidgetKind, _ on: Bool) { if on { widgets.insert(k.rawValue) } else { widgets.remove(k.rawValue) } }
    @Published var primaryOnly: Bool { didSet { d.set(primaryOnly, forKey: "primaryOnly") } }
    @Published var hideFromSharing: Bool { didSet { d.set(hideFromSharing, forKey: "hideFromSharing") } }
    @Published var reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency

    init() {
        position = DockPosition(rawValue: d.string(forKey: "position") ?? "") ?? .bottom
        layout = DockLayoutStyle(rawValue: d.string(forKey: "layout") ?? "") ?? .floating
        autoHide = d.object(forKey: "autoHide") as? Bool ?? true
        iconSize = d.object(forKey: "iconSize") as? Double ?? 48
        dockOpacity = min(1, max(0.15, d.object(forKey: "dockOpacity") as? Double ?? 1))
        primaryOnly = d.bool(forKey: "primaryOnly")
        hideFromSharing = d.bool(forKey: "hideFromSharing")
        widgets = (d.array(forKey: "widgets") as? [String]).map(Set.init) ?? Set(WidgetKind.allCases.filter(\.defaultOn).map(\.rawValue))
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        }
    }

    /// (확대를 뺐으므로 여유 없음)
    var extra: CGFloat { 0 }
}

