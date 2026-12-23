@testable import WorkoutCore

/// Confirmed reference snapshots for the progression integration tests.
/// Values are chosen so the sheet formulas produce exact hand-computable
/// kilograms, including 0.5 kg rounding boundaries, across all three Notes
/// reference ranges.
enum ProgressionReferenceFixture {
  static let start = ConfirmedReferenceSnapshot(
    bodyweightKg: 75,
    lifts: [
      "Klimmzug": .totalLoadOneRepMaxKg(125),
      "Bankdrücken": .oneRepMaxKg(100),
    ],
    fingerAddedKg: ["Half": 30, "Open": 20]
  )

  static let day15 = ConfirmedReferenceSnapshot(
    bodyweightKg: 76,
    lifts: [
      "Klimmzug": .totalLoadOneRepMaxKg(130),
      "Bankdrücken": .oneRepMaxKg(110),
    ],
    fingerAddedKg: ["Half": 30, "Open": 25]
  )

  static let day30 = ConfirmedReferenceSnapshot(
    bodyweightKg: 78,
    lifts: [
      "Klimmzug": .totalLoadOneRepMaxKg(135),
      "Bankdrücken": .oneRepMaxKg(115),
    ],
    fingerAddedKg: ["Half": 35, "Open": 30]
  )

  static let confirmed = ConfirmedReferenceSet(start: start, day15: day15, day30: day30)
}
