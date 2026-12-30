import SwiftUI

struct AccountDetailView: View {
    let accountID: String
    let title: String

    @EnvironmentObject private var session: Session
    @State private var state: LoadState<AccountDetail> = .loading

    var body: some View {
        Loadable(state: state, retry: reload) { account in
            ValueRow(title: "Account type", value: account.type.label, identifier: "account-type")
            Rule()
            ValueRow(title: "Account number", value: "Ending \(account.last4)", identifier: "account-number")
            Rule()
            ValueRow(
                title: "Balance",
                value: Money.format(cents: account.balanceCents, currency: account.currency),
                identifier: "account-balance"
            )
            Rule()
            ValueRow(
                title: account.type == .credit ? "Available credit" : "Available",
                value: Money.format(cents: account.availableCents, currency: account.currency),
                identifier: "account-available"
            )
            Rule()

            SectionHeader(title: "Transactions", identifier: "account-transactions-header")
            Rule()
            ForEach(account.transactions.indices, id: \.self) { index in
                TransactionRow(
                    transaction: account.transactions[index],
                    currency: account.currency,
                    destination: destination(forRowAt: index, in: account.transactions)
                )
                Rule()
            }
        }
        .screen {
            ScreenHeader(title: title, showsBack: true)
        }
        .task {
            if case .loaded = state { return }
            await load()
        }
    }

    /// Where a row leads.
    private func destination(forRowAt index: Int, in transactions: [TransactionSummary]) -> TransactionRoute {
        TransactionRoute(id: transactions[index].id)
    }

    private func reload() {
        state = .loading
        Task { await load() }
    }

    private func load() async {
        do {
            state = .loaded(try await session.load { client, token in
                try await client.account(id: accountID, token: token)
            })
        } catch {
            state = .failed(error.displayMessage)
        }
    }
}

/// One transaction in an account: what it was, when, and how much.
private struct TransactionRow: View {
    let transaction: TransactionSummary
    let currency: String
    let destination: TransactionRoute

    private var amount: String {
        Money.format(cents: abs(transaction.amountCents), currency: currency)
    }

    private var day: String {
        DateText.day(transaction.postedAt)
    }

    var body: some View {
        NavigationLink(value: destination) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(transaction.description)
                        .fontWeight(.semibold)
                    Text(day)
                        .font(.footnote)
                }
                Spacer(minLength: 12)
                Text(amount)
                    .fontWeight(.semibold)
                Text(">")
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityLabel("\(transaction.description), \(day), \(amount)")
        .accessibilityIdentifier("transaction-row-\(transaction.id)")
    }
}
