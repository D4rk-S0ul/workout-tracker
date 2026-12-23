import Foundation
import GRDB
import WorkoutCore

/// Schema version of a stored session-log payload.
public enum SessionLogFormat {
  public static let currentSchemaVersion: Int = 1
}

/// Repository boundary for logged sessions so the SQLite backend can be swapped.
public protocol SessionLogRepository {
  func save(_ log: SessionLog) throws
  func log(id: UUID) throws -> SessionLog?
  func list() throws -> [SessionLog]
  func delete(id: UUID) throws
}

/// GRDB-backed session-log repository. The resolved target snapshot is stored
/// as encoded payload bytes so later plan edits never touch history (spec §5.8).
public struct GRDBSessionLogRepository: SessionLogRepository {
  public let writer: DatabaseWriter

  public init(writer: DatabaseWriter) {
    self.writer = writer
  }

  static func encode(_ log: SessionLog) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(log)
  }

  public func save(_ log: SessionLog) throws {
    let payload = try Self.encode(log)
    try writer.write { db in
      try db.execute(
        sql: """
          INSERT INTO session_logs (id, schema_version, payload) VALUES (?, ?, ?)
          ON CONFLICT(id) DO UPDATE SET
            schema_version = excluded.schema_version,
            payload = excluded.payload
          """,
        arguments: [log.id.uuidString, SessionLogFormat.currentSchemaVersion, payload]
      )
    }
  }

  public func log(id: UUID) throws -> SessionLog? {
    let row = try writer.read { db in
      try Row.fetchOne(
        db, sql: "SELECT schema_version, payload FROM session_logs WHERE id = ?",
        arguments: [id.uuidString]
      )
    }
    guard let row else { return nil }
    let schemaVersion: Int = row["schema_version"]
    let payload: Data = row["payload"]
    return try Self.decode(id: id, schemaVersion: schemaVersion, payload: payload)
  }

  public func list() throws -> [SessionLog] {
    try writer.read { db in
      try Row.fetchAll(
        db, sql: "SELECT id, schema_version, payload FROM session_logs ORDER BY id"
      ).map { row in
        let idString: String? = row["id"]
        guard let idString = idString, let id = UUID(uuidString: idString) else {
          throw WorkoutStoreError.invalidIdentifier(idString ?? "")
        }
        let schemaVersion: Int = row["schema_version"]
        let payload: Data = row["payload"]
        return try Self.decode(id: id, schemaVersion: schemaVersion, payload: payload)
      }
    }
  }

  public func delete(id: UUID) throws {
    try writer.write { db in
      try db.execute(sql: "DELETE FROM session_logs WHERE id = ?", arguments: [id.uuidString])
    }
  }

  private static func decode(id: UUID, schemaVersion: Int, payload: Data) throws -> SessionLog {
    guard schemaVersion == SessionLogFormat.currentSchemaVersion else {
      throw WorkoutStoreError.unsupportedSessionLogSchemaVersion(
        found: schemaVersion, current: SessionLogFormat.currentSchemaVersion
      )
    }
    do {
      return try JSONDecoder().decode(SessionLog.self, from: payload)
    } catch {
      throw WorkoutStoreError.invalidSessionLogPayload(id: id)
    }
  }
}
