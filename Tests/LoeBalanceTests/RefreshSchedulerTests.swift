import Foundation
import XCTest
@testable import LoeBalance

final class RefreshSchedulerTests: XCTestCase {
    func testStartRefreshesImmediatelyThenUsesConfiguredInterval() async {
        let sleeper = RecordingSleeper()
        let recorder = RefreshRecorder()
        let scheduler = RefreshScheduler(interval: 30, sleeper: sleeper, refresh: recorder.run)

        await scheduler.start()
        await sleeper.waitUntilRequested(1)

        let calls = await recorder.callCount
        let durations = await sleeper.requestedDurations
        XCTAssertEqual(calls, 1)
        XCTAssertEqual(durations.first, 30)
        await scheduler.stop()
    }

    func testIntervalUpdatesAreClampedAndUsedForTheNextCycle() async {
        let sleeper = RecordingSleeper()
        let recorder = RefreshRecorder()
        let scheduler = RefreshScheduler(interval: 30, sleeper: sleeper, refresh: recorder.run)

        await scheduler.start()
        await sleeper.waitUntilRequested(1)
        await scheduler.updateInterval(1)
        await sleeper.releaseNextSleep()
        await sleeper.waitUntilRequested(2)

        let durations = await sleeper.requestedDurations
        XCTAssertEqual(durations, [30, 1])
        await scheduler.stop()
    }

    func testManualRefreshSharesAnInFlightRefresh() async {
        let sleeper = RecordingSleeper()
        let recorder = RefreshRecorder()
        let scheduler = RefreshScheduler(interval: 30, sleeper: sleeper, refresh: recorder.run)

        await scheduler.start()
        await recorder.blockNextRefresh()
        await sleeper.waitUntilRequested(1)
        await sleeper.releaseNextSleep()
        await recorder.waitUntilBlocked()
        async let manual: Void = scheduler.refreshNow()
        await recorder.release()
        await manual

        let calls = await recorder.callCount
        XCTAssertEqual(calls, 2)
        await scheduler.stop()
    }

    func testOfflineResultPausesUntilNetworkRecovery() async {
        let sleeper = RecordingSleeper()
        let recorder = RefreshRecorder(results: [RefreshResult.fixture(state: .offline), .fixture()])
        let scheduler = RefreshScheduler(interval: 30, sleeper: sleeper, refresh: recorder.run)

        await scheduler.start()
        await sleeper.waitUntilRequested(1)
        await scheduler.networkBecameAvailable()

        let calls = await recorder.callCount
        XCTAssertEqual(calls, 2)
        await scheduler.stop()
    }

    func testRateLimitUsesRetryAfterThenResetsBackoffAfterSuccess() async {
        let sleeper = RecordingSleeper()
        let until = Date().addingTimeInterval(75)
        let recorder = RefreshRecorder(results: [RefreshResult.fixture(state: .rateLimited(until: until)), .fixture()])
        let scheduler = RefreshScheduler(interval: 30, sleeper: sleeper, refresh: recorder.run)

        await scheduler.start()
        await sleeper.waitUntilRequested(1)
        let durations = await sleeper.requestedDurations
        XCTAssertEqual(durations.first!, until.timeIntervalSinceNow, accuracy: 2)
        await sleeper.releaseNextSleep()
        await recorder.waitUntilCalled(2)
        let calls = await recorder.callCount
        XCTAssertEqual(calls, 2)
        await scheduler.stop()
    }

    func testTimerAndManualRefreshShareTheSameInFlightTask() async {
        let sleeper = RecordingSleeper()
        let recorder = RefreshRecorder()
        let scheduler = RefreshScheduler(interval: 30, sleeper: sleeper, refresh: recorder.run)

        await scheduler.start()
        await recorder.blockNextRefresh()
        await sleeper.waitUntilRequested(1)
        await sleeper.releaseNextSleep()
        await recorder.waitUntilBlocked()
        async let manual: Void = scheduler.refreshNow()
        await Task.yield()
        let callsWhileBlocked = await recorder.callCount
        XCTAssertEqual(callsWhileBlocked, 2)
        await recorder.release()
        await manual
        await scheduler.stop()
    }

    func testFailuresUseBoundedExponentialBackoff() async {
        let sleeper = RecordingSleeper()
        let recorder = RefreshRecorder(errors: [AppError.transport(URLError(.timedOut)), AppError.transport(URLError(.timedOut))])
        let scheduler = RefreshScheduler(interval: 30, sleeper: sleeper, refresh: recorder.run)

        await scheduler.start()
        await sleeper.waitUntilRequested(1)
        await sleeper.releaseNextSleep()
        await sleeper.waitUntilRequested(2)
        await sleeper.releaseNextSleep()
        await sleeper.waitUntilRequested(3)

        let durations = await sleeper.requestedDurations
        XCTAssertEqual(Array(durations.prefix(3)), [30, 10, 20])
        await scheduler.stop()
    }

