import XCTest

@testable import WorkoutCore

/// Integration oracle for step 1.5: every expected kilogram below is
/// hand-computed from the Plan-sheet formulas and the Notes "Referenzwerte"
/// mapping, never from `ProgressionLoadResolver` itself.
final class ProgressionIntegrationTests: XCTestCase {
  private let engine = ProgressionEngine.standard

  // MARK: - Notes reference mapping

  func testNotesReferenceMappingCoversAll14Weeks() throws {
    let references = ProgressionReferenceFixture.confirmed
    for week in 1...14 {
      let expected: ConfirmedReferenceSnapshot
      switch week {
      case 1...5: expected = ProgressionReferenceFixture.start
      case 6...10: expected = ProgressionReferenceFixture.day15
      case 11...14: expected = ProgressionReferenceFixture.day30
      default: fatalError("unreachable")
      }
      XCTAssertEqual(try references.snapshot(forWeek: week), expected, "week \(week)")
    }
    for week in [0, 15, -1] {
      XCTAssertThrowsError(try references.snapshot(forWeek: week)) { error in
        XCTAssertEqual(error as? ProgressionLoadError, .unknownReferenceWeek(week))
      }
    }
  }

  // MARK: - Sheet load formulas

  func testGeneratedWeeksResolveKgFromSheetFormulas() throws {
    // Hand computations:
    // Start (bodyweight 75, Klimmzug total-load 1RM 125, Bankdrücken 1RM 100,
    // finger added Half 30 / Open 20):
    // - week 1 Di, Klimmzug 65%: .65 * 125 - 75 = 6.25 -> 6.5 kg
    // - week 1 Di, Bankdrücken 65%: .65 * 100 = 65.0 kg
    // - week 1 Di, finger 85%: Half .85 * (75 + 30) - 75 = 14.25 -> 14.5 kg;
    //   Open .85 * (75 + 20) - 75 = 5.75 -> 6.0 kg
    // - week 4 Di, 80%: Klimmzug 100 - 75 = 25.0; Bankdrücken 80.0;
    //   finger 92.5%: Half .925 * 105 - 75 = 22.125 -> 22.0;
    //   Open .925 * 95 - 75 = 12.875 -> 13.0
    // - week 5 Di Taper, 76%: Klimmzug 95 - 75 = 20.0; Bankdrücken 76.0;
    //   Half 80%: .8 * 105 - 75 = 9.0
    // - week 5 Do/Fr, 80%: Klimmzug 25.0; Bankdrücken 80.0;
    //   Open 80%: .8 * 95 - 75 = 1.0
    //
    // Tag 15 (bodyweight 76, total-load 1RM 130, Bankdrücken 1RM 110,
    // finger added Half 30 / Open 25):
    // - week 6 Di, 80%: Klimmzug .8 * 130 - 76 = 28.0; Bankdrücken 88.0;
    //   finger 85%: Half .85 * 106 - 76 = 14.1 -> 14.0;
    //   Open .85 * 101 - 76 = 9.85 -> 10.0
    // - week 10 Di Taper, 87.5%: Klimmzug .875 * 130 - 76 = 37.75 -> 38.0;
    //   Bankdrücken .875 * 110 = 96.25 -> 96.5;
    //   Half 80%: .8 * 106 - 76 = 8.8 -> 9.0
    // - week 10 Do/Fr, 92.5%: Klimmzug .925 * 130 - 76 = 44.25 -> 44.5;
    //   Bankdrücken .925 * 110 = 101.75 -> 102.0;
    //   Open 80%: .8 * 101 - 76 = 4.8 -> 5.0
    //
    // Tag 30 (bodyweight 78, total-load 1RM 135, Bankdrücken 1RM 115,
    // finger added Half 35 / Open 30):
    // - week 11 So Kontrast, 87.5% / 80%: Klimmzug .875 * 135 - 78 = 40.125 -> 40.0;
    //   Bankdrücken .8 * 115 = 92.0; Half 90%: .9 * (78 + 35) - 78 = 23.7 -> 23.5
    // - week 12 So, finger Open 90%: .9 * (78 + 30) - 78 = 19.2 -> 19.0
    // - week 14 Di Taper, 85%: Klimmzug .85 * 135 - 78 = 36.75 -> 37.0;
    //   Bankdrücken .85 * 115 = 97.75 -> 98.0;
    //   Open 80%: .8 * (78 + 30) - 78 = 8.4 -> 8.5
    struct LiftExpectation {
      let week: Int
      let weekday: String
      let klimmzugKg: Double
      let benchKg: Double
      let fingerPercent: Double
      let fingerKg: [String: Double]
    }
    let expectations: [LiftExpectation] = [
      LiftExpectation(
        week: 1, weekday: "Di", klimmzugKg: 6.5, benchKg: 65.0,
        fingerPercent: 85, fingerKg: ["Half": 14.5, "Open": 6.0]),
      LiftExpectation(
        week: 4, weekday: "Di", klimmzugKg: 25.0, benchKg: 80.0,
        fingerPercent: 92.5, fingerKg: ["Half": 22.0, "Open": 13.0]),
      LiftExpectation(
        week: 4, weekday: "Do/Fr", klimmzugKg: 25.0, benchKg: 80.0,
        fingerPercent: 82.5, fingerKg: ["Half": 11.5, "Open": 3.5]),
      LiftExpectation(
        week: 5, weekday: "Di", klimmzugKg: 20.0, benchKg: 76.0,
        fingerPercent: 80, fingerKg: ["Half": 9.0]),
      LiftExpectation(
        week: 5, weekday: "Do/Fr", klimmzugKg: 25.0, benchKg: 80.0,
        fingerPercent: 80, fingerKg: ["Open": 1.0]),
      LiftExpectation(
        week: 6, weekday: "Di", klimmzugKg: 28.0, benchKg: 88.0,
        fingerPercent: 85, fingerKg: ["Half": 14.0, "Open": 10.0]),
      LiftExpectation(
        week: 10, weekday: "Di", klimmzugKg: 38.0, benchKg: 96.5,
        fingerPercent: 80, fingerKg: ["Half": 9.0]),
      LiftExpectation(
        week: 10, weekday: "Do/Fr", klimmzugKg: 44.5, benchKg: 102.0,
        fingerPercent: 80, fingerKg: ["Open": 5.0]),
      LiftExpectation(
        week: 11, weekday: "So", klimmzugKg: 40.0, benchKg: 92.0,
        fingerPercent: 90, fingerKg: ["Half": 23.5]),
      LiftExpectation(
        week: 12, weekday: "So", klimmzugKg: 40.0, benchKg: 92.0,
        fingerPercent: 90, fingerKg: ["Open": 19.0]),
      LiftExpectation(
        week: 14, weekday: "Di", klimmzugKg: 37.0, benchKg: 98.0,
        fingerPercent: 80, fingerKg: ["Open": 8.5]),
    ]

    let references = ProgressionReferenceFixture.confirmed
    for expectation in expectations {
      let day = try engine.day(week: expectation.week, weekday: expectation.weekday)
      let pullUp = try XCTUnwrap(day.lifts.first { $0.name == "Klimmzug" })
      let bench = try XCTUnwrap(day.lifts.first { $0.name == "Bankdrücken" })
      let pullUpKg = try ProgressionLoadResolver.resolveLift(
        pullUp, week: expectation.week, weekday: expectation.weekday, references: references)
      let benchKg = try ProgressionLoadResolver.resolveLift(
        bench, week: expectation.week, weekday: expectation.weekday, references: references)
      XCTAssertEqual(
        pullUpKg, expectation.klimmzugKg, "week \(expectation.week) \(expectation.weekday) Klimmzug"
      )
      XCTAssertEqual(
        benchKg, expectation.benchKg, "week \(expectation.week) \(expectation.weekday) Bankdrücken")

      let finger = try XCTUnwrap(
        day.finger, "week \(expectation.week) \(expectation.weekday) finger")
      XCTAssertEqual(finger.percentOfMax, expectation.fingerPercent)
      let fingerKg = try ProgressionLoadResolver.resolveFinger(
        finger, week: expectation.week, weekday: expectation.weekday, references: references)
      XCTAssertEqual(
        fingerKg, expectation.fingerKg, "week \(expectation.week) \(expectation.weekday) finger")
    }
  }

