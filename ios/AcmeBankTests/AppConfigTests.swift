import XCTest
@testable import AcmeBank

final class AppConfigTests: XCTestCase {
    private let fromEnvironment = "http://127.0.0.1:9001"
    private let fromArgument = "http://127.0.0.1:9002"
    private let fromInfoPlist = "http://127.0.0.1:9003"

    private func resolve(
        environment: String? = nil,
        argument: String? = nil,
        infoPlist: String? = nil
    ) -> String {
        var environmentVariables: [String: String] = ["HOME": "/tmp"]
        if let environment {
            environmentVariables[AppConfig.environmentKey] = environment
        }
        var arguments = ["AcmeBank"]
        if let argument {
            arguments += [AppConfig.argumentFlag, argument]
        }
        var info: [String: Any] = ["CFBundleName": "AcmeBank"]
        if let infoPlist {
            info[AppConfig.infoKey] = infoPlist
        }
        return AppConfig.resolveBaseURL(
            environment: environmentVariables,
            arguments: arguments,
            infoDictionary: info
        ).absoluteString
    }

    func testTheLaunchEnvironmentWinsOverEverything() {
        XCTAssertEqual(
            resolve(environment: fromEnvironment, argument: fromArgument, infoPlist: fromInfoPlist),
            fromEnvironment
        )
    }

    func testTheLaunchArgumentWinsOverInfoPlist() {
        XCTAssertEqual(resolve(argument: fromArgument, infoPlist: fromInfoPlist), fromArgument)
    }

    func testInfoPlistWinsOverTheDefault() {
        XCTAssertEqual(resolve(infoPlist: fromInfoPlist), fromInfoPlist)
    }

    func testTheDefaultIsUsedWhenNothingIsSet() {
        XCTAssertEqual(resolve(), "http://127.0.0.1:8787")
        XCTAssertEqual(
            AppConfig.resolveBaseURL(environment: [:], arguments: [], infoDictionary: nil),
            AppConfig.defaultBaseURL
        )
    }

    func testAnUnusableValueFallsThroughToTheNextSource() {
        XCTAssertEqual(resolve(environment: "", argument: fromArgument), fromArgument)
        XCTAssertEqual(resolve(environment: "   ", infoPlist: fromInfoPlist), fromInfoPlist)
        XCTAssertEqual(resolve(environment: "not a url", argument: "ftp://example.test"), "http://127.0.0.1:8787")
    }

    func testAFlagWithNoValueIsIgnored() {
        let url = AppConfig.resolveBaseURL(
            environment: [:],
            arguments: ["AcmeBank", AppConfig.argumentFlag],
            infoDictionary: [AppConfig.infoKey: fromInfoPlist]
        )
        XCTAssertEqual(url.absoluteString, fromInfoPlist)
    }

    func testATrailingSlashIsDropped() {
        XCTAssertEqual(resolve(environment: "http://127.0.0.1:9001/"), "http://127.0.0.1:9001")
        XCTAssertEqual(AppConfig.parse("https://bank.example.test/base//")?.absoluteString, "https://bank.example.test/base")
    }
}
