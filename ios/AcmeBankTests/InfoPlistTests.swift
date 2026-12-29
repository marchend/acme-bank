import XCTest
@testable import AcmeBank

/// The keys `project.yml` must put in the app's Info.plist.
///
/// The plist is generated, so a key lost from `project.yml` is lost silently.
/// These read the built app's own bundle.
final class InfoPlistTests: XCTestCase {
    private var info: [String: Any] {
        Bundle(for: Session.self).infoDictionary ?? [:]
    }

    func testTheAppDeclaresALaunchScreen() {
        // Without one, iOS runs the app letterboxed in a small window.
        XCTAssertNotNil(info["UILaunchScreen"])
    }

    func testPlainHTTPToThisMachineIsAllowed() {
        let transport = info["NSAppTransportSecurity"] as? [String: Any]
        XCTAssertEqual(transport?["NSAllowsLocalNetworking"] as? Bool, true)
    }

    func testTheInfoPlistBaseURLIsUsable() {
        XCTAssertNotNil(AppConfig.parse(info[AppConfig.infoKey] as? String))
    }

    func testTheBundleHasAnIdentifierAndAVersion() {
        XCTAssertEqual(info["CFBundleIdentifier"] as? String, "com.acmebank.app")
        XCTAssertEqual(info["CFBundleShortVersionString"] as? String, "1.0.0")
    }
}
