import SwiftUI

// Kids, ratings, the week plan and the shopping list.

/// Whose answers are showing. Only appears once there is more than one kid.
struct KidPicker: View {
    @EnvironmentObject private var profile: Profile

    var body: some View {
        if profile.kids.count > 1 {
            Chips(items: profile.kids.map { (String($0), "\u{1F9D2} \(profile.name($0))") },
                  selected: [String(profile.kid)]) { if let id = Int($0) { profile.choose(id) } }
        }
    }
}

struct KidsCard: View {
    @EnvironmentObject private var profile: Profile
    private enum Asking { case rename, add }
    @State private var asking: Asking?
    @State private var name = ""
    @State private var removing = false

    var body: some View {
        Card {
            Text("Kids").font(.title2.bold())
            Text("Each kid has their own diet, allergies and favorites.").foregroundStyle(.secondary)
            KidPicker()
            Button("Rename \(profile.name(profile.kid))") {
                name = profile.name(profile.kid)
                asking = .rename
            }
            .buttonStyle(.bordered)
            Button("Add a kid") {
                name = ""
                asking = .add
            }
            .buttonStyle(.bordered)
            if profile.kids.count > 1 {
                Button("Remove \(profile.name(profile.kid))", role: .destructive) { removing = true }
                    .buttonStyle(.bordered)
            }
        }
        .alert(asking == .add ? "Add a kid" : "Rename",
               isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } })) {
            TextField("Kid's first name", text: $name)
            Button("Save") {
                let value = String(name.trimmingCharacters(in: .whitespaces).prefix(20))
                guard !value.isEmpty else { return }
                if asking == .add { profile.addKid(value) } else { profile.rename(profile.kid, value) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if asking == .add { Text("Set their diet and allergies below after adding them.") }
        }
        .alert("Remove \(profile.name(profile.kid)) and everything saved for them?", isPresented: $removing) {
            Button("Remove", role: .destructive) { profile.removeKid(profile.kid) }
            Button("Cancel", role: .cancel) {}
        }
    }
}

/// The buttons under a dish for rating it, planning it and shopping for it.
struct DishExtras: View {
    @EnvironmentObject private var profile: Profile
    let dish: Dish
    var missing: [String]?
    @State private var note: String?

    var body: some View {
        Text("Did \(profile.name(profile.kid)) like it?").font(.subheadline).foregroundStyle(.secondary)
        Chips(items: [("yes", "\u{1F44D} Liked it"), ("no", "\u{1F44E} Didn't")],
              selected: profile.rating(dish.name).map { [$0 ? "yes" : "no"] } ?? []) {
            profile.rate(dish.name, $0 == "yes")
        }
        if dish.meals.contains(Meal.lunch.id) {
            Menu {
                ForEach(LunchPicker.days, id: \.self) { day in
                    Button(day) {
                        profile.plan[day] = dish.name
                        note = "Planned for \(day)."
                    }
                }
            } label: {
                Label("Add to my week", systemImage: "calendar.badge.plus")
            }
            .buttonStyle(.bordered)
        }
        PhotoButton(dish: dish.name)
        if let missing, !missing.isEmpty {
            Button {
                profile.shopping.formUnion(missing)
                profile.bought.subtract(missing)
                note = "Added to your shopping list."
            } label: {
                Label("Add missing to shopping list", systemImage: "cart.badge.plus")
            }
            .buttonStyle(.bordered)
        }
        if let note { Text(note).font(.footnote) }
    }
}

struct WeekView: View {
    @EnvironmentObject private var profile: Profile
    @State private var replacing = false
    @State private var cooking: Dish?
    @State private var note: String?