  // MARK: - Refuse missing references instead of guessing

  func testMissingReferencesThrow() throws {
    let day = try engine.day(week: 6, weekday: "Di")
    let bench = try XCTUnwrap(day.lifts.first { $0.name == "Bankdrücken" })

    let missingBench = ConfirmedReferenceSet(
      start: ConfirmedReferenceSnapshot(
        bodyweightKg: 75,
        lifts: ["Klimmzug": .totalLoadOneRepMaxKg(125)],
        fingerAddedKg: ["Half": 30, "Open": 20]),
      day15: ConfirmedReferenceSnapshot(
        bodyweightKg: 76,
        lifts: ["Klimmzug": .totalLoadOneRepMaxKg(130)],
        fingerAddedKg: ["Half": 30, "Open": 25]),
      day30: ProgressionReferenceFixture.day30
    )
    XCTAssertThrowsError(
      try ProgressionLoadResolver.resolveLift(
        bench, week: 6, weekday: "Di", references: missingBench)
    ) { error in
      XCTAssertEqual(
        error as? ProgressionLoadError, .missingLiftReference(lift: "Bankdrücken", week: 6))
    }
    XCTAssertThrowsError(
      try ProgressionPlanBuilder.makePlan(name: "missing bench", references: missingBench)
    ) { error in
      XCTAssertEqual(
        error as? ProgressionLoadError, .missingLiftReference(lift: "Bankdrücken", week: 1))
    }

    let start = ProgressionReferenceFixture.start
    let missingOpen = ConfirmedReferenceSet(
      start: ConfirmedReferenceSnapshot(
        bodyweightKg: start.bodyweightKg, lifts: start.lifts,
        fingerAddedKg: ["Half": 30]),
      day15: ProgressionReferenceFixture.day15,
      day30: ProgressionReferenceFixture.day30
    )
    let week1Day = try engine.day(week: 1, weekday: "Di")
    let finger = try XCTUnwrap(week1Day.finger)
    XCTAssertThrowsError(
      try ProgressionLoadResolver.resolveFinger(
        finger, week: 1, weekday: "Di", references: missingOpen)
    ) { error in
      XCTAssertEqual(error as? ProgressionLoadError, .missingFingerReference(grip: "Open", week: 1))
    }
  }

