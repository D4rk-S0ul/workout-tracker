import Foundation
import WorkoutCore

/// One block as displayed in the shell: consecutive weeks sharing a block label.
struct PlanBlock: Identifiable, Equatable {
  let index: Int
  let name: String
  let weeks: [PlanWeek]

  var id: Int { index }
  var weekNumbers: [Int] { weeks.map(\.number) }
  var rangeText: String {
    guard let first = weeks.first?.number, let last = weeks.last?.number else { return "" }
    return first == last ? "W\(first)" : "W\(first)–\(last)"
  }
}

/// Pure plan-editing operations for the app shell. Blocks are derived from the
/// weeks' block labels (the stored schema already carries them), and every
/// "Add …" action copies the last entered values where the approved layout says so.
enum PlanEditing {
  static func blocks(in plan: Plan) -> [PlanBlock] {
    var result: [PlanBlock] = []
    var currentName: String?
    var currentWeeks: [PlanWeek] = []
    func flush() {
      guard let name = currentName, !currentWeeks.isEmpty else { return }
      result.append(PlanBlock(index: result.count, name: name, weeks: currentWeeks))
      currentWeeks = []
    }
    for week in plan.weeks {
      if week.block == currentName {
        currentWeeks.append(week)
      } else {
        flush()
        currentName = week.block
        currentWeeks = [week]
      }
    }
    flush()
    return result
  }

  static func starterPlan(named name: String) -> Plan {
    let exercise = Exercise(
      lift: "Back Squat",
      sets: [
        SetPrescription(load: .absoluteKg(60), reps: 8, restSeconds: 180),
        SetPrescription(load: .absoluteKg(65), reps: 8, restSeconds: 180),
        SetPrescription(load: .absoluteKg(70), reps: 8, restSeconds: 180),
      ]
    )
    let days = [TrainingDay(name: "Day 1", exercises: [exercise])]
    let weeks = (1...4).map { number in
      PlanWeek(number: number, block: "Hypertrophy", days: days)
    }
    return Plan(name: name, weeks: weeks)
  }

  static func starterExercise() -> Exercise {
    Exercise(
      lift: "Exercise",
      sets: [
        SetPrescription(load: .absoluteKg(20), reps: 8, restSeconds: 180),
        SetPrescription(load: .absoluteKg(20), reps: 8, restSeconds: 180),
        SetPrescription(load: .absoluteKg(20), reps: 8, restSeconds: 180),
      ]
    )
  }

  static func normalizeWeekNumbers(_ plan: inout Plan) {
    for index in plan.weeks.indices {
      plan.weeks[index].number = index + 1
    }
  }

  /// Adds one week to the selected block, copying its last week's days and values.
  static func addWeek(to plan: inout Plan, blockIndex: Int) {
    let allBlocks = blocks(in: plan)
    guard blockIndex >= 0, blockIndex < allBlocks.count else { return }
    let block = allBlocks[blockIndex]
    guard let lastWeek = block.weeks.last else { return }
    var copy = lastWeek
    let insertIndex = (plan.weeks.firstIndex(where: { $0.number == lastWeek.number }) ?? plan.weeks.count - 1) + 1
    copy.number = plan.weeks.count + 1
    plan.weeks.insert(copy, at: insertIndex)
    normalizeWeekNumbers(&plan)
  }

  /// Adds a four-week block (copying the last week's structure) at the end.
  static func addBlock(to plan: inout Plan, named rawName: String) {
    let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
    let existingNames = Set(blocks(in: plan).map(\.name))
    var name = trimmed.isEmpty ? "Block \(blocks(in: plan).count + 1)" : trimmed
    if existingNames.contains(name) {
      var suffix = 2
      while existingNames.contains("\(name) \(suffix)") { suffix += 1 }
      name = "\(name) \(suffix)"
    }
    let templateDays: [TrainingDay]
    if let last = plan.weeks.last, !last.days.isEmpty {
      templateDays = last.days
    } else {
      templateDays = [TrainingDay(name: "Day 1", exercises: [starterExercise()])]
    }
    let start = plan.weeks.count + 1
    for offset in 0..<4 {
      plan.weeks.append(
        PlanWeek(number: start + offset, block: name, days: templateDays)
      )
    }
    normalizeWeekNumbers(&plan)
  }

  /// Adds a day to `week`, reusing the previous day's exercise values.
  static func addDay(to week: inout PlanWeek) {
    let existingNames = Set(week.days.map(\.name))
    var number = week.days.count + 1
    while existingNames.contains("Day \(number)") { number += 1 }
    let exercises: [Exercise]
    if let last = week.days.last, !last.exercises.isEmpty {
      exercises = last.exercises
    } else if let last = week.days.last {
      exercises = []
      _ = last
    } else {
      exercises = [starterExercise()]
    }
    week.days.append(TrainingDay(name: "Day \(number)", exercises: exercises))
  }

  /// Adds an exercise, reusing the last exercise's values (sets, reps, loads, rest).
  static func addExercise(to day: inout TrainingDay) {
    let copy = day.exercises.last ?? starterExercise()
    day.exercises.append(copy)
  }

  /// Adds a set copying the previous set of the exercise.
  static func addSet(to exercise: inout Exercise) {
    if let last = exercise.sets.last {
      exercise.sets.append(last)
    } else {
      exercise.sets.append(
        SetPrescription(load: .absoluteKg(20), reps: 8, restSeconds: 180)
      )
    }
    exercise.setCount = .fixed(exercise.sets.count)
  }

  static func deleteSet(from exercise: inout Exercise, at index: Int) {
    guard exercise.sets.indices.contains(index), exercise.sets.count > 1 else { return }
    exercise.sets.remove(at: index)
    exercise.setCount = .fixed(exercise.sets.count)
  }

  static func updateSet(
    in exercise: inout Exercise,
    at setIndex: Int,
    load: LoadBasis,
    reps: Int,
    restSeconds: Int
  ) {
    guard exercise.sets.indices.contains(setIndex) else { return }
    let safeReps = max(1, reps)
    let safeRest = max(0, restSeconds)
    // One shared rep count per exercise: editing reps updates every set.
    for index in exercise.sets.indices {
      exercise.sets[index].reps = .fixed(safeReps)
    }
    exercise.sets[setIndex].load = load
    exercise.sets[setIndex].restSeconds = .fixed(safeRest)
    exercise.setCount = .fixed(exercise.sets.count)
  }

  static func nextDay(after log: SessionLog?, in plan: Plan) -> (week: PlanWeek, day: TrainingDay)? {
    let weeks = plan.weeks
    guard !weeks.isEmpty else { return nil }
    if let log,
      let weekIndex = weeks.firstIndex(where: { $0.number == log.weekNumber }),
      let dayIndex = weeks[weekIndex].days.firstIndex(where: { $0.name == log.dayName })
    {
      let week = weeks[weekIndex]
      if dayIndex + 1 < week.days.count {
        return (week, week.days[dayIndex + 1])
      }
      var nextWeekIndex = weekIndex + 1
      while nextWeekIndex < weeks.count {
        if let first = weeks[nextWeekIndex].days.first {
          return (weeks[nextWeekIndex], first)
        }
        nextWeekIndex += 1
      }
      // End of the plan: wrap to the first scheduled day.
    }
    for week in weeks {
      if let day = week.days.first { return (week, day) }
    }
    return nil
  }
}
