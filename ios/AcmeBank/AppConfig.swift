import Foundation

/// Where the app finds its backend.
///
/// The first of these that holds a usable http(s) URL wins:
///
/// 1. the `API_BASE_URL` launch environment variable
/// 2. the `-APIBaseURL <url>` launch argument
/// 3. the `APIBaseURL` key in Info.plist (set in `project.yml`)
/// 4. `http://127.0.0.1:8787`
///
/// A value that is empty or is not an http(s) URL is skipped, not trusted.
enum AppConfig {
    static let environmentKey = "API_BASE_URL"
    static let argumentFlag = "-APIBaseURL"
    static let infoKey = "APIBaseURL"
    static let defaultBaseURL = URL(string: "http://127.0.0.1:8787")!

    /// The base URL for this launch.
    static func baseURL() -> URL {
        resolveBaseURL(
            environment: ProcessInfo.processInfo.environment,
            arguments: ProcessInfo.processInfo.arguments,
            infoDictionary: Bundle.main.infoDictionary
        )
    }

    static func resolveBaseURL(
        environment: [String: String],
        arguments: [String],
        infoDictionary: [String: Any]?
    ) -> URL {
        let candidates: [String?] = [
            environment[environmentKey],
            argumentValue(in: arguments),
            infoDictionary?[infoKey] as? String,
        ]
        for candidate in candidates {
            if let url = parse(candidate) {
                return url
            }
        }
        return defaultBaseURL
    }

    /// The value that follows `-APIBaseURL`, if the flag is present and has one.
    static func argumentValue(in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: argumentFlag),
              arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1]
    }

    /// An http(s) URL with a host, without any trailing slash; `nil` for anything else.
    static func parse(_ raw: String?) -> URL? {
        guard var text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        while text.hasSuffix("/") {
            text.removeLast()
        }
        guard let components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty else {
            return nil
        }
        return components.url
    }
}
