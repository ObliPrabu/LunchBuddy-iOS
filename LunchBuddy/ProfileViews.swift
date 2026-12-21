import SwiftUI

struct DietChoices: View {
    @EnvironmentObject private var profile: Profile

    var body: some View {
        ForEach(Diet.allCases) { diet in
            OptionRow(title: diet.title, detail: diet.detail, on: profile.diet == diet) { profile.diet = diet }
        }
        Card {
            Toggle("Gluten-free", isOn: $profile.glutenFree).font(.headline)
            Text("We'll tell you which things to buy gluten-free.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

struct AllergyChips: View {
    @EnvironmentObject private var profile: Profile

    // Gluten has its own switch, so it isn't listed again as an allergy.
    private var allergens: [String] { Set(Catalog.foods.flatMap(\.allergens)).subtracting(["Gluten"]).sorted() }

    var body: some View {
        Chips(items: allergens.map { ($0, $0) }, selected: profile.blockedAllergens) {
            profile.blockedAllergens.toggle($0)
        }
    }
}

struct BlockedChips: View {
    @EnvironmentObject private var profile: Profile

    private var groups: [String] {
        Catalog.foods.map(\.group).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
    }

    var body: some View {
        ForEach(groups, id: \.self) { group in
            Text(group).font(.footnote.bold()).foregroundStyle(.secondary).padding(.top, 6)
            Chips(items: Catalog.foods.filter { $0.group == group }.map { ($0.id, "\($0.emoji) \($0.name)") },
                  selected: profile.blockedFoods) { profile.blockedFoods.toggle($0) }
        }
    }
}

struct UsualChips: View {
    @EnvironmentObject private var profile: Profile

    var body: some View {
        let unsafe = LunchPicker.unsafeFoods(profile.rules)
        let foods = Catalog.foods.filter { !unsafe.contains($0.id) }
        let groups = foods.map(\.group).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        ForEach(groups, id: \.self) { group in
            Text(group).font(.footnote.bold()).foregroundStyle(.secondary).padding(.top, 6)
            Chips(items: foods.filter { $0.group == group }
                    .map { ($0.id, "\($0.emoji) \($0.label(glutenFree: profile.glutenFree))") },
                  selected: profile.usual) { profile.usual.toggle($0) }
        }
    }
}

struct LabelWarning: View {
    var body: some View {
        Text("Always check food labels yourself. This app only knows typical ingredients.")
            .font(.footnote).foregroundStyle(.secondary)
    }
}

/// The three questions asked the first time.
struct SetupView: View {
    @EnvironmentObject private var profile: Profile
    @State private var step = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                AppearanceButton()
                Text("Step \(step + 1) of 4").font(.footnote.bold()).foregroundStyle(Color.brand)
                switch step {
                case 0:
                    Text("How does your kid eat?").font(.largeTitle.bold())
                    DietChoices()
                case 1:
                    Text("Any allergies?").font(.largeTitle.bold())
                    Text("Tap all that apply. Skip this if there are none.").font(.title3).foregroundStyle(.secondary)
                    AllergyChips()
                    LabelWarning()
                case 2:
                    Text("What don't you eat?").font(.largeTitle.bold())
                    Text("Tap anything you don't eat. We'll leave it out of every idea.").font(.title3).foregroundStyle(.secondary)
                    BlockedChips()
                default:
                    Text("What do you normally give?").font(.largeTitle.bold())
                    Text("Tap the foods you usually have. We'll start from these.").font(.title3).foregroundStyle(.secondary)
                    UsualChips()
                }
                PrimaryButton(title: step == 3 ? "Finish" : "Next") {
                    if step == 3 { profile.setUp = true } else { step += 1 }
                }
                .padding(.top, 12)
                if step > 0 {
                    Button("Back") { step -= 1 }.frame(maxWidth: .infinity)
                }
            }
            .padding(20)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Color.page)
    }
}

struct ProfileView: View {
    @EnvironmentObject private var profile: Profile
    @State private var note: String?
    @State private var showAdmin = false
    @State private var askDone = false
    @State private var sayGoToMeals = false
    @State private var feedback = ""
    @State private var thanks: String?
    /// Changed to redraw after Firebase reports a confirmed email.
    @State private var checks = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                AppearanceButton()
                Text("Profile").font(.largeTitle.bold())
                Card {
                    Text(Account.email ?? "Not signed in").font(.headline)
                    if Account.isAdmin {
                        Label("Admin", systemImage: "star.fill").font(.subheadline.bold()).foregroundStyle(Color.brand)
                    }
                    if Account.needsConfirming {
                        Text("Confirm your email with the link we sent you.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Button("Send it again") { Account.resendConfirmation { note = $0 } }
                        Button("I've confirmed it") { Account.refresh { checks += 1 } }
                        if let note { Text(note).font(.footnote) }
                    }
                    Button(Account.email == nil ? "Sign in" : "Sign out") {
                        Account.signOut()
                        profile.entered = false
                    }
                    .buttonStyle(.bordered)
                }
                if Account.isAdmin {
                    Card {
                        Text("Admin").font(.headline)
                        Text("\(Catalog.foods.count) foods and \(Catalog.dishes.count) dishes in this version.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        PrimaryButton(title: "Open admin dashboard") { showAdmin = true }
                    }
                }
                feedbackCard
                TriesCard()
                ReminderCard()
                if Account.email != nil { FamilyCard() }
                KidsCard()
                Text("How \(profile.name(profile.kid)) eats").font(.headline).padding(.top, 8)
                DietChoices()
                Card {
                    Text("Allergies").font(.title2.bold())
                    AllergyChips()
                    Text("What don't you eat?").font(.title2.bold()).padding(.top, 8)
                    BlockedChips()
                    Text("What do you normally give?").font(.title2.bold()).padding(.top, 8)
                    UsualChips()
                    LabelWarning()
                }
                PrimaryButton(title: "Done picking?") { askDone = true }
                    .padding(.top, 8)
                DeleteButton()
            }
            .padding(20)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Color.page)
        .alert("Done picking?", isPresented: $askDone) {
            Button("Yes") {
                // The next message can only appear once this one has closed.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { sayGoToMeals = true }
            }
            Button("Not yet", role: .cancel) {}
        }
        .alert("Go to the Meals tab at the bottom.", isPresented: $sayGoToMeals) {
            Button("OK") {}
        }
        .sheet(isPresented: $showAdmin) { AdminView().environmentObject(profile) }
        .id(checks)
    }

    private var feedbackCard: some View {
        Card {
            Text("Send feedback").font(.headline)
            if Account.email == nil {
                Text("Sign in to tell us what to improve.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                TextField("What should we add or fix?", text: $feedback, axis: .vertical)
                    .lineLimit(3...6)
                    .textFieldStyle(.roundedBorder)
                Button("Send") {
                    Online.sendFeedback(feedback) { ok in
                        if ok { feedback = "" }
                        thanks = ok ? "Thank you!" : "Couldn't send it. Try again later."
                    }
                }
                .buttonStyle(.bordered)
                .disabled(feedback.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if let thanks { Text(thanks).font(.footnote) }
            }
        }
    }
}
