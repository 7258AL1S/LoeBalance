import Foundation
import WidgetKit

@MainActor
final class WidgetPublisher {
    private var last: WidgetSnapshot?
    private let defaults: UserDefaults
    private let reload: () -> Void

    init(defaults: UserDefaults = UserDefaults(suiteName: WidgetSnapshot.domain)!,
         reload: @escaping () -> Void = { WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshot.kind) }) {
        self.defaults = defaults
        self.reload = reload
    }

    func publish(_ snapshot: BalanceSnapshot, connection: ConnectionState, shake: ShakeStrength) {
        let status: String
        switch connection {
        case .online: status = ""
        case .offline: status = "离线"
        case .rateLimited: status = "限流"
        case .invalidData: status = "数据异常"
        case .loginRequired: clear(); return
        }
        let display = WidgetSnapshot(
            balance: snapshot.balance.currencyText, today: snapshot.todaySpend?.currencyText ?? "—",
            month: snapshot.monthSpend?.currencyText ?? "—",
            requests: snapshot.todayRequests.map { $0.formatted() } ?? "—",
            updated: snapshot.updatedAt, status: status,
            shake: shake == .off ? 0 : shake == .weak ? 4 : 8
        )
        guard display.needsReload(after: last), let data = try? JSONEncoder().encode(display) else { return }
        last = display
        defaults.set(data, forKey: WidgetSnapshot.key)
        reload()
    }

    func clear() {
        last = nil
        defaults.removeObject(forKey: WidgetSnapshot.key)
        reload()
    }
}
