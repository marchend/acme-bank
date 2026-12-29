import SwiftUI

/// Black ink on white paper. Nothing else: no greys, no accent colour.
enum Theme {
    static let ink = Color.black
    static let paper = Color.white
    static let margin: CGFloat = 20
}

/// The one filled button. It inverts while it is pressed.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(configuration.isPressed ? Theme.ink : Theme.paper)
            .background(configuration.isPressed ? Theme.paper : Theme.ink)
            .overlay(Rectangle().stroke(Theme.ink, lineWidth: 2))
    }
}

/// A full-width row that can be tapped. It inverts while it is pressed.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.isPressed ? Theme.paper : Theme.ink)
            .background(configuration.isPressed ? Theme.ink : Theme.paper)
            .contentShape(Rectangle())
    }
}

/// A one-point black line.
struct Rule: View {
    var body: some View {
        Rectangle()
            .fill(Theme.ink)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

/// A title on the left and its value on the right.
///
/// The row is ONE accessibility element whose label is `Title: value`, so a
/// screen reader or a test reads the pair together and can find it by name.
struct ValueRow: View {
    let title: String
    let value: String
    let identifier: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
            Spacer(minLength: 16)
            Text(value)
                .fontWeight(.semibold)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(value)")
        .accessibilityAddTraits(.isStaticText)
        .accessibilityIdentifier(identifier)
    }
}

struct SectionHeader: View {
    let title: String
    let identifier: String

    var body: some View {
        Text(title)
            .font(.headline)
            .padding(.top, 28)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(identifier)
    }
}

struct LoadingView: View {
    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(Theme.ink)
                .accessibilityHidden(true)
            Text("Loading")
                .accessibilityLabel("Loading")
                .accessibilityIdentifier("loading")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct FailureView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Text(message)
                .multilineTextAlignment(.center)
                .accessibilityLabel(message)
                .accessibilityIdentifier("error-message")
            Button("Try again", action: retry)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityLabel("Try again")
                .accessibilityIdentifier("error-retry")
        }
        .padding(Theme.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A screen that loads something: a spinner, then the content or an error with a retry.
struct Loadable<Value, Content: View>: View {
    let state: LoadState<Value>
    let retry: () -> Void
    @ViewBuilder let content: (Value) -> Content

    var body: some View {
        switch state {
        case .loading:
            LoadingView()
        case .failed(let message):
            FailureView(message: message, retry: retry)
        case .loaded(let value):
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    content(value)
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, 32)
            }
        }
    }
}

/// The bar at the top of every signed-in screen: Back, the screen's name, and
/// room for one control on the right.
///
/// The app draws this itself and hides the system navigation bar, so the bar is
/// plain black on white on every iOS version and "Back" is always called "Back".
struct ScreenHeader<Trailing: View>: View {
    let title: String
    let showsBack: Bool
    @ViewBuilder let trailing: Trailing

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .padding(.horizontal, 84)
                    .accessibilityLabel(title)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("screen-title")
                HStack {
                    if showsBack {
                        Button {
                            dismiss()
                        } label: {
                            Text("< Back")
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Back")
                        .accessibilityIdentifier("screen-back")
                    }
                    Spacer()
                    trailing
                }
            }
            .padding(.horizontal, Theme.margin)
            .frame(height: 52)
            Rule()
        }
        .background(Theme.paper)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, showsBack: Bool) {
        self.init(title: title, showsBack: showsBack) { EmptyView() }
    }
}

extension View {
    /// Puts `header` above this screen and hides the system navigation bar.
    func screen<Header: View>(@ViewBuilder header: () -> Header) -> some View {
        VStack(spacing: 0) {
            header()
            self
        }
        .background(Theme.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}
