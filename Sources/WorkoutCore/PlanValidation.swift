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
}

/// Validates a plan before it is stored or shared: missing reference value,
/// negative load and empty day are rejected (spec §6.1). Returns every issue
/// found, not just the first.
public enum PlanValidator {
  public static func validate(_ plan: Plan) -> [PlanValidationIssue] {
    var issues: [PlanValidationIssue] = []
    for (weekIndex, week) in plan.weeks.enumerated() {
      for (dayIndex, day) in week.days.enumerated() {
        if day.exercises.isEmpty {
          issues.append(
            .emptyDay(
              dayName: day.name,
              location: DayLocation(weekIndex: weekIndex, dayIndex: dayIndex)
            )
          )
        }
        for (exerciseIndex, exercise) in day.exercises.enumerated() {
          Self.appendInvalidRange(
            exercise.setCount,
            location: PrescriptionLocation(
              weekIndex: weekIndex, dayIndex: dayIndex, exerciseIndex: exerciseIndex,
              setIndex: nil, field: .setCount
            ),
            to: &issues
          )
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
            switch set.load {
            case .absoluteKg(let kg):
              if kg < 0 {
                issues.append(.negativeLoad(location: location, basis: "absoluteKg(\(kg))"))
              }
            case .percentOfReference(let lift, let percent):
              if plan.references[lift] == nil {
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
            case .bodyweight:
              break
            }
          }
        }
      }
    }
    return issues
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