  // MARK: - Refuse unresolved `?` / test-day loads

  func testUnresolvedQuestionMarkAndTestDayLoadsThrow() throws {
    let references = ProgressionReferenceFixture.confirmed
    for week in [5, 10, 14] {
      let testDay = try engine.day(week: week, weekday: "So")
      XCTAssertTrue(testDay.isTestDay)
      for lift in testDay.lifts {
        XCTAssertThrowsError(
          try ProgressionLoadResolver.resolveLift(
            lift, week: week, weekday: "So", references: references)
        ) { error in
          XCTAssertEqual(
            error as? ProgressionLoadError,
            .unresolvedLiftLoad(lift: lift.name, week: week, day: "So"))
        }
      }
      let testFinger = try XCTUnwrap(testDay.finger)
      XCTAssertThrowsError(
        try ProgressionLoadResolver.resolveFinger(
          testFinger, week: week, weekday: "So", references: references)
      ) { error in
        XCTAssertEqual(
          error as? ProgressionLoadError,
          .unresolvedFingerLoad(grip: "H + O", week: week, day: "So"))
      }
    }

    // A working slot without a percentage is also unresolved (`?`).
    let unresolved = PrescribedLift(name: "Bankdrücken", rest: .seconds(180))
    XCTAssertThrowsError(
      try ProgressionLoadResolver.resolveLift(
        unresolved, week: 1, weekday: "Di", references: references)
    ) { error in
      XCTAssertEqual(
        error as? ProgressionLoadError,
        .unresolvedLiftLoad(lift: "Bankdrücken", week: 1, day: "Di"))
    }

    // Week 11 campus contrast embeds Power Slaps and has no finger load.
    let campusDay = try engine.day(week: 11, weekday: "Di")
    let campusFinger = try XCTUnwrap(campusDay.finger)
    XCTAssertNil(campusFinger.percentOfMax)
    XCTAssertThrowsError(
      try ProgressionLoadResolver.resolveFinger(
        campusFinger, week: 11, weekday: "Di", references: references)
    ) { error in
      XCTAssertEqual(
        error as? ProgressionLoadError,
        .unresolvedFingerLoad(grip: "Campus", week: 11, day: "Di"))
    }

    let unknownGrip = FingerPrescription(
      grip: "Mystery", protocolLabel: "Max Hang", sets: 1, hangsPerSet: .fixed(1),
      percentOfMax: 80)
    XCTAssertThrowsError(
      try ProgressionLoadResolver.resolveFinger(
        unknownGrip, week: 1, weekday: "Di", references: references)
    ) { error in
      XCTAssertEqual(error as? ProgressionLoadError, .unrecognizedFingerGrip("Mystery"))
    }
  }

