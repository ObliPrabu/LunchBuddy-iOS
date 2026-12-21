import GoogleSignInSwift
import SwiftUI

/// The welcome page, and the sign-in and sign-up forms behind it.
struct SignInView: View {
    private enum Page { case welcome, signIn, signUp }

    @EnvironmentObject private var profile: Profile
    @Environment(\.colorScheme) private var colorScheme
    @State private var page = Page.welcome
    @State private var email = ""
    @State private var password = ""
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                AppearanceButton()
                if page == .welcome { welcome } else { form }
            }
            .padding(24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(Color.page)
        .alert("Lunch Buddy", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") {}
        } message: {
            Text(message ?? "")
        }
    }

    @ViewBuilder
    private var welcome: some View {
        Image("Logo")
            .resizable()
            .frame(width: 112, height: 112)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .padding(.top, 40)
            .accessibilityHidden(true)
        Text("Welcome to Lunch Buddy").font(.largeTitle.bold()).multilineTextAlignment(.center)
        Text("Know what to feed your kid in seconds.")
            .foregroundStyle(.secondary).multilineTextAlignment(.center)
            .padding(.bottom, 28)
        PrimaryButton(title: "Sign in") { page = .signIn }
        secondary("Sign up") { page = .signUp }
        google
        Button("Continue without an account") { profile.entered = true }
            .padding(.top, 12)
        Text("Sign in to keep your choices on all your devices. Without an account they stay on this one.")
            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
    }

    @ViewBuilder
    private var form: some View {
        let newAccount = page == .signUp
        Text(newAccount ? "Create your account" : "Sign in")
            .font(.title.bold()).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 24)
        TextField("Email", text: $email)
            .textContentType(.username)
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(14)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 12))
        SecureField(newAccount ? "Password (at least 6 characters)" : "Password", text: $password)
            .textContentType(newAccount ? .newPassword : .password)
            .padding(14)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 12))
        PrimaryButton(title: newAccount ? "Sign up" : "Sign in") {
            Account.signIn(email: email, password: password, newAccount: newAccount) { problem in
                if let problem {
                    message = problem
                } else {
                    password = ""
                    // A new account is told on the Profile tab to confirm its email.
                    profile.entered = true
                }
            }
        }
        Text("or").font(.subheadline).foregroundStyle(.secondary)
        google
        if !newAccount {
            Button("Forgot password?") { Account.resetPassword(email: email) { message = $0 } }
        }
        Button("Back") {
            password = ""
            page = .welcome
        }
    }

    /// Google's own button, so the logo and wording follow their branding rules.
    private var google: some View {
        GoogleSignInButton(scheme: colorScheme == .dark ? .dark : .light, style: .wide) {
            Account.signInWithGoogle { problem in
                if let problem { if !problem.isEmpty { message = problem } }
                else { profile.entered = true }
            }
        }
    }

    private func secondary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.roundedRectangle(radius: 14))
    }
}
