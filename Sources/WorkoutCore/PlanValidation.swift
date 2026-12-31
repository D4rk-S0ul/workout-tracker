import Foundation

/// Where in a plan a validation issue was found.
public struct SetLocation: Sendable, Equatable {
  public var weekIndex: Int
  public var dayIndex: Int
  public var exerciseIndex: Int
  public var setIndex: Int

  public init(weekIndex: Int, dayIndex: Int, exerciseIndex: Int, setIndex: Int) {
    self.weekIndex = weekIndex
    self.dayIndex = dayIndex
    self.exerciseIndex = exerciseIndex
    self.setIndex = setIndex
  }
}

public struct DayLocation: Sendable, Equatable {
  public var weekIndex: Int
  public var dayIndex: Int

  public init(weekIndex: Int, dayIndex: Int) {
    self.weekIndex = weekIndex
    self.dayIndex = dayIndex
  }
}

/// Why a plan is invalid (spec §6.1): missing reference value, negative load,
/// empty day - each with its location so the UI can show all of them at once.
public enum PlanValidationIssue: Error, Equatable {
  case missingReference(lift: String, location: SetLocation)
  case negativeLoad(location: SetLocation, basis: String)
  case emptyDay(dayName: String, location: DayLocation)
  case invalidRange(location: PrescriptionLocation, lower: Int, upper: Int)
  case invalidWeekCount(block: String, count: Int)
  case invalidOverrideWeek(block: String, offset: Int)
  case unknownOverrideExercise(block: String, lift: String)
  case unknownGroupingExercise(dayName: String, lift: String)
  case invalidContrastPair(dayName: String, memberCount: Int)
  case invalidGroupingPause(dayName: String, seconds: Int)
  case missingVariantReference(lift: String, referenceKey: String)
  case invalidDuration(lift: String, location: SetLocation)
  case negativeDuration(location: PrescriptionLocation, seconds: Int)
  case invalidRIR(lift: String, location: SetLocation, value: Int)
  case invalidCountdown(lift: String, seconds: Int)
}

/// Validates a plan before it is stored or shared: missing reference value,
/// negative load, empty day and the richer block/exercise/grouping fields are
/// rejected (spec §6.1). Returns every issue found, not just the first.
public enum PlanValidator {
  public static func validate(_ plan: Plan) -> [PlanValidationIssue] {
    var issues: [PlanValidationIssue] = []
    validateBlocks(plan, issues: &issues)
    let weeks = PlanProgression.resolvedWeeks(of: plan)
    for (weekIndex, week) in weeks.enumerated() {
      for (dayIndex, day) in week.days.enumerated() {
        if day.exercises.isEmpty {
          issues.append(
            .emptyDay(
              dayName: day.name,
              location: DayLocation(weekIndex: weekIndex, dayIndex: dayIndex)
            )
          )
        }
        validateGroups(day, issues: &issues)
        for (exerciseIndex, exercise) in day.exercises.enumerated() {
          Self.appendInvalidRange(
            exercise.setCount,
            location: PrescriptionLocation(
              weekIndex: weekIndex, dayIndex: dayIndex, exerciseIndex: exerciseIndex,
              setIndex: nil, field: .setCount
            ),
            to: &issues
          )
          if let intervalPause = exercise.intervalPauseSeconds {
            if case .fixed(let seconds) = intervalPause, seconds < 0 {
              issues.append(.invalidCountdown(lift: exercise.lift, seconds: seconds))
            }
            Self.appendInvalidRange(
              intervalPause,
              location: PrescriptionLocation(
                weekIndex: weekIndex, dayIndex: dayIndex, exerciseIndex: exerciseIndex,
                setIndex: nil, field: .durationSeconds
              ),
              to: &issues
            )
          }
          if let countdown = exercise.preStartCountdownSeconds, countdown < 0 {
            issues.append(.invalidCountdown(lift: exercise.lift, seconds: countdown))
          }
          for variant in exercise.variants {
            if plan.referenceKg(for: variant.referenceKey) == nil {
              issues.append(
                .missingVariantReference(
                  lift: exercise.lift, referenceKey: variant.referenceKey))
            }
          }
          for (setIndex, set) in exercise.sets.enumerated() {
            let location = SetLocation(
              weekIndex: weekIndex, dayIndex: dayIndex,
              exerciseIndex: exerciseIndex, setIndex: setIndex
            )
            Self.appendInvalidRange(
              set.reps,
              location: PrescriptionLocation(
                weekIndex: weekIndex, dayIndex: dayIndex, exerciseIndex: exerciseIndex,
                setIndex: setIndex, field: .reps
              ),
              to: &issues
            )
            Self.appendInvalidRange(
              set.restSeconds,
              location: PrescriptionLocation(
                weekIndex: weekIndex, dayIndex: dayIndex, exerciseIndex: exerciseIndex,
                setIndex: setIndex, field: .restSeconds
              ),
              to: &issues
            )
            if let duration = set.durationSeconds {
              Self.appendInvalidRange(
                duration,
                location: PrescriptionLocation(
                  weekIndex: weekIndex, dayIndex: dayIndex, exerciseIndex: exerciseIndex,
                  setIndex: setIndex, field: .durationSeconds
                ),
                to: &issues
              )
              if case .fixed(let seconds) = duration, seconds <= 0 {
                issues.append(
                  .negativeDuration(
                    location: PrescriptionLocation(
                      weekIndex: weekIndex, dayIndex: dayIndex, exerciseIndex: exerciseIndex,
                      setIndex: setIndex, field: .durationSeconds),
                    seconds: seconds))
              }
            } else if exercise.kind == .timedHold || exercise.kind == .timedIntervals {
              issues.append(.invalidDuration(lift: exercise.lift, location: location))
            }
            if let rir = set.targetRIR, rir < 0 || rir > 10 {
              issues.append(
                .invalidRIR(lift: exercise.lift, location: location, value: rir))
            }
            switch set.load {
            case .absoluteKg(let kg):
              if kg < 0 {
                issues.append(.negativeLoad(location: location, basis: "absoluteKg(\(kg))"))
              }
            case .percentOfReference(let lift, let percent):
              if plan.referenceKg(for: lift) == nil {
                issues.append(.missingReference(lift: lift, location: location))
              }
              if percent < 0 {
                issues.append(
                  .negativeLoad(
                    location: location, basis: "percentOfReference(\(lift), \(percent))"
                  )
                )
              }
            case .percentOfTotalLoad(let percent):
              if percent < 0 {
                issues.append(
                  .negativeLoad(location: location, basis: "percentOfTotalLoad(\(percent))")
                )
              }
            case .bodyweight, .bodyweightPlusAdded:
              break
            }
          }
        }
      }
    }
    return issues
  }

