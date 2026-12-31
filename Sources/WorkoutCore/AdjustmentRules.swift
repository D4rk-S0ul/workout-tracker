import Foundation

/// One body-weight measurement in the user's history (spec §6.5).
public struct BodyWeightEntry: Codable, Sendable, Equatable {
  public var date: Date
  public var weightKg: Double

  public init(date: Date, weightKg: Double) {
    self.date = date
    self.weightKg = weightKg
  }
}

/// Whether and how the adjustment rule applies plus the other user-configurable
/// values (spec §6.5): default rest, timer countdown, sound/haptic cues,
/// rounding step and body weight with history. New fields are optional on
/// decode and omitted at their defaults on encode, so v1 settings payloads
/// keep decoding and their default encoding shape is unchanged.
public struct AdjustmentSettings: Codable, Sendable, Equatable {
  public var isEnabledGlobally: Bool
  public var isEnabledPerPlan: Bool
  /// Percentage points subtracted once the trigger fires (default 5, user-configurable).
  public var reductionPercentagePoints: Double
  /// Consecutive missed training days that fire the reduction (spec: 2).
  public var missedDaysTrigger: Int
  public var defaultRestSeconds: Int
  public var countdownSeconds: Int
  public var soundCuesEnabled: Bool
  public var hapticCuesEnabled: Bool
  public var roundingStepKg: Double
  public var currentBodyWeightKg: Double?
  public var bodyWeightHistory: [BodyWeightEntry]

  public init(
    isEnabledGlobally: Bool = false,
    isEnabledPerPlan: Bool = false,
    reductionPercentagePoints: Double = 5.0,
    missedDaysTrigger: Int = 2,
    defaultRestSeconds: Int = 90,
    countdownSeconds: Int = 3,
    soundCuesEnabled: Bool = true,
    hapticCuesEnabled: Bool = true,
    roundingStepKg: Double = 0.5,
    currentBodyWeightKg: Double? = nil,
    bodyWeightHistory: [BodyWeightEntry] = []
  ) {
    self.isEnabledGlobally = isEnabledGlobally
    self.isEnabledPerPlan = isEnabledPerPlan
    self.reductionPercentagePoints = reductionPercentagePoints
    self.missedDaysTrigger = missedDaysTrigger
    self.defaultRestSeconds = defaultRestSeconds
    self.countdownSeconds = countdownSeconds
    self.soundCuesEnabled = soundCuesEnabled
    self.hapticCuesEnabled = hapticCuesEnabled
    self.roundingStepKg = roundingStepKg
    self.currentBodyWeightKg = currentBodyWeightKg
    self.bodyWeightHistory = bodyWeightHistory
  }

  /// Active only when on globally AND per plan (never-rule).
  public var isActive: Bool { isEnabledGlobally && isEnabledPerPlan }

  /// Latest recorded body weight, preferring the current value.
  public var latestBodyWeightKg: Double? {
    currentBodyWeightKg ?? bodyWeightHistory.sorted { $0.date < $1.date }.last?.weightKg
  }

  /// Record a body-weight measurement, keeping chronological history. Returns
  /// false for non-positive/non-finite values instead of storing bad data.
  @discardableResult
  public mutating func recordBodyWeight(
    _ kg: Double, at date: Date = Date()
  ) -> Bool {
    guard kg.isFinite, kg > 0 else { return false }
    bodyWeightHistory.append(BodyWeightEntry(date: date, weightKg: kg))
    bodyWeightHistory.sort { $0.date < $1.date }
    currentBodyWeightKg = bodyWeightHistory.last?.weightKg
    return true
  }

  /// Most recent body-weight measurement on or before `date`.
  public func bodyWeight(on date: Date) -> Double? {
    bodyWeightHistory.last { $0.date <= date }?.weightKg ?? currentBodyWeightKg
  }

