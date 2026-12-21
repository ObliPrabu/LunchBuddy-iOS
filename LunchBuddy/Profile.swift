import SwiftUI

/// Light, dark, or whatever the phone is set to.
enum Appearance: String, CaseIterable {
    case auto, light, dark

    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    /// Set on the window so alerts and Google's screen follow it too.
    func apply() {
        let style: UIUserInterfaceStyle = self == .light ? .light : self == .dark ? .dark : .unspecified
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.overrideUserInterfaceStyle = style }
        }
    }
}

/// Everything the app remembers, kept on this phone only.
final class Profile: ObservableObject {
    private let defaults = UserDefaults.standard

    /// True once someone has signed in or chosen to continue without an account.
    @Published var entered: Bool { didSet { defaults.set(entered, forKey: "entered") } }
    @Published var setUp: Bool { didSet { defaults.set(setUp, forKey: "setUp") } }
    @Published var diet: Diet { didSet { defaults.set(diet.rawValue, forKey: key("diet")) } }
    @Published var glutenFree: Bool { didSet { defaults.set(glutenFree, forKey: key("glutenFree")) } }
    @Published var appearance: Appearance {
        didSet {
            defaults.set(appearance.rawValue, forKey: "appearance")
            appearance.apply()
        }
    }
    /// Goes up when a photo is saved, so screens redraw.
    @Published var photoVersion = 0
    /// Goes up when the admin's foods and dishes arrive, so screens redraw.
    @Published var catalogVersion = 0

    func reloadCatalog() {
        Online.loadCatalog { self.catalogVersion += 1 }
    }

    @Published var cuisine: Cuisine { didSet { defaults.set(cuisine.rawValue, forKey: "cuisine") } }
    @Published var meal: Meal { didSet { defaults.set(meal.rawValue, forKey: "meal") } }
    @Published var picked: Set<String> { didSet { save(picked, "picked") } }
    @Published var blockedFoods: Set<String> { didSet { save(blockedFoods, key("blockedFoods")) } }
    @Published var blockedAllergens: Set<String> { didSet { save(blockedAllergens, key("blockedAllergens")) } }
    /// The foods normally given.
    @Published var usual: Set<String> { didSet { save(usual, key("usual")) } }
    /// The hardest dish wanted today: 1 when tired, 3 when happy to cook.
    @Published var effort: Int { didSet { defaults.set(effort, forKey: "effort") } }
    @Published var favorites: Set<String> { didSet { save(favorites, key("favorites")) } }

    @Published var liked: Set<String> { didSet { save(liked, key("liked")) } }
    @Published var disliked: Set<String> { didSet { save(disliked, key("disliked")) } }
    /// New foods this kid is working up to, each as text (see `Tried`).
    @Published var tries: Set<String> { didSet { save(tries, key("tries")) } }
    /// Household-wide: only show the cheaper dishes.
    @Published var budget: Bool = UserDefaults.standard.bool(forKey: "budget") {
        didSet { defaults.set(budget, forKey: "budget") }
    }

    var tried: [String: Tried] { Dictionary(tries.compactMap(Tried.decode)) { first, _ in first } }

    static var today: Int { LunchPicker.localDay(Date()) }

    func offer(_ food: String, ate: Bool) {
        let now = (tried[food] ?? Tried()).offered(ate: ate, Profile.today)
        tries = tries.filter { !$0.hasPrefix("\(food):") }.union([now.encode(food)])
    }

    func stopTrying(_ food: String) { tries = tries.filter { !$0.hasPrefix("\(food):") } }

    /// The lunchbox items ticked today; yesterday's ticks are forgotten.
    var packed: Set<String> {
        defaults.integer(forKey: "packedDay") == Profile.today ? Set(defaults.stringArray(forKey: "packed") ?? []) : []
    }

    func pack(_ item: String, _ on: Bool) {
        var now = packed
        if on { now.insert(item) } else { now.remove(item) }
        defaults.set(Profile.today, forKey: "packedDay")
        defaults.set(now.sorted(), forKey: "packed")
        objectWillChange.send()
    }
    /// Day of the week to dish name, for this kid.
    @Published var plan: [String: String] { didSet { defaults.set(plan, forKey: key("plan")) } }
    /// A cuisine id for each day of the week that has one chosen.
    @Published var dayCuisine: [String: String] { didSet { defaults.set(dayCuisine, forKey: key("dayCuisine")) } }
    /// The shopping list is one for the household, as are its ticks.
    @Published var shopping: Set<String> { didSet { save(shopping, "shopping") } }
    @Published var bought: Set<String> { didSet { save(bought, "bought") } }

