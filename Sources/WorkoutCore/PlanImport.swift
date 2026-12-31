import Foundation

/// One range in a plan together with where it lives and its pick state.
public struct PlanRange: Sendable, Equatable {
  public var location: PrescriptionLocation
  public var range: PrescriptionRange

  public init(location: PrescriptionLocation, range: PrescriptionRange) {
    self.location = location
    self.range = range
  }

  public var key: String { location.key }
}

/// Why a shared plan import was refused instead of picking a silent default.
public enum PlanImportError: Error, Equatable {
  case missingPicks([PrescriptionLocation])
  case pickOutOfRange(location: PrescriptionLocation, value: Int, lower: Int, upper: Int)
  case nonIntegerPick(key: String)
  case unknownPick(key: String)
  case malformedPicks
  case noRangeAt(location: PrescriptionLocation)
}

/// Imports a shared plan and requires an explicit in-range pick for every
/// range (spec §5.4, §6.2). Picks are stored on the range and can be changed
/// later within the same bounds.
public enum PlanImporter {
  /// Every range in a plan, in plan traversal order. Covers materialized weeks,
  /// rule-based block base days (without duplicating weeks) and duration ranges.
  public static func ranges(in plan: Plan) -> [PlanRange] {
    var found: [PlanRange] = []
    appendRanges(in: plan.weeks, blockIndex: nil, to: &found)
    if let blocks = plan.blocks {
      for (blockIndex, block) in blocks.enumerated() {
        appendDayRanges(
          block.baseDays, weekIndex: 0, blockIndex: blockIndex, to: &found)
      }
    }
    return found
  }

  private static func appendRanges(
    in weeks: [PlanWeek],
    blockIndex: Int?,
    to found: inout [PlanRange]
  ) {
    for (weekIndex, week) in weeks.enumerated() {
      appendDayRanges(
        week.days, weekIndex: weekIndex, blockIndex: blockIndex, to: &found)
    }
  }

  private static func appendDayRanges(
    _ days: [TrainingDay],
    weekIndex: Int,
    blockIndex: Int?,
    to found: inout [PlanRange]
  ) {
    for (dayIndex, day) in days.enumerated() {
      for (exerciseIndex, exercise) in day.exercises.enumerated() {
        if case .range(let range) = exercise.setCount {
          found.append(
            PlanRange(
              location: PrescriptionLocation(
                weekIndex: weekIndex, dayIndex: dayIndex, exerciseIndex: exerciseIndex,
                setIndex: nil, field: .setCount, blockIndex: blockIndex
              ),
              range: range
            )
          )
        }
        for (setIndex, set) in exercise.sets.enumerated() {
          appendRange(
            set.reps,
            location: PrescriptionLocation(
              weekIndex: weekIndex, dayIndex: dayIndex, exerciseIndex: exerciseIndex,
              setIndex: setIndex, field: .reps, blockIndex: blockIndex
            ),
            to: &found
          )
          appendRange(
            set.restSeconds,
            location: PrescriptionLocation(
              weekIndex: weekIndex, dayIndex: dayIndex, exerciseIndex: exerciseIndex,
              setIndex: setIndex, field: .restSeconds, blockIndex: blockIndex
            ),
            to: &found
          )
          if let duration = set.durationSeconds {
            appendRange(
              duration,
              location: PrescriptionLocation(
                weekIndex: weekIndex, dayIndex: dayIndex, exerciseIndex: exerciseIndex,
                setIndex: setIndex, field: .durationSeconds, blockIndex: blockIndex
              ),
              to: &found
            )
          }
        }
      }
    }
  }

  private static func appendRange(
    _ prescription: IntPrescription,
    location: PrescriptionLocation,
    to found: inout [PlanRange]
  ) {
    guard case .range(let range) = prescription else { return }
    found.append(PlanRange(location: location, range: range))
  }

  /// The plan's stored picks keyed by range identifier; empty when it has no ranges.
  public static func picks(in plan: Plan) -> [String: Int] {
    var stored: [String: Int] = [:]
    for range in ranges(in: plan) {
      if let selected = range.range.selected {
        stored[range.key] = selected
      }
    }
    return stored
  }

  public static func importPlan(
    from sharedPlanData: Data,
    picks: [String: Int]
  ) throws -> Plan {
    let plan = try SharedPlanCodec.decode(sharedPlanData)
    return try apply(picks: picks, to: plan)
  }

  /// Import with picks supplied as a UTF-8 JSON object `{ "<range key>": number }`.
  /// Non-integer JSON values are refused instead of being truncated.
  public static func importPlan(
    from sharedPlanData: Data,
    picksJSON: Data
  ) throws -> Plan {
    let plan = try SharedPlanCodec.decode(sharedPlanData)
    let picks = try decodePicksJSON(picksJSON)
    return try apply(picks: picks, to: plan)
  }

