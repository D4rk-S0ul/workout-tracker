import Foundation

/// Why the progression engine could not produce a prescription. It refuses to
/// invent a block, week or day the rules do not define.
public enum ProgressionError: Error, Equatable, Sendable {
  case unknownBlock(String)
  case unknownWeek(block: String, week: Int)
  case unknownPlanWeek(week: Int)
  case unknownDay(block: String, week: Int, day: String)
}

/// Rest prescribed for one working set. Most blocks use a fixed rest; contrast
/// blocks encode the heavy → explosive → next-complex pauses; a dash on the
/// sheet means no rest field is prescribed; test days carry a range.
public enum ProgressionRest: Equatable, Sendable {
  case seconds(Int)
  case rangeSeconds(ClosedRange<Int>)
  case contrast(heavyToExplosiveSeconds: Int, nextComplexSeconds: Int, complexes: Int)
  case none
}

/// One prescribed working lift for a generated day. Percentages are stored as
/// percentage points of the reference (65 means 65% 1RM), matching LoadBasis.
public struct PrescribedLift: Equatable, Sendable {
  public var name: String
  public var percentOfReference: Double?
  public var sets: Int?
  public var reps: Int?
  public var rest: ProgressionRest
  public var testLabel: String?

  public init(
    name: String,
    percentOfReference: Double? = nil,
    sets: Int? = nil,
    reps: Int? = nil,
    rest: ProgressionRest,
    testLabel: String? = nil
  ) {
    self.name = name
    self.percentOfReference = percentOfReference
    self.sets = sets
    self.reps = reps
    self.rest = rest
    self.testLabel = testLabel
  }
}

/// One generated training day of a plan week.
public struct PrescribedDay: Equatable, Sendable {
  public var week: Int
  public var block: String
  public var weekday: String
  public var isTestDay: Bool
  public var lifts: [PrescribedLift]

  public init(
    week: Int, block: String, weekday: String, isTestDay: Bool,
    lifts: [PrescribedLift]
  ) {
    self.week = week
    self.block = block
    self.weekday = weekday
    self.isTestDay = isTestDay
    self.lifts = lifts
  }
}

/// One generated week: block label plus its scheduled days.
public struct PrescribedWeek: Equatable, Sendable {
  public var number: Int
  public var block: String
  public var days: [PrescribedDay]

  public init(number: Int, block: String, days: [PrescribedDay]) {
    self.number = number
    self.block = block
    self.days = days
  }
}

/// One day lane of a linear block: a weekday slot with its starting
/// percentage, sets, reps and rest. Week over week the block's percentage and
/// rep steps are applied — the same rule produces any lane, not a 42-row table.
public struct ProgressionLane: Equatable, Sendable {
  public var weekday: String
  public var startPercent: Double
  public var sets: Int
  public var startReps: Int
  public var restSeconds: Int

  public init(
    weekday: String, startPercent: Double, sets: Int, startReps: Int, restSeconds: Int
  ) {
    self.weekday = weekday
    self.startPercent = startPercent
    self.sets = sets
    self.startReps = startReps
    self.restSeconds = restSeconds
  }
}

/// Hypertrophie/Maximalkraft-style linear block rule: `weekCount` weeks with a
/// constant percentage-point step per week and a constant rep step per week,
/// applied to every lane. Klimmzug and Bankdrücken both follow the lane.
public struct LinearBlockSpec: Equatable, Sendable {
  public var weekCount: Int
  public var percentStepPerWeek: Double
  public var repsStepPerWeek: Int
  public var lanes: [ProgressionLane]

  public init(
    weekCount: Int, percentStepPerWeek: Double, repsStepPerWeek: Int,
    lanes: [ProgressionLane]
  ) {
    self.weekCount = weekCount
    self.percentStepPerWeek = percentStepPerWeek
    self.repsStepPerWeek = repsStepPerWeek
    self.lanes = lanes
  }

  public static let hypertrophie = LinearBlockSpec(
    weekCount: 4,
    percentStepPerWeek: 5,
    repsStepPerWeek: -2,
    lanes: [
      ProgressionLane(weekday: "Di", startPercent: 65, sets: 4, startReps: 12, restSeconds: 180),
      ProgressionLane(
        weekday: "Do/Fr", startPercent: 65, sets: 4, startReps: 12, restSeconds: 180),
      ProgressionLane(weekday: "So", startPercent: 65, sets: 4, startReps: 12, restSeconds: 180),
    ]
  )

