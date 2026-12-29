import GRDB
import XCTest

@testable import WorkoutStore

private enum MigrationOrderError: Error {
  case firstMigrationDidNotRun
}

final class StoreMigrationTests: XCTestCase {
  func testFreshDatabaseMigratesToCurrentSchemaAndRerunIsNoOp() throws {
    let database = try TemporaryStoreDatabase()
    let store = WorkoutStore(writer: database.writer)

    XCTAssertTrue(try store.runMigrations())

    let tables = try database.writer.read { db in
      try String.fetchAll(
        db,
        sql: """
          SELECT name FROM sqlite_master
          WHERE type = 'table' AND name IN ('plans', 'session_logs', 'settings')
          ORDER BY name
          """
      )
    }
    XCTAssertEqual(tables, ["plans", "session_logs", "settings"])

    for table in ["plans", "session_logs", "settings"] {
      let columns = try database.writer.read { db in
        try Row.fetchAll(db, sql: "PRAGMA table_info(\(table))").map { row in
          (
            name: row["name"] as String,
            notNull: row["notnull"] as Int,
            primaryKey: row["pk"] as Int
          )
        }
      }
      XCTAssertEqual(columns.map(\.name), ["id", "schema_version", "payload"], table)
      XCTAssertEqual(columns.first?.primaryKey, 1, table)
      XCTAssertTrue(columns.allSatisfy { $0.notNull == 1 }, table)
    }

    let applied = try database.writer.read { db in
      try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations")
    }
    XCTAssertEqual(applied, ["v1_initial_schema", "v2_adjustment_settings"])

    let id = UUID()
    try database.writer.write { db in
      try db.execute(
        sql: "INSERT INTO plans (id, schema_version, payload) VALUES (?, ?, ?)",
        arguments: [id.uuidString, 1, Data("{}".utf8)]
      )
    }

    XCTAssertFalse(try store.runMigrations())
    let rowCount = try database.writer.read { db in
      try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM plans")
    }
    XCTAssertEqual(rowCount, 1)
    let appliedAgain = try database.writer.read { db in
      try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations")
    }
    XCTAssertEqual(appliedAgain, ["v1_initial_schema", "v2_adjustment_settings"])
  }

  func testMigrationsRunInRegistrationOrder() throws {
    let database = try TemporaryStoreDatabase()
    let migrations = [
      StoreMigration(id: "v1_first") { db in
        try db.execute(
          sql: "CREATE TABLE migration_order (id INTEGER PRIMARY KEY, step TEXT NOT NULL)")
        try db.execute(sql: "INSERT INTO migration_order (id, step) VALUES (1, 'first')")
      },
      StoreMigration(id: "v2_second") { db in
        let count = try Int.fetchOne(
          db, sql: "SELECT COUNT(*) FROM migration_order WHERE step = 'first'") ?? 0
        guard count == 1 else { throw MigrationOrderError.firstMigrationDidNotRun }
        try db.execute(sql: "INSERT INTO migration_order (id, step) VALUES (2, 'second')")
      },
    ]
    let store = WorkoutStore(writer: database.writer, migrations: migrations)

    XCTAssertTrue(try store.runMigrations())

    let steps = try database.writer.read { db in
      try String.fetchAll(db, sql: "SELECT step FROM migration_order ORDER BY id")
    }
    XCTAssertEqual(steps, ["first", "second"])
    let identifiers = try database.writer.read { db in
      try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations")
    }
    XCTAssertEqual(identifiers, ["v1_first", "v2_second"])
    XCTAssertFalse(try store.runMigrations())
  }
}
