import Foundation

actor BalanceService {
    private let api: any APIClientProtocol
    private let auth: AuthManager
    private let snapshotStore: any SnapshotStoreProtocol
    private let reconciler: BalanceReconciler
    private let now: @Sendable () -> Date
    private let usagePageSize: Int

    private var priorDays: (userID: Int64, day: Date, zone: TimeZone, spend: Money)?
    private var monthRetryAfter: Date?
    private var refreshTask: Task<RefreshResult, Error>?

    init(
        api: any APIClientProtocol,
        auth: AuthManager,
        snapshotStore: any SnapshotStoreProtocol,
        reconciler: BalanceReconciler = BalanceReconciler(),
        now: @escaping @Sendable () -> Date = { Date() },
        usagePageSize: Int = 100
    ) {
        self.api = api
        self.auth = auth
        self.snapshotStore = snapshotStore
        self.reconciler = reconciler
        self.now = now
        self.usagePageSize = usagePageSize
    }

    func refresh() async throws -> RefreshResult {
        if let refreshTask {
            return try await refreshTask.value
        }

        let task = Task { [self] in
            try await performRefresh()
        }
        refreshTask = task
        defer { refreshTask = nil }
        return try await task.value
    }

    func clearBaseline() async throws {
        priorDays = nil
        monthRetryAfter = nil
        try snapshotStore.save(.empty)
    }

    private func monthSpend(token: String, userID: Int64?, today: Money?, date: Date) async -> Money? {
        guard let today else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let day = calendar.startOfDay(for: date)
        if calendar.component(.day, from: day) == 1 { return today }
        if let userID, let priorDays, priorDays.userID == userID,
           priorDays.day == day, priorDays.zone == calendar.timeZone {
            return priorDays.spend + today
        }
        if let monthRetryAfter, date < monthRetryAfter { return nil }
        guard let start = calendar.dateInterval(of: .month, for: day)?.start,
              let yesterday = calendar.date(byAdding: .day, value: -1, to: day) else { return nil }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = calendar
        format.timeZone = calendar.timeZone
        format.dateFormat = "yyyy-MM-dd"
        let spend: Money
        do {
            spend = try await api.fetchSpend(
                accessToken: token, from: format.string(from: start),
                through: format.string(from: yesterday), timeZone: calendar.timeZone
            )
        } catch {
            // An optional statistic should not retry at the one-second balance polling rate.
            monthRetryAfter = date.addingTimeInterval(60)
            if case AppError.rateLimited(let retryAfter?) = error {
                monthRetryAfter = retryAfter
            }
            return nil
        }
        monthRetryAfter = nil
        if let userID { priorDays = (userID, day, calendar.timeZone, spend) }
        return spend + today
    }

    private func performRefresh() async throws -> RefreshResult {
        let persisted = try snapshotStore.load() ?? .empty

        return try await auth.withAccessToken { [api, usagePageSize] token in
            async let currentUser = api.fetchCurrentUser(accessToken: token)
            async let dashboard = api.fetchDashboardStats(accessToken: token)
            async let usage = api.fetchUsage(accessToken: token, pageSize: usagePageSize)

            let user = try await currentUser
            let stats = try? await dashboard
            let date = now()
            let snapshot = BalanceSnapshot(
                balance: user.balance,
                todaySpend: stats?.todayActualCost,
                monthSpend: await self.monthSpend(token: token, userID: user.id, today: stats?.todayActualCost, date: date),
                todayRequests: stats?.todayRequests,
                updatedAt: date
            )
            guard let records = try? await usage else {
                return RefreshResult(snapshot: snapshot, events: [], connectionState: .online)
            }
            let unseen = records
                .filter { !persisted.recentUsageIDs.contains($0.id) }
                .sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }

            let events: [BalanceAnimationEvent]
            if let previous = persisted.cachedSnapshot {
                events = reconciler.reconcile(
                    previousBalance: previous.balance,
                    currentBalance: snapshot.balance,
                    unseenUsage: unseen
                )
            } else {
                events = []
            }

            var nextState = PersistedSnapshotState(
                cachedSnapshot: snapshot,
                watermarkTime: records.map(\.createdAt).max() ?? persisted.watermarkTime,
                recentUsageIDs: persisted.recentUsageIDs
            )
            nextState.recordUsageIDs(records.map(\.id))
            try snapshotStore.save(nextState)

            return RefreshResult(snapshot: snapshot, events: events, connectionState: .online)
        }
    }
}
