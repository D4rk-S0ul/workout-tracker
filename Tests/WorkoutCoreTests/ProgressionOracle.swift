/// Test-only oracle transcribed by hand from the Plan sheet of
/// `reference/Krafttraining.xlsx` (rows 4–45, tags 1–42). It is deliberately
/// data, not progression-engine code: formulas, `?` cells and test-day rows
/// are recorded as unresolved instead of as literal prescriptions.
enum OracleIntensity: Equatable {
  /// Fraction of 1RM as written on the sheet (0.65 == 65%).
  case percent(Double)
  /// Test-day working prescription is not a percentage but a test label.
  case test(String)
}

enum OracleReps: Equatable {
  case fixed(Int)
  /// The sheet cell is a formula (`J`/`Q` on test days), not a literal rep count.
  case formulaUnresolved
}

enum OracleRest: Equatable {
  case minutes(Int)
  case minutesRange(ClosedRange<Int>)
  case contrast(heavyToExplosiveMinutes: Int, nextComplexMinutes: Int, complexes: Int)
  case dash

  var cellText: String {
    switch self {
    case .minutes(let minutes):
      return String(minutes)
    case .minutesRange(let range):
      return "\(range.lowerBound)–\(range.upperBound)"
    case .contrast(let heavy, let next, _):
      return "\(heavy) → explosiv, \(next) → nächster Komplex"
    case .dash:
      return "–"
    }
  }
}

enum OracleHangCount: Equatable {
  case fixed(Int)
  case upTo(Int)
}

struct OracleLift: Equatable {
  let intensity: OracleIntensity
  let sets: Int?
  let reps: OracleReps
  let rest: OracleRest
  let explosive: String?

  var isTest: Bool {
    if case .test = intensity { return true }
    return false
  }
}

struct OracleFinger: Equatable {
  let grip: String?
  let protocolLabel: String?
  let sets: Int?
  let hangsPerSet: OracleHangCount?
  let durationSeconds: Int?
  /// Fraction of the 7s-Max reference, or nil (test days / campus-only rows).
  let percentOfMax: Double?
  /// `Z == "Neu →"` on 7s-Max test rows: the new reference comes from the test.
  let isNewReferenceTest: Bool
  let rest: OracleRest?
}

struct OracleRow: Equatable {
  let tag: Int
  let week: Int
  let block: String
  let weekday: String
  let pullUp: OracleLift
  let bench: OracleLift
  let finger: OracleFinger?

  var isTestDay: Bool { pullUp.isTest && bench.isTest }
}

