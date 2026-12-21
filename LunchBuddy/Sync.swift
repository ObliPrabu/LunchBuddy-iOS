import Combine
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import UIKit

/// Keeps a signed-in family's kids and choices the same on every device, in
/// profiles/{uid} (only that account can read it), or in families/{code} when
/// two parents share. The newest save wins. Android does the same in Sync.kt.
final class Sync {
    static let shared = Sync()

    private var listener: ListenerRegistration?
    private var watcher: AnyCancellable?
    /// What the account already holds, as far as this device knows. Nil until it has answered.
    private var known: NSDictionary?
    /// Goes up on every start and stop, so late answers from an old one are ignored.
    private var generation = 0

    @MainActor
    func start(_ profile: Profile) {
        stop()
        guard FirebaseApp.app() != nil, let uid = Auth.auth().currentUser?.uid else { return }
        // Another account's family code means nothing to this one.
        if UserDefaults.standard.string(forKey: "syncedUid") != uid { profile.family = nil }
        let mine = Firestore.firestore().collection("profiles").document(uid)
        let now = generation
        mine.getDocument { [weak self] found, _ in
            guard let self, now == self.generation else { return }
            if let found { profile.family = found["family"] as? String }
            self.listen(profile, uid: uid, mine: mine)
        }
    }

    private func listen(_ profile: Profile, uid: String, mine: DocumentReference) {
        let device = UIDevice.current.identifierForVendor?.uuidString ?? "apple"
        let code = profile.family
        let doc = code.map { mine.firestore.collection("families").document($0) } ?? mine
        let defaults = UserDefaults.standard
        func remember() {
            defaults.set(uid, forKey: "syncedUid")
            defaults.set(doc.path, forKey: "syncedPath")
        }

        listener = doc.addSnapshotListener { [weak self] found, _ in
            guard let self, let found, !found.metadata.hasPendingWrites else { return }
            let previous = defaults.string(forKey: "syncedUid")
            if let data = found["data"] as? [String: Any] {
                if found["device"] as? String != device || defaults.string(forKey: "syncedPath") != doc.path {
                    profile.restore(data)
                    self.known = profile.export() as NSDictionary
                    remember()
                } else if self.known == nil {
                    self.known = profile.export() as NSDictionary
                }
            } else if !found.metadata.isFromCache {
                if code != nil {
                    // The other parent stopped sharing: go back to this account's own copy.
                    profile.family = nil
                    mine.updateData(["family": FieldValue.delete()])
                    Task { @MainActor in self.start(profile) }
                } else {
                    // A new account: give it this device's family, unless that family is someone else's.
                    if let previous, previous != uid { profile.forget() }
                    let data = profile.export()
                    self.known = data as NSDictionary
                    mine.setData(["device": device, "data": data])
                    remember()
                }
            }
        }

        watcher = profile.objectWillChange
            .debounce(for: .milliseconds(800), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, let known = self.known else { return }
                let data = profile.export()
                if !known.isEqual(to: data) {
                    self.known = data as NSDictionary
                    let values: [String: Any] = ["device": device, "data": data]
                    // A family document also names its owner, which setData would wipe.
                    if code == nil { doc.setData(values) } else { doc.updateData(values) }
                }
            }
    }

    func stop() {
        generation += 1
        listener?.remove()
        listener = nil
        watcher = nil
        known = nil
    }
}
