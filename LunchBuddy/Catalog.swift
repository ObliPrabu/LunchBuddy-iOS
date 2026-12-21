/// The kinds of food the admin can add. One choice settles both the group and the diet rules.
enum FoodType: String, CaseIterable, Identifiable {
    case grain, meat, seafood, dairyEgg, protein, vegetable, fruit

    var id: String { rawValue }
    var title: String {
        switch self {
        case .grain: return "Grain"
        case .meat: return "Meat"
        case .seafood: return "Fish or shellfish"
        case .dairyEgg: return "Dairy or egg"
        case .protein: return "Plant protein or other"
        case .vegetable: return "Vegetable"
        case .fruit: return "Fruit"
        }
    }
    var group: String {
        switch self {
        case .grain: return "Grains"
        case .meat, .seafood: return "Meat & seafood"
        case .dairyEgg, .protein: return "Protein & dairy"
        case .vegetable: return "Vegetables"
        case .fruit: return "Fruit"
        }
    }
    var kind: String {
        switch self {
        case .meat: return "meat"
        case .seafood: return "fish"
        case .dairyEgg: return "animal"
        default: return "plant"
        }
    }
    var emoji: String {
        switch self {
        case .grain: return "\u{1F33E}"
        case .meat: return "\u{1F356}"
        case .seafood: return "\u{1F41F}"
        case .dairyEgg: return "\u{1F9C0}"
        case .protein: return "\u{1F372}"
        case .vegetable: return "\u{1F957}"
        case .fruit: return "\u{1F34E}"
        }
    }
}

/// The built-in foods and dishes plus the ones the admin added online. Android
/// has the same checks in Catalog.kt.
enum Catalog {
    static let allergens = ["Dairy", "Egg", "Fish", "Gluten", "Peanut", "Sesame", "Shellfish", "Soy", "Tree nuts"]

    private(set) static var extraFoods: [Food] = []
    private(set) static var extraDishes: [Dish] = []

    static var foods: [Food] { LunchData.foods + extraFoods }
    static var dishes: [Dish] { LunchData.dishes + extraDishes }

    /// Takes in what came from the database, dropping anything incomplete. A food
    /// with an allergen or kind this version doesn't know is left out, along with
    /// its dishes, because the allergy and diet filters couldn't be trusted on it.
    static func replace(foods: [Food], dishes: [Dish]) {
        let kinds = Set(FoodType.allCases.map(\.kind))
        let builtIn = Set(LunchData.foods.map(\.id))
        extraFoods = foods.filter {
            !$0.name.isEmpty && kinds.contains($0.kind) && $0.allergens.isSubset(of: allergens)
                && !builtIn.contains($0.id)
        }
        let ids = builtIn.union(extraFoods.map(\.id))
        var taken = Set(LunchData.dishes.map { $0.name.lowercased() })
        extraDishes = dishes.filter {
            !$0.name.isEmpty && !$0.needs.isEmpty && ids.isSuperset(of: $0.needs)
                && !$0.meals.isDisjoint(with: Meal.allCases.map(\.id))
                && taken.insert($0.name.lowercased()).inserted
        }
    }
}
