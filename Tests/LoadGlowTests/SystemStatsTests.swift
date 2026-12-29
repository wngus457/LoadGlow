import XCTest
@testable import LoadGlow

final class SystemStatsTests: XCTestCase {
    func testCPUUsageIsBusyShareOfDelta() {
        let old = CPUTicks(busy: [100, 50, 0], idle: 1000)
        let new = CPUTicks(busy: [120, 55, 0], idle: 1075)
        XCTAssertEqual(cpuUsage(from: old, to: new), 0.25, accuracy: 0.0001)
        XCTAssertEqual(cpuUsage(from: old, to: old), 0)
    }

    func testCPUUsageSurvivesCounterWrap() {
        let old = CPUTicks(busy: [UInt32.max - 4, 0, 0], idle: .max)
        let new = CPUTicks(busy: [5, 0, 0], idle: 9)
        XCTAssertEqual(cpuUsage(from: old, to: new), 0.5, accuracy: 0.0001)
    }

    func testGlowSpreadsFromTheMiddle() {
        XCTAssertEqual(glowStrength(at: 0, level: 0), 0)
        XCTAssertEqual(glowStrength(at: 1, level: 1), 1, accuracy: 0.0001)
        XCTAssertGreaterThan(glowStrength(at: 0, level: 0.3), glowStrength(at: 0.4, level: 0.3))
        XCTAssertGreaterThan(glowStrength(at: 0.5, level: 0.8), glowStrength(at: 0.5, level: 0.3))
    }

    func testLiveReadsArePlausible() throws {
        XCTAssertNotNil(readCPUTicks())
        let used = try XCTUnwrap(readMemoryUsed())
        XCTAssertGreaterThan(used, 0)
        XCTAssertLessThanOrEqual(used, Int64(ProcessInfo.processInfo.physicalMemory))
    }
}
