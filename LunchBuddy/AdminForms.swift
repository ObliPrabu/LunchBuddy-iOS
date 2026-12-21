import SwiftUI

private let saveFailed = "Couldn't save. Are the newest rules published in Firebase?"

struct AddFoodView: View {
    let saved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var emoji = ""
    @State private var type: FoodType?
    @State private var allergens: Set<String> = []
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Food name", text: $name)
                TextField("Emoji (optional)", text: $emoji)
                Picker("What is it?", selection: $type) {
                    Text("Choose").tag(FoodType?.none)
                    ForEach(FoodType.allCases) { Text($0.title).tag(FoodType?.some($0)) }
                }
                Section("Contains (tap all that apply)") {
                    Chips(items: Catalog.allergens.map { ($0, $0) }, selected: allergens) { allergens.toggle($0) }
                }
            }
            .navigationTitle("Add a food")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
            .alert(problem ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK") {}
            }
        }
    }

    private func save() {
        let value = name.trimmingCharacters(in: .whitespaces)
        if value.isEmpty { problem = "Type the food's name."; return }
        if Catalog.foods.contains(where: { $0.name.lowercased() == value.lowercased() }) {
            problem = "That food is already there."
            return
        }
        guard let type else { problem = "Choose what it is."; return }
        if type == .dairyEgg && allergens.isDisjoint(with: ["Dairy", "Egg"]) { problem = "Tap Dairy or Egg below."; return }
        if type == .seafood && allergens.isDisjoint(with: ["Fish", "Shellfish"]) {
            problem = "Tap Fish or Shellfish below."
            return
        }
        Online.addFood(name: value, type: type, emoji: emoji.trimmingCharacters(in: .whitespaces),
                       allergens: allergens) { ok in
            if ok { saved(); dismiss() } else { problem = saveFailed }
        }
    }
}

struct AddDishView: View {
    let saved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var how = ""
    @State private var effort = 2
    @State private var meals: Set<String> = []
    @State private var needs: Set<String> = []
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Dish name", text: $name)
                TextField("How to make it", text: $how, axis: .vertical).lineLimit(3...8)
                Picker("How much work is it?", selection: $effort) {
                    Text("No cooking").tag(1)
                    Text("Quick").tag(2)
                    Text("Takes a while").tag(3)
                }
                Section("Meals") {
                    Chips(items: Meal.allCases.map { ($0.id, $0.title) }, selected: meals) { meals.toggle($0) }
                }
                Section {
                    Chips(items: Catalog.foods.map { ($0.id, "\($0.emoji) \($0.name)") }, selected: needs) {
                        needs.toggle($0)
                    }
                } header: {
                    Text("Foods it needs")
                } footer: {
                    Text("Include everything that goes in, so allergies are caught.")
                }
            }
            .navigationTitle("Add a dish")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
            .alert(problem ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK") {}
            }
        }
    }

    private func save() {
        let value = name.trimmingCharacters(in: .whitespaces)
        let steps = how.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { problem = "Type the dish's name." }
        else if Catalog.dishes.contains(where: { $0.name.lowercased() == value.lowercased() }) {
            problem = "That dish is already there."
        } else if steps.isEmpty { problem = "Say how to make it." }
        else if meals.isEmpty { problem = "Choose at least one meal." }
        else if needs.isEmpty { problem = "Choose the foods it needs." }
        else {
            Online.addDish(name: value, needs: Array(needs), meals: Array(meals), how: steps, effort: effort) { ok in
                if ok { saved(); dismiss() } else { problem = saveFailed }
            }
        }
    }
}
