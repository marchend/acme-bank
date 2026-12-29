import XCTest
@testable import AcmeBank

@MainActor
final class SessionTests: XCTestCase {
    private var session: Session!

    override func setUp() async throws {
        try await super.setUp()
        StubURLProtocol.reset()
        session = Session(client: APIClient(
            baseURL: URL(string: "http://127.0.0.1:9999")!,
            urlSession: StubURLProtocol.session()
        ))
    }

    override func tearDown() async throws {
        StubURLProtocol.reset()
        try await super.tearDown()
    }

    private func answerSignIn(as name: String) {
        StubURLProtocol.respond = { _ in
            (200, #"{"token": "t-1", "customer": {"id": "c-1", "displayName": "\#(name)", "segment": "PREMIER"}}"#)
        }
    }

    func testNobodyIsSignedInAtLaunch() {
        XCTAssertFalse(session.isSignedIn)
        XCTAssertNil(session.signedIn)
    }

    func testSigningInRemembersTheCustomer() async throws {
        answerSignIn(as: "Demo User")
        try await session.signIn(username: "someone", password: "something")
        XCTAssertTrue(session.isSignedIn)
        XCTAssertEqual(session.signedIn?.customer.displayName, "Demo User")
        XCTAssertEqual(session.signedIn?.token, "t-1")
    }

    func testARefusedSignInLeavesNobodySignedIn() async {
        StubURLProtocol.respond = { _ in (401, "{}") }
        do {
            try await session.signIn(username: "someone", password: "wrong")
            XCTFail("Expected the sign-in to be refused")
        } catch {
            XCTAssertEqual(error as? APIError, .invalidCredentials)
        }
        XCTAssertFalse(session.isSignedIn)
    }

    func testSigningOutForgetsTheCustomer() async throws {
        answerSignIn(as: "Demo User")
        try await session.signIn(username: "someone", password: "something")
        session.signOut()
        XCTAssertFalse(session.isSignedIn)
    }

    func testASignedInCallIsRefusedWhenNobodyIsSignedIn() async {
        do {
            _ = try await session.load { client, token in try await client.home(token: token) }
            XCTFail("Expected the call to be refused")
        } catch {
            XCTAssertEqual(error as? APIError, .unauthorized)
        }
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    func testAnEndedSessionSignsTheCustomerOut() async throws {
        answerSignIn(as: "Demo User")
        try await session.signIn(username: "someone", password: "something")
        StubURLProtocol.respond = { _ in (401, "{}") }
        do {
            _ = try await session.load { client, token in try await client.home(token: token) }
            XCTFail("Expected the call to be refused")
        } catch {
            XCTAssertEqual(error as? APIError, .unauthorized)
        }
        XCTAssertFalse(session.isSignedIn)
    }

    func testAnEndedSessionSaysWhyTheCustomerIsBackAtSignIn() async throws {
        answerSignIn(as: "Demo User")
        try await session.signIn(username: "someone", password: "something")
        XCTAssertNil(session.notice)
        StubURLProtocol.respond = { _ in (401, "{}") }
        _ = try? await session.load { client, token in try await client.home(token: token) }
        XCTAssertEqual(session.notice, "Your session has ended. Sign in again.")
    }

    func testSigningInAgainClearsTheNotice() async throws {
        answerSignIn(as: "Demo User")
        try await session.signIn(username: "someone", password: "something")
        StubURLProtocol.respond = { _ in (401, "{}") }
        _ = try? await session.load { client, token in try await client.home(token: token) }
        answerSignIn(as: "Demo User")
        try await session.signIn(username: "someone", password: "something")
        XCTAssertNil(session.notice)
    }

    func testSigningOutLeavesNoNotice() async throws {
        answerSignIn(as: "Demo User")
        try await session.signIn(username: "someone", password: "something")
        session.signOut()
        XCTAssertNil(session.notice)
    }
}
