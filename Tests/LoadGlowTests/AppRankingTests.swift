import XCTest
@testable import LoadGlow

final class AppRankingTests: XCTestCase {
    private struct Item: Identifiable { let id: Int; let value: Double }

    func testTopFiveSortsAndLimits() {
        let items = (1...7).map { Item(id: $0, value: Double($0)) }
        XCTAssertEqual(topFive(items, by: \.value).map(\.id), [7, 6, 5, 4, 3])
    }

    func testHeldOrderStaysAndDropsMissingItems() {
        let items = [Item(id: 1, value: 1), Item(id: 2, value: 9), Item(id: 3, value: 5)]
        XCTAssertEqual(topFive(items, by: \.value, holding: [1, 4, 3]).map(\.id), [1, 3])
    }

    func testOwningBundlePicksInnermostListedApp() {
        let bundles: Set = ["/Applications/Xcode.app", "/Applications/Xcode.app/Contents/Developer/Applications/Simulator.app"]
        XCTAssertEqual(owningBundle(of: "/Applications/Xcode.app/Contents/Helper.app/Contents/MacOS/Helper", among: bundles),
                       "/Applications/Xcode.app")
        XCTAssertEqual(owningBundle(of: "/Applications/Xcode.app/Contents/Developer/Applications/Simulator.app/Contents/MacOS/Simulator", among: bundles),
                       "/Applications/Xcode.app/Contents/Developer/Applications/Simulator.app")
        XCTAssertNil(owningBundle(of: "/Applications/Xcode.app2/x", among: bundles))
        XCTAssertNil(owningBundle(of: "/usr/bin/true", among: bundles))
    }

    func testForceQuitIsOfferedOnlyAfterWaiting() {
        let now = Date()
        XCTAssertEqual(QuitStage(requested: nil, now: now), .idle)
        XCTAssertEqual(QuitStage(requested: now, now: now), .waiting)
        XCTAssertEqual(QuitStage(requested: now.addingTimeInterval(-6), now: now), .stuck)
        XCTAssertEqual(QuitStage(requested: now.addingTimeInterval(-31), now: now), .idle)
    }
}
