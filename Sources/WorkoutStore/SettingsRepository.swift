import Foundation
import GRDB
import WorkoutCore

/// Repository boundary for the single versioned adjustment-settings record.
public protocol AdjustmentSettingsRepository {
  func load() throws -> AdjustmentSettings
  func save(_ settings: AdjustmentSettings) throws
}

/// GRDB-backed settings repository. Exactly one record is kept in place; plans
/// and session logs live in other tables and are never touched by settings saves.
public struct GRDBSettingsRepository: AdjustmentSettingsRepository {
  public static let recordID = "default"
  public let writer: DatabaseWriter

  public init(writer: DatabaseWriter) {
    self.writer = writer
  }

  public func load() throws -> AdjustmentSettings {
    let row = try writer.read { db in
      try Row.fetchOne(
        db, sql: "SELECT schema_version, payload FROM settings WHERE id = ?",
        arguments: [Self.recordID]
      )
    }
    guard let row else { return AdjustmentSettings() }
    let schemaVersion: Int = row["schema_version"]
    let payload: Data = row["payload"]
    guard schemaVersion == SettingsFormat.currentSchemaVersion else {
      throw SettingsSerializationError.unsupportedSchemaVersion(
        found: schemaVersion, current: SettingsFormat.currentSchemaVersion
      )
    }
    do {
      return try SettingsCodec.decode(payload)
    } catch let error as SettingsSerializationError {
      throw error
    } catch {
      throw WorkoutStoreError.invalidSettingsPayload
    }
  }

  public func save(_ settings: AdjustmentSettings) throws {
    let payload = try SettingsCodec.encode(settings)
    try writer.write { db in
      try db.execute(
        sql: """
          INSERT INTO settings (id, schema_version, payload) VALUES (?, ?, ?)
          ON CONFLICT(id) DO UPDATE SET
            schema_version = excluded.schema_version,
            payload = excluded.payload
          """,
        arguments: [Self.recordID, SettingsFormat.currentSchemaVersion, payload]
      )
    }
  }
}