  private enum CodingKeys: String, CodingKey {
    case isEnabledGlobally
    case isEnabledPerPlan
    case reductionPercentagePoints
    case missedDaysTrigger
    case defaultRestSeconds
    case countdownSeconds
    case soundCuesEnabled
    case hapticCuesEnabled
    case roundingStepKg
    case currentBodyWeightKg
    case bodyWeightHistory
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    isEnabledGlobally = try c.decodeIfPresent(Bool.self, forKey: .isEnabledGlobally) ?? false
    isEnabledPerPlan = try c.decodeIfPresent(Bool.self, forKey: .isEnabledPerPlan) ?? false
    reductionPercentagePoints =
      try c.decodeIfPresent(Double.self, forKey: .reductionPercentagePoints) ?? 5.0
    missedDaysTrigger = try c.decodeIfPresent(Int.self, forKey: .missedDaysTrigger) ?? 2
    defaultRestSeconds = try c.decodeIfPresent(Int.self, forKey: .defaultRestSeconds) ?? 90
    countdownSeconds = try c.decodeIfPresent(Int.self, forKey: .countdownSeconds) ?? 3
    soundCuesEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundCuesEnabled) ?? true
    hapticCuesEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticCuesEnabled) ?? true
    let decodedStep = try c.decodeIfPresent(Double.self, forKey: .roundingStepKg) ?? 0.5
    roundingStepKg = decodedStep > 0 ? decodedStep : 0.5
    currentBodyWeightKg = try c.decodeIfPresent(Double.self, forKey: .currentBodyWeightKg)
    bodyWeightHistory =
      try c.decodeIfPresent([BodyWeightEntry].self, forKey: .bodyWeightHistory) ?? []
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(isEnabledGlobally, forKey: .isEnabledGlobally)
    try c.encode(isEnabledPerPlan, forKey: .isEnabledPerPlan)
    try c.encode(reductionPercentagePoints, forKey: .reductionPercentagePoints)
    try c.encode(missedDaysTrigger, forKey: .missedDaysTrigger)
    if defaultRestSeconds != 90 {
      try c.encode(defaultRestSeconds, forKey: .defaultRestSeconds)
    }
    if countdownSeconds != 3 { try c.encode(countdownSeconds, forKey: .countdownSeconds) }
    if !soundCuesEnabled { try c.encode(false, forKey: .soundCuesEnabled) }
    if !hapticCuesEnabled { try c.encode(false, forKey: .hapticCuesEnabled) }
    if roundingStepKg != 0.5 { try c.encode(roundingStepKg, forKey: .roundingStepKg) }
    if let currentBodyWeightKg {
      try c.encode(currentBodyWeightKg, forKey: .currentBodyWeightKg)
    }
    if !bodyWeightHistory.isEmpty {
      try c.encode(bodyWeightHistory, forKey: .bodyWeightHistory)
    }
  }
}

/// Outcome of one scheduled training day for one lift.
public enum TrainingDayOutcome: Sendable, Equatable {
  case completed
  case missed
}

/// One scheduled training day in a lift's history. `label` is for identification only
/// (a date, "Mon", ...): counting happens over training days, never calendar days.
public struct TrainingDayRecord: Sendable, Equatable {
  public var label: String
  public var isTestDay: Bool
  public var outcome: TrainingDayOutcome

  public init(label: String, isTestDay: Bool = false, outcome: TrainingDayOutcome) {
    self.label = label
    self.isTestDay = isTestDay
    self.outcome = outcome
  }
}

/// Non-cumulative adjustment (spec §5.7): after `missedDaysTrigger` consecutive missed
/// training days the percent is reduced by `reductionPercentagePoints` - once, never
/// stacked. A test day resets to the base percent; the reduction persists across
/// completed days until a test day. Counting runs over the lift's scheduled training
/// days, so calendar-day gaps are irrelevant. Inactive settings return the base
/// percent unchanged (never-rule: global AND per plan on).
public enum AdjustmentRules {
  /// The percent each day of `liftHistory` was prescribed at, in order.
  public static func adjustedPercent(
    basePercent: Double, settings: AdjustmentSettings, liftHistory: [TrainingDayRecord]
  ) -> [Double] {
    guard settings.isActive else {
      return Array(repeating: basePercent, count: liftHistory.count)
    }
    var consecutiveMissed = 0
    var isReduced = false
    var percents: [Double] = []
    percents.reserveCapacity(liftHistory.count)
    for day in liftHistory {
      // The percent this day is prescribed at follows from the state before its
      // outcome; a test day always runs at the base percent (it is the reset point).
      if day.isTestDay {
        percents.append(basePercent)
      } else {
        percents.append(isReduced ? basePercent - settings.reductionPercentagePoints : basePercent)
      }
      // Update the state with this day's outcome.
      if day.isTestDay {
        consecutiveMissed = 0
        isReduced = false
      } else {
        switch day.outcome {
        case .missed:
          consecutiveMissed += 1
          if consecutiveMissed >= settings.missedDaysTrigger {
            isReduced = true
          }
        case .completed:
          consecutiveMissed = 0
        }
      }
    }
    return percents
  }
}
