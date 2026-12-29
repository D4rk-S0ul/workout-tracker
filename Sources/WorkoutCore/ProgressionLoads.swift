import Foundation

/// How a confirmed reference value turns a percentage into kilograms
/// (spec §5.6, Plan-sheet columns H/O and AA/AB).
public enum LiftReference: Equatable, Sendable {
  /// Percentage of a direct or Brzycki-estimated 1RM (Bankdrücken).
  case oneRepMaxKg(Double)
  /// Percentage of a total-load 1RM (bodyweight + added); the resolved
  /// target is the added load, so the reference-day bodyweight is subtracted
  /// (Klimmzug).
  case totalLoadOneRepMaxKg(Double)
}

/// One confirmed reference test result: bodyweight on the reference day,
/// the lift references confirmed from that test, and the 7s-Max added load
/// per finger grip (Notes "Referenzwerte").
public struct ConfirmedReferenceSnapshot: Equatable, Sendable {
  public var bodyweightKg: Double
  public var lifts: [String: LiftReference]
  /// 7s-Max added load in kg keyed by grip ("Half", "Open"); negative when
  /// the test was performed unloaded.
  public var fingerAddedKg: [String: Double]

  public init(
    bodyweightKg: Double,
    lifts: [String: LiftReference] = [:],
    fingerAddedKg: [String: Double] = [:]
  ) {
    self.bodyweightKg = bodyweightKg
    self.lifts = lifts
    self.fingerAddedKg = fingerAddedKg
  }
}

/// Confirmed references for the reference sheet's test days and the Notes
/// mapping of those tests to plan weeks.
public struct ConfirmedReferenceSet: Equatable, Sendable {
  public var start: ConfirmedReferenceSnapshot
  public var day15: ConfirmedReferenceSnapshot
  public var day30: ConfirmedReferenceSnapshot

  public init(
    start: ConfirmedReferenceSnapshot,
    day15: ConfirmedReferenceSnapshot,
    day30: ConfirmedReferenceSnapshot
  ) {
    self.start = start
    self.day15 = day15
    self.day30 = day30
  }

  /// Notes "Referenzwerte": Start → weeks 1–5, Tag 15 → weeks 6–10,
  /// Tag 30 → weeks 11–14. Anything else is refused, never guessed.
  public func snapshot(forWeek week: Int) throws -> ConfirmedReferenceSnapshot {
    switch week {
    case 1...5: return start
    case 6...10: return day15
    case 11...14: return day30
    default: throw ProgressionLoadError.unknownReferenceWeek(week)
    }
  }
}

/// Why a generated prescription could not be resolved to kilograms.
public enum ProgressionLoadError: Error, Equatable, Sendable {
  case unknownReferenceWeek(Int)
  case missingLiftReference(lift: String, week: Int)
  case missingFingerReference(grip: String, week: Int)
  case unrecognizedFingerGrip(String)
  /// A working load is missing (e.g. a test-day row whose sheet cell is `?`
  /// or a test label instead of a percentage).
  case unresolvedLiftLoad(lift: String, week: Int, day: String)
  case unresolvedFingerLoad(grip: String, week: Int, day: String)
  /// A non-test lift has no sets/reps to turn into a plan set.
  case incompleteLiftPrescription(lift: String, week: Int, day: String)
  /// A finger prescription with a percentage has no sets or hang count.
  case incompleteFingerPrescription(grip: String, week: Int, day: String)
}

/// Resolves generated prescriptions to kilograms using the sheet's formulas
/// and refuses missing references, unresolved `?` cells and test-day working
/// loads instead of guessing (spec §5.6, Notes "Referenzwerte").
public enum ProgressionLoadResolver {
  /// Resolve one working lift for its plan week.
  public static func resolveLift(
    _ lift: PrescribedLift,
    week: Int,
    weekday: String,
    references: ConfirmedReferenceSet,
    roundingStepKg: Double = 0.5
  ) throws -> Double {
    let snapshot = try references.snapshot(forWeek: week)
    guard lift.testLabel == nil, let percent = lift.percentOfReference else {
      throw ProgressionLoadError.unresolvedLiftLoad(
        lift: lift.name, week: week, day: weekday)
    }
    return try resolveLiftKg(
      lift: lift.name, percent: percent, week: week, snapshot: snapshot,
      roundingStepKg: roundingStepKg)
  }

  /// Resolve a percent for one lift against one confirmed reference snapshot.
  public static func resolveLiftKg(
    lift: String,
    percent: Double,
    week: Int,
    snapshot: ConfirmedReferenceSnapshot,
    roundingStepKg: Double = 0.5
  ) throws -> Double {
    guard let reference = snapshot.lifts[lift] else {
      throw ProgressionLoadError.missingLiftReference(lift: lift, week: week)
    }
    let rawKg: Double
    switch reference {
    case .oneRepMaxKg(let oneRepMax):
      rawKg = percent / 100 * oneRepMax
    case .totalLoadOneRepMaxKg(let totalLoad):
      rawKg = percent / 100 * totalLoad - snapshot.bodyweightKg
    }
    return LoadResolution.roundToStep(rawKg, stepKg: roundingStepKg)
  }

