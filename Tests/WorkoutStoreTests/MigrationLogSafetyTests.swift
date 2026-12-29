import Foundation
import GRDB
import WorkoutCore
import XCTest

@testable import WorkoutStore

private enum TestMigrationError: Error, Equatable {
  case boom
}

final class MigrationLogSafetyTests: XCTestCase {
  private let planID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
  private let logID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
  private let startedAt = Date(timeIntervalSince1970: 1_700_000_000)

  private func populateV1(_ database: TemporaryStoreDatabase) throws -> (
    plan: Plan, log: SessionLog, planPayload: Data, logPayload: Data
  ) {
    try WorkoutStore(writer: database.writer).runMigrations()
    let plan = TestPlans.valid()
    let log = try SessionLog.start(
      plan: plan,
      weekNumber: 1,
      dayName: "Lower A",
      context: LoadContext(references: plan.references, bodyweightKg: 82.5),
      id: logID,
      startedAt: startedAt
    )
    try GRDBPlanRepository(writer: database.writer).save(plan, id: planID)
    try GRDBSessionLogRepository(writer: database.writer).save(log)
    let planPayload = try XCTUnwrap(
      try database.writer.read { db in
        try Data.fetchOne(
          db, sql: "SELECT payload FROM plans WHERE id = ?", arguments: [planID.uuidString])
      })
    let logPayload = try XCTUnwrap(
      try database.writer.read { db in
        try Data.fetchOne(
          db, sql: "SELECT payload FROM session_logs WHERE id = ?", arguments: [logID.uuidString])
      })
    return (plan, log, planPayload, logPayload)
  }

  private func tableNames(_ database: TemporaryStoreDatabase) throws -> [String] {
    try database.writer.read { db in
      try String.fetchAll(
        db, sql: "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name")
    }
  }

  func testV2RebuildPreservesLogsAndPlansAndRerunIsNoOp() throws {
    let database = try TemporaryStoreDatabase()
    let seeded = try populateV1(database)

    let v2Rebuild = StoreMigration(id: "v2_rebuild_session_logs") { db in
      try db.execute(sql: """
        CREATE TABLE session_logs_v2 (
          id TEXT PRIMARY KEY NOT NULL,
          schema_version INTEGER NOT NULL,
          payload BLOB NOT NULL,
          migrated_flag INTEGER NOT NULL DEFAULT 1
        )
        """)
      try db.execute(sql: """
        INSERT INTO session_logs_v2 (id, schema_version, payload, migrated_flag)
        SELECT id, schema_version, payload, 1 FROM session_logs
        """)
      try db.execute(sql: "DROP TABLE session_logs")
      try db.execute(sql: "ALTER TABLE session_logs_v2 RENAME TO session_logs")
    }
    let upgraded = WorkoutStore(
      writer: database.writer,
      migrations: WorkoutStore.schemaMigrations + [v2Rebuild]
    )

    XCTAssertTrue(try upgraded.runMigrations())

    let identifiers = try database.writer.read { db in
      try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations")
    }
    XCTAssertEqual(
      identifiers,
      ["v1_initial_schema", "v2_adjustment_settings", "v2_rebuild_session_logs"]
    )
    let columns = try database.writer.read { db in
      try String.fetchAll(db, sql: "SELECT name FROM pragma_table_info('session_logs') ORDER BY cid")
    }
    XCTAssertEqual(columns, ["id", "schema_version", "payload", "migrated_flag"])

    let plans = GRDBPlanRepository(writer: database.writer)
    let logs = GRDBSessionLogRepository(writer: database.writer)
    XCTAssertEqual(try plans.plan(id: planID), StoredPlan(id: planID, plan: seeded.plan))
    XCTAssertEqual(try logs.log(id: logID), seeded.log)
    let planPayloadAfter = try database.writer.read { db in
      try Data.fetchOne(
        db, sql: "SELECT payload FROM plans WHERE id = ?", arguments: [planID.uuidString])
    }
    let logPayloadAfter = try database.writer.read { db in
      try Data.fetchOne(
        db, sql: "SELECT payload FROM session_logs WHERE id = ?", arguments: [logID.uuidString])
    }
    XCTAssertEqual(planPayloadAfter, seeded.planPayload)
    XCTAssertEqual(logPayloadAfter, seeded.logPayload)
    XCTAssertEqual(try plans.list().count, 1)
    XCTAssertEqual(try logs.list().count, 1)

    XCTAssertFalse(try upgraded.runMigrations())
    let identifiersAfter = try database.writer.read { db in
      try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations")
    }
    XCTAssertEqual(
      identifiersAfter,
      ["v1_initial_schema", "v2_adjustment_settings", "v2_rebuild_session_logs"]
    )
    XCTAssertEqual(try logs.log(id: logID), seeded.log)
    XCTAssertEqual(try logs.list().count, 1)
  }

  func testFailingV2RollsBackLeavingV1AndLogsIntact() throws {
    let database = try TemporaryStoreDatabase()
    let seeded = try populateV1(database)

    let failingV2 = StoreMigration(id: "v2_broken") { db in
      try db.execute(sql: "CREATE TABLE partial_marker (id INTEGER)")
      try db.execute(sql: "DELETE FROM session_logs")
      throw TestMigrationError.boom
    }
    let failingStore = WorkoutStore(
      writer: database.writer,
      migrations: WorkoutStore.schemaMigrations + [failingV2]
    )

    XCTAssertThrowsError(try failingStore.runMigrations()) { error in
      XCTAssertEqual(error as? TestMigrationError, .boom)
    }

    let identifiers = try database.writer.read { db in
      try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations")
    }
    XCTAssertEqual(identifiers, ["v1_initial_schema", "v2_adjustment_settings"])
    XCTAssertFalse(try tableNames(database).contains("partial_marker"))
    XCTAssertEqual(try tableNames(database).filter { $0 == "session_logs" }.count, 1)

    let plans = GRDBPlanRepository(writer: database.writer)
    let logs = GRDBSessionLogRepository(writer: database.writer)
    XCTAssertEqual(try plans.plan(id: planID), StoredPlan(id: planID, plan: seeded.plan))
    XCTAssertEqual(try logs.log(id: logID), seeded.log)
    let logPayloadAfter = try database.writer.read { db in
      try Data.fetchOne(
        db, sql: "SELECT payload FROM session_logs WHERE id = ?", arguments: [logID.uuidString])
    }
    XCTAssertEqual(logPayloadAfter, seeded.logPayload)
    XCTAssertEqual(try logs.list().count, 1)
  }
}
