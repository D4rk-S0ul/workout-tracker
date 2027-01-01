import Foundation
import GRDB
import WorkoutCore
import XCTest

@testable import WorkoutStore

/// Step 5.6 (f): carry-over plan state and test-day results persist through the
/// GRDB repositories and reload value-identically.
final class NextCycleStoreTests: XCTestCase {
  private let planID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
  private let logID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
  private let cycleA = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!
  private let cycleB = UUID(uuidString: "DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")!
  private let start = Date(timeIntervalSince1970: 1_700_000_000)

  func testCarryOverPlanAndTestResultsPersistInStore() throws {
    let database = try TemporaryStoreDatabase()
    defer { _ = database }
    try WorkoutStore(writer: database.writer).runMigrations()
    let plans = GRDBPlanRepository(writer: database.writer)
    let logs = GRDBSessionLogRepository(writer: database.writer)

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
    let result = TestResult(
      lift: "Bench Press", date: start, directOneRepMaxKg: 115,
      source: "cycle final test")
    let carryOver = PlanCycleCarryOver(
      fromCycleNumber: 1,
      fromCycleID: cycleA,
      sourceSessionID: logID,
      sourceWeekNumber: 2,
      sourceDayName: "Final Test",
      testDate: start,
      testResults: [result],
      startTestDays: [PlanDayReference(weekNumber: 1, dayName: "Start Test")])
    let plan = Plan(
      name: "Carry-over Plan",
      references: ["Bench Press": 115],
      weeks: [
        PlanWeek(
          number: 1, block: "Start",
          days: [
            TrainingDay(name: "Start Test", isTestDay: true, exercises: [bench])
          ])
      ],
      referenceRecords: [
        "Bench Press": ReferenceValue(
          kg: 115, kind: .direct, date: start, source: "cycle final test")
      ],
      cycleID: cycleB,
      cycleNumber: 2,
      cycleHistory: [
        PlanCycleSnapshot(
          cycleID: cycleA, cycleNumber: 1, references: ["Bench Press": 100])
      ],
      cycleCarryOver: carryOver
    )
    var log = SessionLog(
      id: logID, planID: planID, startedAt: start, weekNumber: 2,
      dayName: "Final Test", exercises: [], completedAt: start,
      cycleID: cycleA, cycleNumber: 1, bodyWeightKg: 80)
    XCTAssertTrue(log.recordTestResult(result))

    try plans.save(plan, id: planID)
    try logs.save(log)

    let storedPlan = try XCTUnwrap(try plans.plan(id: planID)?.plan)
    XCTAssertEqual(storedPlan, plan)
    XCTAssertEqual(storedPlan.cycleCarryOver, carryOver)
    let storedLog = try XCTUnwrap(try logs.log(id: logID))
    XCTAssertEqual(storedLog, log)
    XCTAssertEqual(storedLog.testResults, [result])
  }
}
