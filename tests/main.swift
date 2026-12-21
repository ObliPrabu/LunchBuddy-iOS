import Foundation
// Plain checks for the picking rules. Run with ./tests/run.sh - no simulator needed.
let everything = Set(LunchData.foods.map(\.id))
func all(_ rules: Rules) -> [Idea] { Meal.allCases.flatMap { LunchPicker.ideas($0, picked: everything, rules: rules) } }

precondition(LunchPicker.ideas(.lunch, picked: [], rules: Rules()).isEmpty)
precondition(LunchPicker.ideas(.lunch, picked: ["bread", "cheese"], rules: Rules()).first?.dish.name == "Grilled cheese")
for allergen in Set(LunchData.foods.flatMap(\.allergens)) {
    let bad = Set(LunchData.foods.filter { $0.allergens.contains(allergen) }.map(\.id))
    precondition(all(Rules(blockedAllergens: [allergen])).allSatisfy { bad.isDisjoint(with: $0.dish.needs) })
}
for food in everything {
    precondition(all(Rules(blockedFoods: [food])).allSatisfy { !$0.dish.needs.contains(food) })
}
let kinds = Dictionary(uniqueKeysWithValues: LunchData.foods.map { ($0.id, $0.kind) })
for diet in Diet.allCases {
    for meal in Meal.allCases {
        let found = LunchPicker.ideas(meal, picked: everything, rules: Rules(diet: diet))
        precondition(found.count >= 3, "\(diet) \(meal)")
        precondition(found.allSatisfy { $0.dish.needs.allSatisfy { !diet.excluded.contains(kinds[$0]!) } })
    }
}
let bread = LunchData.foods.first { $0.id == "bread" }!
precondition(bread.label(glutenFree: true) == "Gluten-free bread" && bread.label(glutenFree: false) == "Bread")
precondition(Set(LunchData.dishes.map(\.name)).count == LunchData.dishes.count)
precondition(LunchData.dishes.allSatisfy { everything.isSuperset(of: $0.needs) })
Catalog.replace(
    foods: [Food(id: "a1", name: "Kiwi", group: "Fruit", allergens: [], kind: "plant", emoji: "K"),
            Food(id: "a2", name: "Odd", group: "Fruit", allergens: ["Moonbeams"], kind: "plant", emoji: "O")],
    dishes: [Dish(name: "Kiwi cup", needs: ["a1"], meals: ["snack"], how: "Cut it up."),
             Dish(name: "Odd cup", needs: ["a2"], meals: ["snack"], how: "No.")])
precondition(LunchPicker.ideas(.snack, picked: ["a1", "a2"], rules: Rules()).map(\.dish.name) == ["Kiwi cup"])
precondition(LunchPicker.ideas(.snack, picked: ["a1"], rules: Rules(blockedFoods: ["a1"])).isEmpty)
for meal in Meal.allCases {
    let easy = LunchPicker.ideas(meal, picked: everything, rules: Rules(), maxEffort: 1)
    precondition(easy.allSatisfy { $0.dish.effort == 1 })
}
precondition(LunchData.dishes.allSatisfy { !$0.steps.isEmpty })
precondition(LunchData.foods.allSatisfy { !$0.amount.isEmpty })
let grilled = LunchData.dishes.first { $0.name == "Grilled cheese" }!
let next = LunchPicker.another(than: grilled, missing: ["bread"], meal: .lunch, have: everything, rules: Rules(), maxEffort: 3)
precondition(next != nil && !next!.needs.contains("bread"))
precondition(LunchPicker.another(than: grilled, missing: everything, meal: .lunch, have: everything, rules: Rules(), maxEffort: 3) == nil)
for cuisine in Cuisine.allCases where cuisine != .any {
    for meal in Meal.allCases {
        let found = LunchPicker.ideas(meal, picked: [], rules: Rules(), cuisine: cuisine)
        precondition(!found.isEmpty, "\(cuisine) \(meal)")
        precondition(found.allSatisfy { $0.dish.cuisines.contains(cuisine.id) })
    }
}
let plain = LunchPicker.ideas(.lunch, picked: everything, rules: Rules())
let rated = LunchPicker.ideas(.lunch, picked: everything, rules: Rules(),
                              liked: [plain.last!.dish.name], disliked: [plain.first!.dish.name])
