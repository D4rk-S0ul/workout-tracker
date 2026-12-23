import XCTest

@testable import WorkoutCore

/// Integration oracle for step 1.6: the adjustment rule changes the generated
/// percentage before the Plan-sheet kg formula is applied. Every expected kg is
/// hand-computed from the sheet formula, never from the resolver itself.
final class ProgressionAdjustmentTests: XCTestCase {
  private let engine = ProgressionEngine.standard
  private let references = ProgressionReferenceFixture.confirmed

  private func settings(
    global: Bool = true, perPlan: Bool = true, reduction: Double = 5, trigger: Int = 2
  ) -> AdjustmentSettings {
    AdjustmentSettings(
      isEnabledGlobally: global, isEnabledPerPlan: perPlan,
      reductionPercentagePoints: reduction, missedDaysTrigger: trigger)
  }

  private func record(
    _ label: String, _ outcome: TrainingDayOutcome, test: Bool = false
  ) -> TrainingDayRecord {
    TrainingDayRecord(label: label, isTestDay: test, outcome: outcome)
  }

  private func generatedLift(week: Int, weekday: String, name: String) throws -> PrescribedLift {
    let day = try engine.day(week: week, weekday: weekday)
    return try XCTUnwrap(day.lifts.first { $0.name == name })
  }

  // MARK: - Two consecutive misses compose before kg resolution

  func testTwoConsecutiveMissesLowerGeneratedTargetsBeforeKgResolution() throws {
    // Week 6 Di (Tag 15: bodyweight 76, Klimmzug total-load 1RM 130,
    // Bankdrücken 1RM 110), base 80%:
    // - Bankdrücken base 80% * 110 = 88.0 kg; adjusted 75% * 110 = 82.5 kg
    // - Klimmzug base .8 * 130 - 76 = 28.0 kg; adjusted .75 * 130 - 76 = 21.5 kg
    let history = [
      record("Wo 5 Di", .missed),
      record("Wo 5 Do/Fr", .missed),
      record("Wo 6 Di", .completed),
    ]
    let bench = try generatedLift(week: 6, weekday: "Di", name: "Bankdrücken")
    let benchTarget = try ProgressionLoadResolver.resolveAdjustedLift(
      bench, week: 6, weekday: "Di", references: references,
      settings: settings(), liftHistory: history)
    XCTAssertEqual(benchTarget.lift, "Bankdrücken")
    XCTAssertEqual(benchTarget.basePercent, 80.0)
    XCTAssertEqual(benchTarget.adjustedPercent, 75.0)
    XCTAssertEqual(benchTarget.kg, 82.5)

    let pullUp = try generatedLift(week: 6, weekday: "Di", name: "Klimmzug")
    let pullUpTarget = try ProgressionLoadResolver.resolveAdjustedLift(
      pullUp, week: 6, weekday: "Di", references: references,
      settings: settings(), liftHistory: history)
    XCTAssertEqual(pullUpTarget.basePercent, 80.0)
    XCTAssertEqual(pullUpTarget.adjustedPercent, 75.0)
    XCTAssertEqual(pullUpTarget.kg, 21.5)
  }

  func testAdjustmentHappensBeforeRounding() throws {
    // Week 6 So base 91.25%, adjusted 86.25%:
    // - Bankdrücken: .9125 * 110 = 100.375 -> 100.5 kg;
    //   adjusted .8625 * 110 = 94.875 -> 95.0 kg
    // - Klimmzug: .9125 * 130 - 76 = 42.625 -> 42.5 kg;
    //   adjusted .8625 * 130 - 76 = 36.125 -> 36.0 kg
    let history = [
      record("prior 1", .missed),
      record("prior 2", .missed),
      record("target", .completed),
    ]
    let bench = try generatedLift(week: 6, weekday: "So", name: "Bankdrücken")
    let baseBench = try ProgressionLoadResolver.resolveLift(
      bench, week: 6, weekday: "So", references: references)
    let adjustedBench = try ProgressionLoadResolver.resolveAdjustedLift(
      bench, week: 6, weekday: "So", references: references,
      settings: settings(), liftHistory: history)
    XCTAssertEqual(baseBench, 100.5)
    XCTAssertEqual(adjustedBench.adjustedPercent, 86.25)
    XCTAssertEqual(adjustedBench.kg, 95.0)

    let pullUp = try generatedLift(week: 6, weekday: "So", name: "Klimmzug")
    let basePullUp = try ProgressionLoadResolver.resolveLift(
      pullUp, week: 6, weekday: "So", references: references)
    let adjustedPullUp = try ProgressionLoadResolver.resolveAdjustedLift(
      pullUp, week: 6, weekday: "So", references: references,
      settings: settings(), liftHistory: history)
    XCTAssertEqual(basePullUp, 42.5)
    XCTAssertEqual(adjustedPullUp.adjustedPercent, 86.25)
    XCTAssertEqual(adjustedPullUp.kg, 36.0)
  }

