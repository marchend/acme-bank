import XCTest
@testable import AcmeBank

final class MoneyTests: XCTestCase {
    func testWholeDollarsAndCents() {
        XCTAssertEqual(Money.format(cents: 428752), "$4,287.52")
    }

    func testMoneyOwedKeepsItsMinusSign() {
        XCTAssertEqual(Money.format(cents: -61234), "-$612.34")
        XCTAssertEqual(Money.format(cents: -475), "-$4.75")
    }

    func testZero() {
        XCTAssertEqual(Money.format(cents: 0), "$0.00")
    }

    func testCentsAreAlwaysTwoDigits() {
        XCTAssertEqual(Money.format(cents: 5), "$0.05")
        XCTAssertEqual(Money.format(cents: -5), "-$0.05")
        XCTAssertEqual(Money.format(cents: 320000), "$3,200.00")
    }

    func testThousandsAreGrouped() {
        XCTAssertEqual(Money.format(cents: 99999), "$999.99")
        XCTAssertEqual(Money.format(cents: 100000), "$1,000.00")
        XCTAssertEqual(Money.format(cents: 2261518), "$22,615.18")
        XCTAssertEqual(Money.format(cents: 123456789012), "$1,234,567,890.12")
    }

    func testAnotherCurrencyIsNamedNotGuessed() {
        XCTAssertEqual(Money.format(cents: 1050, currency: "CAD"), "CAD 10.50")
    }
}
