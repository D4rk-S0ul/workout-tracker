import Foundation

/// Schema version of the shared-plan file package (spec §6.2, ADR 0002).
public enum SharedPlanFormat {
  public static let currentSchemaVersion: Int = 1
}

/// Why a shared-plan file could not be decoded: the codec refuses empty,
/// malformed, truncated or unsupported-version files instead of returning a
/// partial plan (spec §6.2, ADR 0002).
public enum SharedPlanCodecError: Error, Equatable {
  case emptyFile
  case malformedFile
  case unsupportedSchemaVersion(found: Int, current: Int)
}

/// UTF-8 JSON transport for one shared plan. The file carries the plan JSON
/// and its schema version; it never includes session logs (spec §6.2).
public enum SharedPlanCodec {
  private struct Envelope: Codable {
    var schemaVersion: Int
    var plan: Plan
  }

  public static func encode(_ plan: Plan) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(
      Envelope(schemaVersion: SharedPlanFormat.currentSchemaVersion, plan: plan)
    )
  }

  public static func decode(_ data: Data) throws -> Plan {
    guard !data.isEmpty else {
      throw SharedPlanCodecError.emptyFile
    }
    let envelope: Envelope
    do {
      envelope = try JSONDecoder().decode(Envelope.self, from: data)
    } catch {
      throw SharedPlanCodecError.malformedFile
    }
    guard envelope.schemaVersion == SharedPlanFormat.currentSchemaVersion else {
      throw SharedPlanCodecError.unsupportedSchemaVersion(
        found: envelope.schemaVersion, current: SharedPlanFormat.currentSchemaVersion
      )
    }
    // Accept every plan schema the core decodes (v1 and current), so shared files
    // from older app versions stay readable (SPEC §6.2).
    guard PlanFormat.isSupportedSchemaVersion(envelope.plan.schemaVersion) else {
      throw SharedPlanCodecError.unsupportedSchemaVersion(
        found: envelope.plan.schemaVersion, current: PlanFormat.currentSchemaVersion
      )
    }
    return envelope.plan
  }

  public static func write(_ plan: Plan, to url: URL) throws {
    try encode(plan).write(to: url, options: .atomic)
  }

  public static func read(from url: URL) throws -> Plan {
    try decode(Data(contentsOf: url))
  }
}
