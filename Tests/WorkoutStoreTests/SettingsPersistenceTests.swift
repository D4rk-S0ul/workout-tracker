import Foundation
import GRDB
import WorkoutCore
import XCTest

@testable import WorkoutStore

/// Step 3.4: versioned adjustment settings persist behind a repository and
/// migrations add settings storage without touching plans or logs (spec §5.7, §7.3).
final class SettingsPersistenceTests: XCTestCase {
  private let planID = UUID(uuidString: "99999999-9999-9999-9999-999999999999")!
  private let logID = UUID(uuidString: "AAAAAAAA-9999-9999-9999-999999999999")!
  private let startedAt = Date(timeIntervalSince1970: 1_700_000_000)

  private func makeRepository() throws -> (TemporaryStoreDatabase, any AdjustmentSettingsRepository)
  {
    let database = try TemporaryStoreDatabase()
    try WorkoutStore(writer: database.writer).runMigrations()
    return (database, GRDBSettingsRepository(writer: database.writer))
  }

  private func rawPayload(
    _ database: TemporaryStoreDatabase,
    table: String,
    id: UUID
  ) throws -> Data? {
    try database.writer.read { db in
      try Data.fetchOne(
        db, sql: "SELECT payload FROM \(table) WHERE id = ?", arguments: [id.uuidString]
      )
    }
  }

  private func rowCount(_ database: TemporaryStoreDatabase, table: String) throws -> Int {
    try database.writer.read { db in
      try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \(table)") ?? 0
    }
  }

  // MARK: - round-trip, one versioned record, survives reopen

  func testRepositoryPersistsOneVersionedSettingsRecordAndSurvivesReopen() throws {
    let (database, repository) = try makeRepository()
    let settings = AdjustmentSettings(
      isEnabledGlobally: true,
      isEnabledPerPlan: true,
      reductionPercentagePoints: 7.5,
      missedDaysTrigger: 3
    )
    try repository.save(settings)

    XCTAssertEqual(try repository.load(), settings)
    XCTAssertEqual(try rowCount(database, table: "settings"), 1)

    let row = try XCTUnwrap(
      try database.writer.read { db in
        try Row.fetchOne(
          db, sql: "SELECT id, schema_version, payload FROM settings"
        )
      }
    )
    XCTAssertEqual(row["id"] as String, "default")
    XCTAssertEqual(row["schema_version"] as Int, 1)
    let payload: Data = row["payload"]
    let object = try XCTUnwrap(JSONSerialization.jsonObject(with: payload) as? [String: Any])
    XCTAssertEqual((object["schemaVersion"] as? NSNumber)?.intValue, 1)
    let stored = try XCTUnwrap(object["settings"] as? [String: Any])
    XCTAssertEqual(stored["isEnabledGlobally"] as? Bool, true)
    XCTAssertEqual(stored["isEnabledPerPlan"] as? Bool, true)
    XCTAssertEqual((stored["reductionPercentagePoints"] as? NSNumber)?.doubleValue, 7.5)
    XCTAssertEqual((stored["missedDaysTrigger"] as? NSNumber)?.intValue, 3)

    let path = database.directory.appendingPathComponent("workout.sqlite").path
    let reopenedWriter = try DatabaseQueue(path: path)
    let reopened = GRDBSettingsRepository(writer: reopenedWriter)
    XCTAssertEqual(try reopened.load(), settings)
  }

  // MARK: - fresh database defaults

  func testFreshDatabaseReportsDefaultSettingsWithRuleInactive() throws {
    let (database, repository) = try makeRepository()
    let settings = try repository.load()
    XCTAssertEqual(settings, AdjustmentSettings())
    XCTAssertFalse(settings.isActive)
    XCTAssertFalse(settings.isEnabledGlobally)
    XCTAssertFalse(settings.isEnabledPerPlan)
    XCTAssertEqual(settings.reductionPercentagePoints, 5)
    XCTAssertEqual(settings.missedDaysTrigger, 2)
    XCTAssertEqual(try rowCount(database, table: "settings"), 1)
  }

  // MARK: - saving updates in place without touching plans or logs

  func testSavingNewSettingsUpdatesRecordInPlaceAndLeavesPlansAndLogsByteIdentical() throws {
    let (database, repository) = try makeRepository()
    let plans = GRDBPlanRepository(writer: database.writer)
    let logs = GRDBSessionLogRepository(writer: database.writer)
    let plan = TestPlans.valid()
    let log = try SessionLog.start(
      plan: plan,
      weekNumber: 1,
      dayName: "Lower A",
      context: LoadContext(references: plan.references, bodyweightKg: 82.5),
      id: logID,
      startedAt: startedAt
    )
    try plans.save(plan, id: planID)
    try logs.save(log)

    let planPayloadBefore = try XCTUnwrap(try rawPayload(database, table: "plans", id: planID))
    let logPayloadBefore = try XCTUnwrap(
      try rawPayload(database, table: "session_logs", id: logID)
    )
    let recordIDBefore = try database.writer.read { db in
      try String.fetchOne(db, sql: "SELECT id FROM settings")
    }

    let first = AdjustmentSettings(
      isEnabledGlobally: true, isEnabledPerPlan: false,
      reductionPercentagePoints: 6, missedDaysTrigger: 2
    )
    let second = AdjustmentSettings(
      isEnabledGlobally: true, isEnabledPerPlan: true,
      reductionPercentagePoints: 8, missedDaysTrigger: 4
    )
    try repository.save(first)
    try repository.save(second)

    XCTAssertEqual(try repository.load(), second)
    XCTAssertEqual(try rowCount(database, table: "settings"), 1)
    let recordIDAfter = try database.writer.read { db in
      try String.fetchOne(db, sql: "SELECT id FROM settings")
    }
    XCTAssertEqual(recordIDAfter, recordIDBefore)

    XCTAssertEqual(try rawPayload(database, table: "plans", id: planID), planPayloadBefore)
    XCTAssertEqual(try rawPayload(database, table: "session_logs", id: logID), logPayloadBefore)
    XCTAssertEqual(try rowCount(database, table: "plans"), 1)
    XCTAssertEqual(try rowCount(database, table: "session_logs"), 1)
    XCTAssertEqual(try plans.plan(id: planID), StoredPlan(id: planID, plan: plan))
    XCTAssertEqual(try logs.log(id: logID), log)
  }

