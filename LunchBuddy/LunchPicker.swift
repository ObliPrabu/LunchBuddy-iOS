import Foundation

struct Food: Identifiable {
    let id: String
    let name: String
    let group: String
    let allergens: Set<String>
    let kind: String
    let emoji: String
    /// About how much one kid needs; empty for foods the admin added.
    var amount = ""
    /// The cuisines that bring this food; empty for the ordinary ones every cuisine has.
    var cuisines: Set<String> = []

    var hasGluten: Bool { allergens.contains("Gluten") }

    /// What to call it. Gluten-free families see which things to buy specially.
    func label(glutenFree: Bool) -> String {
        glutenFree && hasGluten ? "Gluten-free \(name.lowercased())" : name
    }
}

struct Dish: Identifiable {
    var id: String { name }

    let name: String
    let needs: [String]
    let meals: Set<String>
    let how: String
    /// 1 no cooking, 2 quick, 3 takes a while.
    var effort: Int = 2
    var cuisines: Set<String> = []

    /// The instructions, one sentence to a step.
    var steps: [String] {
        var found: [String] = []
        how.enumerateSubstrings(in: how.startIndex..<how.endIndex, options: .bySentences) { sentence, _, _, _ in
            let step = sentence?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !step.isEmpty { found.append(step) }
        }
        return found
    }
}

enum Diet: String, CaseIterable, Identifiable {
    case everything, vegetarian, vegan

    var id: String { rawValue }
    var title: String {
        switch self {
        case .everything: return "Eats everything"
        case .vegetarian: return "Vegetarian"
        case .vegan: return "Vegan"
        }
    }
    var detail: String {
        switch self {
        case .everything: return "No food groups left out"
        case .vegetarian: return "No meat or fish"
        case .vegan: return "No meat, fish, dairy or eggs"
        }
    }
    var excluded: Set<String> {
        switch self {
        case .everything: return []
        case .vegetarian: return ["meat", "fish"]
        case .vegan: return ["meat", "fish", "animal"]
        }
    }
}

/// How many times a kid has been offered a new food, how often they ate some, and when last.
struct Tried: Equatable {
    var offered = 0
    var ate = 0
    var lastDay = 0

    static let maxOffers = 10
    static let gapDays = 3

    /// Worth offering again: not today, and not given up on. Kids often need a dozen tries.
    func due(_ today: Int) -> Bool { offered < Tried.maxOffers && today - lastDay >= Tried.gapDays }

    func offered(ate eaten: Bool, _ today: Int) -> Tried {
        Tried(offered: offered + 1, ate: ate + (eaten ? 1 : 0), lastDay: today)
    }

    /// Saved as one piece of text so it syncs like the other lists.
    func encode(_ food: String) -> String { "\(food):\(offered):\(ate):\(lastDay)" }

    static func decode(_ text: String) -> (String, Tried)? {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 4, let offered = Int(parts[1]), let ate = Int(parts[2]), let last = Int(parts[3]) else { return nil }
        return (parts[0], Tried(offered: offered, ate: ate, lastDay: last))
    }
}

/// `any` shows everything.
enum Cuisine: String, CaseIterable, Identifiable {
    case any, american, mexican, italian, indian, chinese, japanese, korean, mediterranean, thai, filipino

    var id: String { rawValue }
    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

enum Meal: String, CaseIterable, Identifiable {
    case breakfast, lunch, snack, dinner

    var id: String { rawValue }
    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// What this child must not be given.
struct Rules {
    var diet: Diet = .everything
    var blockedFoods: Set<String> = []
    var blockedAllergens: Set<String> = []
}

/// A dish idea, plus the foods it needs that weren't picked.
struct Idea: Identifiable {
    let dish: Dish
    let missing: [String]
    var id: String { dish.name }
}

/// The deciding part of the app. Android has the same rules in
/// LunchPicker.kt - change both together. Gluten-free is not a filter: every
/// food with gluten has a gluten-free version in shops, so the screens relabel
/// those foods instead (see `Food.label`).
/// Video sites a recipe can be watched on. YouTube is first because it explains steps best.
enum VideoSite: String, CaseIterable {
    case youtube = "YouTube", tiktok = "TikTok", instagram = "Instagram", facebook = "Facebook"
}

enum LunchPicker {
    /// A search for this dish on the chosen site (we link to searches, so links never go stale).
    static func videoLink(_ site: VideoSite, _ dishName: String) -> String {
        let q = "\(dishName) recipe for kids".addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        switch site {
        case .youtube: return "https://www.youtube.com/results?search_query=\(q)"
        case .tiktok: return "https://www.tiktok.com/search?q=\(q)"
        case .instagram:
            let tag = String(dishName.lowercased().filter { $0.isLetter || $0.isNumber })
            return "https://www.instagram.com/explore/tags/\(tag)recipe/"
        case .facebook: return "https://www.facebook.com/search/videos/?q=\(q)"
        }
    }

