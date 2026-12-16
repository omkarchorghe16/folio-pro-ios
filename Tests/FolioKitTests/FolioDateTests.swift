import Foundation
import Testing
@testable import FolioKit

struct FolioDateTests {
    @Test func parsesTheMarketFeedFormatWithZoneAndMicroseconds() throws {
        let date = try #require(FolioDate.parse("2026-11-29T20:35:35.994417Z"))
        #expect(date.timeIntervalSince1970 == 1_795_984_535.994)
    }

    @Test func takesTheCharacterlessPortfolioFormatAsUTC() throws {
        let withZone = try #require(FolioDate.parse("2026-09-29T20:09:30.466715Z"))
        let without = try #require(FolioDate.parse("2026-09-29T20:09:30.466715"))
        #expect(withZone == without)
    }

    @Test func parsesWithoutFractionAndWithOffset() throws {
        let plain = try #require(FolioDate.parse("2026-01-02T03:04:05Z"))
        let offset = try #require(FolioDate.parse("2026-01-02T05:04:05+02:00"))
        #expect(plain == offset)
    }

    @Test func rejectsText() {
        #expect(FolioDate.parse("yesterday") == nil)
    }
}
