import SwiftUI
import WidgetKit

struct BalanceEntry: TimelineEntry {
    let date: Date
    let display: WidgetSnapshot?
}

struct BalanceProvider: TimelineProvider {
    func placeholder(in context: Context) -> BalanceEntry {
        BalanceEntry(date: .now, display: WidgetSnapshot(
            balance: "$28.64", today: "$1.36", month: "$24.70", requests: "128",
            updated: .now, status: "", shake: 4))
    }

    private func current() -> BalanceEntry {
        let data = UserDefaults(suiteName: WidgetSnapshot.domain)?.data(forKey: WidgetSnapshot.key)
        let display = data.flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) }
        return BalanceEntry(date: .now, display: display)
    }

    func getSnapshot(in context: Context, completion: @escaping (BalanceEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BalanceEntry>) -> Void) {
        completion(Timeline(entries: [current()], policy: .never))
    }
}

struct BalanceWidgetView: View {
    let display: WidgetSnapshot?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "wallet.bifold.fill").foregroundStyle(.mint).widgetAccentable()
                Text("LoeBalance").fontWeight(.semibold)
                Spacer()
                if let display {
                    if !display.status.isEmpty { Text(display.status).foregroundStyle(.orange) }
                    Text(display.updated, style: .time).monospacedDigit().foregroundStyle(.secondary)
                }
            }.font(.system(size: 13))
            Spacer(minLength: 2)
            if let display {
                let travel = reduceMotion ? 0 : display.shake
                Text(display.balance)
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                    .id(display.balance)
                    .transition(travel == 0 ? .identity : .asymmetric(
                        insertion: .offset(x: CGFloat(travel)),
                        removal: .opacity.animation(.linear(duration: 0.01))
                    ))
                    .animation(travel == 0 ? nil : .spring(response: 0.18, dampingFraction: 0.38), value: display.balance)
                    .privacySensitive()
                Spacer(minLength: 4)
                Divider()
                Spacer(minLength: 4)
                HStack(spacing: 10) {
                    metric("今日花费", display.today)
                    metric("本月花费", display.month)
                    metric("今日请求", display.requests)
                }
            } else {
                Text("打开 LoeBalance 并登录").font(.headline)
                Spacer()
            }
        }
        .containerBackground(for: .widget) { Color(nsColor: .windowBackgroundColor) }
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 16, weight: .semibold, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.55).privacySensitive()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

@main
struct LoeBalanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshot.kind, provider: BalanceProvider()) { entry in
            BalanceWidgetView(display: entry.display)
        }
        .configurationDisplayName("LoeBalance")
        .description("查看余额、今日与本月花费及今日请求次数。")
        .supportedFamilies([.systemMedium])
    }
}
