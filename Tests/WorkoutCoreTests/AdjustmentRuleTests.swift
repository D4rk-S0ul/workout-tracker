import XCTest

@testable import WorkoutCore

final class AdjustmentRuleTests: XCTestCase {
  private let base = 80.0

  private func settings(
    globally: Bool = true, perPlan: Bool = true, reduction: Double = 5.0, trigger: Int = 2
  ) -> AdjustmentSettings {
    AdjustmentSettings(
      isEnabledGlobally: globally, isEnabledPerPlan: perPlan,
      reductionPercentagePoints: reduction, missedDaysTrigger: trigger
    )
  }

  private func day(_ label: String, _ outcome: TrainingDayOutcome, test: Bool = false) -> TrainingDayRecord {
    TrainingDayRecord(label: label, isTestDay: test, outcome: outcome)
  }

  // MARK: - Never-rule: active only when on globally AND per plan

  func testInactiveWhenGloballyOff() {
    let history = [day("Mon", .missed), day("Wed", .missed), day("Fri", .completed)]
    XCTAssertEqual(
      AdjustmentRules.adjustedPercent(basePercent: base, settings: settings(globally: false, perPlan: true), liftHistory: history),
      [80, 80, 80]
    )
  }

  func testInactiveWhenPerPlanOff() {
    let history = [day("Mon", .missed), day("Wed", .missed), day("Fri", .completed)]
    XCTAssertEqual(
      AdjustmentRules.adjustedPercent(basePercent: base, settings: settings(globally: true, perPlan: false), liftHistory: history),
      [80, 80, 80]
    )
  }

  // MARK: - Trigger and non-cumulative reduction

  func testTriggerAfterTwoConsecutiveMissedTrainingDays() {
    // Mon 80 (base); Wed 80 (1st miss); Fri 80 (2nd miss - trigger fires after it);
    // Mon 75, Wed 75 (reduction persists; only a test day resets it).
    let history = [
      day("Mon", .completed), day("Wed", .missed), day("Fri", .missed),
      day("Mon", .completed), day("Wed", .completed),
    ]
    XCTAssertEqual(
      AdjustmentRules.adjustedPercent(basePercent: base, settings: settings(), liftHistory: history),
      [80, 80, 80, 75, 75]
    )
  }

  func testNonCumulative() {
    // Four straight misses never stack past one reduction: never 70.
    let history = [
      day("Mon", .missed), day("Wed", .missed), day("Fri", .missed),
      day("Mon", .missed), day("Wed", .completed),
    ]
    XCTAssertEqual(
      AdjustmentRules.adjustedPercent(basePercent: base, settings: settings(), liftHistory: history),
      [80, 80, 75, 75, 75]
    )
  }

  // MARK: - Training-day counting (not calendar days)

  func testTrainingDayCountingNotCalendarDays() {
    // Mon -> Wed skips Tue (a rest day, not a training day): the misses are still
    // consecutive training days, so Fri runs reduced.
    let history = [day("Mon", .missed), day("Wed", .missed), day("Fri", .completed)]
    XCTAssertEqual(
      AdjustmentRules.adjustedPercent(basePercent: base, settings: settings(), liftHistory: history),
      [80, 80, 75]
    )
  }

  func testCompletedDayBreaksStreak() {
    let history = [
      day("Mon", .missed), day("Wed", .completed), day("Fri", .missed), day("Mon", .completed),
    ]
    XCTAssertEqual(
      AdjustmentRules.adjustedPercent(basePercent: base, settings: settings(), liftHistory: history),
      [80, 80, 80, 80]
    )
  }

  // MARK: - Test-day reset

  func testTestDayResetsAndCanRetrigger() {
    // Mon 80, Wed 80 (trigger fires after Wed), Test 80 (reset),
    // Mon 80 (streak 1), Wed 80 (streak 2 - fires after Wed), Fri 75.
    let history = [
      day("Mon", .missed), day("Wed", .missed), day("Test", .completed, test: true),
      day("Mon", .missed), day("Wed", .missed), day("Fri", .completed),
    ]
    XCTAssertEqual(
      AdjustmentRules.adjustedPercent(basePercent: base, settings: settings(), liftHistory: history),
      [80, 80, 80, 80, 80, 75]
    )
  }

  // MARK: - Per lift, configurable values

  func testPerLiftIndependent() {
    // Lift A missed its first two training days; lift B completed everything.
    let liftA = [day("Mon", .missed), day("Wed", .missed), day("Fri", .completed)]
    let liftB = [day("Mon", .completed), day("Wed", .completed), day("Fri", .completed)]
    XCTAssertEqual(
      AdjustmentRules.adjustedPercent(basePercent: base, settings: settings(), liftHistory: liftA),
      [80, 80, 75]
    )
    XCTAssertEqual(
      AdjustmentRules.adjustedPercent(basePercent: base, settings: settings(), liftHistory: liftB),
      [80, 80, 80]
    )
  }

  func testReductionAmountConfigurable() {
    // Never-rule 6: the reduction amount is user-configurable.
    let history = [day("Mon", .missed), day("Wed", .missed), day("Fri", .completed)]
    XCTAssertEqual(
      AdjustmentRules.adjustedPercent(basePercent: base, settings: settings(reduction: 10), liftHistory: history),
      [80, 80, 70]
    )
  }

  func testTriggerCountConfigurable() {
    // With trigger 3, two misses do not fire; three do (the day after fires reduced).
    let twoMisses = [day("Mon", .missed), day("Wed", .missed), day("Fri", .completed)]
    XCTAssertEqual(
      AdjustmentRules.adjustedPercent(basePercent: base, settings: settings(trigger: 3), liftHistory: twoMisses),
      [80, 80, 80]
    )
    let threeMisses = [
      day("Mon", .missed), day("Wed", .missed), day("Fri", .missed), day("Mon", .completed),
    ]
    XCTAssertEqual(
      AdjustmentRules.adjustedPercent(basePercent: base, settings: settings(trigger: 3), liftHistory: threeMisses),
      [80, 80, 80, 75]
    )
  }

  func testEmptyHistory() {
    XCTAssertEqual(
      AdjustmentRules.adjustedPercent(basePercent: base, settings: settings(), liftHistory: []),
      []
    )
  }
}