    static let maxMissing = 2

    /// Foods that cost more, so dishes without them are the budget ones.
    static let pricey: Set<String> = [
        "salmon", "shrimp", "crab", "lamb", "whitefish", "avocado", "mango", "pineapple", "berries",
        "almondbutter", "falafel", "paneer", "beef", "feta", "mozzarella", "edamame",
    ]

    static func isBudget(_ dish: Dish) -> Bool { pricey.isDisjoint(with: dish.needs) }

    /// Dishes for any meal that use up what is picked, most of it first. For when the
    /// fridge needs clearing rather than a meal needs choosing.
    static func useUp(picked: Set<String>, rules: Rules, maxEffort: Int = 3, budget: Bool = false,
                      liked: Set<String> = [], disliked: Set<String> = []) -> [Idea] {
        let unsafe = unsafeFoods(rules)
        let have = picked.subtracting(unsafe)
        return Catalog.dishes
            .filter { $0.effort <= maxEffort && unsafe.isDisjoint(with: $0.needs) && (!budget || isBudget($0))
                && !have.isDisjoint(with: $0.needs) }
            .map { dish in Idea(dish: dish, missing: dish.needs.filter { !have.contains($0) }) }
            .filter { $0.missing.count <= maxMissing }
            .sorted { a, b in
                let noA = disliked.contains(a.dish.name), noB = disliked.contains(b.dish.name)
                if noA != noB { return noB }
                let yesA = liked.contains(a.dish.name), yesB = liked.contains(b.dish.name)
                if yesA != yesB { return yesA }
                let usedA = a.dish.needs.count - a.missing.count, usedB = b.dish.needs.count - b.missing.count
                if usedA != usedB { return usedA > usedB }
                if a.missing.count != b.missing.count { return a.missing.count < b.missing.count }
                return a.dish.name < b.dish.name
            }
    }

    /// Days since 1970 by the clock on the wall, so a new day starts at local midnight.
    static func localDay(_ date: Date, zone: TimeZone = .current) -> Int {
        Int((date.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: date))) / 86_400)
    }

    /// What goes in the lunchbox besides the main dish.
    static let packing = ["\u{1F964} A drink", "\u{1F34E} A fruit", "\u{1F36A} A snack", "\u{1F944} A spoon or fork",
                          "\u{1F9FB} A napkin", "\u{2744}\u{FE0F} An ice pack"]

    static func unsafeFoods(_ rules: Rules) -> Set<String> {
        Set(Catalog.foods
            .filter { rules.blockedFoods.contains($0.id) || rules.diet.excluded.contains($0.kind)
                || !$0.allergens.isDisjoint(with: rules.blockedAllergens) }
            .map(\.id))
    }

    static let days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    /// Lunches for every day of the week, each day with its own cuisine if chosen: different dishes, safe for this kid and never
    /// ones they turned down. Liked ones come first, then those needing least
    /// beyond what is normally given. Ties are shuffled so weeks differ.
    static func planWeek(rules: Rules, usual: Set<String>, liked: Set<String>, disliked: Set<String>,
                         budget: Bool = false, cuisines: [Cuisine] = []) -> [Dish?] {
        let unsafe = unsafeFoods(rules)
        func rank(_ dish: Dish) -> (Int, Int) {
            (liked.contains(dish.name) ? 0 : 1, dish.needs.filter { !usual.contains($0) }.count)
        }
        let pool = Catalog.dishes
            .filter { $0.meals.contains(Meal.lunch.id) && unsafe.isDisjoint(with: $0.needs) && !disliked.contains($0.name) && (!budget || isBudget($0)) }
            .shuffled()
            .sorted { rank($0) < rank($1) }
        var used = Set<String>()
        return days.indices.map { i in
            let cuisine = i < cuisines.count ? cuisines[i] : Cuisine.any
            let pick = pool.first { !used.contains($0.name) && (cuisine == .any || $0.cuisines.contains(cuisine.id)) }
            if let pick { used.insert(pick.name) }
            return pick
        }
    }

