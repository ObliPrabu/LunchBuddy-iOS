import FirebaseAuth
import FirebaseCore
import GoogleSignIn
import UIKit

/// Signing in and up through Firebase, with Google or with an email and
/// password. Needs GoogleService-Info.plist. The app never stores or logs a
/// password; it goes straight to Firebase.
enum Account {
    /// Only hides or shows screens on this phone. Anything that has to be truly
    /// protected needs the same check in Firebase security rules.
    /// Read from Admin.plist, which is kept out of the repo. Without it nobody is the admin.
    private static var adminEmail: String {
        guard let url = Bundle.main.url(forResource: "Admin", withExtension: "plist"),
              let values = NSDictionary(contentsOf: url) else { return "" }
        return (values["email"] as? String)?.lowercased() ?? ""
    }

    private static var user: User? { FirebaseApp.app() == nil ? nil : Auth.auth().currentUser }

    static var needsConfirming: Bool { user?.isEmailVerified == false }

    /// The address must be confirmed, or anyone could sign up as the admin.
    static var isAdmin: Bool {
        user?.isEmailVerified == true && user?.email?.lowercased() == adminEmail
    }

    /// Asks Firebase again, to notice an email that has since been confirmed.
    static func refresh(done: @escaping () -> Void) {
        guard let user else { return }
        // A fresh token too, or the database would still think the email is unconfirmed.
        user.reload { _ in user.getIDTokenForcingRefresh(true) { _, _ in done() } }
    }

    static func resendConfirmation(done: @escaping (String) -> Void) {
        user?.sendEmailVerification { error in
            done(error == nil ? "Email sent. Check your inbox and spam." : "Couldn't send it. Try again later.")
        }
    }

    /// `done` gets nil on success, otherwise what to tell the person.
    static func signIn(email: String, password: String, newAccount: Bool, done: @escaping (String?) -> Void) {
        guard FirebaseApp.app() != nil else {
            done("Sign-in isn't set up yet. You can continue without an account.")
            return
        }
        let email = email.trimmingCharacters(in: .whitespaces)
        guard !email.isEmpty, !password.isEmpty else {
            done("Type your email and password.")
            return
        }
        let finish: (AuthDataResult?, Error?) -> Void = { result, error in
            if let error {
                done(error.localizedDescription)
            } else {
                if newAccount { result?.user.sendEmailVerification(completion: nil) }
                done(nil)
            }
        }
        if newAccount {
            Auth.auth().createUser(withEmail: email, password: password, completion: finish)
        } else {
            Auth.auth().signIn(withEmail: email, password: password, completion: finish)
        }
    }

    static func resetPassword(email: String, done: @escaping (String) -> Void) {
        let email = email.trimmingCharacters(in: .whitespaces)
        guard FirebaseApp.app() != nil, !email.isEmpty else {
            done("Type your email first.")
            return
        }
        Auth.auth().sendPasswordReset(withEmail: email) { error in
            done(error == nil ? "If that account exists, a reset email is on its way."
                              : "Couldn't send it. Check the address.")
        }
    }

    static var email: String? {
        FirebaseApp.app() == nil ? nil : Auth.auth().currentUser?.email
    }

    /// `done` gets nil on success, otherwise what to tell the person.
    /// An empty message means they cancelled.
    @MainActor
    static func signInWithGoogle(done: @escaping (String?) -> Void) {
        let failed = "Google sign-in didn't work. Please try again."
        // Google crashes the app if its return address isn't registered, so check first.
        guard let clientID = FirebaseApp.app()?.options.clientID,
              registeredSchemes.contains(clientID.split(separator: ".").reversed().joined(separator: ".")),
              let screen = UIApplication.shared.connectedScenes
                  .compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first
        else {
            done("Google sign-in isn't set up yet. You can continue without an account.")
            return
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        GIDSignIn.sharedInstance.signIn(withPresenting: screen) { result, error in
            if let error = error as NSError?, error.code == GIDSignInError.canceled.rawValue {
                done("")
                return
            }
            guard let user = result?.user, let idToken = user.idToken?.tokenString else {
                done(failed)
                return
            }
            let credential = GoogleAuthProvider.credential(withIDToken: idToken,
                                                           accessToken: user.accessToken.tokenString)
            Auth.auth().signIn(with: credential) { _, error in
                done(error == nil ? nil : failed)
            }
        }
    }

    static func signOut() {
        guard FirebaseApp.app() != nil else { return }
        GIDSignIn.sharedInstance.signOut()
        try? Auth.auth().signOut()
    }

    private static var registeredSchemes: [String] {
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        return types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
    }
}