  public static let maximalkraft = LinearBlockSpec(
    weekCount: 4,
    percentStepPerWeek: 1.5,
    repsStepPerWeek: 0,
    lanes: [
      ProgressionLane(weekday: "Di", startPercent: 80, sets: 4, startReps: 6, restSeconds: 180),
      ProgressionLane(
        weekday: "Do/Fr", startPercent: 85, sets: 4, startReps: 4, restSeconds: 180),
      ProgressionLane(
        weekday: "So", startPercent: 91.25, sets: 3, startReps: 2, restSeconds: 180),
    ]
  )
}

/// The rule behind one scheduled block. New block shapes (Taper, Kontrast) add
/// cases here rather than tables of precomputed days.
public enum ProgressionBlockRule: Equatable, Sendable {
  case linear(LinearBlockSpec)

  public var weekCount: Int {
    switch self {
    case .linear(let spec): return spec.weekCount
    }
  }
}

/// A named block positioned at an absolute plan week.
public struct ScheduledBlock: Equatable, Sendable {
  public var name: String
  public var startWeek: Int
  public var rule: ProgressionBlockRule

  public init(name: String, startWeek: Int, rule: ProgressionBlockRule) {
    self.name = name
    self.startWeek = startWeek
    self.rule = rule
  }

  public var weekRange: ClosedRange<Int> {
    startWeek...(startWeek + rule.weekCount - 1)
  }
}

/// Generates week/day prescriptions from block rules. Blocks are looked up by
/// name or absolute week; anything the rules do not define throws a typed error
/// instead of being guessed.
public struct ProgressionEngine: Equatable, Sendable {
  public var blocks: [ScheduledBlock]

  public init(blocks: [ScheduledBlock]) {
    self.blocks = blocks
  }

  /// The reference sheet's weekly schedule (all 14 weeks are filled in as the
  /// Taper/Kontrast phase rules land).
  public static let standard = ProgressionEngine(blocks: [
    ScheduledBlock(
      name: "Hypertrophie", startWeek: 1, rule: .linear(.hypertrophie)),
    ScheduledBlock(
      name: "Maximalkraft", startWeek: 6, rule: .linear(.maximalkraft)),
  ])

  public func week(_ number: Int) throws -> PrescribedWeek {
    guard let block = blocks.first(where: { $0.weekRange.contains(number) }) else {
      throw ProgressionError.unknownPlanWeek(week: number)
    }
    let days = try block.rule.weekdayOrder.map { weekday in
      try day(block: block, week: number, weekday: weekday)
    }
    return PrescribedWeek(number: number, block: block.name, days: days)
  }

  /// All weeks of the scheduled blocks, ordered by week number.
  public func allWeeks() throws -> [PrescribedWeek] {
    let weekNumbers = blocks.flatMap { Array($0.weekRange) }.sorted()
    return try weekNumbers.map { try week($0) }
  }

  public func day(week: Int, weekday: String) throws -> PrescribedDay {
    guard let block = blocks.first(where: { $0.weekRange.contains(week) }) else {
      throw ProgressionError.unknownPlanWeek(week: week)
    }
    return try day(block: block, week: week, weekday: weekday)
  }

  public func day(block name: String, week: Int, weekday: String) throws -> PrescribedDay {
    let namedBlocks = blocks.filter { $0.name == name }
    guard !namedBlocks.isEmpty else {
      throw ProgressionError.unknownBlock(name)
    }
    guard let block = namedBlocks.first(where: { $0.weekRange.contains(week) }) else {
      throw ProgressionError.unknownWeek(block: name, week: week)
    }
    return try day(block: block, week: week, weekday: weekday)
  }

  private func day(block: ScheduledBlock, week: Int, weekday: String) throws -> PrescribedDay {
    switch block.rule {
    case .linear(let spec):
      guard let lane = spec.lanes.first(where: { $0.weekday == weekday }) else {
        throw ProgressionError.unknownDay(block: block.name, week: week, day: weekday)
      }
      let weekIndex = week - block.startWeek
      let percent = lane.startPercent + Double(weekIndex) * spec.percentStepPerWeek
      let reps = lane.startReps + weekIndex * spec.repsStepPerWeek
      let lifts = ["Klimmzug", "Bankdrücken"].map { lift in
        PrescribedLift(
          name: lift,
          percentOfReference: percent,
          sets: lane.sets,
          reps: reps,
          rest: .seconds(lane.restSeconds)
        )
      }
      return PrescribedDay(
        week: week, block: block.name, weekday: weekday, isTestDay: false, lifts: lifts)
    }
  }
}

extension ProgressionBlockRule {
  fileprivate var weekdayOrder: [String] {
    switch self {
    case .linear(let spec): return spec.lanes.map(\.weekday)
    }
  }
}