    // ---- kids ----

    /// The kid whose answers are showing. The first one is number 0.
    @Published private(set) var kid: Int { didSet { defaults.set(kid, forKey: "kid") } }
    @Published private(set) var kids: [Int] { didSet { defaults.set(kids, forKey: "kids") } }
    @Published private var names: [String: String] { didSet { defaults.set(names, forKey: "kidNames") } }

    func name(_ id: Int) -> String { names[String(id)] ?? (id == 0 ? "My kid" : "Kid \(id + 1)") }

    func rename(_ id: Int, _ name: String) { names[String(id)] = name }

    func addKid(_ name: String) {
        let id = (kids.max() ?? 0) + 1
        kids.append(id)
        rename(id, name)
        choose(id)
    }

    /// Forgets a kid and everything about them. The last one can't be removed.
    func removeKid(_ id: Int) {
        guard kids.count > 1 else { return }
        if kid == id { choose(kids.first { $0 != id }!) }
        kids.removeAll { $0 == id }
        names[String(id)] = nil
        for name in Self.lists + ["diet", "glutenFree", "plan", "dayCuisine"] {
            defaults.removeObject(forKey: key(name, id))
        }
    }

    /// Shows another kid's answers.
    func choose(_ id: Int) {
        kid = id
        // The kid is set first, so each value saved while loading goes back under their own name.
        func load(_ name: String) -> Set<String> { Set(defaults.stringArray(forKey: key(name)) ?? []) }
        diet = Diet(rawValue: defaults.string(forKey: key("diet")) ?? "") ?? .everything
        glutenFree = defaults.bool(forKey: key("glutenFree"))
        blockedFoods = load("blockedFoods")
        blockedAllergens = load("blockedAllergens")
        usual = load("usual")
        favorites = load("favorites")
        liked = load("liked")
        disliked = load("disliked")
        tries = load("tries")
        plan = defaults.dictionary(forKey: key("plan")) as? [String: String] ?? [:]
        dayCuisine = defaults.dictionary(forKey: key("dayCuisine")) as? [String: String] ?? [:]
    }

    // The first kid keeps the plain names, so nothing saved before kids existed is lost.
    private func key(_ name: String, _ id: Int? = nil) -> String {
        let id = id ?? kid
        return id == 0 ? name : "k\(id)_\(name)"
    }

    /// True for liked, false for turned down, nil for no answer.
    func rating(_ dish: String) -> Bool? {
        liked.contains(dish) ? true : disliked.contains(dish) ? false : nil
    }

    /// Tapping the same answer again clears it.
    func rate(_ dish: String, _ answer: Bool?) {
        let answer = rating(dish) == answer ? nil : answer
        if answer == true { liked.insert(dish) } else { liked.remove(dish) }
        if answer == false { disliked.insert(dish) } else { disliked.remove(dish) }
    }

    /// The code of the family this account shares, or nil when it keeps its own.
    @Published var family: String? = UserDefaults.standard.string(forKey: "family") {
        didSet { defaults.set(family, forKey: "family") }
    }

    /// Whether this device reminds you at 6 pm about tomorrow's lunch.
    @Published var remind: Bool = UserDefaults.standard.bool(forKey: "remind") {
        didSet { defaults.set(remind, forKey: "remind") }
    }

    /// "Name: dish" for each kid with a safe lunch planned that day.
    func lunches(_ day: String) -> [String] {
        kids.sorted().compactMap { id in
            guard let planned = (defaults.dictionary(forKey: key("plan", id)) as? [String: String])?[day],
                  // A dish that can't be checked against the allergies isn't shown.
                  let dish = Catalog.dishes.first(where: { $0.name == planned }) else { return nil }
            func list(_ name: String) -> Set<String> { Set(defaults.stringArray(forKey: key(name, id)) ?? []) }
            let diet = Diet(rawValue: defaults.string(forKey: key("diet", id)) ?? "") ?? .everything
            let rules = Rules(diet: diet, blockedFoods: list("blockedFoods"), blockedAllergens: list("blockedAllergens"))
            guard LunchPicker.isSafe(dish, rules) else { return nil }
            return kids.count > 1 ? "\(name(id)): \(planned)" : planned
        }
    }

    // ---- the same on all your devices ----

