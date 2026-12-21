import SwiftUI
import WidgetKit

/// Today's planned lunch on the Home Screen. The app leaves the lunches in the
/// shared group; nothing is worked out here.
struct LunchEntry: TimelineEntry {
    let date: Date
    let title: String
    let lines: [String]
}

struct LunchProvider: TimelineProvider {
    func placeholder(in context: Context) -> LunchEntry {
        LunchEntry(date: Date(), title: "Today's lunch", lines: ["Grilled cheese"])
    }

    func getSnapshot(in context: Context, completion: @escaping (LunchEntry) -> Void) {
        completion(entry(for: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LunchEntry>) -> Void) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // One entry a day, so it moves on at midnight without opening the app.
        let entries = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }.map(entry)
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(for date: Date) -> LunchEntry {
        let days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday"]
        let index = Calendar.current.component(.weekday, from: date) - 2
        guard days.indices.contains(index) else {
            return LunchEntry(date: date, title: "Weekend", lines: ["No school lunch today."])
        }
        let week = UserDefaults(suiteName: "group.com.obliprabu.lunchbuddy")?
            .dictionary(forKey: "lunches") as? [String: [String]]
        let lines = week?[days[index]] ?? []
        return LunchEntry(date: date, title: "Today's lunch", lines: lines.isEmpty ? ["Nothing planned."] : lines)
    }
}

struct LunchWidgetView: View {
    let entry: LunchEntry

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 4) {
            Text(entry.title).font(.caption.bold()).foregroundStyle(.blue)
            ForEach(entry.lines, id: \.self) { Text($0).font(.headline).minimumScaleFactor(0.7) }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if #available(iOS 17.0, *) {
            content.containerBackground(.background, for: .widget)
        } else {
            content.padding()
        }
    }
}

@main
struct LunchWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LunchWidget", provider: LunchProvider()) { LunchWidgetView(entry: $0) }
            .configurationDisplayName("Today's lunch")
            .description("The lunch planned for today.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
