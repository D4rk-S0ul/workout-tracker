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
    makePlan(
      named: name, exercises: ["Back Squat"], blocks: 1, weeksPerBlock: 4, daysPerWeek: 1)
  }

  /// Low-click plan creation: asks for exercise names plus block, week and
  /// days-per-week counts and expands them into a complete editable plan.
  static func makePlan(
    named rawName: String,
    exercises rawExercises: [String],
    blocks: Int,
    weeksPerBlock: Int,
    daysPerWeek: Int
  ) -> Plan {
    let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
    let exerciseNames = rawExercises
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
    let names = exerciseNames.isEmpty ? ["Exercise"] : exerciseNames
    let safeBlocks = max(1, blocks)
    let safeWeeks = max(1, weeksPerBlock)
    let safeDays = max(1, daysPerWeek)

    var references: [String: Double] = [:]
    let exercises = names.map { lift -> Exercise in
      references[lift] = 100
      var exercise = Exercise(
        lift: lift,
        sets: (0..<3).map { _ in
          SetPrescription(
            load: .percentOfReference(lift: lift, percent: 70),
            reps: 8,
            restSeconds: 180
          )
        }
      )
      exercise.restSeconds = .fixed(180)
      return exercise
    }
    let days = (1...safeDays).map { dayNumber in
      TrainingDay(name: "Day \(dayNumber)", exercises: exercises)
    }
    var weeks: [PlanWeek] = []
    var weekNumber = 1
    for blockIndex in 1...safeBlocks {
      let blockName = "Block \(blockIndex)"
      for _ in 0..<safeWeeks {
        weeks.append(PlanWeek(number: weekNumber, block: blockName, days: days))
        weekNumber += 1
      }
    }
    return Plan(name: name.isEmpty ? "Plan" : name, references: references, weeks: weeks)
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

  /// Updates one set's load and reps. Reps are editable per set and never
  /// overwrite the other sets' reps.
  static func updateSet(
    in exercise: inout Exercise,
    at setIndex: Int,
    load: LoadBasis,
    reps: Int
  ) {
    guard exercise.sets.indices.contains(setIndex) else { return }
    exercise.sets[setIndex].load = load
    exercise.sets[setIndex].reps = .fixed(max(1, reps))
    exercise.setCount = .fixed(exercise.sets.count)
  }

  /// Legacy signature kept for callers that still pass rest: rest is now an
  /// exercise-level setting, so this applies it to the whole exercise.
  static func updateSet(
    in exercise: inout Exercise,
    at setIndex: Int,
    load: LoadBasis,
    reps: Int,
    restSeconds: Int
  ) {
    updateSet(in: &exercise, at: setIndex, load: load, reps: reps)
    setRest(seconds: restSeconds, in: &exercise)
  }

  /// Rest is per exercise: sets the exercise-level rest and keeps legacy set
  /// rest fields in sync for validation/import compatibility.
  static func setRest(seconds: Int, in exercise: inout Exercise) {
    let safeRest: IntPrescription = .fixed(max(0, seconds))
    exercise.restSeconds = safeRest
    for index in exercise.sets.indices {
      exercise.sets[index].restSeconds = safeRest
    }
  }

  static func setWeightStep(kg: Double, in exercise: inout Exercise) {
    let step = kg > 0 ? kg : 0.5
    exercise.weightStepKg = step
  }

  /// Ensures an exercise has a positive 1RM reference entry when the user edits
  /// it as a percentage of 1RM.
  static func setReference(in plan: inout Plan, for lift: String, kg: Double) {
    let trimmed = lift.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    plan.references[trimmed] = max(0, kg)
  }

  static func renamePlan(_ plan: inout Plan, to rawName: String) {
    let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { return }
    plan.name = name
  }

  /// Renames one exercise occurrence, moves its percent-of-1RM bases to the new
  /// lift name and carries the reference when no other exercise uses the old name.
  static func renameExercise(
    in plan: inout Plan,
    weekNumber: Int,
    dayName: String,
    exerciseIndex: Int,
    to rawName: String
  ) {
    let newName = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !newName.isEmpty,
      let weekIndex = plan.weeks.firstIndex(where: { $0.number == weekNumber }),
      let dayIndex = plan.weeks[weekIndex].days.firstIndex(where: { $0.name == dayName }),
      plan.weeks[weekIndex].days[dayIndex].exercises.indices.contains(exerciseIndex)
    else { return }
    let oldName = plan.weeks[weekIndex].days[dayIndex].exercises[exerciseIndex].lift
    guard oldName != newName else { return }
    var exercise = plan.weeks[weekIndex].days[dayIndex].exercises[exerciseIndex]
    exercise.lift = newName
    for index in exercise.sets.indices {
      if case .percentOfReference(let lift, let percent) = exercise.sets[index].load,
        lift == oldName
      {
        exercise.sets[index].load = .percentOfReference(lift: newName, percent: percent)
      }
    }
    plan.weeks[weekIndex].days[dayIndex].exercises[exerciseIndex] = exercise
    let oldStillUsed = plan.weeks.contains { week in
      week.days.contains { day in
        day.exercises.contains { $0.lift == oldName }
      }
    }
    if plan.references[newName] == nil, let oldReference = plan.references[oldName] {
      plan.references[newName] = oldReference
    }
    if !oldStillUsed {
      plan.references.removeValue(forKey: oldName)
    }
  }

  static func renameBlock(in plan: inout Plan, blockIndex: Int, to rawName: String) {
    let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    let allBlocks = blocks(in: plan)
    guard allBlocks.indices.contains(blockIndex) else { return }
    let weekNumbers = Set(allBlocks[blockIndex].weeks.map(\.number))
    for index in plan.weeks.indices where weekNumbers.contains(plan.weeks[index].number) {
      plan.weeks[index].block = trimmed
    }
  }

  static func deleteBlock(in plan: inout Plan, blockIndex: Int) {
    let allBlocks = blocks(in: plan)
    guard allBlocks.indices.contains(blockIndex) else { return }
    let weekNumbers = Set(allBlocks[blockIndex].weeks.map(\.number))
    plan.weeks.removeAll { weekNumbers.contains($0.number) }
    normalizeWeekNumbers(&plan)
  }

  static func deleteWeek(in plan: inout Plan, weekNumber: Int) {
    guard let index = plan.weeks.firstIndex(where: { $0.number == weekNumber }) else { return }
    plan.weeks.remove(at: index)
    normalizeWeekNumbers(&plan)
  }

  static func deleteDay(
    in plan: inout Plan, weekNumber: Int, dayName: String
  ) {
    guard let weekIndex = plan.weeks.firstIndex(where: { $0.number == weekNumber }),
      let dayIndex = plan.weeks[weekIndex].days.firstIndex(where: { $0.name == dayName })
    else { return }
    plan.weeks[weekIndex].days.remove(at: dayIndex)
  }

  static func nextDay(after log: SessionLog?, in plan: Plan) -> (week: PlanWeek, day: TrainingDay)? {
    let weeks = plan.weeks
    guard !weeks.isEmpty else { return nil }
    var positions: [(weekIndex: Int, dayIndex: Int)] = []
    for (weekIndex, week) in weeks.enumerated() {
      for dayIndex in week.days.indices {
        positions.append((weekIndex, dayIndex))
      }
    }
    guard !positions.isEmpty else { return nil }

    var startIndex = 0
    if let log,
      let positionIndex = positions.firstIndex(where: {
        weeks[$0.weekIndex].number == log.weekNumber
          && weeks[$0.weekIndex].days[$0.dayIndex].name == log.dayName
      })
    {
      startIndex = (positionIndex + 1) % positions.count
    }
    for offset in 0..<positions.count {
      let position = positions[(startIndex + offset) % positions.count]
      let week = weeks[position.weekIndex]
      let day = week.days[position.dayIndex]
      if PlanCycle.isStartTestSatisfied(
        weekNumber: week.number, dayName: day.name, in: plan)
      {
        continue
      }
      return (week, day)
    }
    return nil
  }
}