  // MARK: - Non-cumulative

  func testReductionIsNotCumulative() throws {
    // Four straight misses still yield a single -5 pp: 80% -> 75%, not 70%.
    // Week 6 Di Bankdrücken: 75% * 110 = 82.5 kg (not 70% * 110 = 77.0).
    let history = [
      record("miss 1", .missed),
      record("miss 2", .missed),
      record("miss 3", .missed),
      record("miss 4", .missed),
      record("target", .completed),
    ]
    let bench = try generatedLift(week: 6, weekday: "Di", name: "Bankdrücken")
    let target = try ProgressionLoadResolver.resolveAdjustedLift(
      bench, week: 6, weekday: "Di", references: references,
      settings: settings(), liftHistory: history)
    XCTAssertEqual(target.basePercent, 80.0)
    XCTAssertEqual(target.adjustedPercent, 75.0)
    XCTAssertEqual(target.kg, 82.5)
  }

  func testAdjustmentIsTrackedPerGeneratedLift() throws {
    // Bench missed two training days; Klimmzug completed them.
    let misses = [
      record("prior 1", .missed), record("prior 2", .missed), record("target", .completed),
    ]
    let completed = [
      record("prior 1", .completed), record("prior 2", .completed),
      record("target", .completed),
    ]
    let bench = try generatedLift(week: 6, weekday: "Di", name: "Bankdrücken")
    let benchTarget = try ProgressionLoadResolver.resolveAdjustedLift(
      bench, week: 6, weekday: "Di", references: references,
      settings: settings(), liftHistory: misses)
    XCTAssertEqual(benchTarget.adjustedPercent, 75.0)
    XCTAssertEqual(benchTarget.kg, 82.5)

    let pullUp = try generatedLift(week: 6, weekday: "Di", name: "Klimmzug")
    let pullUpTarget = try ProgressionLoadResolver.resolveAdjustedLift(
      pullUp, week: 6, weekday: "Di", references: references,
      settings: settings(), liftHistory: completed)
    XCTAssertEqual(pullUpTarget.adjustedPercent, 80.0)
    XCTAssertEqual(pullUpTarget.kg, 28.0)
  }

  // MARK: - Global AND per-plan gating

  func testRuleOffLeavesBaseKgUnchanged() throws {
    // Week 6 Di Bankdrücken base 80% * 110 = 88.0 kg; Klimmzug .8 * 130 - 76 = 28.0 kg.
    let history = [
      record("prior 1", .missed),
      record("prior 2", .missed),
      record("target", .completed),
    ]
    let bench = try generatedLift(week: 6, weekday: "Di", name: "Bankdrücken")
    let pullUp = try generatedLift(week: 6, weekday: "Di", name: "Klimmzug")
    for (global, perPlan) in [(false, false), (true, false), (false, true)] {
      let inactive = settings(global: global, perPlan: perPlan)
      XCTAssertFalse(inactive.isActive, "global \(global), perPlan \(perPlan)")
      let benchTarget = try ProgressionLoadResolver.resolveAdjustedLift(
        bench, week: 6, weekday: "Di", references: references,
        settings: inactive, liftHistory: history)
      XCTAssertEqual(benchTarget.adjustedPercent, 80.0)
      XCTAssertEqual(benchTarget.kg, 88.0)
      let pullUpTarget = try ProgressionLoadResolver.resolveAdjustedLift(
        pullUp, week: 6, weekday: "Di", references: references,
        settings: inactive, liftHistory: history)
      XCTAssertEqual(pullUpTarget.adjustedPercent, 80.0)
      XCTAssertEqual(pullUpTarget.kg, 28.0)
    }

    let active = settings(global: true, perPlan: true)
    let activeTarget = try ProgressionLoadResolver.resolveAdjustedLift(
      bench, week: 6, weekday: "Di", references: references,
      settings: active, liftHistory: history)
    XCTAssertEqual(activeTarget.adjustedPercent, 75.0)
    XCTAssertEqual(activeTarget.kg, 82.5)
  }

