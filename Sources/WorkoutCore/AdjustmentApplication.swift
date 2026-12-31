import Foundation

/// A scheduled plan day whose percent-based targets are reduced by the
/// adjustment rule, for marking in the plan and log UI (spec §5.7).
public struct AdjustedPlanDay: Sendable, Equatable {
  public var weekNumber: Int
  public var dayName: String
  public var adjustedLifts: [String]

  public init(weekNumber: Int, dayName: String, adjustedLifts: [String]) {
    self.weekNumber = weekNumber
    self.dayName = dayName
    self.adjustedLifts = adjustedLifts
  }
}

/// Applies the v1 adjustment rule to ordinary logged plan sessions (spec §5.7):
/// tracked per lift on scheduled training days, requires set 1 to reach both
/// target reps and target weight, is non-cumulative, resets on test days and
/// is active only when enabled globally, per plan settings and by the plan.
public enum AdjustmentApplication {
  public struct AdjustedBasis: Sendable, Equatable {
    public var basis: LoadBasis
    public var snapshot: AdjustmentApplicationSnapshot

    public init(basis: LoadBasis, snapshot: AdjustmentApplicationSnapshot) {
      self.basis = basis
      self.snapshot = snapshot
    }
  }

  /// Effective activation: global setting AND per-plan setting AND plan flag.
  public static func isActive(settings: AdjustmentSettings, plan: Plan) -> Bool {
    settings.isEnabledGlobally && settings.isEnabledPerPlan && plan.adjustmentRuleEnabled
  }

  /// Effective settings for one plan (never-rule: global AND per plan).
  public static func effectiveSettings(
    _ settings: AdjustmentSettings, plan: Plan
  ) -> AdjustmentSettings {
    var result = settings
    result.isEnabledPerPlan = settings.isEnabledPerPlan && plan.adjustmentRuleEnabled
    return result
  }

  /// Derive one lift's scheduled training-day history up to and including the
  /// target day from stored logs. Days without a logged entry are skipped so
  /// they neither count as misses nor break a miss streak.
  public static func liftHistory(
    lift: String,
    plan: Plan,
    targetWeekNumber: Int,
    targetDayName: String,
    logs: [SessionLog]
  ) -> [TrainingDayRecord] {
    let weeks = PlanProgression.resolvedWeeks(of: plan)
    var records: [TrainingDayRecord] = []
    var reachedTarget = false
    for week in weeks {
      for day in week.days {
        let isTarget = week.number == targetWeekNumber && day.name == targetDayName
        let containsLift = day.exercises.contains { $0.lift == lift }
        guard containsLift else {
          if isTarget { reachedTarget = true }
          continue
        }
        if isTarget {
          records.append(
            TrainingDayRecord(
              label: "W\(week.number) \(day.name)", isTestDay: day.isTestDay,
              outcome: .completed))
          reachedTarget = true
          break
        }
        guard week.number < targetWeekNumber
          || (week.number == targetWeekNumber && dayBefore(day.name, targetDayName, in: week))
        else { continue }
        let log = matchingLog(week: week.number, day: day.name, lift: lift, logs: logs)
        if day.isTestDay {
          // A test day resets adjustment state regardless of its outcome, even
          // when it has not been logged yet (it still lies before the target).
          let testOutcome = log.map { outcome(for: day, log: $0, lift: lift) } ?? .completed
          records.append(
            TrainingDayRecord(
              label: "W\(week.number) \(day.name)", isTestDay: true,
              outcome: testOutcome))
        } else if let log, let outcome = outcomeIfLogged(day: day, log: log, lift: lift) {
          records.append(
            TrainingDayRecord(
              label: "W\(week.number) \(day.name)", isTestDay: false, outcome: outcome))
        }
      }
      if reachedTarget { break }
    }
    return records
  }

