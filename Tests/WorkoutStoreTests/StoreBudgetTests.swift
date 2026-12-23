import GRDB
import XCTest

@testable import WorkoutStore

/// Stage 0 budget check for the persistence component (bounded truth): prove on
/// the pinned CI runner that GRDB builds, opens a real on-disk SQLite database,
/// runs the store's migration entry point, and round-trips a row.
final class StoreBudgetTests: XCTestCase {
  func testStoreOpensOnDiskDatabaseRunsMigrationsAndRoundTripsARow() throws {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("workout-store-budget-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let databaseURL = directory.appendingPathComponent("workout.sqlite")
    let writer = try DatabaseQueue(path: databaseURL.path)
    let store = WorkoutStore(writer: writer)

    XCTAssertTrue(try store.runMigrations())

    try writer.write { db in
      try db.execute(sql: "CREATE TABLE budget_smoke (id TEXT PRIMARY KEY, value TEXT NOT NULL)")
      try db.execute(
        sql: "INSERT INTO budget_smoke (id, value) VALUES (?, ?)",
        arguments: ["row-1", "ok"]
      )
    }

    let value = try writer.read { db in
      try String.fetchOne(
        db, sql: "SELECT value FROM budget_smoke WHERE id = ?", arguments: ["row-1"])
    }

    XCTAssertEqual(value, "ok")
    XCTAssertTrue(FileManager.default.fileExists(atPath: databaseURL.path))
  }
}