  // MARK: - Test-day reset

  func testTestDayResetsToBase() throws {
    // Two misses reduce; the test day resets; the next working day is back at base:
    // week 6 Di Bankdrücken 80% * 110 = 88.0 kg.
    let history = [
      record("Wo 5 Di", .missed),
      record("Wo 5 Do/Fr", .missed),
      record("Wo 5 So Test", .completed, test: true),
      record("Wo 6 Di", .completed),
    ]
    let bench = try generatedLift(week: 6, weekday: "Di", name: "Bankdrücken")
    let resetTarget = try ProgressionLoadResolver.resolveAdjustedLift(
      bench, week: 6, weekday: "Di", references: references,
      settings: settings(), liftHistory: history)
    XCTAssertEqual(resetTarget.basePercent, 80.0)
    XCTAssertEqual(resetTarget.adjustedPercent, 80.0)
    XCTAssertEqual(resetTarget.kg, 88.0)

    // After the reset, two fresh misses trigger the same -5 pp again.
    // 75% * 110 = 82.5 kg.
    let retriggered = [
      record("test", .completed, test: true),
      record("next 1", .missed),
      record("next 2", .missed),
      record("next target", .completed),
    ]
    let retriggeredTarget = try ProgressionLoadResolver.resolveAdjustedLift(
      bench, week: 6, weekday: "Di", references: references,
      settings: settings(), liftHistory: retriggered)
    XCTAssertEqual(retriggeredTarget.adjustedPercent, 75.0)
    XCTAssertEqual(retriggeredTarget.kg, 82.5)
  }

  // MARK: - Configurable reduction and trigger

  func testConfigurableReductionAndTriggerCompose() throws {
    let bench = try generatedLift(week: 6, weekday: "Di", name: "Bankdrücken")
    let twoMisses = [
      record("prior 1", .missed), record("prior 2", .missed), record("target", .completed),
    ]
    // 10 pp reduction: 80% -> 70%, 70% * 110 = 77.0 kg.
    let tenPoint = try ProgressionLoadResolver.resolveAdjustedLift(
      bench, week: 6, weekday: "Di", references: references,
      settings: settings(reduction: 10), liftHistory: twoMisses)
    XCTAssertEqual(tenPoint.adjustedPercent, 70.0)
    XCTAssertEqual(tenPoint.kg, 77.0)

    // Trigger 3: two misses leave 80% (88.0 kg); three misses reduce to 75% (82.5 kg).
    let trigger3Two = try ProgressionLoadResolver.resolveAdjustedLift(
      bench, week: 6, weekday: "Di", references: references,
      settings: settings(trigger: 3), liftHistory: twoMisses)
    XCTAssertEqual(trigger3Two.adjustedPercent, 80.0)
    XCTAssertEqual(trigger3Two.kg, 88.0)
    let threeMisses = [
      record("prior 1", .missed), record("prior 2", .missed),
      record("prior 3", .missed), record("target", .completed),
    ]
    let trigger3Three = try ProgressionLoadResolver.resolveAdjustedLift(
      bench, week: 6, weekday: "Di", references: references,
      settings: settings(trigger: 3), liftHistory: threeMisses)
    XCTAssertEqual(trigger3Three.adjustedPercent, 75.0)
    XCTAssertEqual(trigger3Three.kg, 82.5)
  }

  func testEmptyHistoryThrows() throws {
    let bench = try generatedLift(week: 6, weekday: "Di", name: "Bankdrücken")
    XCTAssertThrowsError(
      try ProgressionLoadResolver.resolveAdjustedLift(
        bench, week: 6, weekday: "Di", references: references,
        settings: settings(), liftHistory: [])
    ) { error in
      XCTAssertEqual(error as? ProgressionAdjustmentError, .emptyHistory(lift: "Bankdrücken"))
    }
  }
}
