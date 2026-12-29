import SwiftUI

@main
struct AcmeBankApp: App {
    @StateObject private var session = Session(client: APIClient(baseURL: AppConfig.baseURL()))

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .preferredColorScheme(.light)
                .tint(Theme.ink)
        }
    }
}

/// Login when nobody is signed in, the accounts otherwise.
///
/// The session is held in memory only, so every launch starts at Login.
struct RootView: View {
    @EnvironmentObject private var session: Session

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()
            if session.isSignedIn {
                NavigationStack {
                    HomeView()
                }
            } else {
                LoginView()
            }
        }
        .foregroundStyle(Theme.ink)
    }
}