    var body: some View {
        let dishes = Dictionary(Catalog.dishes.map { ($0.name, $0) }) { first, _ in first }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                AppearanceButton()
                Text("This week").font(.largeTitle.bold())
                KidPicker()
                Text("Lunches for every day, weekends too. Pick a cuisine for each day if you like.").foregroundStyle(.secondary)
                PackingCard()
                PrimaryButton(title: "Fill my week") {
                    if profile.plan.isEmpty { fill() } else { replacing = true }
                }
                ForEach(LunchPicker.days, id: \.self) { day in
                    let dish = profile.plan[day].flatMap { dishes[$0] }
                    let safe = dish.map { LunchPicker.isSafe($0, profile.rules) } ?? false
                    Card {
                        Text(day).font(.subheadline.bold()).foregroundStyle(Color.brand)
                        if let dish {
                            Text(safe ? dish.name : "\u{26A0}\u{FE0F} \(dish.name) doesn't fit this profile anymore")
                                .font(.title3.bold())
                        } else {
                            Text("Nothing planned").font(.title3).foregroundStyle(.secondary)
                        }
                        if let dish, safe {
                            Button("See the recipe") { cooking = dish }.buttonStyle(.bordered)
                        }
                        Menu("Cuisine: \(cuisine(day).title)") {
                            ForEach(Cuisine.allCases) { option in
                                Button(option.title) {
                                    profile.dayCuisine[day] = option == .any ? nil : option.rawValue
                                }
                            }
                        }
                        Menu("Choose") {
                            ForEach(choices.filter { cuisine(day) == .any || $0.cuisines.contains(cuisine(day).rawValue) }, id: \.name) { choice in
                                Button(choice.name) { profile.plan[day] = choice.name }
                            }
                        }
                        .buttonStyle(.bordered)
                        if dish != nil {
                            Button("Remove", role: .destructive) { profile.plan[day] = nil }.buttonStyle(.bordered)
                        }
                    }
                }
                let needed = planned(dishes)
                if !needed.isEmpty {
                    PrimaryButton(title: "Add this week's food to shopping list") {
                        profile.shopping.formUnion(needed)
                        profile.bought.subtract(needed)
                        note = "Added. Tick off what you already have."
                    }
                }
                if let note { Text(note).font(.footnote) }
            }
            .padding(20)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Color.page)
        .sheet(item: $cooking) { RecipeView(dish: $0).environmentObject(profile) }
        .alert("Replace the whole week with new ideas?", isPresented: $replacing) {
            Button("Replace") { fill() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var choices: [Dish] {
        Catalog.dishes
            .filter { $0.meals.contains(Meal.lunch.id) && LunchPicker.isSafe($0, profile.rules) }
            .sorted {
                let a = profile.disliked.contains($0.name), b = profile.disliked.contains($1.name)
                return a == b ? $0.name < $1.name : b
            }
    }

    private func planned(_ dishes: [String: Dish]) -> Set<String> {
        Set(profile.plan.values.compactMap { dishes[$0] }.filter { LunchPicker.isSafe($0, profile.rules) }.flatMap(\.needs))
    }

    private func cuisine(_ day: String) -> Cuisine {
        profile.dayCuisine[day].flatMap(Cuisine.init(rawValue:)) ?? .any
    }

    private func fill() {
        let week = LunchPicker.planWeek(rules: profile.rules, usual: profile.usual, liked: profile.liked,
                                        disliked: profile.disliked, budget: profile.budget,
                                        cuisines: LunchPicker.days.map { cuisine($0) })
        var plan: [String: String] = [:]
        for (day, dish) in zip(LunchPicker.days, week) { plan[day] = dish?.name }
        profile.plan = plan
    }
}

struct ShoppingView: View {
    @EnvironmentObject private var profile: Profile
    @State private var adding = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                AppearanceButton()
                Text("Shopping list").font(.largeTitle.bold())
                PrimaryButton(title: "Add foods") { adding = true }
                let items = Catalog.foods.filter { profile.shopping.contains($0.id) }
                if items.isEmpty {
                    Text("Nothing to buy. Add foods here, or from a dish or your week.").foregroundStyle(.secondary)
                } else {
                    let wanted = items.filter { !profile.bought.contains($0.id) }
                    if !wanted.isEmpty {
                        ShareLink("Send the list", item: "Shopping list\n" + wanted
                            .map { "- \($0.label(glutenFree: profile.glutenFree))" }.joined(separator: "\n"))
                            .buttonStyle(.bordered)
                    }
                    Card {
                        ForEach(items) { food in
                            let done = profile.bought.contains(food.id)
                            Button { profile.bought.toggle(food.id) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                        .font(.title2)
                                        .foregroundStyle(done ? Color.brand : Color.secondary)
                                    Text("\(food.emoji) \(food.label(glutenFree: profile.glutenFree))")
                                        .font(.title3)
                                        .strikethrough(done)
                                        .foregroundStyle(done ? Color.secondary : Color.primary)
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(done ? .isSelected : [])
                        }
                    }
                }
                if !profile.shopping.isDisjoint(with: profile.bought) {
                    Button("Clear ticked items") {
                        profile.shopping.subtract(profile.bought)
                        profile.bought = []
                    }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(20)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Color.page)
        .sheet(isPresented: $adding) { AddToListView().environmentObject(profile) }
    }
}

private struct AddToListView: View {
    @EnvironmentObject private var profile: Profile
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Button("Done") { dismiss() }
                Text("Add to the list").font(.title.bold())
                Text("Tap a food to add it or take it off.").foregroundStyle(.secondary)
                Chips(items: Catalog.foods.map { ($0.id, "\($0.emoji) \($0.name)") }, selected: profile.shopping) {
                    profile.shopping.toggle($0)
                }
            }
            .padding(20)
        }
        .background(Color.page)
    }
}

