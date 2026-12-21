import SwiftUI

// Worked out each time, because the admin's foods arrive after the app opens.
private var foodsByID: [String: Food] {
    Dictionary(Catalog.foods.map { ($0.id, $0) }) { first, _ in first }
}

struct DishCard: View {
    @EnvironmentObject private var profile: Profile
    let dish: Dish
    var missing: [String]?
    @State private var cooking = false

    var body: some View {
        Card {
            Text(dish.needs.compactMap { foodsByID[$0]?.emoji }.joined(separator: " ")).font(.title)
            if profile.photoVersion >= 0, let photo = PhotoStore.load(dish.name) {
                Image(uiImage: photo).resizable().scaledToFill().frame(height: 200).clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityLabel("Photo of \(dish.name)")
            }
            Text(dish.name).font(.title3.bold())
            Label("About \(LunchPicker.dishMinutes(dish)) min", systemImage: "clock")
                .font(.subheadline).foregroundStyle(.secondary)
            if let missing {
                Text(missing.isEmpty ? "✓ You have everything" : "You also need: \(labels(missing))")
                    .font(.footnote.bold()).foregroundStyle(Color.brand)
            }
            let special = profile.glutenFree ? dish.needs.filter { foodsByID[$0]?.hasGluten == true } : []
            if !special.isEmpty {
                Text("Use \(labels(special)).").font(.footnote.bold())
            }
            Text(dish.how).foregroundStyle(.secondary)
            PrimaryButton(title: "I'm gonna make this!") { cooking = true }
            let saved = profile.favorites.contains(dish.name)
            Button { profile.favorites.toggle(dish.name) } label: {
                Label(saved ? "Saved" : "Save to favorites", systemImage: saved ? "heart.fill" : "heart")
            }
            .buttonStyle(.bordered)
            DishExtras(dish: dish, missing: missing)
        }
        .sheet(isPresented: $cooking) { RecipeView(dish: dish).environmentObject(profile) }
    }

    private func labels(_ ids: [String]) -> String {
        ids.compactMap { foodsByID[$0]?.label(glutenFree: profile.glutenFree).lowercased() }
            .joined(separator: ", ")
    }
}

