import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import Foundation

/// The only things kept online: who has an account and the feedback they send.
/// firestore.rules (in the Android project) decides who may read it. Android
/// uses the same collections.
enum Online {
    static let max = 200

    struct Person: Identifiable {
        let id: String
        let email: String
        let joined: Date?
        let lastSeen: Date?
    }
    struct Note: Identifiable {
        let id: String
        let email: String
        let text: String
    }
    struct Dashboard {
        let people: [Person]
        let notes: [Note]
    }

    private static var user: User? { FirebaseApp.app() == nil ? nil : Auth.auth().currentUser }
    private static var db: Firestore { Firestore.firestore() }

    /// Records that this account used the app. Failing quietly is fine.
    static func checkIn() {
        guard let user else { return }
        var data: [String: Any] = ["email": user.email ?? "", "lastSeen": FieldValue.serverTimestamp()]
        if let joined = user.metadata.creationDate { data["joined"] = joined }
        db.collection("users").document(user.uid).setData(data)
    }

    static func sendFeedback(_ text: String, done: @escaping (Bool) -> Void) {
        guard let user else { return done(false) }
        let data: [String: Any] = [
            "uid": user.uid,
            "email": user.email ?? "",
            "text": String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500)),
            "created": FieldValue.serverTimestamp(),
        ]
        db.collection("feedback").addDocument(data: data) { done($0 == nil) }
    }

    /// Fetches the admin's added foods and dishes; offline, Firestore answers from
    /// its own cache.
    static func loadCatalog(done: @escaping () -> Void) {
        guard FirebaseApp.app() != nil else { return }
        db.collection("foods").getDocuments { foods, _ in
            guard let foods else { return }
            db.collection("dishes").getDocuments { dishes, _ in
                guard let dishes else { return }
                Catalog.replace(
                    foods: foods.documents.map {
                        Food(id: $0.documentID,
                             name: $0["name"] as? String ?? "",
                             group: $0["group"] as? String ?? "",
                             allergens: Set($0["allergens"] as? [String] ?? []),
                             kind: $0["kind"] as? String ?? "",
                             emoji: $0["emoji"] as? String ?? "")
                    },
                    dishes: dishes.documents.map {
                        Dish(name: $0["name"] as? String ?? "",
                             needs: $0["needs"] as? [String] ?? [],
                             meals: Set($0["meals"] as? [String] ?? []),
                             how: $0["how"] as? String ?? "",
                             effort: $0["effort"] as? Int ?? 2)
                    })
                done()
            }
        }
    }

    static func addFood(name: String, type: FoodType, emoji: String, allergens: Set<String>,
                        done: @escaping (Bool) -> Void) {
        db.collection("foods").addDocument(data: [
            "name": name, "group": type.group, "kind": type.kind,
            "emoji": emoji.isEmpty ? type.emoji : emoji, "allergens": Array(allergens),
        ]) { done($0 == nil) }
    }

    static func addDish(name: String, needs: [String], meals: [String], how: String, effort: Int,
                        done: @escaping (Bool) -> Void) {
        db.collection("dishes").addDocument(data: ["name": name, "needs": needs, "meals": meals, "how": how, "effort": effort]) {
            done($0 == nil)
        }
    }

    static func removeFood(_ id: String, done: @escaping () -> Void) {
        db.collection("foods").document(id).delete { _ in done() }
    }

    static func removeDish(named name: String, done: @escaping () -> Void) {
        db.collection("dishes").whereField("name", isEqualTo: name).getDocuments { found, _ in
            found?.documents.forEach { $0.reference.delete() }
            done()
        }
    }

    /// `done` gets nil if the database refused or couldn't be reached.
    static func dashboard(done: @escaping (Dashboard?) -> Void) {
        guard user != nil else { return done(nil) }
        db.collection("users").order(by: "lastSeen", descending: true).limit(to: max)
            .getDocuments(source: .server) { users, error in
                guard let users, error == nil else { return done(nil) }
                db.collection("feedback").order(by: "created", descending: true).limit(to: max)
                    .getDocuments(source: .server) { feedback, error in
                        guard let feedback, error == nil else { return done(nil) }
                        done(Dashboard(
                            people: users.documents.map {
                                Person(id: $0.documentID,
                                       email: $0["email"] as? String ?? "",
                                       joined: ($0["joined"] as? Timestamp)?.dateValue(),
                                       lastSeen: ($0["lastSeen"] as? Timestamp)?.dateValue())
                            },
                            notes: feedback.documents.map {
                                Note(id: $0.documentID,
                                     email: $0["email"] as? String ?? "",
                                     text: $0["text"] as? String ?? "")
                            }))
                    }
            }
    }

    static func deleteFeedback(_ id: String, done: @escaping () -> Void) {
        db.collection("feedback").document(id).delete { _ in done() }
    }
}
