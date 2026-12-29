import Foundation
import GRDB
import WorkoutCore

/// A plan plus the identity assigned by the store.
public struct StoredPlan: Sendable, Equatable {
  public let id: UUID
  public let plan: Plan

  public init(id: UUID, plan: Plan) {
    self.id = id
    self.plan = plan
  }
}

/// Repository boundary for plans so the SQLite backend can be swapped.
public protocol PlanRepository {
  func save(_ plan: Plan, id: UUID) throws
  func plan(id: UUID) throws -> StoredPlan?
  func list() throws -> [StoredPlan]
  func delete(id: UUID) throws
}

/// GRDB-backed plan repository. The schema-versioned plan payload is stored
/// verbatim so plan round-trips do not depend on table shape.
public struct GRDBPlanRepository: PlanRepository {
  public let writer: DatabaseWriter

  public init(writer: DatabaseWriter) {
    self.writer = writer
  }

  public func save(_ plan: Plan, id: UUID) throws {
    let payload = try PlanCodec.encode(plan)
    try writer.write { db in
      try db.execute(
        sql: """
          INSERT INTO plans (id, schema_version, payload) VALUES (?, ?, ?)
          ON CONFLICT(id) DO UPDATE SET
            schema_version = excluded.schema_version,
            payload = excluded.payload
          """,
        arguments: [id.uuidString, plan.schemaVersion, payload]
      )
    }
  }

  public func plan(id: UUID) throws -> StoredPlan? {
    let row = try writer.read { db in
      try Row.fetchOne(
        db, sql: "SELECT schema_version, payload FROM plans WHERE id = ?",
        arguments: [id.uuidString]
      )
    }
    guard let row else { return nil }
    let schemaVersion: Int = row["schema_version"]
    let payload: Data = row["payload"]
    return try Self.decode(id: id, schemaVersion: schemaVersion, payload: payload)
  }

  public func list() throws -> [StoredPlan] {
    try writer.read { db in
      try Row.fetchAll(
        db, sql: "SELECT id, schema_version, payload FROM plans ORDER BY id"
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
      try db.execute(sql: "DELETE FROM plans WHERE id = ?", arguments: [id.uuidString])
    }
  }

  private static func decode(id: UUID, schemaVersion: Int, payload: Data) throws -> StoredPlan {
    guard PlanFormat.isSupportedSchemaVersion(schemaVersion) else {
      throw PlanSerializationError.unsupportedSchemaVersion(
        found: schemaVersion, current: PlanFormat.currentSchemaVersion
      )
    }
    do {
      return StoredPlan(id: id, plan: try PlanCodec.decode(payload))
    } catch let error as PlanSerializationError {
      throw error
    } catch {
      throw WorkoutStoreError.invalidPlanPayload(id: id)
    }
  }
}