  /// Change an already-stored pick to another value inside the same range.
  public static func setPick(
    in plan: Plan,
    at location: PrescriptionLocation,
    to value: Int
  ) throws -> Plan {
    guard let existing = ranges(in: plan).first(where: { $0.location == location }) else {
      throw PlanImportError.noRangeAt(location: location)
    }
    guard existing.range.contains(value) else {
      throw PlanImportError.pickOutOfRange(
        location: location, value: value,
        lower: existing.range.lower, upper: existing.range.upper
      )
    }
    return try updateRange(in: plan, at: location) { range in
      var updated = range
      updated.selected = value
      return updated
    }
  }

  private static func apply(picks: [String: Int], to plan: Plan) throws -> Plan {
    let allRanges = ranges(in: plan)
    let validKeys = Set(allRanges.map(\.key))
    for key in picks.keys.sorted() where !validKeys.contains(key) {
      throw PlanImportError.unknownPick(key: key)
    }
    let missing = allRanges.filter { picks[$0.key] == nil }.map(\.location)
    guard missing.isEmpty else {
      throw PlanImportError.missingPicks(missing)
    }
    var imported = plan
    for range in allRanges {
      guard let value = picks[range.key] else { continue }
      guard range.range.contains(value) else {
        throw PlanImportError.pickOutOfRange(
          location: range.location, value: value,
          lower: range.range.lower, upper: range.range.upper
        )
      }
      imported = try updateRange(in: imported, at: range.location) { existing in
        var updated = existing
        updated.selected = value
        return updated
      }
    }
    return imported
  }

  private static func decodePicksJSON(_ data: Data) throws -> [String: Int] {
    enum RawPick: Decodable {
      case integer(Int)

      init(from decoder: Decoder) throws {
        let key = decoder.codingPath.last?.stringValue ?? ""
        let container = try decoder.singleValueContainer()
        guard let value = try? container.decode(Int.self) else {
          throw PlanImportError.nonIntegerPick(key: key)
        }
        self = .integer(value)
      }
    }

    do {
      let raw = try JSONDecoder().decode([String: RawPick].self, from: data)
      return raw.mapValues { value in
        switch value {
        case .integer(let integer): return integer
        }
      }
    } catch let error as PlanImportError {
      throw error
    } catch {
      throw PlanImportError.malformedPicks
    }
  }

  private static func updateRange(
    in plan: Plan,
    at location: PrescriptionLocation,
    transform: (PrescriptionRange) throws -> PrescriptionRange
  ) throws -> Plan {
    if let blockIndex = location.blockIndex {
      var updated = plan
      guard var blocks = updated.blocks, blocks.indices.contains(blockIndex),
        blocks[blockIndex].baseDays.indices.contains(location.dayIndex)
      else { throw PlanImportError.noRangeAt(location: location) }
      var day = blocks[blockIndex].baseDays[location.dayIndex]
      try updateExercise(
        in: &day, exerciseIndex: location.exerciseIndex, setIndex: location.setIndex,
        field: location.field, location: location, transform: transform)
      blocks[blockIndex].baseDays[location.dayIndex] = day
      updated.blocks = blocks
      return updated
    }
    guard plan.weeks.indices.contains(location.weekIndex) else {
      throw PlanImportError.noRangeAt(location: location)
    }
    var week = plan.weeks[location.weekIndex]
    guard week.days.indices.contains(location.dayIndex) else {
      throw PlanImportError.noRangeAt(location: location)
    }
    var day = week.days[location.dayIndex]
    try updateExercise(
      in: &day, exerciseIndex: location.exerciseIndex, setIndex: location.setIndex,
      field: location.field, location: location, transform: transform)
    week.days[location.dayIndex] = day
    var updated = plan
    updated.weeks[location.weekIndex] = week
    return updated
  }

  private static func updateExercise(
    in day: inout TrainingDay,
    exerciseIndex: Int,
    setIndex: Int?,
    field: PrescriptionField,
    location: PrescriptionLocation,
    transform: (PrescriptionRange) throws -> PrescriptionRange
  ) throws {
    guard day.exercises.indices.contains(exerciseIndex) else {
      throw PlanImportError.noRangeAt(location: location)
    }
    var exercise = day.exercises[exerciseIndex]
    switch field {
    case .setCount:
      guard case .range(let range) = exercise.setCount else {
        throw PlanImportError.noRangeAt(location: location)
      }
      exercise.setCount = .range(try transform(range))
    case .reps, .restSeconds, .durationSeconds:
      guard let setIndex, exercise.sets.indices.contains(setIndex) else {
        throw PlanImportError.noRangeAt(location: location)
      }
      var set = exercise.sets[setIndex]
      switch field {
      case .reps:
        guard case .range(let range) = set.reps else {
          throw PlanImportError.noRangeAt(location: location)
        }
        set.reps = .range(try transform(range))
      case .restSeconds:
        guard case .range(let range) = set.restSeconds else {
          throw PlanImportError.noRangeAt(location: location)
        }
        set.restSeconds = .range(try transform(range))
      case .durationSeconds:
        guard let duration = set.durationSeconds,
          case .range(let range) = duration
        else { throw PlanImportError.noRangeAt(location: location) }
        set.durationSeconds = .range(try transform(range))
      case .setCount:
        throw PlanImportError.noRangeAt(location: location)
      }
      exercise.sets[setIndex] = set
    }
    day.exercises[exerciseIndex] = exercise
  }
}
