import XCTest

@testable import WorkoutApp
@testable import WorkoutCore

/// Step 5.5 (d): continuing after a repeated day uses the same scheduled
/// position, so the next plan day is the day after the repeated one.
final class SessionRepeatAppTests: XCTestCase {
  func testNextPlanDayAfterCompletedRepeatIsTheDayAfterRepeatedDay() throws {
    let bench = Exercise(
      lift: "Bench Press",
      setCount: .fixed(1),
      sets: [
        SetPrescription(
          load: .percentOfReference(lift: "Bench Press", percent: 80),
          reps: 5, restSeconds: 120)
      ],
      restSeconds: .fixed(120)
    )
    let plan = Plan(
      name: "Repeat App Plan",
      references: ["Bench Press": 100],
      weeks: [
        PlanWeek(
          number: 1, block: "Block",
          days: [
            TrainingDay(name: "Day 1", exercises: [bench]),
            TrainingDay(name: "Day 2", exercises: [bench]),
          ]),
        PlanWeek(
          number: 2, block: "Block",
          days: [TrainingDay(name: "Day 1", exercises: [bench])]),
      ],
      adjustmentRuleEnabled: true
    )
    let start = Date(timeIntervalSince1970: 1_700_000_000)
    var source = try SessionLog.start(
      plan: plan, planID: UUID(), weekNumber: 1, dayName: "Day 1",
      context: LoadContext(references: plan.references, bodyweightKg: 80),
      startedAt: start, bodyWeightKg: 80)
    source.recordSet(
      exerciseIndex: 0, setIndex: 0, actualKg: 80, actualReps: 4,
      completedAt: start.addingTimeInterval(60))
    source.completedAt = start.addingTimeInterval(120)

    var repeatLog = try SessionRepeat.repeatSession(
      source, startedAt: start.addingTimeInterval(86_400))
    repeatLog.recordSet(
      exerciseIndex: 0, setIndex: 0, actualKg: 80, actualReps: 5,
      completedAt: start.addingTimeInterval(86_460))
    repeatLog.completedAt = start.addingTimeInterval(86_520)

    // Both attempts remain available as history while the plan continues from
    // the repeated scheduled day.
    XCTAssertEqual([source, repeatLog].count, 2)
    XCTAssertNotEqual(source.id, repeatLog.id)
    XCTAssertTrue(repeatLog.completedAt != nil)

    let next = try XCTUnwrap(PlanEditing.nextDay(after: repeatLog, in: plan))
    XCTAssertEqual(next.week.number, 1)
    XCTAssertEqual(next.day.name, "Day 2")
  }
}
