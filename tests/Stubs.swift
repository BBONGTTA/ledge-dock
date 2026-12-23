import AppKit
import Combine

let testHome: URL = {
    guard let p = ProcessInfo.processInfo.environment["TEST_HOME"], !p.isEmpty else { fatalError("tests/run.sh로 실행하세요") }
    return URL(fileURLWithPath: p)
}()
let testAppSupport = testHome.appendingPathComponent("Library/Application Support")

func testDockPreference(_ key: CFString, _ app: CFString) -> Any? { nil }

final class TestDefaults {
    static let standard = TestDefaults()
    var values: [String: Any] = [:]
    func array(forKey k: String) -> [Any]? { values[k] as? [Any] }
    func double(forKey k: String) -> Double { values[k] as? Double ?? 0 }
    func string(forKey k: String) -> String? { values[k] as? String }
    func set(_ v: Any?, forKey k: String) { values[k] = v }
}

enum DockPosition: String {
    case bottom, left, right
    var vertical: Bool { self != .bottom }
}
enum WidgetKind: String { case nowPlaying, calendar, dev }

final class DockSettings: ObservableObject {
    static let shared = DockSettings()
    var position = DockPosition.bottom
    var iconSize = 48.0
    var magnification = false
    var magSize = 64.0
    var widgets: Set<String> = []
    func isOn(_ k: WidgetKind) -> Bool { widgets.contains(k.rawValue) }
}
final class DevServersModel {
    static let shared = DevServersModel()
    var servers: [Int] = []
}
enum CalendarWidget { static let textWidth: CGFloat = 170 }
