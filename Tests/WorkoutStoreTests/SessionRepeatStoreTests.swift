import Foundation
import GRDB
import WorkoutCore
import XCTest

@testable import WorkoutStore

/// Step 5.5 (c): the original and its repeat persist as distinct records
/// without changing the stored plan or the original log payload.
final class SessionRepeatStoreTests: XCTestCase {
  private let planID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
  private let sourceID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
  private let repeatID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
  private let start = Date(timeIntervalSince1970: 1_700_000_000)

  private func makePlan() -> Plan {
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
      name: "Repeat Stored Plan",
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
  }

  private func rawPayload(_ database: TemporaryStoreDatabase, table: String, id: String) throws
    -> Data?
  {
    try database.writer.read { db in
      try Data.fetchOne(
        db, sql: "SELECT payload FROM \(table) WHERE id = ?", arguments: [id])
    }
  }

  func testOriginalAndRepeatPersistInStoreWithIdenticalPlanAndUnchangedOriginal() throws {
    let database = try TemporaryStoreDatabase()
    defer { _ = database }
    try WorkoutStore(writer: database.writer).runMigrations()
    let plans = GRDBPlanRepository(writer: database.writer)
    let logs = GRDBSessionLogRepository(writer: database.writer)
    let plan = makePlan()

    var source = try SessionLog.start(
      plan: plan, planID: planID, weekNumber: 1, dayName: "Day 1",
      context: LoadContext(references: plan.references, bodyweightKg: 80),
      id: sourceID, startedAt: start, bodyWeightKg: 80)
    source.recordSet(
      exerciseIndex: 0, setIndex: 0, actualKg: 80, actualReps: 4,
      completedAt: start.addingTimeInterval(120))
    source.completedAt = start.addingTimeInterval(180)

    try plans.save(plan, id: planID)
    try logs.save(source)
    let planPayloadBefore = try XCTUnwrap(
      try rawPayload(database, table: "plans", id: planID.uuidString))
    let sourcePayloadBefore = try XCTUnwrap(
      try rawPayload(database, table: "session_logs", id: sourceID.uuidString))

    let repeated = try SessionRepeat.repeatSession(
      source, id: repeatID, startedAt: start.addingTimeInterval(86_400))
    try logs.save(repeated)

    XCTAssertEqual(
      try rawPayload(database, table: "plans", id: planID.uuidString), planPayloadBefore)
    XCTAssertEqual(
      try rawPayload(database, table: "session_logs", id: sourceID.uuidString), sourcePayloadBefore)
    XCTAssertEqual(try logs.log(id: sourceID), source)
    XCTAssertEqual(try logs.log(id: repeatID), repeated)
    XCTAssertEqual(try logs.list().count, 2)
    XCTAssertEqual(Set(try logs.list().map(\.id)), [sourceID, repeatID])
    XCTAssertEqual(try logs.log(id: repeatID)?.repeatsSessionID, sourceID)
    XCTAssertEqual(try logs.log(id: sourceID)?.repeatsSessionID, nil)
    XCTAssertEqual(try plans.plan(id: planID)?.plan, plan)
  }
}
