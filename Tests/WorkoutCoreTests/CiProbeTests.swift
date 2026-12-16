import XCTest
@testable import WorkoutCore

// TEMPORARY — deliberately fails. Exists only to prove CI runs the full `swift test` suite
// and turns a real test failure red, distinct from a broken workflow. It is deliberately NOT
// in the LoadResolutionTests filter, so the local pre-commit hook (which runs only that
// filter) does not run it — which is the point: the local hook is narrow, CI is complete.
// Delete it with its branch after the demonstration.
final class CiProbeTests: XCTestCase {
    func testCiRunsTheFullSuite() {
        XCTAssertEqual(1 + 1, 3, "Intentional failure: proves CI runs the whole suite.")
    }
}
