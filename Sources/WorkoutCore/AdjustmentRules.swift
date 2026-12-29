import Foundation

/// Whether and how the adjustment rule applies (spec §5.7). Never-rule: the rule is
/// active only when on globally AND per plan; the reduction amount is user-configurable.
public struct AdjustmentSettings: Codable, Sendable, Equatable {
  public var isEnabledGlobally: Bool
  public var isEnabledPerPlan: Bool
  /// Percentage points subtracted once the trigger fires (default 5, user-configurable).
  public var reductionPercentagePoints: Double
  /// Consecutive missed training days that fire the reduction (spec: 2).
  public var missedDaysTrigger: Int

  public init(
    isEnabledGlobally: Bool = false,
    isEnabledPerPlan: Bool = false,
    reductionPercentagePoints: Double = 5.0,
    missedDaysTrigger: Int = 2
  ) {
    self.isEnabledGlobally = isEnabledGlobally
    self.isEnabledPerPlan = isEnabledPerPlan
    self.reductionPercentagePoints = reductionPercentagePoints
    self.missedDaysTrigger = missedDaysTrigger
  }

  /// Active only when on globally AND per plan (never-rule).
  public var isActive: Bool { isEnabledGlobally && isEnabledPerPlan }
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