    /// How long to set a timer for a step, or nil if it names no time. The lower number, to check early.
    static func stepMinutes(_ step: String) -> Int? {
        if let found = step.range(of: #"\d+(?: (?:to|or) \d+)? (?:more )?minutes?"#, options: .regularExpression) {
            return Int(step[found].prefix { $0.isNumber })
        }
        return step.range(of: #"\b1 hour\b"#, options: .regularExpression) != nil ? 60 : nil
    }

    /// Roughly how long a dish takes: the timed steps plus a little for getting things ready.
    static func dishMinutes(_ dish: Dish) -> Int {
        let total = dish.steps.reduce(0) { $0 + (stepMinutes($1) ?? 0) } + (dish.effort == 3 ? 10 : 5)
        return (total + 4) / 5 * 5
    }

    /// Safe dishes whose name, or one of whose foods, contains `query`.
    static func search(_ query: String, rules: Rules) -> [Dish] {
        let wanted = query.trimmingCharacters(in: .whitespaces).lowercased()
        if wanted.isEmpty { return [] }
        let names = Dictionary(Catalog.foods.map { ($0.id, $0.name.lowercased()) }) { first, _ in first }
        let unsafe = unsafeFoods(rules)
        return Catalog.dishes
            .filter { unsafe.isDisjoint(with: $0.needs) }
            .filter { dish in dish.name.lowercased().contains(wanted) || dish.needs.contains { names[$0]?.contains(wanted) == true } }
            .sorted { $0.name < $1.name }
    }

    static func isSafe(_ dish: Dish, _ rules: Rules) -> Bool {
        unsafeFoods(rules).isDisjoint(with: dish.needs)
    }

    /// Another dish to make when `missing` foods turn out not to be at home: the
    /// best one that needs none of them, or nil if there isn't one.
    static func another(than current: Dish, missing: Set<String>, meal: Meal, have: Set<String>,
                        rules: Rules, maxEffort: Int, cuisine: Cuisine = .any) -> Dish? {
        var without = rules
        without.blockedFoods.formUnion(missing)
        return ideas(meal, picked: have.subtracting(missing), rules: without, maxEffort: maxEffort, cuisine: cuisine)
            .first { $0.dish.name != current.name }?.dish
    }

    /// Dishes for this meal that use at least one picked food, need at most
    /// `maxMissing` others, and contain nothing unsafe. The ones needing the
    /// least extra shopping come first.
    ///
    /// Choosing a cuisine is asking to see its dishes, so those are all listed
    /// however much shopping they need.
    static func ideas(_ meal: Meal, picked: Set<String>, rules: Rules, maxEffort: Int = 3,
                      cuisine: Cuisine = .any, liked: Set<String> = [], disliked: Set<String> = [],
                      budget: Bool = false) -> [Idea] {
        let unsafe = unsafeFoods(rules)
        let safePicked = picked.subtracting(unsafe)
        return Catalog.dishes
            .filter { $0.meals.contains(meal.id) && $0.effort <= maxEffort && (!budget || isBudget($0)) && unsafe.isDisjoint(with: $0.needs)
                && (cuisine == .any ? !safePicked.isDisjoint(with: $0.needs) : $0.cuisines.contains(cuisine.id)) }
            .map { dish in Idea(dish: dish, missing: dish.needs.filter { !safePicked.contains($0) }) }
            .filter { cuisine != .any || $0.missing.count <= maxMissing }
            .sorted { a, b in
                // What the kid turned down goes last, what they enjoyed comes first.
                let noA = disliked.contains(a.dish.name), noB = disliked.contains(b.dish.name)
                if noA != noB { return noB }
                let yesA = liked.contains(a.dish.name), yesB = liked.contains(b.dish.name)
                if yesA != yesB { return yesA }
                if a.missing.count != b.missing.count { return a.missing.count < b.missing.count }
                let usedA = a.dish.needs.count - a.missing.count
                let usedB = b.dish.needs.count - b.missing.count
                if usedA != usedB { return usedA > usedB }
                return a.dish.name < b.dish.name
            }
    }
}
