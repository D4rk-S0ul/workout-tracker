import Foundation

/// A generated lift after the adjustment rule and kg resolution.
public struct AdjustedLiftTarget: Equatable, Sendable {
  public var lift: String
  public var basePercent: Double
  public var adjustedPercent: Double
  public var kg: Double

  public init(lift: String, basePercent: Double, adjustedPercent: Double, kg: Double) {
    self.lift = lift
    self.basePercent = basePercent
    self.adjustedPercent = adjustedPercent
    self.kg = kg
  }
}

/// Why the adjustment rule could not be composed with a generated load.
public enum ProgressionAdjustmentError: Error, Equatable, Sendable {
  case emptyHistory(lift: String)
}

extension ProgressionLoadResolver {
  /// Apply the adjustment rule to a generated lift's base percent before kg
  /// resolution. `liftHistory` is the lift's scheduled training-day history
  /// including the target day as its last record; a test-day record resets the
  /// adjustment state (spec §5.7, sheet columns AD/AE).
  public static func resolveAdjustedLift(
    _ lift: PrescribedLift,
    week: Int,
    weekday: String,
    references: ConfirmedReferenceSet,
    settings: AdjustmentSettings,
    liftHistory: [TrainingDayRecord],
    roundingStepKg: Double = 0.5
  ) throws -> AdjustedLiftTarget {
    let snapshot = try references.snapshot(forWeek: week)
    guard lift.testLabel == nil, let basePercent = lift.percentOfReference else {
      throw ProgressionLoadError.unresolvedLiftLoad(
        lift: lift.name, week: week, day: weekday)
    }
    guard !liftHistory.isEmpty else {
      throw ProgressionAdjustmentError.emptyHistory(lift: lift.name)
    }
    let percents = AdjustmentRules.adjustedPercent(
      basePercent: basePercent, settings: settings, liftHistory: liftHistory)
    let adjustedPercent = percents[percents.count - 1]
    let kg = try resolveLiftKg(
      lift: lift.name, percent: adjustedPercent, week: week, snapshot: snapshot,
      roundingStepKg: roundingStepKg)
    return AdjustedLiftTarget(
      lift: lift.name, basePercent: basePercent, adjustedPercent: adjustedPercent, kg: kg)
  }
}