struct MealsView: View {
    @EnvironmentObject private var profile: Profile
    /// The dish names on show, or nil before anyone has asked for ideas.
    @State private var shown: [String]?
    @State private var showMore = false
    @State private var allFoods = false
    @State private var searching = false
    @State private var useUp = false

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    AppearanceButton()
                    Text("What's for \(profile.meal.title.lowercased())?").font(.largeTitle.bold())
                    KidPicker()
                    Button { searching = true } label: {
                        Label("Search dishes", systemImage: "magnifyingglass").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .sheet(isPresented: $searching) { SearchView().environmentObject(profile) }
                    DueBanner()
                    Chips(items: [("budget", "\u{1F4B0} Budget dishes"), ("useup", "\u{1F961} Use up what I picked (any meal)")],
                          selected: Set([profile.budget ? "budget" : nil, useUp ? "useup" : nil].compactMap { $0 })) {
                        if $0 == "budget" { profile.budget.toggle() } else { useUp.toggle() }
                        shown = nil
                    }
                    if !tags.isEmpty {
                        Text(tags.joined(separator: "  •  ")).font(.footnote.bold()).foregroundStyle(Color.brand)
                    }
                    Picker("Meal", selection: $profile.meal) {
                        ForEach(Meal.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    Card {
                        Text("Are you tired?").font(.title.bold())
                        Chips(items: [("1", "Yes, no cooking"), ("2", "A little, quick"), ("3", "No, I can cook")],
                              selected: [String(profile.effort)]) { profile.effort = Int($0) ?? 3 }
                    }

                    Menu {
                        Picker("Cuisine", selection: $profile.cuisine) {
                            ForEach(Cuisine.allCases) { Text($0.title).tag($0) }
                        }
                    } label: {
                        Text("\u{1F30D} Cuisine: \(profile.cuisine.title)  \u{25BE}")
                            .font(.title3.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.card, in: RoundedRectangle(cornerRadius: 14))
                    }

                    foodCard

                    PrimaryButton(title: "What should I make?") {
                        showMore = false
                        shown = findIdeas().map(\.id)
                        scroll(scroller)
                    }
                    Button("Surprise me") {
                        let ideas = findIdeas()
                        let fewest = ideas.first?.missing.count
                        let best = ideas.filter { $0.missing.count == fewest }
                        let liked = best.filter { !profile.disliked.contains($0.dish.name) }
                        shown = (liked.isEmpty ? best : liked).shuffled().prefix(1).map(\.id)
                        scroll(scroller)
                    }
                    .frame(maxWidth: .infinity)

                    if let shown { results(shown).id("results") }
                }
                .padding(20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .background(Color.page)
        }
        // Old ideas may now be unsafe or out of date.
        .onChange(of: profile.picked) { _ in shown = nil }
        .onChange(of: profile.kid) { _ in shown = nil }
        .onChange(of: profile.usual) { _ in shown = nil }
        .onChange(of: profile.effort) { _ in shown = nil }
        .onChange(of: profile.cuisine) { _ in shown = nil }
        .onChange(of: profile.meal) { _ in shown = nil }
        .onChange(of: profile.diet) { _ in shown = nil }
        .onChange(of: profile.blockedFoods) { _ in shown = nil }
        .onChange(of: profile.blockedAllergens) { _ in shown = nil }
    }

    private var tags: [String] {
        var values: [String] = []
        if profile.diet != .everything { values.append(profile.diet.title) }
        if profile.glutenFree { values.append("Gluten-free") }
        return values + profile.blockedAllergens.sorted().map { "No \($0.lowercased())" }
    }

    private var foodCard: some View {
        let unsafe = LunchPicker.unsafeFoods(profile.rules)
        let usual = profile.usual.subtracting(unsafe)
        // Only what is normally given, so the list stays short.
        let short = !usual.isEmpty && !allFoods
        // The ordinary foods are in every cuisine; its own extras join them.
        let cuisine = profile.cuisine
        let foods = Catalog.foods.filter {
            !unsafe.contains($0.id) && (cuisine == .any || $0.cuisines.isEmpty || $0.cuisines.contains(cuisine.id))
                && (!short || usual.contains($0.id) || profile.picked.contains($0.id) || $0.cuisines.contains(cuisine.id))
        }
        let groups = foods.map(\.group).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return Card {
            Text(short ? "What do you have today?" : "What do you want to use?").font(.title.bold())
            if !usual.isEmpty {
                Text("Tap some, or skip it to use what you normally give.")
                    .font(.body).foregroundStyle(.secondary)
            }
            ForEach(groups, id: \.self) { group in
                Text(group).font(.footnote.bold()).foregroundStyle(.secondary).padding(.top, 6)
                Chips(items: foods.filter { $0.group == group }
                        .map { ($0.id, "\($0.emoji) \($0.label(glutenFree: profile.glutenFree))") },
                      selected: profile.picked) { profile.picked.toggle($0) }
            }
            if !usual.isEmpty {
                Button(short ? "Show all foods" : "Show only my usual foods") { allFoods.toggle() }
                    .buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder
    private func results(_ names: [String]) -> some View {
        let ideas = findIdeas().filter { names.contains($0.id) }
        VStack(alignment: .leading, spacing: 12) {
            if ideas.isEmpty { Text(nothingFound) }
            ForEach(showMore ? ideas : Array(ideas.prefix(3))) { DishCard(dish: $0.dish, missing: $0.missing) }
            if !showMore && ideas.count > 3 {
                Button("Show more (\(ideas.count - 3))") { showMore = true }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var nothingFound: String {
        let unsafe = LunchPicker.unsafeFoods(profile.rules)
        if profile.cuisine != .any {
            return "No \(profile.cuisine.title) \(profile.meal.title.lowercased()) fits. Try another meal, or a different answer above."
        }
        if profile.picked.union(profile.usual).subtracting(unsafe).isEmpty { return "Pick at least one food first." }
        if profile.effort < 3 {
            return "Nothing that easy with these foods. Try adding a food, or pick a different answer above."
        }
        return "No \(profile.meal.title.lowercased()) matches yet. Try another food or two."
    }

    /// Today's taps, or what is normally given when nothing is tapped.
    private func findIdeas() -> [Idea] {
        let picked = profile.picked.subtracting(LunchPicker.unsafeFoods(profile.rules))
        if useUp {
            return LunchPicker.useUp(picked: picked.isEmpty ? profile.usual : picked, rules: profile.rules,
                                     maxEffort: profile.effort, budget: profile.budget,
                                     liked: profile.liked, disliked: profile.disliked)
        }
        return LunchPicker.ideas(profile.meal, picked: picked.isEmpty ? profile.usual : picked,
                                 rules: profile.rules, maxEffort: profile.effort, cuisine: profile.cuisine,
                                 liked: profile.liked, disliked: profile.disliked, budget: profile.budget)
    }

    private func scroll(_ scroller: ScrollViewProxy) {
        // Wait a moment so the new cards exist before scrolling to them.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            withAnimation { scroller.scrollTo("results", anchor: .top) }
        }
    }
}

struct FavoritesView: View {
    @EnvironmentObject private var profile: Profile

    var body: some View {
        let saved = Catalog.dishes.filter { profile.favorites.contains($0.name) }
        let safe = saved.filter { LunchPicker.isSafe($0, profile.rules) }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                AppearanceButton()
                Text("Favorites").font(.largeTitle.bold())
                KidPicker()
                if saved.isEmpty {
                    Text("Tap the heart on any idea to keep it here.").foregroundStyle(.secondary)
                }
                ForEach(safe, id: \.name) { DishCard(dish: $0) }
                if saved.count > safe.count {
                    Text("\(saved.count - safe.count) saved dish(es) hidden because they don't fit your kid's profile.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(20)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Color.page)
    }
}

struct SearchView: View {
    @EnvironmentObject private var profile: Profile
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var cooking: Dish?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Button("Close") { dismiss() }
                Text("Search").font(.largeTitle.bold())
                TextField("Dish or food", text: $query)
                    .autocorrectionDisabled()
                    .padding(14)
                    .background(Color.card, in: RoundedRectangle(cornerRadius: 12))
                let found = LunchPicker.search(query, rules: profile.rules)
                if found.isEmpty && !query.isEmpty { Text("Nothing found for this kid.").foregroundStyle(.secondary) }
                ForEach(found.prefix(25)) { dish in
                    Button { cooking = dish } label: {
                        HStack {
                            Text(dish.name).font(.headline)
                            Spacer()
                            Text("\(LunchPicker.dishMinutes(dish)) min").foregroundStyle(.secondary)
                        }
                        .padding(14)
                        .background(Color.card, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
        }
        .background(Color.page)
        .sheet(item: $cooking) { RecipeView(dish: $0).environmentObject(profile) }
    }
}
