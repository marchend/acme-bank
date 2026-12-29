import XCTest
@testable import AcmeBank

/// Answers requests from a closure instead of the network.
final class StubURLProtocol: URLProtocol {
    static var respond: ((URLRequest) -> (status: Int, body: String))?
    static var requests: [URLRequest] = []

    static func reset() {
        respond = nil
        requests = []
    }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        StubURLProtocol.requests.append(request)
        guard let respond = StubURLProtocol.respond, let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
            return
        }
        let answer = respond(request)
        let response = HTTPURLResponse(
            url: url,
            statusCode: answer.status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(answer.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

final class APIClientTests: XCTestCase {
    private var client: APIClient!

    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
        client = APIClient(
            baseURL: URL(string: "http://127.0.0.1:9999")!,
            urlSession: StubURLProtocol.session()
        )
    }

    override func tearDown() {
        StubURLProtocol.reset()
        super.tearDown()
    }

    private func expectError<Value>(
        _ expected: APIError,
        from call: () async throws -> Value,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        do {
            _ = try await call()
            XCTFail("Expected \(expected), but the call succeeded", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? APIError, expected, file: file, line: line)
        }
    }

    func testLoginPostsToTheLoginAddressAndReadsTheToken() async throws {
        StubURLProtocol.respond = { _ in
            (200, #"{"token": "t-1", "customer": {"id": "cust-1001", "displayName": "Demo User", "segment": "PREMIER"}}"#)
        }
        let login = try await client.login(username: "someone", password: "something")
        XCTAssertEqual(login.token, "t-1")
        XCTAssertEqual(login.customer.displayName, "Demo User")

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:9999/api/login")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
    }

    func testARefusedSignInIsInvalidCredentials() async {
        StubURLProtocol.respond = { _ in
            (401, #"{"message": "Invalid username or password.", "code": "INVALID_CREDENTIALS"}"#)
        }
        await expectError(.invalidCredentials) {
            try await self.client.login(username: "someone", password: "wrong")
        }
    }

    func testSignedInCallsCarryTheToken() async throws {
        StubURLProtocol.respond = { _ in
            (200, #"{"customer": {"id": "c", "displayName": "D", "segment": "RETAIL"}, "totalBalanceCents": 0, "currency": "USD", "accounts": []}"#)
        }
        _ = try await client.home(token: "t-42")
        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:9999/api/home")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer t-42")
    }

    func testAccountAndTransactionAddresses() async {
        // The answer does not matter here, only where each call went.
        StubURLProtocol.respond = { _ in (404, "{}") }
        _ = try? await client.account(id: "acct-3", token: "t")
        _ = try? await client.transaction(id: "txn-7", token: "t")
        XCTAssertEqual(
            StubURLProtocol.requests.map { $0.url?.absoluteString },
            [
                "http://127.0.0.1:9999/api/accounts/acct-3",
                "http://127.0.0.1:9999/api/transactions/txn-7",
            ]
        )
        XCTAssertEqual(StubURLProtocol.requests.map(\.httpMethod), ["GET", "GET"])
    }

    func testAnEndedSessionIsUnauthorizedNotInvalidCredentials() async {
        StubURLProtocol.respond = { _ in (401, #"{"message": "Sign in to continue.", "code": "UNAUTHORIZED"}"#) }
        await expectError(.unauthorized) { try await self.client.home(token: "stale") }
    }

    func testAnotherCustomersAccountIsNotFound() async {
        StubURLProtocol.respond = { _ in (404, #"{"message": "Account not found.", "code": "NOT_FOUND"}"#) }
        await expectError(.notFound) { try await self.client.account(id: "acct-11", token: "t") }
    }

    func testAServerErrorKeepsItsStatus() async {
        StubURLProtocol.respond = { _ in (503, "{}") }
        await expectError(.server(status: 503)) { try await self.client.transaction(id: "txn-1", token: "t") }
    }

    func testNoAnswerIsUnreachable() async {
        StubURLProtocol.respond = nil
        await expectError(.unreachable) { try await self.client.home(token: "t") }
    }

    func testAnAnswerThatIsNotTheExpectedJSONIsABadResponse() async {
        StubURLProtocol.respond = { _ in (200, "<html>not json</html>") }
        await expectError(.badResponse) { try await self.client.home(token: "t") }
    }

    func testEveryErrorHasSomethingToSay() {
        let errors: [APIError] = [.invalidCredentials, .unauthorized, .notFound, .server(status: 500), .unreachable, .badResponse]
        for error in errors {
            XCTAssertFalse(error.message.isEmpty)
        }
        XCTAssertEqual(APIError.invalidCredentials.message, "Invalid username or password.")
    }
}