  /// The adjusted load basis and snapshot for one set, or nil when the rule is
  /// inactive or the target is not reduced.
  public static func adjustmentForSet(
    lift: String,
    basis: LoadBasis,
    plan: Plan,
    weekNumber: Int,
    dayName: String,
    logs: [SessionLog],
    settings: AdjustmentSettings,
    planAdjustmentEnabled: Bool
  ) -> AdjustedBasis? {
    var effective = settings
    effective.isEnabledPerPlan = settings.isEnabledPerPlan && planAdjustmentEnabled
    guard effective.isActive else { return nil }
    let basePercent: Double
    switch basis {
    case .percentOfReference(_, let percent), .percentOfTotalLoad(let percent):
      basePercent = percent
    case .absoluteKg, .bodyweight, .bodyweightPlusAdded:
      return nil
    }
    let history = liftHistory(
      lift: lift, plan: plan, targetWeekNumber: weekNumber, targetDayName: dayName,
      logs: logs)
    guard !history.isEmpty else { return nil }
    let percents = AdjustmentRules.adjustedPercent(
      basePercent: basePercent, settings: effective, liftHistory: history)
    guard let adjusted = percents.last else { return nil }
    let reduction = roundTiny(basePercent - adjusted)
    guard reduction > 0.0000001 else { return nil }
    let adjustedBasis: LoadBasis
    let finalPercent = roundTiny(adjusted)
    switch basis {
    case .percentOfReference(let referenceLift, _):
      adjustedBasis = .percentOfReference(lift: referenceLift, percent: finalPercent)
    case .percentOfTotalLoad:
      adjustedBasis = .percentOfTotalLoad(percent: finalPercent)
    default:
      return nil
    }
    return AdjustedBasis(
      basis: adjustedBasis,
      snapshot: AdjustmentApplicationSnapshot(
        basePercent: basePercent,
        adjustedPercent: finalPercent,
        reductionPercentagePoints: reduction))
  }

  /// Scheduled plan days that would currently be reduced, for visible marking
  /// in the plan (spec §5.7).
  public static func adjustedDays(
    in plan: Plan,
    logs: [SessionLog],
    settings: AdjustmentSettings
  ) -> [AdjustedPlanDay] {
    guard isActive(settings: settings, plan: plan) else { return [] }
    var result: [AdjustedPlanDay] = []
    for week in PlanProgression.resolvedWeeks(of: plan) {
      for day in week.days {
        var adjustedLifts: [String] = []
        for exercise in day.exercises {
          for set in exercise.sets {
            if adjustmentForSet(
              lift: exercise.lift, basis: set.load, plan: plan,
              weekNumber: week.number, dayName: day.name, logs: logs,
              settings: settings, planAdjustmentEnabled: plan.adjustmentRuleEnabled) != nil
            {
              if !adjustedLifts.contains(exercise.lift) { adjustedLifts.append(exercise.lift) }
              break
            }
          }
        }
        if !adjustedLifts.isEmpty {
          result.append(
            AdjustedPlanDay(
              weekNumber: week.number, dayName: day.name, adjustedLifts: adjustedLifts))
        }
      }
    }
    return result
  }

  private static func roundTiny(_ value: Double) -> Double {
    (value * 1_000_000).rounded() / 1_000_000
  }

  private static func dayBefore(
    _ dayName: String, _ targetDayName: String, in week: PlanWeek
  ) -> Bool {
    guard let dayIndex = week.days.firstIndex(where: { $0.name == dayName }),
      let targetIndex = week.days.firstIndex(where: { $0.name == targetDayName })
    else { return false }
    return dayIndex < targetIndex
  }

  /// The latest attempt for a scheduled day that already has a recorded or
  /// completed outcome. When a day was repeated, the newer attempt wins and
  /// the older attempt remains history without being counted twice.
  private static func matchingLog(
    week: Int, day: String, lift: String, logs: [SessionLog]
  ) -> SessionLog? {
    let matching = logs
      .filter { $0.weekNumber == week && $0.dayName == day }
      .sorted { lhs, rhs in
        let left = lhs.completedAt ?? lhs.startedAt
        let right = rhs.completedAt ?? rhs.startedAt
        if left != right { return left < right }
        return lhs.startedAt < rhs.startedAt
      }
    return matching.last { log in
      guard let exercise = log.exercises.first(where: { $0.lift == lift }),
        let first = exercise.sets.first
      else { return false }
      return log.completedAt != nil || first.isRecorded
    }
  }

  private static func outcome(
    for day: TrainingDay, log: SessionLog, lift: String
  ) -> TrainingDayOutcome {
    outcomeIfLogged(day: day, log: log, lift: lift) ?? .completed
  }

  private static func outcomeIfLogged(
    day: TrainingDay, log: SessionLog, lift: String
  ) -> TrainingDayOutcome? {
    guard let exercise = log.exercises.first(where: { $0.lift == lift }),
      let first = exercise.sets.first
    else { return nil }
    // An in-progress log without any recorded marker is not an outcome yet.
    if log.completedAt == nil && !first.isRecorded { return nil }
    if first.isSkipped { return .missed }
    let actualReps = first.actualReps ?? first.targetReps
    let actualKg = first.actualKg ?? first.targetKg
    if actualReps >= first.targetReps && actualKg >= first.targetKg {
      return .completed
    }
    return .missed
  }
}

extension Plan {
  /// Convenience for UI marking: scheduled days with an active adjustment.
  public func adjustedDays(
    logs: [SessionLog], settings: AdjustmentSettings
  ) -> [AdjustedPlanDay] {
    AdjustmentApplication.adjustedDays(in: self, logs: logs, settings: settings)
  }
}
