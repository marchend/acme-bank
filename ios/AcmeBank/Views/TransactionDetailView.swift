import SwiftUI

struct TransactionDetailView: View {
    let transactionID: String

    @EnvironmentObject private var session: Session
    @State private var state: LoadState<TransactionDetail> = .loading

    var body: some View {
        Loadable(state: state, retry: reload) { transaction in
            ValueRow(title: "Description", value: transaction.description, identifier: "transaction-description")
            Rule()
            ValueRow(
                title: "Amount",
                value: Money.format(cents: transaction.amountCents, currency: transaction.currency),
                identifier: "transaction-amount"
            )
            Rule()
            ValueRow(title: "Date", value: DateText.dayAndTime(transaction.postedAt), identifier: "transaction-date")
            Rule()
            ValueRow(title: "Account", value: transaction.accountName, identifier: "transaction-account")
            Rule()
            ValueRow(title: "Category", value: transaction.category.sentenceCased, identifier: "transaction-category")
            Rule()
            ValueRow(title: "Status", value: transaction.status.sentenceCased, identifier: "transaction-status")
            Rule()
            ValueRow(title: "Reference", value: transaction.reference, identifier: "transaction-reference")
            Rule()
        }
        .screen {
            ScreenHeader(title: "Transaction", showsBack: true)
        }
        .task {
            if case .loaded = state { return }
            await load()
        }
    }

    private func reload() {
        state = .loading
        Task { await load() }
    }

    private func load() async {
        do {
            state = .loaded(try await session.load { client, token in
                try await client.transaction(id: transactionID, token: token)
            })
        } catch {
            state = .failed(error.displayMessage)
        }
    }
}