  // MARK: - Generated 14-week plan validation and round-trip

  func testGeneratedPlanValidatesAndRoundTrips() throws {
    let plan = try ProgressionPlanBuilder.makePlan(
      name: "14-week climbing block", references: ProgressionReferenceFixture.confirmed)
    XCTAssertEqual(plan.weeks.count, 14)
    XCTAssertEqual(plan.weeks.map(\.number), Array(1...14))
    XCTAssertEqual(plan.schemaVersion, PlanFormat.currentSchemaVersion)
    XCTAssertEqual(PlanValidator.validate(plan), [])

    let week1Di = plan.weeks[0].days[0]
    XCTAssertEqual(week1Di.name, "Di")
    XCTAssertFalse(week1Di.isTestDay)
    XCTAssertEqual(week1Di.exercises.map(\.lift), ["Klimmzug", "Bankdrücken", "Half", "Open"])
    XCTAssertEqual(week1Di.exercises[0].sets.count, 4)
    XCTAssertTrue(
      week1Di.exercises[0].sets.allSatisfy {
        $0.load == .absoluteKg(6.5) && $0.reps == 12 && $0.restSeconds == 180
      })
    XCTAssertTrue(week1Di.exercises[1].sets.allSatisfy { $0.load == .absoluteKg(65.0) })
    XCTAssertTrue(
      week1Di.exercises[2].sets.allSatisfy {
        $0.load == .absoluteKg(14.5) && $0.reps == 1 && $0.restSeconds == 120
      })
    XCTAssertTrue(week1Di.exercises[3].sets.allSatisfy { $0.load == .absoluteKg(6.0) })

    let week10Di = plan.weeks[9].days[0]
    let week10Klimmzug = try XCTUnwrap(week10Di.exercises.first { $0.lift == "Klimmzug" })
    XCTAssertTrue(week10Klimmzug.sets.allSatisfy { $0.load == .absoluteKg(38.0) })
    let week10Half = try XCTUnwrap(week10Di.exercises.first { $0.lift == "Half" })
    XCTAssertTrue(week10Half.sets.allSatisfy { $0.load == .absoluteKg(9.0) })

    // Test days stay flagged and carry no guessed working loads.
    for weekIndex in [4, 9, 13] {
      let testDay = plan.weeks[weekIndex].days[2]
      XCTAssertTrue(testDay.isTestDay)
      XCTAssertEqual(testDay.name, "So")
      XCTAssertEqual(testDay.exercises.map(\.lift), ["Klimmzug", "Bankdrücken"])
      XCTAssertTrue(testDay.exercises.allSatisfy { $0.sets.isEmpty })
    }

    // Campus contrast days have no separate finger load exercise.
    let week11Di = plan.weeks[10].days[0]
    XCTAssertEqual(week11Di.exercises.map(\.lift), ["Klimmzug", "Bankdrücken"])
    XCTAssertTrue(week11Di.exercises[0].sets.allSatisfy { $0.load == .absoluteKg(40.0) })
    XCTAssertTrue(week11Di.exercises[1].sets.allSatisfy { $0.load == .absoluteKg(92.0) })

    let week14Di = plan.weeks[13].days[0]
    let week14Open = try XCTUnwrap(week14Di.exercises.first { $0.lift == "Open" })
    XCTAssertTrue(week14Open.sets.allSatisfy { $0.load == .absoluteKg(8.5) })

    let data = try PlanCodec.encode(plan)
    let decoded = try PlanCodec.decode(data)
    XCTAssertEqual(decoded, plan)
    XCTAssertEqual(decoded.schemaVersion, PlanFormat.currentSchemaVersion)
    let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    XCTAssertEqual(
      (object["schemaVersion"] as? NSNumber)?.intValue, PlanFormat.currentSchemaVersion)
  }
}
