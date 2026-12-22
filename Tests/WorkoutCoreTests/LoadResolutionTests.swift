import XCTest

@testable import WorkoutCore

final class LoadResolutionTests: XCTestCase {
  // MARK: - Brzycki (known values hand-computed from spec §5.6: 1RM = w / (1.0278 - 0.0278 * reps))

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

  func testBrzyckiRoundedToHalfKg() {
    // 100 kg x 10 -> 100 / 0.7498 = 133.3689 -> nearest 0.5 -> 133.5
    // 80 kg x 3 -> 80 / 0.9444 = 84.7099 -> nearest 0.5 -> 84.5
    XCTAssertEqual(LoadResolution.roundToStep(LoadResolution.brzyckiOneRepMax(weightKg: 100, reps: 10)), 133.5)
    XCTAssertEqual(LoadResolution.roundToStep(LoadResolution.brzyckiOneRepMax(weightKg: 80, reps: 3)), 84.5)
  }

  func testRoundToStep() {
    XCTAssertEqual(LoadResolution.roundToStep(1.37), 1.5)
    XCTAssertEqual(LoadResolution.roundToStep(1.12), 1.0)
    XCTAssertEqual(LoadResolution.roundToStep(2.25, stepKg: 0.25), 2.25)
  }

  // MARK: - Resolver (known values hand-computed; rounding to the 0.5 kg plate step)

  func testResolveAbsoluteKg() throws {
    let context = LoadContext(bodyweightKg: 75)
    XCTAssertEqual(try LoadResolution.resolve(.absoluteKg(100), context: context), 100.0)
    // 102.3 kg -> nearest 0.5 -> 102.5
    XCTAssertEqual(try LoadResolution.resolve(.absoluteKg(102.3), context: context), 102.5)
  }

  func testResolvePercentOfReference() throws {
    let context = LoadContext(references: ["Back Squat": 140], bodyweightKg: 75)
    // 72.5% of 140 kg = 101.5 kg; 85% of 140 kg = 119 kg
    XCTAssertEqual(try LoadResolution.resolve(.percentOfReference(lift: "Back Squat", percent: 72.5), context: context), 101.5)
    XCTAssertEqual(try LoadResolution.resolve(.percentOfReference(lift: "Back Squat", percent: 85), context: context), 119.0)
  }

  func testResolvePercentOfTotalLoad() throws {
    // Total load = body weight 75 + added 5 = 80 kg; 60% -> 48 kg
    let context = LoadContext(bodyweightKg: 75, addedLoadKg: 5)
    XCTAssertEqual(try LoadResolution.resolve(.percentOfTotalLoad(percent: 60), context: context), 48.0)
    // Body weight only: 90 kg at 55% -> 49.5 kg
    let plain = LoadContext(bodyweightKg: 90)
    XCTAssertEqual(try LoadResolution.resolve(.percentOfTotalLoad(percent: 55), context: plain), 49.5)
  }

  func testResolveBodyweight() throws {
    // 82.3 kg body weight -> nearest 0.5 -> 82.5
    let context = LoadContext(bodyweightKg: 82.3)
    XCTAssertEqual(try LoadResolution.resolve(.bodyweight, context: context), 82.5)
    let exact = LoadContext(bodyweightKg: 70)
    XCTAssertEqual(try LoadResolution.resolve(.bodyweight, context: exact), 70.0)
  }

  func testResolveMissingReferenceThrows() {
    let context = LoadContext(references: ["Back Squat": 140], bodyweightKg: 75)
    XCTAssertThrowsError(
      try LoadResolution.resolve(.percentOfReference(lift: "Deadlift", percent: 80), context: context)
    ) { error in
      XCTAssertEqual(error as? LoadResolutionError, .missingReference(lift: "Deadlift"))
    }
  }

  func testResolveConfigurableRoundingStep() throws {
    // 60% of 80 kg = 48 kg; at a 5 kg step -> 50 kg
    let context = LoadContext(bodyweightKg: 75, addedLoadKg: 5)
    XCTAssertEqual(try LoadResolution.resolve(.percentOfTotalLoad(percent: 60), context: context, roundingStepKg: 5), 50.0)
  }

  func testEstimatedReferenceThroughBrzycki() throws {
    // Reference estimated as the 1RM from a 100 kg x 10 test: 133.3689 kg;
    // 80% of it = 106.6951 -> nearest 0.5 -> 106.5
    let oneRM = LoadResolution.brzyckiOneRepMax(weightKg: 100, reps: 10)
    let context = LoadContext(references: ["Bench Press": oneRM], bodyweightKg: 75)
    XCTAssertEqual(try LoadResolution.resolve(.percentOfReference(lift: "Bench Press", percent: 80), context: context), 106.5)
  }
}