    func testNoHeaderRateLimitUsesFullFallbackSequence() async {
        let sleeper = RecordingSleeper()
        let errors: [Error] = Array(repeating: AppError.rateLimited(retryAfter: nil), count: 6)
        let recorder = RefreshRecorder(errors: errors)
        let scheduler = RefreshScheduler(interval: 30, sleeper: sleeper, refresh: recorder.run)

        await scheduler.start()
        await sleeper.waitUntilRequested(1)
        for index in 0..<6 {
            await sleeper.releaseNextSleep()
            await sleeper.waitUntilRequested(2 + index)
        }

        let durations = await sleeper.requestedDurations
        XCTAssertEqual(Array(durations.dropFirst().prefix(6)), [10, 20, 40, 80, 160, 300])
        await scheduler.stop()
    }

    func testStopInFlightThenRestartIgnoresStaleCompletion() async {
        let sleeper = RecordingSleeper()
        let recorder = RefreshRecorder(blocked: true)
        let scheduler = RefreshScheduler(interval: 30, sleeper: sleeper, refresh: recorder.run)

        async let firstStart: Void = scheduler.start()
        await recorder.waitUntilStarted()
        await scheduler.stop()
        await recorder.release()
        await firstStart

        await recorder.unblock()
        await scheduler.start()
        let calls = await recorder.callCount
        XCTAssertEqual(calls, 2)
        await scheduler.stop()
    }

    func testStopCancelsLoopAndPendingSleep() async {
        let sleeper = RecordingSleeper()
        let recorder = RefreshRecorder()
        let scheduler = RefreshScheduler(interval: 30, sleeper: sleeper, refresh: recorder.run)

        await scheduler.start()
        await scheduler.stop()
        await sleeper.releaseAll()
        await Task.yield()

        let calls = await recorder.callCount
        XCTAssertEqual(calls, 1)
    }

    func testSystemWakeRefreshesImmediately() async {
        let sleeper = RecordingSleeper()
        let recorder = RefreshRecorder()
        let scheduler = RefreshScheduler(interval: 30, sleeper: sleeper, refresh: recorder.run)

        await scheduler.start()
        await sleeper.waitUntilRequested(1)
        await scheduler.systemDidWake()
        await recorder.waitUntilCalled(2)

        let calls = await recorder.callCount
        XCTAssertEqual(calls, 2)
        await scheduler.stop()
    }
}

actor RecordingSleeper: AsyncSleeping {
    private(set) var requestedDurations: [TimeInterval] = []
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var requestWaiters: [(target: Int, continuation: CheckedContinuation<Void, Never>)] = []

    func sleep(for seconds: TimeInterval) async throws {
        requestedDurations.append(seconds)
        let ready = requestWaiters.filter { requestedDurations.count >= $0.target }
        requestWaiters.removeAll { requestedDurations.count >= $0.target }
        ready.forEach { $0.continuation.resume() }
        try Task.checkCancellation()
        await withTaskCancellationHandler {
            await withCheckedContinuation { waiters.append($0) }
        } onCancel: {
            Task { await self.releaseAll() }
        }
        try Task.checkCancellation()
    }

    func releaseNextSleep() {
        guard !waiters.isEmpty else { return }
        waiters.removeFirst().resume()
    }

    func releaseAll() {
        let current = waiters
        waiters.removeAll()
        current.forEach { $0.resume() }
    }

    func waitUntilRequested(_ count: Int) async {
        guard requestedDurations.count < count else { return }
        await withCheckedContinuation { continuation in
            requestWaiters.append((count, continuation))
        }
    }
}

actor RefreshRecorder {
    private(set) var callCount = 0
    private var results: [Result<RefreshResult, Error>]
    private var blocked: Bool
    private var started = false
    private var continuation: CheckedContinuation<Void, Never>?
    private var blockedContinuation: CheckedContinuation<Void, Never>?
    private var callCountWaiters: [(target: Int, continuation: CheckedContinuation<Void, Never>)] = []
    private var isBlocked = false
    private var blockNext = false

    init(results: [RefreshResult] = [.fixture()], errors: [Error] = [], blocked: Bool = false) {
        self.results = results.map(Result.success) + errors.map(Result.failure)
        self.blocked = blocked
    }

    func run() async throws -> RefreshResult {
        callCount += 1
        let ready = callCountWaiters.filter { callCount >= $0.target }
        callCountWaiters.removeAll { callCount >= $0.target }
        ready.forEach { $0.continuation.resume() }
        started = true
        continuation?.resume()
        continuation = nil
        if blocked || blockNext {
            blockNext = false
            isBlocked = true
            blockedContinuation?.resume()
            blockedContinuation = nil
            await withCheckedContinuation { continuation = $0 }
            isBlocked = false
        }
        guard !results.isEmpty else { return .fixture() }
        return try results.removeFirst().get()
    }

    func waitUntilStarted() async {
        if !started { await withCheckedContinuation { continuation = $0 } }
    }

    func waitUntilCalled(_ count: Int) async {
        guard callCount < count else { return }
        await withCheckedContinuation { continuation in
            callCountWaiters.append((count, continuation))
        }
    }

    func waitUntilBlocked() async {
        if !isBlocked { await withCheckedContinuation { blockedContinuation = $0 } }
    }

    func release() { continuation?.resume(); continuation = nil }
    func blockNextRefresh() { blockNext = true }
    func unblock() { blocked = false }
}

private extension RefreshResult {
    static func fixture(state: ConnectionState = .online) -> Self {
        Self(snapshot: BalanceSnapshot(balance: Money(decimal: 1), todaySpend: nil, todayRequests: nil, updatedAt: Date()), events: [], connectionState: state)
    }
}