  // MARK: - existing v1 database migration preserves plans and logs byte-for-byte

  func testExistingV1DatabaseMigratesToSettingsStoragePreservingPlansAndLogs() throws {
    let database = try TemporaryStoreDatabase()
    let v1OnlyStore = WorkoutStore(
      writer: database.writer, migrations: [WorkoutStore.schemaMigrations[0]]
    )
    XCTAssertTrue(try v1OnlyStore.runMigrations())

    var v1Plan = TestPlans.valid()
    v1Plan.schemaVersion = 1
    let log = try SessionLog.start(
      plan: v1Plan,
      weekNumber: 1,
      dayName: "Lower A",
      context: LoadContext(references: v1Plan.references, bodyweightKg: 82.5),
      id: logID,
      startedAt: startedAt
    )
    try GRDBPlanRepository(writer: database.writer).save(v1Plan, id: planID)
    try GRDBSessionLogRepository(writer: database.writer).save(log)
    let planPayloadBefore = try XCTUnwrap(try rawPayload(database, table: "plans", id: planID))
    let logPayloadBefore = try XCTUnwrap(
      try rawPayload(database, table: "session_logs", id: logID)
    )

    let store = WorkoutStore(writer: database.writer)
    XCTAssertTrue(try store.runMigrations())

    let applied = try database.writer.read { db in
      try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations ORDER BY rowid")
    }
    XCTAssertEqual(applied, ["v1_initial_schema", "v2_adjustment_settings"])
    XCTAssertEqual(try rowCount(database, table: "settings"), 1)
    XCTAssertEqual(try rawPayload(database, table: "plans", id: planID), planPayloadBefore)
    XCTAssertEqual(try rawPayload(database, table: "session_logs", id: logID), logPayloadBefore)
    XCTAssertEqual(
      try GRDBPlanRepository(writer: database.writer).plan(id: planID),
      StoredPlan(id: planID, plan: v1Plan)
    )
    XCTAssertEqual(try GRDBSessionLogRepository(writer: database.writer).log(id: logID), log)
    let settings = GRDBSettingsRepository(writer: database.writer)
    XCTAssertEqual(try settings.load(), AdjustmentSettings())

    XCTAssertFalse(try store.runMigrations())
    XCTAssertEqual(try rawPayload(database, table: "plans", id: planID), planPayloadBefore)
    XCTAssertEqual(try rawPayload(database, table: "session_logs", id: logID), logPayloadBefore)
    XCTAssertEqual(try settings.load(), AdjustmentSettings())
    XCTAssertEqual(try rowCount(database, table: "settings"), 1)
  }

  // MARK: - malformed and unsupported-version settings payloads refused

  func testMalformedAndUnsupportedVersionSettingsPayloadsThrowTypedErrors() throws {
    // Row schema_version is unsupported.
    let (databaseA, repositoryA) = try makeRepository()
    try databaseA.writer.write { db in
      try db.execute(
        sql: "UPDATE settings SET schema_version = 2 WHERE id = ?",
        arguments: [GRDBSettingsRepository.recordID]
      )
    }
    XCTAssertThrowsError(try repositoryA.load()) { error in
      XCTAssertEqual(
        error as? SettingsSerializationError,
        .unsupportedSchemaVersion(found: 2, current: 1)
      )
    }

    // Payload envelope schemaVersion is unsupported while the row version is current.
    let (databaseB, repositoryB) = try makeRepository()
    try databaseB.writer.write { db in
      let payload = Data(
        """
        {"schemaVersion":2,"settings":{"isEnabledGlobally":false,"isEnabledPerPlan":false,"reductionPercentagePoints":5,"missedDaysTrigger":2}}
        """.utf8
      )
      try db.execute(
        sql: "UPDATE settings SET payload = ? WHERE id = ?",
        arguments: [payload, GRDBSettingsRepository.recordID]
      )
    }
    XCTAssertThrowsError(try repositoryB.load()) { error in
      XCTAssertEqual(
        error as? SettingsSerializationError,
        .unsupportedSchemaVersion(found: 2, current: 1)
      )
    }

    // Malformed payload.
    let (databaseC, repositoryC) = try makeRepository()
    try databaseC.writer.write { db in
      try db.execute(
        sql: "UPDATE settings SET payload = ? WHERE id = ?",
        arguments: [Data("{not json".utf8), GRDBSettingsRepository.recordID]
      )
    }
    XCTAssertThrowsError(try repositoryC.load()) { error in
      XCTAssertEqual(error as? WorkoutStoreError, .invalidSettingsPayload)
    }
  }
}