    private static let lists = ["blockedFoods", "blockedAllergens", "usual", "favorites", "liked", "disliked", "tries"]

    /// Everything that follows the account, in the shape Android uses too.
    func export() -> [String: Any] {
        let saved: [[String: Any]] = kids.sorted().map { id in
            var kid: [String: Any] = [
                "id": id,
                "name": name(id),
                "diet": defaults.string(forKey: key("diet", id)) ?? Diet.everything.rawValue,
                "glutenFree": defaults.bool(forKey: key("glutenFree", id)),
                "plan": defaults.dictionary(forKey: key("plan", id)) as? [String: String] ?? [:],
                "dayCuisine": defaults.dictionary(forKey: key("dayCuisine", id)) as? [String: String] ?? [:],
            ]
            for list in Self.lists { kid[list] = (defaults.stringArray(forKey: key(list, id)) ?? []).sorted() }
            return kid
        }
        return ["setUp": setUp, "shopping": shopping.sorted(), "bought": bought.sorted(), "kids": saved]
    }

    /// Replaces what is on this device with a copy from the account.
    func restore(_ data: [String: Any]) {
        guard let saved = data["kids"] as? [[String: Any]] else { return }
        let ids = saved.compactMap { $0["id"] as? Int }
        guard !ids.isEmpty else { return }
        wipeKids()
        var newNames: [String: String] = [:]
        for kid in saved {
            guard let id = kid["id"] as? Int else { continue }
            newNames[String(id)] = kid["name"] as? String
            defaults.set(kid["diet"] as? String, forKey: key("diet", id))
            defaults.set(kid["glutenFree"] as? Bool ?? false, forKey: key("glutenFree", id))
            defaults.set(kid["plan"] as? [String: String] ?? [:], forKey: key("plan", id))
            defaults.set(kid["dayCuisine"] as? [String: String] ?? [:], forKey: key("dayCuisine", id))
            for list in Self.lists { defaults.set(kid[list] as? [String] ?? [], forKey: key(list, id)) }
        }
        kids = ids
        names = newNames
        shopping = Set(data["shopping"] as? [String] ?? [])
        bought = Set(data["bought"] as? [String] ?? [])
        setUp = data["setUp"] as? Bool ?? false
        choose(ids.contains(kid) ? kid : ids[0])
    }

    /// Empties the saved kids and lists, so one account's family never lands in another's.
    func forget() {
        wipeKids()
        kids = [0]
        names = [:]
        shopping = []
        bought = []
        setUp = false
        choose(0)
    }

    private func wipeKids() {
        for id in kids {
            for name in Self.lists + ["diet", "glutenFree", "plan", "dayCuisine"] { defaults.removeObject(forKey: key(name, id)) }
        }
    }

    init() {
        let d = UserDefaults.standard
        func load(_ key: String) -> Set<String> { Set(d.stringArray(forKey: key) ?? []) }
        entered = d.bool(forKey: "entered")
        setUp = d.bool(forKey: "setUp")
        appearance = Appearance(rawValue: d.string(forKey: "appearance") ?? "") ?? .auto
        cuisine = Cuisine(rawValue: d.string(forKey: "cuisine") ?? "") ?? .any
        meal = Meal(rawValue: d.string(forKey: "meal") ?? "") ?? .lunch
        picked = load("picked")
        effort = d.object(forKey: "effort") as? Int ?? 3
        shopping = load("shopping")
        bought = load("bought")
        let allKids = d.array(forKey: "kids") as? [Int] ?? [0]
        let current = d.integer(forKey: "kid")
        kids = allKids
        kid = allKids.contains(current) ? current : allKids[0]
        names = d.dictionary(forKey: "kidNames") as? [String: String] ?? [:]
        // Filled in properly by choose(), which needs everything set first.
        diet = .everything
        glutenFree = false
        blockedFoods = []
        blockedAllergens = []
        usual = []
        favorites = []
        liked = []
        disliked = []
        tries = []
        plan = [:]
        dayCuisine = [:]
        choose(kid)
    }

    var rules: Rules { Rules(diet: diet, blockedFoods: blockedFoods, blockedAllergens: blockedAllergens) }

    private func save(_ values: Set<String>, _ key: String) {
        defaults.set(values.sorted(), forKey: key)
    }
}

extension Set where Element == String {
    mutating func toggle(_ value: String) {
        if remove(value) == nil { insert(value) }
    }
}