  /// Resolve the fingerboard added load for each grip a prescription covers.
  /// `H/O`, `H → O`, `O → H` and `H + O` cover both Half and Open, matching
  /// the two weight columns on the sheet.
  public static func resolveFinger(
    _ finger: FingerPrescription,
    week: Int,
    weekday: String,
    references: ConfirmedReferenceSet,
    roundingStepKg: Double = 0.5
  ) throws -> [String: Double] {
    let snapshot = try references.snapshot(forWeek: week)
    guard let percent = finger.percentOfMax, !finger.isNewReferenceTest else {
      throw ProgressionLoadError.unresolvedFingerLoad(
        grip: finger.grip, week: week, day: weekday)
    }
    let grips = try fingerGrips(for: finger.grip)
    var resolved: [String: Double] = [:]
    for grip in grips {
      guard let added = snapshot.fingerAddedKg[grip] else {
        throw ProgressionLoadError.missingFingerReference(grip: grip, week: week)
      }
      let rawKg =
        percent / 100 * (snapshot.bodyweightKg + added) - snapshot.bodyweightKg
      resolved[grip] = LoadResolution.roundToStep(rawKg, stepKg: roundingStepKg)
    }
    return resolved
  }

  static func fingerGrips(for grip: String) throws -> [String] {
    switch grip {
    case "Half":
      return ["Half"]
    case "Open":
      return ["Open"]
    case "H/O", "H → O", "H + O":
      return ["Half", "Open"]
    case "O → H":
      return ["Open", "Half"]
    default:
      throw ProgressionLoadError.unrecognizedFingerGrip(grip)
    }
  }
}

/// Builds a validated, shareable `Plan` from the progression engine and the
/// confirmed reference set. Working sets carry the resolved kilograms; test
/// days keep their lift slots with no sets because their working loads are
/// unresolved on the sheet.
public enum ProgressionPlanBuilder {
  public static func makePlan(
    name: String,
    engine: ProgressionEngine = .standard,
    references: ConfirmedReferenceSet,
    roundingStepKg: Double = 0.5
  ) throws -> Plan {
    let weeks = try engine.allWeeks().map { week in
      PlanWeek(
        number: week.number,
        block: week.block,
        days: try week.days.map {
          try makeDay($0, references: references, roundingStepKg: roundingStepKg)
        }
      )
    }
    var planReferences: [String: Double] = [:]
    for (lift, reference) in references.start.lifts {
      switch reference {
      case .oneRepMaxKg(let kg):
        planReferences[lift] = kg
      case .totalLoadOneRepMaxKg(let kg):
        planReferences[lift] = kg
      }
    }
    return Plan(name: name, references: planReferences, weeks: weeks)
  }

  private static func makeDay(
    _ day: PrescribedDay,
    references: ConfirmedReferenceSet,
    roundingStepKg: Double
  ) throws -> TrainingDay {
    var exercises: [Exercise] = []
    for lift in day.lifts {
      if day.isTestDay {
        // Test-day working loads are unresolved on the sheet; keep the lift
        // slot visible without inventing a load or rep count.
        exercises.append(Exercise(lift: lift.name, sets: []))
        continue
      }
      guard lift.testLabel == nil, lift.percentOfReference != nil else {
        throw ProgressionLoadError.unresolvedLiftLoad(
          lift: lift.name, week: day.week, day: day.weekday)
      }
      guard let setCount = lift.sets, let reps = lift.reps else {
        throw ProgressionLoadError.incompleteLiftPrescription(
          lift: lift.name, week: day.week, day: day.weekday)
      }
      let kg = try ProgressionLoadResolver.resolveLift(
        lift, week: day.week, weekday: day.weekday, references: references,
        roundingStepKg: roundingStepKg)
      let rest = restSeconds(lift.rest)
      let sets = Array(
        repeating: SetPrescription(
          load: .absoluteKg(kg), reps: .fixed(reps), restSeconds: .fixed(rest)),
        count: setCount)
      exercises.append(Exercise(lift: lift.name, sets: sets))
    }
    if let finger = day.finger, !day.isTestDay {
      exercises.append(
        contentsOf: try makeFingerExercises(
          finger, week: day.week, weekday: day.weekday, references: references,
          roundingStepKg: roundingStepKg))
    }
    return TrainingDay(name: day.weekday, isTestDay: day.isTestDay, exercises: exercises)
  }

  private static func makeFingerExercises(
    _ finger: FingerPrescription,
    week: Int,
    weekday: String,
    references: ConfirmedReferenceSet,
    roundingStepKg: Double
  ) throws -> [Exercise] {
    guard finger.isNewReferenceTest == false else {
      throw ProgressionLoadError.unresolvedFingerLoad(
        grip: finger.grip, week: week, day: weekday)
    }
    guard finger.percentOfMax != nil else {
      // Campus contrast work embeds Power Slaps instead of a fingerboard set.
      return []
    }
    guard let setCount = finger.sets, let hangs = finger.hangsPerSet else {
      throw ProgressionLoadError.incompleteFingerPrescription(
        grip: finger.grip, week: week, day: weekday)
    }
    let resolved = try ProgressionLoadResolver.resolveFinger(
      finger, week: week, weekday: weekday, references: references,
      roundingStepKg: roundingStepKg)
    let rest = finger.rest.map(restSeconds) ?? 0
    return try ProgressionLoadResolver.fingerGrips(for: finger.grip).map { grip in
      guard let kg = resolved[grip] else {
        throw ProgressionLoadError.missingFingerReference(grip: grip, week: week)
      }
      let sets = Array(
        repeating: SetPrescription(
          load: .absoluteKg(kg), reps: .fixed(hangs.count), restSeconds: .fixed(rest)),
        count: setCount)
      return Exercise(lift: grip, sets: sets)
    }
  }

  private static func restSeconds(_ rest: ProgressionRest) -> Int {
    switch rest {
    case .seconds(let seconds):
      return seconds
    case .rangeSeconds(let range):
      return range.lowerBound
    case .contrast(let heavyToExplosive, _, _):
      return heavyToExplosive
    case .none:
      return 0
    }
  }
}

extension FingerHangs {
  fileprivate var count: Int {
    switch self {
    case .fixed(let count), .upTo(let count):
      return count
    }
  }
}
