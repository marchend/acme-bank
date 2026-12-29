import Foundation

/// What the backend sends. Field names match the JSON one for one.

struct Customer: Decodable, Equatable {
    let id: String
    let displayName: String
    let segment: String

    /// `Premier customer`, `Retail customer`.
    var segmentLabel: String {
        segment.prefix(1).uppercased() + segment.dropFirst().lowercased() + " customer"
    }
}

struct LoginResponse: Decodable, Equatable {
    let token: String
    let customer: Customer
}

enum AccountType: String, Decodable, Equatable {
    case chequing = "CHEQUING"
    case savings = "SAVINGS"
    case credit = "CREDIT"
    case investment = "INVESTMENT"
    case other = "OTHER"

    /// A type this build does not know is shown as a plain account, not a failure.
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = AccountType(rawValue: raw) ?? .other
    }

    var label: String {
        switch self {
        case .chequing: return "Chequing"
        case .savings: return "Savings"
        case .credit: return "Credit card"
        case .investment: return "Investment"
        case .other: return "Account"
        }
    }
}

struct AccountSummary: Decodable, Equatable, Identifiable {
    let id: String
    let name: String
    let type: AccountType
    let last4: String
    let balanceCents: Int
    let availableCents: Int
    let currency: String
}

struct HomeResponse: Decodable, Equatable {
    let customer: Customer
    let totalBalanceCents: Int
    let currency: String
    let accounts: [AccountSummary]
}

struct TransactionSummary: Decodable, Equatable, Identifiable {
    let id: String
    let description: String
    let amountCents: Int
    let postedAt: Date
    let category: String
}

struct AccountDetail: Decodable, Equatable, Identifiable {
    let id: String
    let name: String
    let type: AccountType
    let last4: String
    let balanceCents: Int
    let availableCents: Int
    let currency: String
    let transactions: [TransactionSummary]
}

struct TransactionDetail: Decodable, Equatable, Identifiable {
    let id: String
    let accountId: String
    let accountName: String
    let description: String
    let amountCents: Int
    let currency: String
    let postedAt: Date
    let category: String
    let status: String
    let reference: String
}

extension String {
    /// `POSTED` and `dining` both read better as `Posted` and `Dining`.
    var sentenceCased: String {
        prefix(1).uppercased() + dropFirst().lowercased()
    }
}
