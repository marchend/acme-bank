import XCTest
@testable import AcmeBank

final class DateTextTests: XCTestCase {
    private var deviceTimeZone: TimeZone!

    /// Every test here runs as if the device were in Auckland, twelve or
    /// thirteen hours ahead of UTC, so text that followed the device's time
    /// zone would come out a day or half a day wrong.
    override func setUp() {
        super.setUp()
        deviceTimeZone = NSTimeZone.default
        NSTimeZone.default = TimeZone(identifier: "Pacific/Auckland")!
    }

    override func tearDown() {
        NSTimeZone.default = deviceTimeZone
        super.tearDown()
    }

    private func date(_ text: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: text))
    }

    func testDay() throws {
        XCTAssertEqual(DateText.day(try date("2026-06-07T13:11:00Z")), "Jun 7, 2026")
        XCTAssertEqual(DateText.day(try date("2026-05-29T16:22:00Z")), "May 29, 2026")
    }

    func testDayAndTimeIsTwentyFourHourUTC() throws {
        XCTAssertEqual(DateText.dayAndTime(try date("2026-06-07T13:11:00Z")), "Jun 7, 2026 at 13:11 UTC")
        XCTAssertEqual(DateText.dayAndTime(try date("2026-06-01T00:00:00Z")), "Jun 1, 2026 at 00:00 UTC")
    }

    func testTheDayDoesNotMoveWithTheDevicesTimeZone() throws {
        // 23:30 UTC is already the next day east of UTC, and still the same day west of it.
        XCTAssertEqual(DateText.day(try date("2026-06-07T23:30:00Z")), "Jun 7, 2026")
        XCTAssertEqual(DateText.day(try date("2026-06-07T00:30:00Z")), "Jun 7, 2026")
    }
}