  private static func validateBlocks(
    _ plan: Plan, issues: inout [PlanValidationIssue]
  ) {
    guard let blocks = plan.blocks else { return }
    for block in blocks {
      if block.weekCount <= 0 {
        issues.append(.invalidWeekCount(block: block.name, count: block.weekCount))
      }
      let liftsByDay = block.baseDays.map { day in
        (day.name, Set(day.exercises.map(\.lift)))
      }
      for override in block.progression.weekOverrides {
        if override.weekOffset < 0 || override.weekOffset >= block.weekCount {
          issues.append(.invalidOverrideWeek(block: block.name, offset: override.weekOffset))
        }
        for exerciseOverride in override.exerciseOverrides {
          let matches = liftsByDay.contains { dayName, lifts in
            (exerciseOverride.dayName == nil || exerciseOverride.dayName == dayName)
              && lifts.contains(exerciseOverride.lift)
          }
          if !matches {
            issues.append(
              .unknownOverrideExercise(block: block.name, lift: exerciseOverride.lift))
          }
          if let setCount = exerciseOverride.setCount, setCount < 1 {
            issues.append(.invalidOverrideWeek(block: block.name, offset: override.weekOffset))
          }
          if let rir = exerciseOverride.targetRIR, rir < 0 || rir > 10 {
            issues.append(
              .invalidOverrideWeek(block: block.name, offset: override.weekOffset))
          }
          for setOverride in exerciseOverride.setOverrides {
            if setOverride.setIndex < 0
              || (exerciseOverride.setCount != nil
                && setOverride.setIndex >= (exerciseOverride.setCount ?? 0))
            {
              issues.append(
                .invalidOverrideWeek(block: block.name, offset: override.weekOffset))
            }
            if let rir = setOverride.targetRIR, rir < 0 || rir > 10 {
              issues.append(
                .invalidOverrideWeek(block: block.name, offset: override.weekOffset))
            }
          }
        }
      }
    }
  }

  private static func validateGroups(
    _ day: TrainingDay, issues: inout [PlanValidationIssue]
  ) {
    let names = Set(day.exercises.map(\.lift))
    for group in day.groups {
      if group.kind == .contrastPair && group.exerciseNames.count != 2 {
        issues.append(
          .invalidContrastPair(dayName: day.name, memberCount: group.exerciseNames.count))
      }
      if let pause = group.intraPairPauseSeconds, pause < 0 {
        issues.append(.invalidGroupingPause(dayName: day.name, seconds: pause))
      }
      for name in group.exerciseNames where !names.contains(name) {
        issues.append(.unknownGroupingExercise(dayName: day.name, lift: name))
      }
    }
  }

  private static func appendInvalidRange(
    _ prescription: IntPrescription,
    location: PrescriptionLocation,
    to issues: inout [PlanValidationIssue]
  ) {
    guard case .range(let range) = prescription, !range.isValid else { return }
    issues.append(
      .invalidRange(location: location, lower: range.lower, upper: range.upper)
    )
  }
}
