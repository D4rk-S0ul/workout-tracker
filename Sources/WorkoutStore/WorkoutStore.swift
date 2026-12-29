import Foundation
import GRDB
import WorkoutCore

/// Why the store could not read stored data. The store reports that it cannot
/// answer instead of silently returning an approximate plan or log.
public enum WorkoutStoreError: Error, Equatable {
  case invalidPlanPayload(id: UUID)
  case invalidSessionLogPayload(id: UUID)
  case unsupportedSessionLogSchemaVersion(found: Int, current: Int)
  case invalidSettingsPayload
  case invalidIdentifier(String)
}

/// One versioned schema migration. Migrations are registered in order and are
/// never edited after they ship (spec §7.3).
public struct StoreMigration {
  public let id: String
  let migrate: @Sendable (Database) throws -> Void

  public init(id: String, migrate: @escaping @Sendable (Database) throws -> Void) {
    self.id = id
    self.migrate = migrate
  }
}

/// Persistence layer. Repositories sit behind protocols so the GRDB/SQLite
/// backend can be swapped, and migrations are versioned from day one so logs are
/// never lost on a schema change (spec §7.3).
public struct WorkoutStore {
  public let writer: DatabaseWriter
  private let migrations: [StoreMigration]

  public init(writer: DatabaseWriter) {
    self.init(writer: writer, migrations: WorkoutStore.schemaMigrations)
  }

  init(writer: DatabaseWriter, migrations: [StoreMigration]) {
    self.writer = writer
    self.migrations = migrations
  }

  /// Schema v1: plans and session logs are stored as schema-versioned JSON
  /// payloads behind UUID identities.
  static let schemaMigrations: [StoreMigration] = [
    StoreMigration(id: "v1_initial_schema") { db in
      try db.execute(sql: """
        CREATE TABLE plans (
          id TEXT PRIMARY KEY NOT NULL,
          schema_version INTEGER NOT NULL,
          payload BLOB NOT NULL
        )
        """)
      try db.execute(sql: """
        CREATE TABLE session_logs (
          id TEXT PRIMARY KEY NOT NULL,
          schema_version INTEGER NOT NULL,
          payload BLOB NOT NULL
        )
        """)
    },
    StoreMigration(id: "v2_adjustment_settings") { db in
      try db.execute(sql: """
        CREATE TABLE settings (
          id TEXT PRIMARY KEY NOT NULL,
          schema_version INTEGER NOT NULL,
          payload BLOB NOT NULL
        )
        """)
      let payload = try SettingsCodec.encode(AdjustmentSettings())
      try db.execute(
        sql: "INSERT INTO settings (id, schema_version, payload) VALUES (?, ?, ?)",
        arguments: [GRDBSettingsRepository.recordID, SettingsFormat.currentSchemaVersion, payload]
      )
    },
  ]

  /// Applies the versioned migrations in order and returns whether any
  /// migration ran. Already-applied migrations are skipped; schema changes
  /// never erase stored data.
  @discardableResult
  public func runMigrations() throws -> Bool {
    var migrator = DatabaseMigrator()
    for migration in migrations {
      migrator.registerMigration(migration.id) { db in
        try migration.migrate(db)
      }
    }
    let appliedBefore = try writer.read { db in try migrator.appliedMigrations(db) }
    try migrator.migrate(writer)
    let appliedAfter = try writer.read { db in try migrator.appliedMigrations(db) }
    return appliedBefore != appliedAfter
  }

  /// Opens the app's local SQLite database inside `directory`, creating
  /// `directory` first if it does not exist yet (a fresh iOS install has no
  /// Application Support directory, and SQLite would fail with error 14), and
  /// runs the versioned migrations.
  public static func openLocalStore(
    in directory: URL,
    filename: String = "workouttracker.sqlite"
  ) throws -> WorkoutStore {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let queue = try DatabaseQueue(path: directory.appendingPathComponent(filename).path)
    let store = WorkoutStore(writer: queue)
    try store.runMigrations()
    return store
  }
}
