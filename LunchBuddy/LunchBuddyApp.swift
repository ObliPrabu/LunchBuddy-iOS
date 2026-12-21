import FirebaseCore
import GoogleSignIn
import SwiftUI

@main
struct LunchBuddyApp: App {
    init() {
        // Firebase only starts once its config file has been added to the app.
        if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .onOpenURL { GIDSignIn.sharedInstance.handle($0) }
        }
    }
}
