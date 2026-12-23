// 사용 한도가 정한 지점을 넘으면 사용량 패널을 한 번 띄운다. 지점마다 그 한도 주기당 한 번.
import Foundation

struct LimitAlert: Equatable {
    var reset: Double = 0       // 그 주기의 리셋 시각(1970 기준 초)
    var fired: Set<Int> = []

    enum Window: String {
        case fiveHour, weekly
        /// 지점은 "사용한 %"다. `defaults write io.github.bbongtta.ledge weeklyAlertAt -array -int 70 -int 95`처럼 바꾼다.
        var thresholds: [Int] {
            (UserDefaults.standard.array(forKey: "\(rawValue)AlertAt") as? [Int]) ?? (self == .weekly ? [50, 90] : [80])
        }
    }

    /// 새로 넘은 지점이 있으면 true. 한 번에 여러 지점을 넘어도 한 번만 띄운다.
    mutating func update(percent: Double, resetsAt: Date, thresholds: [Int]) -> Bool {
        // 리셋 시각은 조회마다 조금 흔들릴 수 있어 한 시간 넘게 달라져야 새 주기로 본다
        if abs(resetsAt.timeIntervalSince1970 - reset) > 3600 { fired = [] }
        reset = resetsAt.timeIntervalSince1970
        let new = thresholds.filter { percent >= Double($0) && !fired.contains($0) }
        fired.formUnion(new)
        return !new.isEmpty
    }

    static func load(_ w: Window) -> LimitAlert {
        let d = UserDefaults.standard
        return LimitAlert(reset: d.double(forKey: "\(w.rawValue)AlertReset"), fired: Set(d.array(forKey: "\(w.rawValue)AlertFired") as? [Int] ?? []))
    }
    func save(_ w: Window) {
        UserDefaults.standard.set(reset, forKey: "\(w.rawValue)AlertReset")
        UserDefaults.standard.set(fired.sorted(), forKey: "\(w.rawValue)AlertFired")
    }
}