// ---- new foods, packing ----

/// Foods that are due to be offered again.
struct DueBanner: View {
    @EnvironmentObject private var profile: Profile

    var body: some View {
        let foods = Dictionary(Catalog.foods.map { ($0.id, $0) }) { first, _ in first }
        let due = profile.tried.filter { $0.value.due(Profile.today) }.keys.sorted().compactMap { foods[$0] }
        if !due.isEmpty {
            Card {
                Text("Time to offer again").font(.title3.bold())
                Text(due.map { "\($0.emoji) \($0.name)" }.joined(separator: ", "))
                Text("Tap Profile, then Trying new foods, to log how it went.").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

struct TriesCard: View {
    @EnvironmentObject private var profile: Profile

    var body: some View {
        let foods = Dictionary(Catalog.foods.map { ($0.id, $0) }) { first, _ in first }
        let unsafe = LunchPicker.unsafeFoods(profile.rules)
        Card {
            Text("Trying new foods").font(.title2.bold())
            Text("Kids often need 8 to 15 tries before they accept a new food. Offer it every few days, and we'll remind you.")
                .foregroundStyle(.secondary)
            ForEach(profile.tried.keys.sorted(), id: \.self) { id in
                if let food = foods[id], let tried = profile.tried[id] {
                    Text("\(food.emoji) \(food.name)").font(.headline).padding(.top, 8)
                    Text("Offered \(tried.offered) time(s), ate some \(tried.ate). "
                         + (tried.offered >= Tried.maxOffers ? "That's plenty of tries."
                            : tried.due(Profile.today) ? "Ready to offer again." : "Try again in a few days."))
                        .font(.subheadline).foregroundStyle(.secondary)
                    Chips(items: [("ate", "\u{1F60B} Ate some"), ("no", "\u{1F645} Not today")], selected: []) {
                        profile.offer(id, ate: $0 == "ate")
                    }
                    Button("Stop trying") { profile.stopTrying(id) }.buttonStyle(.bordered)
                }
            }
            Menu {
                ForEach(Catalog.foods.filter { profile.tried[$0.id] == nil && !unsafe.contains($0.id) }) { food in
                    Button("\(food.emoji) \(food.name)") {
                        // Starts as if offered a few days ago, so it shows as ready today.
                        profile.tries.insert(Tried(offered: 0, ate: 0, lastDay: Profile.today - Tried.gapDays).encode(food.id))
                    }
                }
            } label: {
                Label("Add a food to try", systemImage: "plus")
            }
            .buttonStyle(.bordered)
        }
    }
}

struct PackingCard: View {
    @EnvironmentObject private var profile: Profile

    var body: some View {
        let weekday = (Calendar.current.component(.weekday, from: Date()) + 5) % 7
        let main = LunchPicker.days.indices.contains(weekday) ? profile.lunches(LunchPicker.days[weekday]) : []
        let packed = profile.packed
        Card {
            Text("Pack the lunchbox").font(.title3.bold())
            Text("Ticks reset every morning.").font(.footnote).foregroundStyle(.secondary)
            ForEach(main.map { "\u{1F371} \($0)" } + LunchPicker.packing, id: \.self) { item in
                let done = packed.contains(item)
                Button { profile.pack(item, !done) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundStyle(done ? Color.brand : Color.secondary)
                        Text(item).strikethrough(done).foregroundStyle(done ? Color.secondary : Color.primary)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(done ? .isSelected : [])
            }
        }
    }
}