precondition(rated.first!.dish.name == plain.last!.dish.name && rated.last!.dish.name == plain.first!.dish.name)
let vegan = Rules(diet: .vegan, blockedAllergens: ["Peanut"])
let week = LunchPicker.planWeek(rules: vegan, usual: [], liked: ["Chickpea salad"], disliked: ["Avocado toast"])
precondition(Set(week.map { $0!.name }).count == 7 && week.first!!.name == "Chickpea salad")
precondition(week.allSatisfy { LunchPicker.isSafe($0!, vegan) && $0!.meals.contains("lunch") && $0!.name != "Avocado toast" })
let themed: [Cuisine] = [.italian, .any, .mexican, .any, .indian, .thai, .japanese]
let themedWeek = LunchPicker.planWeek(rules: Rules(), usual: [], liked: [], disliked: [], cuisines: themed)
precondition(themedWeek.count == 7 && Set(themedWeek.map { $0!.name }).count == 7)
for (cuisine, dish) in zip(themed, themedWeek) where cuisine != .any { precondition(dish!.cuisines.contains(cuisine.rawValue), "\(cuisine)") }
precondition(LunchPicker.stepMinutes("usually 8 to 12 minutes.") == 8)
precondition(LunchPicker.stepMinutes("Cook 2 more minutes.") == 2)
precondition(LunchPicker.stepMinutes("Freeze for about 1 hour until firm.") == 60)
precondition(LunchPicker.stepMinutes("Wait 30 seconds.") == nil)
precondition(LunchPicker.dishMinutes(LunchData.dishes.first { $0.name == "Turkey sandwich" }!) == 5)
precondition(LunchPicker.dishMinutes(LunchData.dishes.first { $0.name == "Lentil soup" }!) >= 30)
precondition(LunchPicker.search("grilled", rules: Rules()).contains { $0.name == "Grilled cheese" })
precondition(LunchPicker.search("cheese", rules: Rules(blockedAllergens: ["Dairy"])).isEmpty)
for meal in Meal.allCases {
    let cheap = LunchPicker.ideas(meal, picked: everything, rules: Rules(), budget: true)
    precondition(cheap.count >= 3 && cheap.allSatisfy { LunchPicker.isBudget($0.dish) }, "budget \(meal)")
}
precondition(LunchPicker.planWeek(rules: Rules(), usual: [], liked: [], disliked: [], budget: true).count == 7)
let used = LunchPicker.useUp(picked: ["potato", "chicken", "carrot", "peas"], rules: Rules())
precondition(used.first?.dish.name == "Chicken and potatoes" && used.allSatisfy { $0.missing.count <= LunchPicker.maxMissing })
precondition(LunchPicker.useUp(picked: ["chicken"], rules: Rules(diet: .vegan)).isEmpty)
let kiwi = Tried(offered: 1, ate: 0, lastDay: 100)
precondition(!kiwi.due(102) && kiwi.due(103) && !Tried(offered: 10, ate: 2, lastDay: 0).due(1000))
let again = kiwi.offered(ate: true, 103)
precondition(again == Tried(offered: 2, ate: 1, lastDay: 103))
precondition(Tried.decode(again.encode("kiwi"))?.0 == "kiwi" && Tried.decode(again.encode("kiwi"))?.1 == again)
let zone = TimeZone(identifier: "America/New_York")!
func day(_ time: String) -> Int { LunchPicker.localDay(ISO8601DateFormatter().date(from: time)!, zone: zone) }
// 6:30 pm and 8 pm there are the same day; 12:30 am is the next one.
precondition(day("2026-12-16T23:30:00Z") == day("2026-12-17T01:00:00Z"))
precondition(day("2026-12-17T05:30:00Z") == day("2026-12-16T23:30:00Z") + 1)
precondition(LunchPicker.videoLink(.youtube, "Mac & cheese").hasPrefix("https://www.youtube.com/results?search_query=Mac%20%26%20cheese%20recipe"))
precondition(LunchPicker.videoLink(.instagram, "Mac & cheese") == "https://www.instagram.com/explore/tags/maccheeserecipe/")
print("All checks passed")
