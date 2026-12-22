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

/// The explosive half of a contrast pair (heavy set → pause → explosive set).
public struct ContrastExplosive: Equatable, Sendable {
  public var name: String
  public var reps: Int
  /// For Power Slaps: reps per hand (2 je Hand); nil for bodyweight plyos.
  public var repsPerHand: Int?

  public init(name: String, reps: Int, repsPerHand: Int? = nil) {
    self.name = name
    self.reps = reps
    self.repsPerHand = repsPerHand
  }

  /// The sheet's notation, e.g. `Power Slaps × 4 (2 je Hand)`.
  public var label: String {
    let base = "\(name) × \(reps)"
    if let repsPerHand { return "\(base) (\(repsPerHand) je Hand)" }
    return base
  }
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
  public var contrast: ContrastExplosive?

  public init(
    name: String,
    percentOfReference: Double? = nil,
    sets: Int? = nil,
    reps: Int? = nil,
    rest: ProgressionRest,
    testLabel: String? = nil,
    contrast: ContrastExplosive? = nil
  ) {
    self.name = name
    self.percentOfReference = percentOfReference
    self.sets = sets
    self.reps = reps
    self.rest = rest
    self.testLabel = testLabel
    self.contrast = contrast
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

/// One day of a Taper week: either a low-volume working day or the end-of-week
/// test day (whose working loads stay unresolved).
public enum TaperDayPrescription: Equatable, Sendable {
  case working(percent: Double, sets: Int, reps: Int, restSeconds: Int)
  case test(label: String, restSecondsRange: ClosedRange<Int>)
}

public struct TaperLane: Equatable, Sendable {
  public var weekday: String
  public var prescription: TaperDayPrescription

  public init(weekday: String, prescription: TaperDayPrescription) {
    self.weekday = weekday
    self.prescription = prescription
  }
}

/// One-week taper block: low volume at high intensity, ending in a test day
/// (spec §5.6 / sheet Taper weeks 5, 10, 14).
public struct TaperBlockSpec: Equatable, Sendable {
  public var lanes: [TaperLane]

  public init(lanes: [TaperLane]) {
    self.lanes = lanes
  }

  public static let week5 = TaperBlockSpec(lanes: [
    TaperLane(
      weekday: "Di",
      prescription: .working(percent: 76, sets: 2, reps: 5, restSeconds: 180)),
    TaperLane(
      weekday: "Do/Fr",
      prescription: .working(percent: 80, sets: 2, reps: 3, restSeconds: 180)),
    TaperLane(
      weekday: "So",
      prescription: .test(label: "3RM-Test → 1RM", restSecondsRange: 180...300)),
  ])

  public static let week10 = TaperBlockSpec(lanes: [
    TaperLane(
      weekday: "Di",
      prescription: .working(percent: 87.5, sets: 2, reps: 2, restSeconds: 180)),
    TaperLane(
      weekday: "Do/Fr",
      prescription: .working(percent: 92.5, sets: 2, reps: 1, restSeconds: 180)),
    TaperLane(
      weekday: "So",
      prescription: .test(label: "3RM-Test → 1RM", restSecondsRange: 180...300)),
  ])

  public static let week14 = TaperBlockSpec(lanes: [
    TaperLane(
      weekday: "Di",
      prescription: .working(percent: 85, sets: 2, reps: 2, restSeconds: 180)),
    TaperLane(
      weekday: "Do/Fr",
      prescription: .working(percent: 80, sets: 2, reps: 1, restSeconds: 180)),
    TaperLane(
      weekday: "So",
      prescription: .test(label: "1RM-Test → 1RM", restSecondsRange: 180...300)),
  ])
}

/// One lift lane of a Kontrast training day: heavy working set followed by an
/// explosive set.
public struct ContrastLiftRule: Equatable, Sendable {
  public var lift: String
  public var percent: Double
  public var sets: Int
  public var reps: Int
  public var explosive: ContrastExplosive

  public init(
    lift: String, percent: Double, sets: Int, reps: Int, explosive: ContrastExplosive
  ) {
    self.lift = lift
    self.percent = percent
    self.sets = sets
    self.reps = reps
    self.explosive = explosive
  }
}

public struct ContrastLane: Equatable, Sendable {
  public var weekday: String
  public var lifts: [ContrastLiftRule]

  public init(weekday: String, lifts: [ContrastLiftRule]) {
    self.weekday = weekday
    self.lifts = lifts
  }
}

/// Kontrast block rule: same weekly contrast pairs for each week of the block
/// (weeks 11–13 on the sheet).
public struct ContrastBlockSpec: Equatable, Sendable {
  public var weekCount: Int
  public var heavyToExplosiveSeconds: Int
  public var nextComplexSeconds: Int
  public var complexes: Int
  public var lanes: [ContrastLane]

  public init(
    weekCount: Int, heavyToExplosiveSeconds: Int, nextComplexSeconds: Int,
    complexes: Int, lanes: [ContrastLane]
  ) {
    self.weekCount = weekCount
    self.heavyToExplosiveSeconds = heavyToExplosiveSeconds
    self.nextComplexSeconds = nextComplexSeconds
    self.complexes = complexes
    self.lanes = lanes
  }

  public static let standard = ContrastBlockSpec(
    weekCount: 3,
    heavyToExplosiveSeconds: 240,
    nextComplexSeconds: 180,
    complexes: 3,
    lanes: [
      ContrastLane(
        weekday: "Di",
        lifts: [
          ContrastLiftRule(
            lift: "Klimmzug", percent: 87.5, sets: 3, reps: 3,
            explosive: ContrastExplosive(name: "Power Slaps", reps: 4, repsPerHand: 2)),
          ContrastLiftRule(
            lift: "Bankdrücken", percent: 80, sets: 3, reps: 4,
            explosive: ContrastExplosive(name: "Plyo-Liegestütz", reps: 4)),
        ]),
      ContrastLane(
        weekday: "Do/Fr",
        lifts: [
          ContrastLiftRule(
            lift: "Klimmzug", percent: 87.5, sets: 3, reps: 3,
            explosive: ContrastExplosive(name: "Power Slaps", reps: 4, repsPerHand: 2)),
          ContrastLiftRule(
            lift: "Bankdrücken", percent: 80, sets: 3, reps: 4,
            explosive: ContrastExplosive(name: "Plyo-Liegestütz", reps: 4)),
        ]),
      ContrastLane(
        weekday: "So",
        lifts: [
          ContrastLiftRule(
            lift: "Klimmzug", percent: 87.5, sets: 3, reps: 3,
            explosive: ContrastExplosive(name: "Expl. Klimmzug", reps: 4)),
          ContrastLiftRule(
            lift: "Bankdrücken", percent: 80, sets: 3, reps: 4,
            explosive: ContrastExplosive(name: "Plyo-Liegestütz", reps: 4)),
        ]),
    ])
}

/// The rule behind one scheduled block. New block shapes add cases here rather
/// than tables of precomputed days.
public enum ProgressionBlockRule: Equatable, Sendable {
  case linear(LinearBlockSpec)
  case taper(TaperBlockSpec)
  case contrast(ContrastBlockSpec)

  public var weekCount: Int {
    switch self {
    case .linear(let spec): return spec.weekCount
    case .taper: return 1
    case .contrast(let spec): return spec.weekCount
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

  /// The reference sheet's 14-week schedule: Hypertrophie 1–4, Taper 5,
  /// Maximalkraft 6–9, Taper 10, Kontrast 11–13, Taper 14.
  public static let standard = ProgressionEngine(blocks: [
    ScheduledBlock(
      name: "Hypertrophie", startWeek: 1, rule: .linear(.hypertrophie)),
    ScheduledBlock(name: "Taper", startWeek: 5, rule: .taper(.week5)),
    ScheduledBlock(
      name: "Maximalkraft", startWeek: 6, rule: .linear(.maximalkraft)),
    ScheduledBlock(name: "Taper", startWeek: 10, rule: .taper(.week10)),
    ScheduledBlock(name: "Kontrast", startWeek: 11, rule: .contrast(.standard)),
    ScheduledBlock(name: "Taper", startWeek: 14, rule: .taper(.week14)),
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

    case .taper(let spec):
      guard let lane = spec.lanes.first(where: { $0.weekday == weekday }) else {
        throw ProgressionError.unknownDay(block: block.name, week: week, day: weekday)
      }
      switch lane.prescription {
      case .working(let percent, let sets, let reps, let restSeconds):
        let lifts = ["Klimmzug", "Bankdrücken"].map { lift in
          PrescribedLift(
            name: lift,
            percentOfReference: percent,
            sets: sets,
            reps: reps,
            rest: .seconds(restSeconds)
          )
        }
        return PrescribedDay(
          week: week, block: block.name, weekday: weekday, isTestDay: false, lifts: lifts)
      case .test(let label, let restSecondsRange):
        let lifts = ["Klimmzug", "Bankdrücken"].map { lift in
          PrescribedLift(
            name: lift,
            rest: .rangeSeconds(restSecondsRange),
            testLabel: label
          )
        }
        return PrescribedDay(
          week: week, block: block.name, weekday: weekday, isTestDay: true, lifts: lifts)
      }

    case .contrast(let spec):
      guard let lane = spec.lanes.first(where: { $0.weekday == weekday }) else {
        throw ProgressionError.unknownDay(block: block.name, week: week, day: weekday)
      }
      let rest = ProgressionRest.contrast(
        heavyToExplosiveSeconds: spec.heavyToExplosiveSeconds,
        nextComplexSeconds: spec.nextComplexSeconds,
        complexes: spec.complexes
      )
      let lifts = lane.lifts.map { rule in
        PrescribedLift(
          name: rule.lift,
          percentOfReference: rule.percent,
          sets: rule.sets,
          reps: rule.reps,
          rest: rest,
          contrast: rule.explosive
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
    case .taper(let spec): return spec.lanes.map(\.weekday)
    case .contrast(let spec): return spec.lanes.map(\.weekday)
    }
  }
}
