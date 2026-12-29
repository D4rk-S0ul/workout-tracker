import Foundation

/// Errors from plan encode/decode (spec §5.8, §6.2, §7.3).
public enum PlanSerializationError: Error, Equatable {
  /// The payload carries a schema version this build does not handle. Unknown
  /// versions are refused rather than misread; migrations land with the
  /// persistence step.
  case unsupportedSchemaVersion(found: Int, current: Int)
  /// A range is invalid (lower < 1 or lower > upper) and must not be decoded
  /// as a usable prescription (spec §5.4).
  case invalidRange(location: PrescriptionLocation, lower: Int, upper: Int)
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
    guard PlanFormat.isSupportedSchemaVersion(plan.schemaVersion) else {
      throw PlanSerializationError.unsupportedSchemaVersion(
        found: plan.schemaVersion, current: PlanFormat.currentSchemaVersion
      )
    }
    if let invalid = PlanValidator.validate(plan).first(where: {
      if case .invalidRange = $0 { return true }
      return false
    }), case .invalidRange(let location, let lower, let upper) = invalid {
      throw PlanSerializationError.invalidRange(
        location: location, lower: lower, upper: upper
      )
    }
    return plan
  }
}
