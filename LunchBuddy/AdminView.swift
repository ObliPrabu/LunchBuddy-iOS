import SwiftUI

/// Accounts and feedback. The database rules, not this screen, keep it private.
struct AdminView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var profile: Profile
    @State private var addingFood = false
    @State private var addingDish = false
    @State private var removingFood: Food?
    @State private var removingDish: String?
    @State private var data: Online.Dashboard?
    @State private var failed = false
    @State private var deleting: Online.Note?
    @Environment(\.openURL) private var openURL
    @State private var noMailApp = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Button("Done") { dismiss() }
                Text("Admin dashboard").font(.largeTitle.bold())
                addedItems
                if let data {
                    content(data)
                } else if failed {
                    Text("Couldn't load. Check that the database is created and its rules are published in Firebase.")
                    Button("Try again") { load() }.buttonStyle(.bordered)
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .padding(20)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Color.page)
        .onAppear { load() }
        .sheet(isPresented: $addingFood) { AddFoodView { profile.reloadCatalog() } }
        .sheet(isPresented: $addingDish) { AddDishView { profile.reloadCatalog() } }
        .alert("Delete this food? Dishes that use it disappear too.",
               isPresented: Binding(get: { removingFood != nil }, set: { if !$0 { removingFood = nil } }),
               presenting: removingFood) { food in
            Button("Delete \(food.name)", role: .destructive) { Online.removeFood(food.id) { profile.reloadCatalog() } }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Delete this dish for everyone?",
               isPresented: Binding(get: { removingDish != nil }, set: { if !$0 { removingDish = nil } }),
               presenting: removingDish) { name in
            Button("Delete \(name)", role: .destructive) { Online.removeDish(named: name) { profile.reloadCatalog() } }
            Button("Cancel", role: .cancel) {}
        }
        .alert("No email app could be opened on this phone.", isPresented: $noMailApp) {
            Button("OK") {}
        }
        .alert("Delete this message for good?",
               isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { note in
            Button("Delete", role: .destructive) { Online.deleteFeedback(note.id) { load() } }
            Button("Cancel", role: .cancel) {}
        }
    }

    @ViewBuilder
    private var addedItems: some View {
        Text("Foods and dishes").font(.headline).padding(.top, 8)
        PrimaryButton(title: "Add a food") { addingFood = true }
        PrimaryButton(title: "Add a dish") { addingDish = true }
        ForEach(Catalog.extraFoods) { food in
            Card {
                Text("\(food.emoji) \(food.name)").font(.subheadline.bold())
                Button("Delete", role: .destructive) { removingFood = food }
            }
        }
        ForEach(Catalog.extraDishes, id: \.name) { dish in
            Card {
                Text(dish.name).font(.subheadline.bold())
                Button("Delete", role: .destructive) { removingDish = dish.name }
            }
        }
    }

    @ViewBuilder
    private func content(_ data: Online.Dashboard) -> some View {
        let week = Date().addingTimeInterval(-7 * 24 * 60 * 60)
        stat("Accounts", data.people.count)
        stat("Used in the last 7 days", data.people.filter { ($0.lastSeen ?? .distantPast) > week }.count)
        stat("Feedback messages", data.notes.count)

        Text("Feedback").font(.headline).padding(.top, 12)
        if data.notes.isEmpty { Text("Nothing yet.").foregroundStyle(.secondary) }
        ForEach(data.notes) { note in
            Card {
                Text(note.text)
                Text(note.email).font(.footnote).foregroundStyle(.secondary)
                Button("Delete", role: .destructive) { deleting = note }
            }
        }

        Text("Accounts").font(.headline).padding(.top, 12)
        // Everyone but yourself, hidden from each other in BCC.
        let others = data.people.map(\.email)
            .filter { !$0.isEmpty && $0.lowercased() != Account.email?.lowercased() }
        if !others.isEmpty {
            PrimaryButton(title: "Email everyone (\(others.count))") { writeEmail(others, hidden: true) }
        }
        ForEach(data.people) { person in
            Card {
                Text(person.email).font(.subheadline.bold())
                Text([person.joined.map { "Joined \(day($0))" }, person.lastSeen.map { "last used \(day($0))" }]
                        .compactMap { $0 }.joined(separator: "  \u{2022}  "))
                    .font(.footnote).foregroundStyle(.secondary)
                if !person.email.isEmpty {
                    Button("Email") { writeEmail([person.email], hidden: false) }
                }
            }
        }
        Button("Refresh") { load() }.buttonStyle(.bordered).frame(maxWidth: .infinity)
    }

    /// Opens the phone's mail app with the addresses filled in; nothing is sent from here.
    private func writeEmail(_ addresses: [String], hidden: Bool) {
        var parts = URLComponents()
        parts.scheme = "mailto"
        var items = [URLQueryItem(name: "subject", value: "Lunch Buddy")]
        if hidden { items.append(URLQueryItem(name: "bcc", value: addresses.joined(separator: ","))) }
        else { parts.path = addresses.joined(separator: ",") }
        parts.queryItems = items
        // A "+" in an address would otherwise be read as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = parts.url else { return }
        openURL(url) { opened in noMailApp = !opened }
    }

    private func stat(_ label: String, _ value: Int) -> some View {
        Card {
            Text(value >= Online.max ? "\(Online.max)+" : "\(value)")
                .font(.largeTitle.bold()).foregroundStyle(Color.brand)
            Text(label).font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func day(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }

    private func load() {
        data = nil
        failed = false
        // The token has to be fresh for a just-confirmed email to count.
        Account.refresh {
            Online.dashboard {
                data = $0
                failed = $0 == nil
            }
        }
    }
}
