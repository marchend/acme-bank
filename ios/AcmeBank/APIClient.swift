import Foundation

enum APIError: Error, Equatable {
    /// The username and password did not match.
    case invalidCredentials
    /// The session is not valid any more.
    case unauthorized
    case notFound
    case server(status: Int)
    /// No answer at all: the backend is not running, or not where the app is looking.
    case unreachable
    /// An answer the app could not read.
    case badResponse

    var message: String {
        switch self {
        case .invalidCredentials: return "Invalid username or password."
        case .unauthorized: return "Your session has ended. Sign in again."
        case .notFound: return "That could not be found."
        case .server(let status): return "The bank could not answer (error \(status))."
        case .unreachable: return "Cannot reach the bank. Check that the backend is running."
        case .badResponse: return "The bank sent an answer this app could not read."
        }
    }
}

/// The four calls the app makes.
struct APIClient {
    let baseURL: URL
    var urlSession: URLSession = APIClient.defaultSession

    static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    func login(username: String, password: String) async throws -> LoginResponse {
        var request = makeRequest(path: "api/login", method: "POST", token: nil)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(
            withJSONObject: ["username": username, "password": password]
        )
        return try await send(request, isSignIn: true)
    }

    func home(token: String) async throws -> HomeResponse {
        try await send(makeRequest(path: "api/home", method: "GET", token: token))
    }

    func account(id: String, token: String) async throws -> AccountDetail {
        try await send(makeRequest(path: "api/accounts/\(id)", method: "GET", token: token))
    }

    func transaction(id: String, token: String) async throws -> TransactionDetail {
        try await send(makeRequest(path: "api/transactions/\(id)", method: "GET", token: token))
    }

    func makeRequest(path: String, method: String, token: String?) -> URLRequest {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func send<Body: Decodable>(_ request: URLRequest, isSignIn: Bool = false) async throws -> Body {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            throw APIError.unreachable
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError.badResponse
        }
        switch http.statusCode {
        case 200..<300:
            do {
                return try APIClient.decoder.decode(Body.self, from: data)
            } catch {
                throw APIError.badResponse
            }
        case 401:
            throw isSignIn ? APIError.invalidCredentials : APIError.unauthorized
        case 404:
            throw APIError.notFound
        default:
            throw APIError.server(status: http.statusCode)
        }
    }
}
