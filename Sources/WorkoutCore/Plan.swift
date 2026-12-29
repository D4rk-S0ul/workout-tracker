import Foundation

/// Schema version of the plan payload. Bump only together with a migration that
/// keeps logs (spec §7.3); the codec refuses versions it cannot handle.
public enum PlanFormat {
  public static let currentSchemaVersion: Int = 2

  /// v1 predates ranged prescriptions; its fixed-only payloads remain readable
  /// directly so stored rows never need rewriting to preserve their values.
  public static func isSupportedSchemaVersion(_ version: Int) -> Bool {
    version == 1 || version == currentSchemaVersion
  }
}

/// One prescribed set: a load basis, reps and rest (seconds), each numeric
/// prescription fixed or an inclusive range (spec §5.4).
public struct SetPrescription: Codable, Sendable, Equatable {
  public var load: LoadBasis
  public var reps: IntPrescription
  public var restSeconds: IntPrescription

  public init(load: LoadBasis, reps: IntPrescription, restSeconds: IntPrescription) {
    self.load = load
    self.reps = reps
    self.restSeconds = restSeconds
  }
}

/// One exercise within a training day, keyed by lift name so reference values
/// (training maxes) can be attached to it. `setCount` is fixed (normally equal
/// to `sets.count`) or an inclusive range (spec §5.4).
public struct Exercise: Codable, Sendable, Equatable {
  public var lift: String
  public var setCount: IntPrescription
  public var sets: [SetPrescription]

  public init(lift: String, sets: [SetPrescription]) {
    self.lift = lift
    self.setCount = .fixed(sets.count)
    self.sets = sets
  }

  public init(lift: String, setCount: IntPrescription, sets: [SetPrescription]) {
    self.lift = lift
    self.setCount = setCount
    self.sets = sets
  }

  private enum CodingKeys: String, CodingKey {
    case lift
    case setCount
    case sets
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    lift = try container.decode(String.self, forKey: .lift)
    sets = try container.decode([SetPrescription].self, forKey: .sets)
    setCount =
      try container.decodeIfPresent(IntPrescription.self, forKey: .setCount)
      ?? .fixed(sets.count)
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(lift, forKey: .lift)
    try container.encode(sets, forKey: .sets)
    // Fixed set counts that match the sets array are already carried by its
    // length, so a fixed-only plan keeps the v1 JSON shape.
    if case .fixed(let count) = setCount, count == sets.count {
      return
    }
    try container.encode(setCount, forKey: .setCount)
  }
}

/// One scheduled training day. Test days are the reset point of the adjustment
/// rule (spec §5.7) and are flagged as such.
public struct TrainingDay: Codable, Sendable, Equatable {
  public var name: String
  public var isTestDay: Bool
  public var exercises: [Exercise]

  public init(name: String, isTestDay: Bool = false, exercises: [Exercise]) {
    self.name = name
    self.isTestDay = isTestDay
    self.exercises = exercises
  }
}

/// One week of a block-periodized plan: block label plus the scheduled days.
public struct PlanWeek: Codable, Sendable, Equatable {
  public var number: Int
  public var block: String
  public var days: [TrainingDay]

  public init(number: Int, block: String, days: [TrainingDay]) {
    self.number = number
    self.block = block
    self.days = days
  }
}

/// A block-periodized training plan (spec: multi-week, blocks, test weeks).
/// `references` maps lift name to its reference (training max) in kg; per
/// never-rule 4 they are never updated silently.
public struct Plan: Codable, Sendable, Equatable {
  public var schemaVersion: Int
  public var name: String
  public var references: [String: Double]
  public var weeks: [PlanWeek]

  public init(
    name: String,
    schemaVersion: Int = PlanFormat.currentSchemaVersion,
    references: [String: Double] = [:],
    weeks: [PlanWeek]
  ) {
    self.schemaVersion = schemaVersion
    self.name = name
    self.references = references
    self.weeks = weeks
  }
}
