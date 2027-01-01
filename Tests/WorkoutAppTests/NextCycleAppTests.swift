import XCTest

@testable import WorkoutApp
@testable import WorkoutCore

/// Step 5.6 (d): a carried-over start test is already satisfied, so continuing
/// into the new cycle skips the duplicate 1RM test while keeping later test
/// days scheduled.
final class NextCycleAppTests: XCTestCase {
  private let start = Date(timeIntervalSince1970: 1_700_000_000)
  private let planID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
  private let cycleA = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!
  private let cycleB = UUID(uuidString: "DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")!

  private func cyclePlan() -> Plan {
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
    return Plan(
      name: "App Cycle Plan",
      references: ["Bench Press": 100],
      weeks: [
        PlanWeek(
          number: 1, block: "Start",
          days: [
            TrainingDay(name: "Start Test", isTestDay: true, exercises: [bench]),
            TrainingDay(name: "Day 1", exercises: [bench]),
          ]),
        PlanWeek(
          number: 2, block: "Build",
          days: [
            TrainingDay(name: "Day 1", exercises: [bench]),
            TrainingDay(name: "Final Test", isTestDay: true, exercises: [bench]),
          ]),
      ],
      cycleID: cycleA,
      cycleNumber: 1
    )
  }

  private func completedFinalLog(plan: Plan) -> SessionLog {
    var log = SessionLog(
      id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
      planID: planID, startedAt: start, weekNumber: 2, dayName: "Final Test",
      exercises: [], completedAt: start, cycleID: cycleA, cycleNumber: 1)
    log.recordTestResult(
      TestResult(
        lift: "Bench Press", date: start, directOneRepMaxKg: 115,
        source: "cycle final test"))
    return log
  }

  func testNextDaySkipsCarriedOverStartTestButKeepsLaterTestDays() throws {
    let plan = cyclePlan()
    let finalLog = completedFinalLog(plan: plan)
    let suggestion = try XCTUnwrap(
      PlanCycle.nextCycleSuggestion(for: plan, planID: planID, logs: [finalLog]))
    let restarted = try PlanCycle.acceptNextCycleSuggestion(
      suggestion, for: plan, newCycleID: cycleB, confirmed: true)

    let firstDay = try XCTUnwrap(PlanEditing.nextDay(after: nil, in: restarted))
    XCTAssertEqual(firstDay.week.number, 1)
    XCTAssertEqual(firstDay.day.name, "Day 1")

    let afterOldFinal = try XCTUnwrap(
      PlanEditing.nextDay(after: finalLog, in: restarted))
    XCTAssertEqual(afterOldFinal.week.number, 1)
    XCTAssertEqual(afterOldFinal.day.name, "Day 1")

    let week1Day1Log = SessionLog(
      id: UUID(), planID: planID, startedAt: start, weekNumber: 1, dayName: "Day 1",
      exercises: [], completedAt: start, cycleID: cycleB, cycleNumber: 2)
    let afterDay1 = try XCTUnwrap(
      PlanEditing.nextDay(after: week1Day1Log, in: restarted))
    XCTAssertEqual(afterDay1.week.number, 2)
    XCTAssertEqual(afterDay1.day.name, "Day 1")

    let week2Day1Log = SessionLog(
      id: UUID(), planID: planID, startedAt: start, weekNumber: 2, dayName: "Day 1",
      exercises: [], completedAt: start, cycleID: cycleB, cycleNumber: 2)
    let afterWeek2Day1 = try XCTUnwrap(
      PlanEditing.nextDay(after: week2Day1Log, in: restarted))
    XCTAssertEqual(afterWeek2Day1.week.number, 2)
    XCTAssertEqual(afterWeek2Day1.day.name, "Final Test")
  }

  func testNextDayWithoutCarryOverStillSchedulesStartTest() throws {
    let plan = cyclePlan()
    let finalLog = completedFinalLog(plan: plan)
    let next = try XCTUnwrap(PlanEditing.nextDay(after: finalLog, in: plan))
    XCTAssertEqual(next.week.number, 1)
    XCTAssertEqual(next.day.name, "Start Test")
  }
}
