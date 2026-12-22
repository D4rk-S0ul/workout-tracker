import Foundation

/// Errors from plan encode/decode (spec §5.8, §6.2, §7.3).
public enum PlanSerializationError: Error, Equatable {
  /// The payload carries a schema version this build does not handle. Unknown
  /// versions are refused rather than misread; migrations land with the
  /// persistence step.
  case unsupportedSchemaVersion(found: Int, current: Int)
}

/// Codable transport for plans: the schema version is carried in the payload and
/// checked on decode; round-trips are identity (spec §6.2).
public enum PlanCodec {
  public static func encode(_ plan: Plan) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(plan)
  }

  public static func decode(_ data: Data) throws -> Plan {
    let plan = try JSONDecoder().decode(Plan.self, from: data)
    guard plan.schemaVersion == PlanFormat.currentSchemaVersion else {
      throw PlanSerializationError.unsupportedSchemaVersion(
        found: plan.schemaVersion, current: PlanFormat.currentSchemaVersion
      )
    }
    return plan
  }
}
