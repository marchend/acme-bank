import Foundation

/// Who is signed in.
///
/// Held in memory and nowhere else: nothing is written to the keychain or to
/// disk, so closing the app signs the customer out and every launch starts at
/// Login.
@MainActor
final class Session: ObservableObject {
    struct SignedIn: Equatable {
        let token: String
        let customer: Customer
    }

    @Published private(set) var signedIn: SignedIn?
    /// Why the customer is back at Sign in when they did not ask to be.
    /// Sign in shows it until they sign in or out again.
    @Published private(set) var notice: String?
    let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    var isSignedIn: Bool {
        signedIn != nil
    }

    func signIn(username: String, password: String) async throws {
        let response = try await client.login(username: username, password: password)
        notice = nil
        signedIn = SignedIn(token: response.token, customer: response.customer)
    }

    func signOut() {
        notice = nil
        signedIn = nil
    }

    /// Makes a signed-in call. If the backend says the session is over, the
    /// customer is signed out here too, which returns them to Login with a
    /// line saying why.
    func load<Value>(_ call: (APIClient, String) async throws -> Value) async throws -> Value {
        guard let token = signedIn?.token else {
            throw APIError.unauthorized
        }
        do {
            return try await call(client, token)
        } catch APIError.unauthorized {
            signedIn = nil
            notice = APIError.unauthorized.message
            throw APIError.unauthorized
        }
    }
}

/// A screen's data: on its way, here, or failed with something to show.
enum LoadState<Value> {
    case loading
    case loaded(Value)
    case failed(String)
}

extension Error {
    /// What to tell the customer about this error.
    var displayMessage: String {
        (self as? APIError)?.message ?? "Something went wrong. Try again."
    }
}
