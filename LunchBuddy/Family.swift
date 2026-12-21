import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import SwiftUI

/// Sharing with another parent, and deleting everything. A returned string is a
/// problem to show the person.
@MainActor
enum Family {
    private static var db: Firestore { Firestore.firestore() }
    private static var uid: String? { FirebaseApp.app() == nil ? nil : Auth.auth().currentUser?.uid }

    /// No letters or digits that look alike. 12 of them can't realistically be guessed.
    private static func newCode() -> String {
        let letters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        var random = SystemRandomNumberGenerator()
        return String((0..<12).map { _ in letters.randomElement(using: &random)! })
    }

    static func pretty(_ code: String) -> String {
        stride(from: 0, to: code.count, by: 4)
            .map { String(code.dropFirst($0).prefix(4)) }
            .joined(separator: "-")
    }

    static func startSharing(_ profile: Profile) async -> String? {
        guard let uid else { return "Sign in first." }
        let code = newCode()
        do {
            try await db.collection("families").document(code)
                .setData(["owner": uid, "device": "new", "data": profile.export()])
            try await db.collection("profiles").document(uid).setData(["family": code], merge: true)
        } catch {
            return "Couldn't start sharing. Are the newest rules published?"
        }
        profile.family = code
        return nil
    }

    static func join(_ profile: Profile, typed: String) async -> String? {
        guard let uid else { return "Sign in first." }
        let code = typed.uppercased().filter { $0.isLetter || $0.isNumber }
        if code.count != 12 { return "A family code has 12 letters and numbers." }
        do {
            guard try await db.collection("families").document(code).getDocument().exists else {
                return "No family has that code."
            }
            try await db.collection("profiles").document(uid).setData(["family": code], merge: true)
        } catch {
            return "Couldn't join. Try again."
        }
        profile.family = code
        return nil
    }

    /// The parent who made the family ends it for both; the other one just leaves. Both keep a copy.
    static func stopSharing(_ profile: Profile) async -> String? {
        guard let uid, let code = profile.family else { return nil }
        do {
            let shared = db.collection("families").document(code)
            if try await shared.getDocument()["owner"] as? String == uid { try await shared.delete() }
            try await db.collection("profiles").document(uid).setData(["device": "left", "data": profile.export()])
        } catch {
            return "Couldn't stop sharing. Try again."
        }
        profile.family = nil
        return nil
    }

    /// Deletes what is stored online for this account, then the account itself.
    /// Syncing must be stopped, or it would save everything straight back.
    static func deleteAccount() async -> (done: Bool, message: String) {
        guard let user = Auth.auth().currentUser else { return (false, "Sign in first.") }
        do {
            let mine = db.collection("profiles").document(user.uid)
            if let code = try await mine.getDocument()["family"] as? String {
                let shared = db.collection("families").document(code)
                if try await shared.getDocument()["owner"] as? String == user.uid { try await shared.delete() }
            }
            for message in try await db.collection("feedback").whereField("uid", isEqualTo: user.uid).getDocuments().documents {
                try await message.reference.delete()
            }
            try await mine.delete()
            try await db.collection("users").document(user.uid).delete()
        } catch {
            return (false, "Couldn't delete everything. Check your connection and try again.")
        }
        do {
            try await user.delete()
            return (true, "Your account and data are deleted.")
        } catch {
            return (true, "Your saved data is deleted. To remove the sign-in too, sign in again and press Delete once more.")
        }
    }
}

struct FamilyCard: View {
    @EnvironmentObject private var profile: Profile
    @State private var typed = ""
    @State private var joining = false
    @State private var stopping = false
    @State private var problem: String?

    var body: some View {
        Card {
            Text("Share with another parent").font(.title3.bold())
            if let code = profile.family {
                Text(Family.pretty(code)).font(.title2.bold().monospaced()).foregroundStyle(Color.brand)
                    .textSelection(.enabled)
                Text("Anyone with this code can see and change your family, so only give it to the other parent.")
                    .font(.footnote).foregroundStyle(.secondary)
                ShareLink("Send the code", item: "Our Lunch Buddy family code: \(Family.pretty(code))")
                    .buttonStyle(.bordered)
                Button("Stop sharing") { stopping = true }.buttonStyle(.bordered)
            } else {
                Text("You'd both see and change the same kids, week and shopping list.").foregroundStyle(.secondary)
                Button("Get a family code") { run { await Family.startSharing(profile) } }.buttonStyle(.bordered)
                Button("I have a code") {
                    typed = ""
                    joining = true
                }
                .buttonStyle(.bordered)
            }
        }
        .alert("Join a family", isPresented: $joining) {
            TextField("Family code", text: $typed).textInputAutocapitalization(.characters)
            Button("Join") { run { await Family.join(profile, typed: typed) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Their kids and lists replace the ones on this device.")
        }
        .alert("Stop sharing? You keep a copy of the kids and lists.", isPresented: $stopping) {
            Button("Stop") { run { await Family.stopSharing(profile) } }
            Button("Cancel", role: .cancel) {}
        }
        .alert(problem ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") {}
        }
    }

    private func run(_ work: @escaping () async -> String?) {
        Task { @MainActor in
            Sync.shared.stop()
            problem = await work()
            Sync.shared.start(profile)
        }
    }
}

struct DeleteButton: View {
    @EnvironmentObject private var profile: Profile
    @State private var asking = false
    @State private var working = false
    @State private var problem: String?

    var body: some View {
        Button(Account.email == nil ? "Delete my data" : "Delete my account and data", role: .destructive) {
            asking = true
        }
        .buttonStyle(.bordered)
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
        .disabled(working)
        .alert("Delete your kids, allergies, favorites, week and shopping list? This can't be undone.",
               isPresented: $asking) {
            Button("Delete", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) {}
        }
        .alert(problem ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") {}
        }
    }

    private func delete() {
        Task { @MainActor in
            working = true
            defer { working = false }
            Sync.shared.stop()
            if Account.email != nil {
                let result = await Family.deleteAccount()
                if !result.done {
                    problem = result.message
                    Sync.shared.start(profile)
                    return
                }
            }
            PhotoStore.deleteAll()
            // Leaving the screen shows the welcome page, which says it all.
            profile.forget()
            profile.family = nil
            Account.signOut()
            profile.entered = false
        }
    }
}
