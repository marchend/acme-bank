import XCTest
@testable import AcmeBank

/// The JSON here is what the mock backend sends, field for field.
final class ModelsTests: XCTestCase {
    private func decode<Value: Decodable>(_ type: Value.Type, _ json: String) throws -> Value {
        try APIClient.decoder.decode(type, from: Data(json.utf8))
    }

    func testLogin() throws {
        let login = try decode(LoginResponse.self, """
        {"token": "abc123", "customer": {"id": "cust-1001", "displayName": "Demo User", "segment": "PREMIER"}}
        """)
        XCTAssertEqual(login.token, "abc123")
        XCTAssertEqual(login.customer, Customer(id: "cust-1001", displayName: "Demo User", segment: "PREMIER"))
    }

    func testHome() throws {
        let home = try decode(HomeResponse.self, """
        {
          "customer": {"id": "cust-1001", "displayName": "Demo User", "segment": "PREMIER"},
          "totalBalanceCents": 2261518,
          "currency": "USD",
          "accounts": [
            {"id": "acct-1", "name": "Unlimited Chequing", "type": "CHEQUING", "last4": "4821",
             "balanceCents": 428752, "availableCents": 428752, "currency": "USD"},
            {"id": "acct-3", "name": "Platinum Credit Card", "type": "CREDIT", "last4": "1188",
             "balanceCents": -61234, "availableCents": 938766, "currency": "USD"}
          ]
        }
        """)
        XCTAssertEqual(home.totalBalanceCents, 2261518)
        XCTAssertEqual(home.accounts.map(\.id), ["acct-1", "acct-3"])
        XCTAssertEqual(home.accounts[1].type, .credit)
        XCTAssertEqual(home.accounts[1].balanceCents, -61234)
        XCTAssertEqual(home.accounts[1].availableCents, 938766)
    }

    func testAccountWithTransactions() throws {
        let account = try decode(AccountDetail.self, """
        {
          "id": "acct-1", "name": "Unlimited Chequing", "type": "CHEQUING", "last4": "4821",
          "balanceCents": 428752, "availableCents": 428752, "currency": "USD",
          "transactions": [
            {"id": "txn-9", "description": "Coffee Bar", "amountCents": -475,
             "postedAt": "2026-06-07T13:11:00Z", "category": "dining"}
          ]
        }
        """)
        XCTAssertEqual(account.transactions.count, 1)
        XCTAssertEqual(account.transactions[0].amountCents, -475)
        XCTAssertEqual(DateText.day(account.transactions[0].postedAt), "Jun 7, 2026")
    }

    func testTransaction() throws {
        let transaction = try decode(TransactionDetail.self, """
        {
          "id": "txn-7", "accountId": "acct-3", "accountName": "Platinum Credit Card",
          "description": "Grocery Mart", "amountCents": -8643, "currency": "USD",
          "postedAt": "2026-06-04T18:42:00Z", "category": "groceries",
          "status": "POSTED", "reference": "REF-000007"
        }
        """)
        XCTAssertEqual(transaction.accountName, "Platinum Credit Card")
        XCTAssertEqual(transaction.amountCents, -8643)
        XCTAssertEqual(DateText.dayAndTime(transaction.postedAt), "Jun 4, 2026 at 18:42 UTC")
        XCTAssertEqual(transaction.status.sentenceCased, "Posted")
        XCTAssertEqual(transaction.category.sentenceCased, "Groceries")
    }

    func testAnAccountTypeThisBuildDoesNotKnowStillDecodes() throws {
        let account = try decode(AccountSummary.self, """
        {"id": "acct-9", "name": "Mortgage", "type": "MORTGAGE", "last4": "0001",
         "balanceCents": -1, "availableCents": 0, "currency": "USD"}
        """)
        XCTAssertEqual(account.type, .other)
        XCTAssertEqual(account.type.label, "Account")
    }

    func testAccountTypeLabels() {
        XCTAssertEqual(AccountType.chequing.label, "Chequing")
        XCTAssertEqual(AccountType.savings.label, "Savings")
        XCTAssertEqual(AccountType.credit.label, "Credit card")
        XCTAssertEqual(AccountType.investment.label, "Investment")
    }

    func testSegmentLabel() {
        XCTAssertEqual(Customer(id: "1", displayName: "A", segment: "PREMIER").segmentLabel, "Premier customer")
        XCTAssertEqual(Customer(id: "2", displayName: "B", segment: "RETAIL").segmentLabel, "Retail customer")
    }
}
