import Foundation

// Compiled into the app and extension. No account identifiers, usage records or credentials.
struct WidgetSnapshot: Codable, Equatable, Sendable {
    static let kind = "LoeBalanceWidget"
    static let domain = "cx.loe.LoeBalance.WidgetDisplay"
    static let key = "display"
    let balance: String
    let today: String
    let month: String
    let requests: String
    let updated: Date
    let status: String
    let shake: Int

    func needsReload(after old: Self?) -> Bool {
        guard let old else { return true }
        return balance != old.balance || today != old.today || month != old.month ||
            requests != old.requests || status != old.status || shake != old.shake ||
            abs(updated.timeIntervalSince(old.updated)) >= 60
    }
}
