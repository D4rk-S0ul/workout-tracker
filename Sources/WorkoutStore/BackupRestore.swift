import Foundation
import GRDB
import WorkoutCore

/// Schema version of the full-store backup file package.
public enum BackupFormat {
  public static let currentSchemaVersion: Int = 1
}

/// Why a backup file could not be decoded or restored. Empty, truncated,
/// malformed and unsupported-version files are refused before any destination
/// row is touched.
public enum BackupError: Error, Equatable {
  case emptyFile
  case malformedFile
  case unsupportedSchemaVersion(found: Int, current: Int)
  case invalidPlanPayload(id: UUID)
  case invalidSessionLogPayload(id: UUID)
  case invalidSettingsPayload
  case duplicatePlanID(UUID)
  case duplicateSessionLogID(UUID)
}

/// Raw rows of one backup. Payload bytes are carried verbatim so a restore
/// reproduces plans and session logs byte-for-byte as well as value-for-value.
struct BackupPlanRecord: Codable, Equatable {
  var id: UUID
  var schemaVersion: Int
  var payload: Data
}

struct BackupSessionLogRecord: Codable, Equatable {
  var id: UUID
  var schemaVersion: Int
  var payload: Data
}

struct BackupSettingsRecord: Codable, Equatable {
  var schemaVersion: Int
  var payload: Data
}

struct BackupEnvelope: Codable, Equatable {
  var schemaVersion: Int
  var plans: [BackupPlanRecord]
  var sessionLogs: [BackupSessionLogRecord]
  var settings: BackupSettingsRecord
}

enum BackupCodec {
  static func encode(_ snapshot: BackupEnvelope) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(snapshot)
  }

  static func decode(_ data: Data) throws -> BackupEnvelope {
    guard !data.isEmpty else {
      throw BackupError.emptyFile
    }
    let envelope: BackupEnvelope
    do {
      envelope = try JSONDecoder().decode(BackupEnvelope.self, from: data)
    } catch {
      throw BackupError.malformedFile
    }
    guard envelope.schemaVersion == BackupFormat.currentSchemaVersion else {
      throw BackupError.unsupportedSchemaVersion(
        found: envelope.schemaVersion, current: BackupFormat.currentSchemaVersion
      )
    }
    try validate(envelope)
    return envelope
  }

  static func validate(_ envelope: BackupEnvelope) throws {
    var planIDs = Set<UUID>()
    for record in envelope.plans {
      guard planIDs.insert(record.id).inserted else {
        throw BackupError.duplicatePlanID(record.id)
      }
      guard PlanFormat.isSupportedSchemaVersion(record.schemaVersion) else {
        throw BackupError.invalidPlanPayload(id: record.id)
      }
      do {
        _ = try PlanCodec.decode(record.payload)
      } catch {
        throw BackupError.invalidPlanPayload(id: record.id)
      }
    }

    var logIDs = Set<UUID>()
    for record in envelope.sessionLogs {
      guard logIDs.insert(record.id).inserted else {
        throw BackupError.duplicateSessionLogID(record.id)
      }
      guard record.schemaVersion == SessionLogFormat.currentSchemaVersion else {
        throw BackupError.invalidSessionLogPayload(id: record.id)
      }
      let log: SessionLog
      do {
        log = try JSONDecoder().decode(SessionLog.self, from: record.payload)
      } catch {
        throw BackupError.invalidSessionLogPayload(id: record.id)
      }
      guard log.id == record.id else {
        throw BackupError.invalidSessionLogPayload(id: record.id)
      }
    }

    guard envelope.settings.schemaVersion == SettingsFormat.currentSchemaVersion else {
      throw BackupError.invalidSettingsPayload
    }
    do {
      _ = try SettingsCodec.decode(envelope.settings.payload)
    } catch {
      throw BackupError.invalidSettingsPayload
    }
  }
}

extension WorkoutStore {
  /// Build one versioned backup file from every plan, session log and the
  /// settings record currently stored. Reads happen in one snapshot.
  public func backupData() throws -> Data {
    let envelope = try writer.read { db -> BackupEnvelope in
      let planRows = try Row.fetchAll(
        db, sql: "SELECT id, schema_version, payload FROM plans ORDER BY id"
      )
      let plans = try planRows.map { row in
        let idString: String? = row["id"]
        guard let idString, let id = UUID(uuidString: idString) else {
          throw WorkoutStoreError.invalidIdentifier(idString ?? "")
        }
        let schemaVersion: Int = row["schema_version"]
        let payload: Data = row["payload"]
        return BackupPlanRecord(id: id, schemaVersion: schemaVersion, payload: payload)
      }

      let logRows = try Row.fetchAll(
        db, sql: "SELECT id, schema_version, payload FROM session_logs ORDER BY id"
      )
      let logs = try logRows.map { row in
        let idString: String? = row["id"]
        guard let idString, let id = UUID(uuidString: idString) else {
          throw WorkoutStoreError.invalidIdentifier(idString ?? "")
        }
        let schemaVersion: Int = row["schema_version"]
        let payload: Data = row["payload"]
        return BackupSessionLogRecord(
          id: id, schemaVersion: schemaVersion, payload: payload
        )
      }

      guard
        let settingsRow = try Row.fetchOne(
          db, sql: "SELECT schema_version, payload FROM settings WHERE id = ?",
          arguments: [GRDBSettingsRepository.recordID]
        )
      else {
        throw BackupError.invalidSettingsPayload
      }
      let settingsVersion: Int = settingsRow["schema_version"]
      let settingsPayload: Data = settingsRow["payload"]

      return BackupEnvelope(
        schemaVersion: BackupFormat.currentSchemaVersion,
        plans: plans,
        sessionLogs: logs,
        settings: BackupSettingsRecord(
          schemaVersion: settingsVersion, payload: settingsPayload
        )
      )
    }
    try BackupCodec.validate(envelope)
    return try BackupCodec.encode(envelope)
  }

  /// Decode and validate a backup file completely before touching the store.
  public func restoreBackup(_ data: Data) throws {
    let envelope = try BackupCodec.decode(data)
    try writer.write { db in
      try db.execute(sql: "DELETE FROM session_logs")
      try db.execute(sql: "DELETE FROM plans")
      try db.execute(sql: "DELETE FROM settings")
      for record in envelope.plans {
        try db.execute(
          sql: "INSERT INTO plans (id, schema_version, payload) VALUES (?, ?, ?)",
          arguments: [record.id.uuidString, record.schemaVersion, record.payload]
        )
      }
      for record in envelope.sessionLogs {
        try db.execute(
          sql: "INSERT INTO session_logs (id, schema_version, payload) VALUES (?, ?, ?)",
          arguments: [record.id.uuidString, record.schemaVersion, record.payload]
        )
      }
      try db.execute(
        sql: "INSERT INTO settings (id, schema_version, payload) VALUES (?, ?, ?)",
        arguments: [
          GRDBSettingsRepository.recordID,
          envelope.settings.schemaVersion,
          envelope.settings.payload,
        ]
      )
    }
  }

  public func writeBackup(to url: URL) throws {
    try backupData().write(to: url, options: .atomic)
  }

  public func restoreBackup(from url: URL) throws {
    try restoreBackup(Data(contentsOf: url))
  }
}
