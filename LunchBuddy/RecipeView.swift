import AudioToolbox
import SwiftUI

/// The recipe with things to tick off while cooking.
struct RecipeView: View {
    @EnvironmentObject private var profile: Profile
    @Environment(\.dismiss) private var dismiss
    let dish: Dish
    @State private var ticked: Set<String> = []
    /// Set when another dish is opened in place of the first one.
    @State private var swapped: Dish?
    @State private var asking = false
    @State private var ready = false
    @State private var nothingElse = false

    private var shown: Dish { swapped ?? dish }
    /// One timer runs at a time, while the recipe is open.
    @State private var timer: (step: Int, ends: Date)?
    @State private var now = Date()
    @State private var timeUp = false
    @State private var rate = false
    private let clock = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
    private var missing: [String] { shown.needs.filter { !ticked.contains("food:\($0)") } }

    @Environment(\.openURL) private var openURL
    private func open(_ site: VideoSite) {
        if let url = URL(string: LunchPicker.videoLink(site, shown.name)) { openURL(url) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Button("Back") { dismiss() }
                Text(shown.name).font(.largeTitle.bold())
                Label("About \(LunchPicker.dishMinutes(shown)) min", systemImage: "clock").foregroundStyle(.secondary)
                Card {
                    Text("Ingredients").font(.headline)
                    Text("For one kid").font(.footnote).foregroundStyle(.secondary)
                    ForEach(shown.needs, id: \.self) { id in
                        if let food = Catalog.foods.first(where: { $0.id == id }) {
                            let amount = food.amount.isEmpty ? "" : "  (\(food.amount))"
                            row("food:\(id)", "\(food.emoji) \(food.label(glutenFree: profile.glutenFree))\(amount)")
                        }
                    }
                }
                Card {
                    Text("Instructions").font(.headline)
                    ForEach(Array(shown.steps.enumerated()), id: \.offset) { index, step in
                        row("step:\(index)", "\(index + 1). \(step)")
                        if let minutes = LunchPicker.stepMinutes(step) { timerButton(index, minutes) }
                    }
                }
                Card {
                    Text("Watch how it's made").font(.headline)
                    PrimaryButton(title: "\u{25B6} YouTube (best step-by-step)") { open(.youtube) }
                    ForEach([VideoSite.tiktok, .instagram, .facebook], id: \.self) { site in
                        Button(site.rawValue) { open(site) }.buttonStyle(.bordered)
                    }
                    Text("Don't have TikTok? Switch to a YouTube, Instagram or Facebook video.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                LabelWarning()
                Button("All done! \u{1F389}") { rate = true }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
                PrimaryButton(title: "Got everything?") {
                    if missing.isEmpty { ready = true } else { asking = true }
                }
            }
            .padding(20)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        // A new dish starts back at the top.
        .id(shown.name)
        .background(Color.page)
        .onReceive(clock) { time in
            now = time
            if let timer, time >= timer.ends {
                setTimer(nil)
                AudioServicesPlayAlertSound(1005)
                timeUp = true
            }
        }
        .onDisappear { setTimer(nil) }
        .alert("Time's up!", isPresented: $timeUp) { Button("OK") {} }
        .alert("Did \(profile.name(profile.kid)) like it?", isPresented: $rate) {
            Button("\u{1F44D} Yes") { finish(true) }
            Button("\u{1F44E} No") { finish(false) }
            Button("Not sure yet", role: .cancel) { dismiss() }
        }
        .alert("You're all set!", isPresented: $ready) {
            Button("Thanks") {}
        } message: {
            Text("Have fun cooking.")
        }
        .alert("Want another idea?", isPresented: $asking) {
            Button("Show me another") { openAnother() }
            Button("Keep this one", role: .cancel) {}
        } message: {
            Text("Not ticked yet: \(missingNames). If you don't have it today, I can find something else.")
        }
        .alert("I couldn't find another one with what you have.", isPresented: $nothingElse) {
            Button("OK") {}
        } message: {
            Text("Try tapping more foods on Meals.")
        }
    }

    private var missingNames: String {
        missing.compactMap { id in Catalog.foods.first { $0.id == id }?.label(glutenFree: profile.glutenFree).lowercased() }
            .joined(separator: ", ")
    }

    private func openAnother() {
        let meal = shown.meals.contains(profile.meal.id)
            ? profile.meal : Meal.allCases.first { shown.meals.contains($0.id) } ?? profile.meal
        let have = profile.picked.union(profile.usual)
            .union(shown.needs.filter { ticked.contains("food:\($0)") })
        guard let next = LunchPicker.another(than: shown, missing: Set(missing), meal: meal, have: have,
                                             rules: profile.rules, maxEffort: profile.effort,
                                             cuisine: shown.cuisines.contains(profile.cuisine.id) ? profile.cuisine : .any) else {
            nothingElse = true
            return
        }
        swapped = next
        ticked = []
        setTimer(nil)
    }

    private func finish(_ liked: Bool) {
        if profile.rating(shown.name) != liked { profile.rate(shown.name, liked) }
        dismiss()
    }

    private func setTimer(_ value: (step: Int, ends: Date)?) {
        timer = value
        // The screen stays on while something is counting down.
        UIApplication.shared.isIdleTimerDisabled = value != nil
    }

    private func timerButton(_ step: Int, _ minutes: Int) -> some View {
        let running = timer?.step == step
        let left = running ? max(0, Int(timer!.ends.timeIntervalSince(now).rounded(.up))) : 0
        return Button {
            now = Date()
            setTimer(running ? nil : (step, Date().addingTimeInterval(Double(minutes * 60))))
        } label: {
            Label(running ? "\(left / 60):\(String(format: "%02d", left % 60))  (tap to stop)" : "Start \(minutes) min timer",
                  systemImage: "timer")
                .monospacedDigit()
        }
        .buttonStyle(.bordered)
        .padding(.leading, 34)
    }

    private func row(_ key: String, _ label: String) -> some View {
        let done = ticked.contains(key)
        return Button { ticked.toggle(key) } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(done ? Color.brand : Color.secondary)
                Text(label)
                    .strikethrough(done)
                    .foregroundStyle(done ? Color.secondary : Color.primary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(done ? .isSelected : [])
    }
}
