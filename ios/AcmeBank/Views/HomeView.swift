import SwiftUI

/// Where a tapped account row goes.
struct AccountRoute: Hashable {
    let id: String
    let name: String
}

/// Where a tapped transaction row goes.
struct TransactionRoute: Hashable {
    let id: String
}

struct HomeView: View {
    @EnvironmentObject private var session: Session
    @State private var state: LoadState<HomeResponse> = .loading

    var body: some View {
        Loadable(state: state, retry: reload) { home in
            Text("Welcome, \(home.customer.displayName)")
                .font(.title2.weight(.bold))
                .padding(.top, 24)
                .accessibilityLabel("Welcome, \(home.customer.displayName)")
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("home-greeting")
            Text(home.customer.segmentLabel)
                .padding(.top, 4)
                .padding(.bottom, 20)
                .accessibilityLabel(home.customer.segmentLabel)
                .accessibilityIdentifier("home-segment")

            Rule()
            ValueRow(
                title: "Total balance",
                value: Money.format(cents: home.totalBalanceCents, currency: home.currency),
                identifier: "home-total-balance"
            )
            Rule()

            SectionHeader(title: "Accounts", identifier: "home-accounts-header")
            Rule()
            ForEach(home.accounts) { account in
                AccountRow(account: account)
                Rule()
            }
        }
        .screen {
            ScreenHeader(title: "Home", showsBack: false) {
                Button {
                    session.signOut()
                } label: {
                    Text("Sign out")
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Sign out")
                .accessibilityIdentifier("home-sign-out")
            }
        }
        .navigationDestination(for: AccountRoute.self) { route in
            AccountDetailView(accountID: route.id, title: route.name)
        }
        .navigationDestination(for: TransactionRoute.self) { route in
            TransactionDetailView(transactionID: route.id)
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
                try await client.home(token: token)
            })
        } catch {
            state = .failed(error.displayMessage)
        }
    }
}

/// One account on Home: its name, what kind it is, and its balance.
///
/// Its accessibility label is everything the row shows, so a test that reads
/// labels can check the balance as well as find the row.
private struct AccountRow: View {
    let account: AccountSummary

    private var kind: String {
        "\(account.type.label) ending \(account.last4)"
    }

    private var balance: String {
        Money.format(cents: account.balanceCents, currency: account.currency)
    }

    var body: some View {
        NavigationLink(value: AccountRoute(id: account.id, name: account.name)) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(account.name)
                        .fontWeight(.semibold)
                    Text(kind)
                        .font(.footnote)
                }
                Spacer(minLength: 12)
                Text(balance)
                    .fontWeight(.semibold)
                Text(">")
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityLabel("\(account.name), \(kind), \(balance)")
        .accessibilityIdentifier("account-row-\(account.id)")
    }
}
