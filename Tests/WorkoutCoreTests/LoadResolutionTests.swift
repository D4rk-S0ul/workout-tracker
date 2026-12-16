import XCTest
@testable import WorkoutCore

final class LoadResolutionTests: XCTestCase {
    func testBrzyckiKnownValue() {
        // 100 kg for 10 reps -> 1RM = 100 / (1.0278 - 0.0278*10) = 100 / 0.7498 ≈ 133.37
        let oneRM = LoadResolution.brzyckiOneRepMax(weightKg: 100, reps: 10)
        XCTAssertEqual(oneRM, 133.37, accuracy: 0.01)
    }

    func testBrzyckiBelowTenRepsNote() {
        // Brzycki is most reliable below 10 reps; the formula still computes a value.
        let oneRM = LoadResolution.brzyckiOneRepMax(weightKg: 60, reps: 5)
        XCTAssertEqual(oneRM, 60 / (1.0278 - 0.0278 * 5), accuracy: 0.001)
    }

    func testRoundToStep() {
        XCTAssertEqual(LoadResolution.roundToStep(1.37), 1.5)
        XCTAssertEqual(LoadResolution.roundToStep(1.12), 1.0)
        XCTAssertEqual(LoadResolution.roundToStep(2.25, stepKg: 0.25), 2.25)
    }
}
