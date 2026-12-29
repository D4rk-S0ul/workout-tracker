import Foundation

/// Schema version of the persisted settings payload (spec §5.7, §7.3).
public enum SettingsFormat {
  public static let currentSchemaVersion: Int = 1
}

/// Why a settings payload could not be decoded.
public enum SettingsSerializationError: Error, Equatable {
  case unsupportedSchemaVersion(found: Int, current: Int)
}

/// Versioned JSON transport for adjustment settings.
public enum SettingsCodec {
  private struct Envelope: Codable {
    var schemaVersion: Int
    var settings: AdjustmentSettings
  }

  public static func encode(_ settings: AdjustmentSettings) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(
      Envelope(schemaVersion: SettingsFormat.currentSchemaVersion, settings: settings)
    )
  }

  public static func decode(_ data: Data) throws -> AdjustmentSettings {
    let envelope = try JSONDecoder().decode(Envelope.self, from: data)
    guard envelope.schemaVersion == SettingsFormat.currentSchemaVersion else {
      throw SettingsSerializationError.unsupportedSchemaVersion(
        found: envelope.schemaVersion, current: SettingsFormat.currentSchemaVersion
      )
    }
    return envelope.settings
  }
}
