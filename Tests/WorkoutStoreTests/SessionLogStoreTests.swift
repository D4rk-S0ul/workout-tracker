import Foundation
import GRDB
import WorkoutCore
import XCTest

@testable import WorkoutStore

final class SessionLogStoreTests: XCTestCase {
  private let logID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
  private let startedAt = Date(timeIntervalSince1970: 1_700_000_000)

  private func makeDatabase() throws -> (
    TemporaryStoreDatabase, GRDBPlanRepository, GRDBSessionLogRepository
  ) {
    let database = try TemporaryStoreDatabase()
    try WorkoutStore(writer: database.writer).runMigrations()
    return (
      database,
      GRDBPlanRepository(writer: database.writer),
      GRDBSessionLogRepository(writer: database.writer)
    )
  }

  private func makeHandComputedLog(from plan: Plan) throws -> SessionLog {
    // Reference Back Squat 140 kg, 72.5% = 101.5 kg; bodyweight 82.5 kg,
    // Pull-ups bodyweight = 82.5 kg. The test never asks LoadResolution for its
    // own expected answer.
    try SessionLog.start(
      plan: plan,
      weekNumber: 1,
      dayName: "Lower A",
      context: LoadContext(references: plan.references, bodyweightKg: 82.5),
      id: logID,
      startedAt: startedAt
    )
  }

  private func rawPayload(
    _ database: TemporaryStoreDatabase, id: UUID
  ) throws -> Data? {
    try database.writer.read { db in
      try Data.fetchOne(
        db, sql: "SELECT payload FROM session_logs WHERE id = ?", arguments: [id.uuidString])
    }
  }

  func testSessionLogRoundTripsValueAndByteIdentical() throws {
    let (database, _, repository) = try makeDatabase()
    let plan = TestPlans.valid()
    let log = try makeHandComputedLog(from: plan)
    XCTAssertEqual(log.exercises.first?.sets.first?.targetKg, 101.5)
    XCTAssertEqual(log.exercises.first?.sets.first?.targetReps, 8)
    XCTAssertEqual(log.exercises.first?.sets.first?.targetRestSeconds, 180)

    try repository.save(log)

    let storedPayload = try XCTUnwrap(try rawPayload(database, id: logID))
    XCTAssertEqual(storedPayload, try GRDBSessionLogRepository.encode(log))
    let reloaded = try XCTUnwrap(try repository.log(id: logID))
    XCTAssertEqual(reloaded, log)
    XCTAssertEqual(try GRDBSessionLogRepository.encode(reloaded), storedPayload)
  }

  func testEditingOrDeletingPlanLeavesStoredLogUnchanged() throws {
    let (database, plans, logs) = try makeDatabase()
    var plan = TestPlans.valid()
    let planID = UUID()
    let log = try makeHandComputedLog(from: plan)

    try plans.save(plan, id: planID)
    try logs.save(log)
    let payloadBefore = try XCTUnwrap(try rawPayload(database, id: logID))

    plan.references["Back Squat"] = 160
    plan.weeks[0].days[0].exercises[0].sets[0].reps = 5
    plan.weeks.removeAll { $0.number == 2 }
    try plans.save(plan, id: planID)

    XCTAssertEqual(try rawPayload(database, id: logID), payloadBefore)
    XCTAssertEqual(try logs.log(id: logID), log)
    XCTAssertEqual(try logs.log(id: logID)?.exercises.first?.sets.first?.targetKg, 101.5)

    try plans.delete(id: planID)
    XCTAssertNil(try plans.plan(id: planID))
    XCTAssertEqual(try rawPayload(database, id: logID), payloadBefore)
    XCTAssertEqual(try logs.log(id: logID), log)
  }

  func testListDeleteAndMissingId() throws {
    let (database, _, repository) = try makeDatabase()
    _ = database
    let plan = TestPlans.valid()
    let log = try makeHandComputedLog(from: plan)

    XCTAssertNil(try repository.log(id: UUID()))
    try repository.save(log)
    XCTAssertEqual(try repository.list(), [log])
    try repository.delete(id: logID)
    XCTAssertNil(try repository.log(id: logID))
    XCTAssertTrue(try repository.list().isEmpty)
  }
}