enum ProgressionOracle {
  static let rows: [OracleRow] = [
    // Week 1 — Hypertrophie
    OracleRow(tag: 1, week: 1, block: "Hypertrophie", weekday: "Di",
      pullUp: OracleLift(intensity: .percent(0.65), sets: 4, reps: .fixed(12), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.65), sets: 4, reps: .fixed(12), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.85, isNewReferenceTest: false, rest: .minutes(2))),
    OracleRow(tag: 2, week: 1, block: "Hypertrophie", weekday: "Do/Fr",
      pullUp: OracleLift(intensity: .percent(0.65), sets: 4, reps: .fixed(12), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.65), sets: 4, reps: .fixed(12), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H → O", protocolLabel: "Intermittierend 10 s an / 6 s Pause", sets: 2, hangsPerSet: .upTo(12), durationSeconds: 10, percentOfMax: 0.8, isNewReferenceTest: false, rest: .minutes(4))),
    OracleRow(tag: 3, week: 1, block: "Hypertrophie", weekday: "So",
      pullUp: OracleLift(intensity: .percent(0.65), sets: 4, reps: .fixed(12), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.65), sets: 4, reps: .fixed(12), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.85, isNewReferenceTest: false, rest: .minutes(2))),
    // Week 2 — Hypertrophie
    OracleRow(tag: 4, week: 2, block: "Hypertrophie", weekday: "Di",
      pullUp: OracleLift(intensity: .percent(0.7), sets: 4, reps: .fixed(10), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.7), sets: 4, reps: .fixed(10), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.875, isNewReferenceTest: false, rest: .minutes(2))),
    OracleRow(tag: 5, week: 2, block: "Hypertrophie", weekday: "Do/Fr",
      pullUp: OracleLift(intensity: .percent(0.7), sets: 4, reps: .fixed(10), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.7), sets: 4, reps: .fixed(10), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "O → H", protocolLabel: "Intermittierend 10 s an / 6 s Pause", sets: 2, hangsPerSet: .upTo(12), durationSeconds: 10, percentOfMax: 0.8, isNewReferenceTest: false, rest: .minutes(4))),
    OracleRow(tag: 6, week: 2, block: "Hypertrophie", weekday: "So",
      pullUp: OracleLift(intensity: .percent(0.7), sets: 4, reps: .fixed(10), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.7), sets: 4, reps: .fixed(10), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.875, isNewReferenceTest: false, rest: .minutes(2))),
    // Week 3 — Hypertrophie
    OracleRow(tag: 7, week: 3, block: "Hypertrophie", weekday: "Di",
      pullUp: OracleLift(intensity: .percent(0.75), sets: 4, reps: .fixed(8), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.75), sets: 4, reps: .fixed(8), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.9, isNewReferenceTest: false, rest: .minutes(2))),
    OracleRow(tag: 8, week: 3, block: "Hypertrophie", weekday: "Do/Fr",
      pullUp: OracleLift(intensity: .percent(0.75), sets: 4, reps: .fixed(8), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.75), sets: 4, reps: .fixed(8), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H → O", protocolLabel: "Intermittierend 10 s an / 6 s Pause", sets: 2, hangsPerSet: .upTo(12), durationSeconds: 10, percentOfMax: 0.825, isNewReferenceTest: false, rest: .minutes(4))),
    OracleRow(tag: 9, week: 3, block: "Hypertrophie", weekday: "So",
      pullUp: OracleLift(intensity: .percent(0.75), sets: 4, reps: .fixed(8), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.75), sets: 4, reps: .fixed(8), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.9, isNewReferenceTest: false, rest: .minutes(2))),
    // Week 4 — Hypertrophie
    OracleRow(tag: 10, week: 4, block: "Hypertrophie", weekday: "Di",
      pullUp: OracleLift(intensity: .percent(0.8), sets: 4, reps: .fixed(6), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.8), sets: 4, reps: .fixed(6), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.925, isNewReferenceTest: false, rest: .minutes(2))),
    OracleRow(tag: 11, week: 4, block: "Hypertrophie", weekday: "Do/Fr",
      pullUp: OracleLift(intensity: .percent(0.8), sets: 4, reps: .fixed(6), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.8), sets: 4, reps: .fixed(6), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "O → H", protocolLabel: "Intermittierend 10 s an / 6 s Pause", sets: 2, hangsPerSet: .upTo(12), durationSeconds: 10, percentOfMax: 0.825, isNewReferenceTest: false, rest: .minutes(4))),
    OracleRow(tag: 12, week: 4, block: "Hypertrophie", weekday: "So",
      pullUp: OracleLift(intensity: .percent(0.8), sets: 4, reps: .fixed(6), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.8), sets: 4, reps: .fixed(6), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.925, isNewReferenceTest: false, rest: .minutes(2))),
    // Week 5 — Taper + test day (tag 15)
    OracleRow(tag: 13, week: 5, block: "Taper", weekday: "Di",
      pullUp: OracleLift(intensity: .percent(0.76), sets: 2, reps: .fixed(5), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.76), sets: 2, reps: .fixed(5), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "Half", protocolLabel: "Intermittierend 10 s an / 6 s Pause", sets: 1, hangsPerSet: .fixed(6), durationSeconds: 10, percentOfMax: 0.8, isNewReferenceTest: false, rest: .dash)),
    OracleRow(tag: 14, week: 5, block: "Taper", weekday: "Do/Fr",
      pullUp: OracleLift(intensity: .percent(0.8), sets: 2, reps: .fixed(3), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.8), sets: 2, reps: .fixed(3), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "Open", protocolLabel: "Intermittierend 10 s an / 6 s Pause", sets: 1, hangsPerSet: .fixed(6), durationSeconds: 10, percentOfMax: 0.8, isNewReferenceTest: false, rest: .dash)),
    OracleRow(tag: 15, week: 5, block: "Taper", weekday: "So",
      pullUp: OracleLift(intensity: .test("3RM-Test → 1RM"), sets: nil, reps: .formulaUnresolved, rest: .minutesRange(3...5), explosive: nil),
      bench: OracleLift(intensity: .test("3RM-Test → 1RM"), sets: nil, reps: .formulaUnresolved, rest: .minutesRange(3...5), explosive: nil),
      finger: OracleFinger(grip: "H + O", protocolLabel: "7s-Max-Test", sets: nil, hangsPerSet: nil, durationSeconds: 7, percentOfMax: nil, isNewReferenceTest: true, rest: .minutes(3))),
    // Week 6 — Maximalkraft
    OracleRow(tag: 16, week: 6, block: "Maximalkraft", weekday: "Di",
      pullUp: OracleLift(intensity: .percent(0.8), sets: 4, reps: .fixed(6), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.8), sets: 4, reps: .fixed(6), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.85, isNewReferenceTest: false, rest: .minutes(2))),
    OracleRow(tag: 17, week: 6, block: "Maximalkraft", weekday: "Do/Fr",
      pullUp: OracleLift(intensity: .percent(0.85), sets: 4, reps: .fixed(4), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.85), sets: 4, reps: .fixed(4), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "O → H", protocolLabel: "Intermittierend 10 s an / 6 s Pause", sets: 2, hangsPerSet: .upTo(12), durationSeconds: 10, percentOfMax: 0.8, isNewReferenceTest: false, rest: .minutes(4))),
    OracleRow(tag: 18, week: 6, block: "Maximalkraft", weekday: "So",
      pullUp: OracleLift(intensity: .percent(0.9125), sets: 3, reps: .fixed(2), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.9125), sets: 3, reps: .fixed(2), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.85, isNewReferenceTest: false, rest: .minutes(2))),
    // Week 7 — Maximalkraft
    OracleRow(tag: 19, week: 7, block: "Maximalkraft", weekday: "Di",
      pullUp: OracleLift(intensity: .percent(0.815), sets: 4, reps: .fixed(6), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.815), sets: 4, reps: .fixed(6), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.875, isNewReferenceTest: false, rest: .minutes(2))),
    OracleRow(tag: 20, week: 7, block: "Maximalkraft", weekday: "Do/Fr",
      pullUp: OracleLift(intensity: .percent(0.865), sets: 4, reps: .fixed(4), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.865), sets: 4, reps: .fixed(4), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H → O", protocolLabel: "Intermittierend 10 s an / 6 s Pause", sets: 2, hangsPerSet: .upTo(12), durationSeconds: 10, percentOfMax: 0.8, isNewReferenceTest: false, rest: .minutes(4))),
    OracleRow(tag: 21, week: 7, block: "Maximalkraft", weekday: "So",
      pullUp: OracleLift(intensity: .percent(0.9275), sets: 3, reps: .fixed(2), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.9275), sets: 3, reps: .fixed(2), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.875, isNewReferenceTest: false, rest: .minutes(2))),
    // Week 8 — Maximalkraft
    OracleRow(tag: 22, week: 8, block: "Maximalkraft", weekday: "Di",
      pullUp: OracleLift(intensity: .percent(0.83), sets: 4, reps: .fixed(6), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.83), sets: 4, reps: .fixed(6), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.9, isNewReferenceTest: false, rest: .minutes(2))),
    OracleRow(tag: 23, week: 8, block: "Maximalkraft", weekday: "Do/Fr",
      pullUp: OracleLift(intensity: .percent(0.88), sets: 4, reps: .fixed(4), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.88), sets: 4, reps: .fixed(4), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "O → H", protocolLabel: "Intermittierend 10 s an / 6 s Pause", sets: 2, hangsPerSet: .upTo(12), durationSeconds: 10, percentOfMax: 0.825, isNewReferenceTest: false, rest: .minutes(4))),
    OracleRow(tag: 24, week: 8, block: "Maximalkraft", weekday: "So",
      pullUp: OracleLift(intensity: .percent(0.9425), sets: 3, reps: .fixed(2), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.9425), sets: 3, reps: .fixed(2), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.9, isNewReferenceTest: false, rest: .minutes(2))),
    // Week 9 — Maximalkraft
    OracleRow(tag: 25, week: 9, block: "Maximalkraft", weekday: "Di",
      pullUp: OracleLift(intensity: .percent(0.845), sets: 4, reps: .fixed(6), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.845), sets: 4, reps: .fixed(6), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.925, isNewReferenceTest: false, rest: .minutes(2))),
    OracleRow(tag: 26, week: 9, block: "Maximalkraft", weekday: "Do/Fr",
      pullUp: OracleLift(intensity: .percent(0.895), sets: 4, reps: .fixed(4), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.895), sets: 4, reps: .fixed(4), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H → O", protocolLabel: "Intermittierend 10 s an / 6 s Pause", sets: 2, hangsPerSet: .upTo(12), durationSeconds: 10, percentOfMax: 0.825, isNewReferenceTest: false, rest: .minutes(4))),
    OracleRow(tag: 27, week: 9, block: "Maximalkraft", weekday: "So",
      pullUp: OracleLift(intensity: .percent(0.9575), sets: 3, reps: .fixed(2), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.9575), sets: 3, reps: .fixed(2), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "H/O", protocolLabel: "Max Hang (H/O abwechselnd)", sets: 6, hangsPerSet: .fixed(1), durationSeconds: 7, percentOfMax: 0.925, isNewReferenceTest: false, rest: .minutes(2))),
    // Week 10 — Taper + test day (tag 30)
    OracleRow(tag: 28, week: 10, block: "Taper", weekday: "Di",
      pullUp: OracleLift(intensity: .percent(0.875), sets: 2, reps: .fixed(2), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.875), sets: 2, reps: .fixed(2), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "Half", protocolLabel: "Max Hang", sets: 3, hangsPerSet: .fixed(1), durationSeconds: 5, percentOfMax: 0.8, isNewReferenceTest: false, rest: .minutes(2))),
    OracleRow(tag: 29, week: 10, block: "Taper", weekday: "Do/Fr",
      pullUp: OracleLift(intensity: .percent(0.925), sets: 2, reps: .fixed(1), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.925), sets: 2, reps: .fixed(1), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "Open", protocolLabel: "Max Hang", sets: 3, hangsPerSet: .fixed(1), durationSeconds: 5, percentOfMax: 0.8, isNewReferenceTest: false, rest: .minutes(2))),
    OracleRow(tag: 30, week: 10, block: "Taper", weekday: "So",
      pullUp: OracleLift(intensity: .test("3RM-Test → 1RM"), sets: nil, reps: .formulaUnresolved, rest: .minutesRange(3...5), explosive: nil),
      bench: OracleLift(intensity: .test("3RM-Test → 1RM"), sets: nil, reps: .formulaUnresolved, rest: .minutesRange(3...5), explosive: nil),
      finger: OracleFinger(grip: "H + O", protocolLabel: "7s-Max-Test", sets: nil, hangsPerSet: nil, durationSeconds: 7, percentOfMax: nil, isNewReferenceTest: true, rest: .minutes(3))),
    // Week 11 — Kontrast
    OracleRow(tag: 31, week: 11, block: "Kontrast", weekday: "Di",
      pullUp: OracleLift(intensity: .percent(0.875), sets: 3, reps: .fixed(3), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Power Slaps × 4 (2 je Hand)"),
      bench: OracleLift(intensity: .percent(0.8), sets: 3, reps: .fixed(4), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Plyo-Liegestütz × 4"),
      finger: OracleFinger(grip: "Campus", protocolLabel: "Power Slaps im Kontrast, kein separates Fingerboard", sets: nil, hangsPerSet: nil, durationSeconds: nil, percentOfMax: nil, isNewReferenceTest: false, rest: nil)),
    OracleRow(tag: 32, week: 11, block: "Kontrast", weekday: "Do/Fr",
      pullUp: OracleLift(intensity: .percent(0.875), sets: 3, reps: .fixed(3), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Power Slaps × 4 (2 je Hand)"),
      bench: OracleLift(intensity: .percent(0.8), sets: 3, reps: .fixed(4), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Plyo-Liegestütz × 4"),
      finger: OracleFinger(grip: "Campus", protocolLabel: "Power Slaps im Kontrast, kein separates Fingerboard", sets: nil, hangsPerSet: nil, durationSeconds: nil, percentOfMax: nil, isNewReferenceTest: false, rest: nil)),
    OracleRow(tag: 33, week: 11, block: "Kontrast", weekday: "So",
      pullUp: OracleLift(intensity: .percent(0.875), sets: 3, reps: .fixed(3), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Expl. Klimmzug × 4"),
      bench: OracleLift(intensity: .percent(0.8), sets: 3, reps: .fixed(4), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Plyo-Liegestütz × 4"),
      finger: OracleFinger(grip: "Half", protocolLabel: "Max Hang", sets: 3, hangsPerSet: .fixed(1), durationSeconds: 5, percentOfMax: 0.9, isNewReferenceTest: false, rest: .minutes(2))),
    // Week 12 — Kontrast
    OracleRow(tag: 34, week: 12, block: "Kontrast", weekday: "Di",
      pullUp: OracleLift(intensity: .percent(0.875), sets: 3, reps: .fixed(3), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Power Slaps × 4 (2 je Hand)"),
      bench: OracleLift(intensity: .percent(0.8), sets: 3, reps: .fixed(4), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Plyo-Liegestütz × 4"),
      finger: OracleFinger(grip: "Campus", protocolLabel: "Power Slaps im Kontrast, kein separates Fingerboard", sets: nil, hangsPerSet: nil, durationSeconds: nil, percentOfMax: nil, isNewReferenceTest: false, rest: nil)),
    OracleRow(tag: 35, week: 12, block: "Kontrast", weekday: "Do/Fr",
      pullUp: OracleLift(intensity: .percent(0.875), sets: 3, reps: .fixed(3), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Power Slaps × 4 (2 je Hand)"),
      bench: OracleLift(intensity: .percent(0.8), sets: 3, reps: .fixed(4), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Plyo-Liegestütz × 4"),
      finger: OracleFinger(grip: "Campus", protocolLabel: "Power Slaps im Kontrast, kein separates Fingerboard", sets: nil, hangsPerSet: nil, durationSeconds: nil, percentOfMax: nil, isNewReferenceTest: false, rest: nil)),
    OracleRow(tag: 36, week: 12, block: "Kontrast", weekday: "So",
      pullUp: OracleLift(intensity: .percent(0.875), sets: 3, reps: .fixed(3), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Expl. Klimmzug × 4"),
      bench: OracleLift(intensity: .percent(0.8), sets: 3, reps: .fixed(4), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Plyo-Liegestütz × 4"),
      finger: OracleFinger(grip: "Open", protocolLabel: "Max Hang", sets: 3, hangsPerSet: .fixed(1), durationSeconds: 5, percentOfMax: 0.9, isNewReferenceTest: false, rest: .minutes(2))),
    // Week 13 — Kontrast
    OracleRow(tag: 37, week: 13, block: "Kontrast", weekday: "Di",
      pullUp: OracleLift(intensity: .percent(0.875), sets: 3, reps: .fixed(3), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Power Slaps × 4 (2 je Hand)"),
      bench: OracleLift(intensity: .percent(0.8), sets: 3, reps: .fixed(4), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Plyo-Liegestütz × 4"),
      finger: OracleFinger(grip: "Campus", protocolLabel: "Power Slaps im Kontrast, kein separates Fingerboard", sets: nil, hangsPerSet: nil, durationSeconds: nil, percentOfMax: nil, isNewReferenceTest: false, rest: nil)),
    OracleRow(tag: 38, week: 13, block: "Kontrast", weekday: "Do/Fr",
      pullUp: OracleLift(intensity: .percent(0.875), sets: 3, reps: .fixed(3), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Power Slaps × 4 (2 je Hand)"),
      bench: OracleLift(intensity: .percent(0.8), sets: 3, reps: .fixed(4), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Plyo-Liegestütz × 4"),
      finger: OracleFinger(grip: "Campus", protocolLabel: "Power Slaps im Kontrast, kein separates Fingerboard", sets: nil, hangsPerSet: nil, durationSeconds: nil, percentOfMax: nil, isNewReferenceTest: false, rest: nil)),
    OracleRow(tag: 39, week: 13, block: "Kontrast", weekday: "So",
      pullUp: OracleLift(intensity: .percent(0.875), sets: 3, reps: .fixed(3), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Expl. Klimmzug × 4"),
      bench: OracleLift(intensity: .percent(0.8), sets: 3, reps: .fixed(4), rest: .contrast(heavyToExplosiveMinutes: 4, nextComplexMinutes: 3, complexes: 3), explosive: "Plyo-Liegestütz × 4"),
      finger: OracleFinger(grip: "Half", protocolLabel: "Max Hang", sets: 3, hangsPerSet: .fixed(1), durationSeconds: 5, percentOfMax: 0.9, isNewReferenceTest: false, rest: .minutes(2))),
    // Week 14 — Taper + test day (tag 42)
    OracleRow(tag: 40, week: 14, block: "Taper", weekday: "Di",
      pullUp: OracleLift(intensity: .percent(0.85), sets: 2, reps: .fixed(2), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.85), sets: 2, reps: .fixed(2), rest: .minutes(3), explosive: nil),
      finger: OracleFinger(grip: "Open", protocolLabel: "Max Hang", sets: 3, hangsPerSet: .fixed(1), durationSeconds: 5, percentOfMax: 0.8, isNewReferenceTest: false, rest: .minutes(2))),
    OracleRow(tag: 41, week: 14, block: "Taper", weekday: "Do/Fr",
      pullUp: OracleLift(intensity: .percent(0.8), sets: 2, reps: .fixed(1), rest: .minutes(3), explosive: nil),
      bench: OracleLift(intensity: .percent(0.8), sets: 2, reps: .fixed(1), rest: .minutes(3), explosive: nil),
      finger: nil),
    OracleRow(tag: 42, week: 14, block: "Taper", weekday: "So",
      pullUp: OracleLift(intensity: .test("1RM-Test → 1RM"), sets: nil, reps: .formulaUnresolved, rest: .minutesRange(3...5), explosive: nil),
      bench: OracleLift(intensity: .test("1RM-Test → 1RM"), sets: nil, reps: .formulaUnresolved, rest: .minutesRange(3...5), explosive: nil),
      finger: OracleFinger(grip: "H + O", protocolLabel: "7s-Max-Test", sets: nil, hangsPerSet: nil, durationSeconds: 7, percentOfMax: nil, isNewReferenceTest: true, rest: .minutes(3))),
  ]

  static let testTags: Set<Int> = [15, 30, 42]

  /// `?` formula caches in rows 4–45: unresolved, never literal prescriptions.
  static let questionMarkCells: Set<String> = [
    "AA33", "AB33", "J33", "Q33",
    "H34", "O34", "H35", "O35", "AA36", "H36", "O36", "H37", "O37", "H38", "O38", "AB39",
    "H39", "O39", "H40", "O40", "H41", "O41", "AA42", "H42", "O42", "AB43", "H43", "O43",
    "H44", "O44", "AA45", "AB45", "J45", "Q45",
  ]

  static func row(tag: Int) -> OracleRow? {
    rows.first { $0.tag == tag }
  }
}
