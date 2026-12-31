import Foundation

/// An inclusive integer range: lower and upper bounds are both allowed
/// (spec §5.4). Validity is checked by validation and decode so callers can
/// report a bad range instead of trapping in a `ClosedRange` initializer.
public struct PrescriptionRange: Codable, Sendable, Equatable {
  public var lower: Int
  public var upper: Int
  /// The importing user's chosen value once picked (spec §5.4); nil means the
  /// range is still unresolved and must not be used as a session target.
  public var selected: Int?

  public init(lower: Int, upper: Int, selected: Int? = nil) {
    self.lower = lower
    self.upper = upper
    self.selected = selected
  }

  /// Ranges must be positive and non-empty: lower < 1 or lower > upper is invalid;
  /// a stored pick, when present, must stay inside the inclusive bounds.
  public var isValid: Bool {
    guard lower >= 1, lower <= upper else { return false }
    if let selected { return contains(selected) }
    return true
  }

  public func contains(_ value: Int) -> Bool {
    value >= lower && value <= upper
  }
}

/// A numeric prescription that is either a fixed value or an inclusive range
/// (spec §5.4). Fixed values encode as plain JSON numbers so existing v1 plan
/// payloads stay readable; ranges encode as `{"lower": ..., "upper": ...}`.
public enum IntPrescription: Codable, Sendable, Equatable, ExpressibleByIntegerLiteral {
  case fixed(Int)
  case range(PrescriptionRange)

  public init(integerLiteral value: Int) {
    self = .fixed(value)
  }

  public var fixedValue: Int? {
    guard case .fixed(let value) = self else { return nil }
    return value
  }

  public var rangeValue: PrescriptionRange? {
    guard case .range(let range) = self else { return nil }
    return range
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    if let value = try? container.decode(Int.self) {
      self = .fixed(value)
    } else {
      self = .range(try container.decode(PrescriptionRange.self))
    }
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .fixed(let value):
      try container.encode(value)
    case .range(let range):
      try container.encode(range)
    }
  }
}

/// Which numeric prescription field a range or its issue belongs to.
public enum PrescriptionField: String, Sendable, Hashable, Equatable {
  case setCount
  case reps
  case restSeconds
  case durationSeconds
}

/// Address of a prescription range within a plan.
public struct PrescriptionLocation: Sendable, Hashable, Equatable {
  public var weekIndex: Int
  public var dayIndex: Int
  public var exerciseIndex: Int
  public var setIndex: Int?
  public var field: PrescriptionField
  /// Set when the range lives in a plan block's `baseDays` rather than a
  /// materialized week. Legacy week locations keep `blockIndex == nil`.
  public var blockIndex: Int?

  public init(
    weekIndex: Int,
    dayIndex: Int,
    exerciseIndex: Int,
    setIndex: Int?,
    field: PrescriptionField,
    blockIndex: Int? = nil
  ) {
    self.weekIndex = weekIndex
    self.dayIndex = dayIndex
    self.exerciseIndex = exerciseIndex
    self.setIndex = setIndex
    self.field = field
    self.blockIndex = blockIndex
  }

  /// Stable human-readable identifier used in import pick files.
  public var key: String {
    let prefix: String
    if let blockIndex {
      prefix = "blocks[\(blockIndex)].days[\(dayIndex)].exercises[\(exerciseIndex)]"
    } else {
      prefix = "weeks[\(weekIndex)].days[\(dayIndex)].exercises[\(exerciseIndex)]"
    }
    switch field {
    case .setCount:
      return "\(prefix).setCount"
    case .reps, .restSeconds, .durationSeconds:
      return "\(prefix).sets[\(setIndex ?? 0)].\(field.rawValue)"
    }
  }
}
