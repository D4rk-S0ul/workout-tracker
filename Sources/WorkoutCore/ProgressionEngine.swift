import Foundation

/// Why the progression engine could not produce a prescription. It refuses to
/// invent a block, week or day the rules do not define.
public enum ProgressionError: Error, Equatable, Sendable {
  case unknownBlock(String)
  case unknownWeek(block: String, week: Int)
  case unknownPlanWeek(week: Int)
  case unknownDay(block: String, week: Int, day: String)
  case missingFingerProtocol(block: String, week: Int, day: String)
  case invalidFingerProtocol(String)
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
  public var finger: FingerPrescription?

  public init(
    week: Int, block: String, weekday: String, isTestDay: Bool,
    lifts: [PrescribedLift], finger: FingerPrescription? = nil
  ) {
    self.week = week
    self.block = block
    self.weekday = weekday
    self.isTestDay = isTestDay
    self.lifts = lifts
    self.finger = finger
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

/// Hangs prescribed per set on the fingerboard: a fixed count or "bis N".
public enum FingerHangs: Equatable, Sendable {
  case fixed(Int)
  case upTo(Int)
}

/// Fully resolved fingerboard prescription for one training day. Percentages
/// use percentage points of the 7s-Max reference (85 means 85%), matching the
/// lift fields; test days leave the working weight unresolved.
public struct FingerPrescription: Equatable, Sendable {
  public var grip: String
  public var protocolLabel: String
  public var sets: Int?
  public var hangsPerSet: FingerHangs?
  public var durationSeconds: Int?
  public var percentOfMax: Double?
  public var isNewReferenceTest: Bool
  public var rest: ProgressionRest?

  public init(
    grip: String,
    protocolLabel: String,
    sets: Int? = nil,
    hangsPerSet: FingerHangs? = nil,
    durationSeconds: Int? = nil,
    percentOfMax: Double? = nil,
    isNewReferenceTest: Bool = false,
    rest: ProgressionRest? = nil
  ) {
    self.grip = grip
    self.protocolLabel = protocolLabel
    self.sets = sets
    self.hangsPerSet = hangsPerSet
    self.durationSeconds = durationSeconds
    self.percentOfMax = percentOfMax
    self.isNewReferenceTest = isNewReferenceTest
    self.rest = rest
  }
}

/// Mechanical definition of a fingerboard protocol. Labels shown on the plan
/// sheet are derived from these values so a malformed protocol cannot be
/// emitted silently.
public enum FingerProtocolSpec: Equatable, Sendable {
  case maxHang(
    sets: Int, hangs: Int, durationSeconds: Int, restSeconds: Int, alternatingGrip: Bool)
  case intermittent(
    sets: Int, hangs: FingerHangs, workSeconds: Int, pauseSeconds: Int, restSeconds: Int?)
  case maxTest(durationSeconds: Int, restSeconds: Int)
  case contrastEmbedded(label: String)
}

/// One scheduled finger protocol: grip, protocol mechanics and — where the
/// sheet prescribes a percentage — intensity relative to the 7s-Max reference.
public struct FingerDaySpec: Equatable, Sendable {
  public var grip: String
  public var protocolSpec: FingerProtocolSpec
  public var percentOfMax: Double?

  public init(grip: String, protocolSpec: FingerProtocolSpec, percentOfMax: Double? = nil) {
    self.grip = grip
    self.protocolSpec = protocolSpec
    self.percentOfMax = percentOfMax
  }
}

public enum FingerDayRule: Equatable, Sendable {
  /// Explicitly no fingerboard work on this day (Taper week 14 Thu/Fri).
  case none
  case prescription(FingerDaySpec)
}

public struct FingerScheduledDay: Equatable, Sendable {
  public var weekday: String
  public var rule: FingerDayRule

  public init(weekday: String, rule: FingerDayRule) {
    self.weekday = weekday
    self.rule = rule
  }
}

public struct FingerScheduledWeek: Equatable, Sendable {
  public var days: [FingerScheduledDay]

  public init(days: [FingerScheduledDay]) {
    self.days = days
  }
}

/// Per-week finger schedule used by Taper and Kontrast weeks.
public struct FingerSchedule: Equatable, Sendable {
  public var weeks: [FingerScheduledWeek]

  public init(weeks: [FingerScheduledWeek]) {
    self.weeks = weeks
  }

  private static let campusDay = FingerScheduledDay(
    weekday: "Di",
    rule: .prescription(
      FingerDaySpec(
        grip: "Campus",
        protocolSpec: .contrastEmbedded(
          label: "Power Slaps im Kontrast, kein separates Fingerboard"))))
  private static let campusThuFri = FingerScheduledDay(
    weekday: "Do/Fr",
    rule: .prescription(
      FingerDaySpec(
        grip: "Campus",
        protocolSpec: .contrastEmbedded(
          label: "Power Slaps im Kontrast, kein separates Fingerboard"))))
  private static let testDay = FingerScheduledDay(
    weekday: "So",
    rule: .prescription(
      FingerDaySpec(
        grip: "H + O", protocolSpec: .maxTest(durationSeconds: 7, restSeconds: 180))))

  private static func taperIntermittent(grip: String) -> FingerDayRule {
    .prescription(
      FingerDaySpec(
        grip: grip,
        protocolSpec: .intermittent(
          sets: 1, hangs: .fixed(6), workSeconds: 10, pauseSeconds: 6, restSeconds: nil),
        percentOfMax: 80))
  }

  private static func taperMaxHang(grip: String) -> FingerDayRule {
    .prescription(
      FingerDaySpec(
        grip: grip,
        protocolSpec: .maxHang(
          sets: 3, hangs: 1, durationSeconds: 5, restSeconds: 120, alternatingGrip: false),
        percentOfMax: 80))
  }

  private static func kontrastWeek(sundayGrip: String) -> FingerScheduledWeek {
    FingerScheduledWeek(days: [
      campusDay,
      campusThuFri,
      FingerScheduledDay(
        weekday: "So",
        rule: .prescription(
          FingerDaySpec(
            grip: sundayGrip,
            protocolSpec: .maxHang(
              sets: 3, hangs: 1, durationSeconds: 5, restSeconds: 120,
              alternatingGrip: false),
            percentOfMax: 90))),
    ])
  }

  public static let taperWeek5 = FingerSchedule(weeks: [
    FingerScheduledWeek(days: [
      FingerScheduledDay(weekday: "Di", rule: taperIntermittent(grip: "Half")),
      FingerScheduledDay(weekday: "Do/Fr", rule: taperIntermittent(grip: "Open")),
      testDay,
    ])
  ])

  public static let taperWeek10 = FingerSchedule(weeks: [
    FingerScheduledWeek(days: [
      FingerScheduledDay(weekday: "Di", rule: taperMaxHang(grip: "Half")),
      FingerScheduledDay(weekday: "Do/Fr", rule: taperMaxHang(grip: "Open")),
      testDay,
    ])
  ])

  public static let taperWeek14 = FingerSchedule(weeks: [
    FingerScheduledWeek(days: [
      FingerScheduledDay(weekday: "Di", rule: taperMaxHang(grip: "Open")),
      FingerScheduledDay(weekday: "Do/Fr", rule: .none),
      testDay,
    ])
  ])

  public static let kontrast = FingerSchedule(weeks: [
    kontrastWeek(sundayGrip: "Half"),
    kontrastWeek(sundayGrip: "Open"),
    kontrastWeek(sundayGrip: "Half"),
  ])
}

/// Repeating finger rule for linear blocks (Hypertrophie and Maximalkraft):
/// Max Hang on Tue/Sun and intermittent hangs on Thu/Fri, each following the
/// block's per-week percentages.
public struct NormalLinearFingerSpec: Equatable, Sendable {
  public var weekCount: Int
  public var maxHangWeekdays: [String]
  public var intermittentWeekday: String
  public var maxHangGrip: String
  /// Grips alternate by absolute plan-week parity (odd/even).
  public var intermittentGripOddWeek: String
  public var intermittentGripEvenWeek: String
  public var maxHangPercents: [Double]
  public var intermittentPercents: [Double]
  public var maxHangProtocol: FingerProtocolSpec
  public var intermittentProtocol: FingerProtocolSpec

  public init(
    weekCount: Int,
    maxHangWeekdays: [String],
    intermittentWeekday: String,
    maxHangGrip: String,
    intermittentGripOddWeek: String,
    intermittentGripEvenWeek: String,
    maxHangPercents: [Double],
    intermittentPercents: [Double],
    maxHangProtocol: FingerProtocolSpec,
    intermittentProtocol: FingerProtocolSpec
  ) {
    self.weekCount = weekCount
    self.maxHangWeekdays = maxHangWeekdays
    self.intermittentWeekday = intermittentWeekday
    self.maxHangGrip = maxHangGrip
    self.intermittentGripOddWeek = intermittentGripOddWeek
    self.intermittentGripEvenWeek = intermittentGripEvenWeek
    self.maxHangPercents = maxHangPercents
    self.intermittentPercents = intermittentPercents
    self.maxHangProtocol = maxHangProtocol
    self.intermittentProtocol = intermittentProtocol
  }

  public static let standard = NormalLinearFingerSpec(
    weekCount: 4,
    maxHangWeekdays: ["Di", "So"],
    intermittentWeekday: "Do/Fr",
    maxHangGrip: "H/O",
    intermittentGripOddWeek: "H → O",
    intermittentGripEvenWeek: "O → H",
    maxHangPercents: [85, 87.5, 90, 92.5],
    intermittentPercents: [80, 80, 82.5, 82.5],
    maxHangProtocol: .maxHang(
      sets: 6, hangs: 1, durationSeconds: 7, restSeconds: 120, alternatingGrip: true),
    intermittentProtocol: .intermittent(
      sets: 2, hangs: .upTo(12), workSeconds: 10, pauseSeconds: 6, restSeconds: 240)
  )
}

/// How a scheduled block assigns finger protocols to its days.
public enum FingerBlockRule: Equatable, Sendable {
  case normalLinear(NormalLinearFingerSpec)
  case schedule(FingerSchedule)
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
  public var fingerRule: FingerBlockRule?

  public init(
    name: String, startWeek: Int, rule: ProgressionBlockRule,
    fingerRule: FingerBlockRule? = nil
  ) {
    self.name = name
    self.startWeek = startWeek
    self.rule = rule
    self.fingerRule = fingerRule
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
      name: "Hypertrophie", startWeek: 1, rule: .linear(.hypertrophie),
      fingerRule: .normalLinear(.standard)),
    ScheduledBlock(
      name: "Taper", startWeek: 5, rule: .taper(.week5),
      fingerRule: .schedule(.taperWeek5)),
    ScheduledBlock(
      name: "Maximalkraft", startWeek: 6, rule: .linear(.maximalkraft),
      fingerRule: .normalLinear(.standard)),
    ScheduledBlock(
      name: "Taper", startWeek: 10, rule: .taper(.week10),
      fingerRule: .schedule(.taperWeek10)),
    ScheduledBlock(
      name: "Kontrast", startWeek: 11, rule: .contrast(.standard),
      fingerRule: .schedule(.kontrast)),
    ScheduledBlock(
      name: "Taper", startWeek: 14, rule: .taper(.week14),
      fingerRule: .schedule(.taperWeek14)),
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
    var prescribed = try workingDay(block: block, week: week, weekday: weekday)
    prescribed.finger = try finger(block: block, week: week, weekday: weekday)
    return prescribed
  }

  private func workingDay(
    block: ScheduledBlock, week: Int, weekday: String
  ) throws -> PrescribedDay {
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

  // MARK: - Finger protocols

  private func finger(
    block: ScheduledBlock, week: Int, weekday: String
  ) throws -> FingerPrescription? {
    guard let fingerRule = block.fingerRule else { return nil }
    let weekIndex = week - block.startWeek
    let daySpec: FingerDaySpec
    switch fingerRule {
    case .normalLinear(let spec):
      try validateNormalFingerSpec(spec)
      guard weekIndex >= 0, weekIndex < spec.weekCount else {
        throw ProgressionError.missingFingerProtocol(block: block.name, week: week, day: weekday)
      }
      if spec.maxHangWeekdays.contains(weekday) {
        daySpec = FingerDaySpec(
          grip: spec.maxHangGrip,
          protocolSpec: spec.maxHangProtocol,
          percentOfMax: spec.maxHangPercents[weekIndex])
      } else if weekday == spec.intermittentWeekday {
        let grip =
          week % 2 == 1 ? spec.intermittentGripOddWeek : spec.intermittentGripEvenWeek
        daySpec = FingerDaySpec(
          grip: grip,
          protocolSpec: spec.intermittentProtocol,
          percentOfMax: spec.intermittentPercents[weekIndex])
      } else {
        throw ProgressionError.missingFingerProtocol(block: block.name, week: week, day: weekday)
      }

    case .schedule(let schedule):
      guard weekIndex >= 0, schedule.weeks.indices.contains(weekIndex) else {
        throw ProgressionError.missingFingerProtocol(block: block.name, week: week, day: weekday)
      }
      guard
        let scheduled = schedule.weeks[weekIndex].days.first(where: { $0.weekday == weekday })
      else {
        throw ProgressionError.missingFingerProtocol(block: block.name, week: week, day: weekday)
      }
      switch scheduled.rule {
      case .none:
        return nil
      case .prescription(let spec):
        daySpec = spec
      }
    }
    return try makeFinger(daySpec)
  }

  private func makeFinger(_ day: FingerDaySpec) throws -> FingerPrescription {
    let grip = day.grip.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !grip.isEmpty else {
      throw ProgressionError.invalidFingerProtocol("finger grip is empty")
    }
    try validateFingerProtocol(day.protocolSpec)

    switch day.protocolSpec {
    case .maxHang(let sets, let hangs, let duration, let rest, let alternatingGrip):
      let percent = try requiredPercent(day.percentOfMax, for: "Max Hang")
      return FingerPrescription(
        grip: grip,
        protocolLabel: alternatingGrip ? "Max Hang (H/O abwechselnd)" : "Max Hang",
        sets: sets,
        hangsPerSet: .fixed(hangs),
        durationSeconds: duration,
        percentOfMax: percent,
        isNewReferenceTest: false,
        rest: .seconds(rest)
      )

    case .intermittent(let sets, let hangs, let work, let pause, let rest):
      let percent = try requiredPercent(day.percentOfMax, for: "intermittent hangs")
      let resolvedRest: ProgressionRest =
        rest.map { ProgressionRest.seconds($0) } ?? ProgressionRest.none
      return FingerPrescription(
        grip: grip,
        protocolLabel: "Intermittierend \(work) s an / \(pause) s Pause",
        sets: sets,
        hangsPerSet: hangs,
        durationSeconds: work,
        percentOfMax: percent,
        isNewReferenceTest: false,
        rest: resolvedRest
      )

    case .maxTest(let duration, let rest):
      try rejectPercent(day.percentOfMax, for: "7s-Max test")
      return FingerPrescription(
        grip: grip,
        protocolLabel: "\(duration)s-Max-Test",
        durationSeconds: duration,
        isNewReferenceTest: true,
        rest: .seconds(rest)
      )

    case .contrastEmbedded(let label):
      try rejectPercent(day.percentOfMax, for: "embedded contrast protocol")
      return FingerPrescription(grip: grip, protocolLabel: label)
    }
  }

  private func validateNormalFingerSpec(_ spec: NormalLinearFingerSpec) throws {
    guard spec.weekCount > 0 else {
      throw ProgressionError.invalidFingerProtocol("week count must be positive")
    }
    guard !spec.maxHangWeekdays.isEmpty,
      spec.maxHangWeekdays.allSatisfy({ !$0.trimmingCharacters(in: .whitespaces).isEmpty })
    else {
      throw ProgressionError.invalidFingerProtocol("max-hang weekdays are empty")
    }
    guard !spec.intermittentWeekday.trimmingCharacters(in: .whitespaces).isEmpty else {
      throw ProgressionError.invalidFingerProtocol("intermittent weekday is empty")
    }
    let grips = [
      spec.maxHangGrip, spec.intermittentGripOddWeek, spec.intermittentGripEvenWeek,
    ]
    guard grips.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
      throw ProgressionError.invalidFingerProtocol("linear finger grip is empty")
    }
    guard spec.maxHangPercents.count == spec.weekCount else {
      throw ProgressionError.invalidFingerProtocol(
        "max-hang percentage schedule must cover \(spec.weekCount) weeks")
    }
    guard spec.intermittentPercents.count == spec.weekCount else {
      throw ProgressionError.invalidFingerProtocol(
        "intermittent percentage schedule must cover \(spec.weekCount) weeks")
    }
    for percent in spec.maxHangPercents + spec.intermittentPercents {
      guard percent > 0, percent <= 100 else {
        throw ProgressionError.invalidFingerProtocol(
          "percentage of 7s-Max \(percent) is outside (0, 100]")
      }
    }
    try validateFingerProtocol(spec.maxHangProtocol)
    try validateFingerProtocol(spec.intermittentProtocol)
  }

  private func validateFingerProtocol(_ spec: FingerProtocolSpec) throws {
    switch spec {
    case .maxHang(let sets, let hangs, let duration, let rest, _):
      guard sets > 0, hangs > 0, duration > 0, rest > 0 else {
        throw ProgressionError.invalidFingerProtocol(
          "max hang sets/hangs/duration/rest must be positive")
      }
    case .intermittent(let sets, let hangs, let work, let pause, let rest):
      let hangCount: Int
      switch hangs {
      case .fixed(let count): hangCount = count
      case .upTo(let count): hangCount = count
      }
      guard sets > 0, hangCount > 0, work > 0, pause > 0 else {
        throw ProgressionError.invalidFingerProtocol(
          "intermittent sets/hangs/work/pause must be positive")
      }
      if let rest {
        guard rest > 0 else {
          throw ProgressionError.invalidFingerProtocol("intermittent rest must be positive")
        }
      }
    case .maxTest(let duration, let rest):
      guard duration > 0, rest > 0 else {
        throw ProgressionError.invalidFingerProtocol("max-test duration/rest must be positive")
      }
    case .contrastEmbedded(let label):
      guard !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw ProgressionError.invalidFingerProtocol("embedded contrast label is empty")
      }
    }
  }

  private func requiredPercent(_ percent: Double?, for name: String) throws -> Double {
    guard let percent else {
      throw ProgressionError.invalidFingerProtocol("\(name) requires a percent of 7s-Max")
    }
    guard percent > 0, percent <= 100 else {
      throw ProgressionError.invalidFingerProtocol(
        "\(name) percent \(percent) is outside (0, 100]")
    }
    return percent
  }

  private func rejectPercent(_ percent: Double?, for name: String) throws {
    guard percent == nil else {
      throw ProgressionError.invalidFingerProtocol("\\(name) must not prescribe a percentage")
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
