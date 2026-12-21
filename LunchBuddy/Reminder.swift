import SwiftUI
import UserNotifications
import WidgetKit

/// Tells the widget and the 6 pm reminders what is planned.
@MainActor
enum Planned {
    /// The widget runs separately, so the lunches are left where both can read them.
    static func publish(_ profile: Profile) {
        let week = Dictionary(uniqueKeysWithValues: LunchPicker.days.map { ($0, profile.lunches($0)) })
        UserDefaults(suiteName: "group.com.obliprabu.lunchbuddy")?.set(week, forKey: "lunches")
        WidgetCenter.shared.reloadAllTimelines()
        remind(profile, week: week)
    }

    private static func remind(_ profile: Profile, week: [String: [String]]) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: LunchPicker.days.map { "lunch-\($0)" })
        guard profile.remind else { return }
        for (index, day) in LunchPicker.days.enumerated() {
            guard let lunches = week[day], !lunches.isEmpty else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Tomorrow's lunch"
            content.body = lunches.joined(separator: ", ") + ". Do you have everything?"
            content.sound = .default
            var when = DateComponents()
            when.weekday = index + 1 // Sunday is 1, and reminds about Monday.
            when.hour = 18
            center.add(UNNotificationRequest(identifier: "lunch-\(day)", content: content,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)))
        }
    }
}

struct ReminderCard: View {
    @EnvironmentObject private var profile: Profile
    @State private var refused = false

    var body: some View {
        Card {
            Toggle("Evening reminder", isOn: $profile.remind).font(.headline)
            Text("Around 6 pm: tomorrow's planned lunch.").font(.subheadline).foregroundStyle(.secondary)
            if refused {
                Text("Notifications are off for this app. Turn them on in Settings.").font(.footnote)
            }
        }
        .onChange(of: profile.remind) { on in
            guard on else {
                Planned.publish(profile)
                return
            }
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { allowed, _ in
                Task { @MainActor in
                    refused = !allowed
                    if !allowed { profile.remind = false }
                    Planned.publish(profile)
                }
            }
        }
    }
}
