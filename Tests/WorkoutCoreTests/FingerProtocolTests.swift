import XCTest

@testable import WorkoutCore

final class FingerProtocolTests: XCTestCase {
  func testAllFingerPrescriptionsMatchOracle() throws {
    let engine = ProgressionEngine.standard
    let rows = ProgressionOracle.rows
    XCTAssertEqual(rows.count, 42)
    for row in rows {
      let day = try engine.day(block: row.block, week: row.week, weekday: row.weekday)
      guard let oracle = row.finger else {
        XCTAssertNil(day.finger, "tag \(row.tag) should have no finger protocol")
        continue
      }
      guard let finger = day.finger else {
        XCTFail("tag \(row.tag) is missing its finger protocol")
        continue
      }
      assertFinger(finger, matches: oracle, tag: row.tag)
    }
  }

  func testNormalBlocksMaxHangAndIntermittentSchedules() throws {
    let engine = ProgressionEngine.standard
    for startWeek in [1, 6] {
      let maxHangPercents = [85.0, 87.5, 90, 92.5]
      let intermittentPercents = [80.0, 80, 82.5, 82.5]
      for offset in 0..<4 {
        let week = startWeek + offset

        for weekday in ["Di", "So"] {
          let day = try engine.day(week: week, weekday: weekday)
          let finger = try XCTUnwrap(day.finger)
          XCTAssertEqual(finger.grip, "H/O")
          XCTAssertEqual(finger.protocolLabel, "Max Hang (H/O abwechselnd)")
          XCTAssertEqual(finger.sets, 6)
          XCTAssertEqual(finger.hangsPerSet, .fixed(1))
          XCTAssertEqual(finger.durationSeconds, 7)
          XCTAssertEqual(finger.percentOfMax ?? -1, maxHangPercents[offset], accuracy: 0.0001)
          XCTAssertEqual(finger.rest, .seconds(120))
          XCTAssertFalse(finger.isNewReferenceTest)
        }

        let thursday = try engine.day(week: week, weekday: "Do/Fr")
        let finger = try XCTUnwrap(thursday.finger)
        XCTAssertEqual(finger.grip, week % 2 == 1 ? "H → O" : "O → H")
        XCTAssertEqual(finger.protocolLabel, "Intermittierend 10 s an / 6 s Pause")
        XCTAssertEqual(finger.sets, 2)
        XCTAssertEqual(finger.hangsPerSet, .upTo(12))
        XCTAssertEqual(finger.durationSeconds, 10)
        XCTAssertEqual(finger.percentOfMax ?? -1, intermittentPercents[offset], accuracy: 0.0001)
        XCTAssertEqual(finger.rest, .seconds(240))
        XCTAssertFalse(finger.isNewReferenceTest)
      }
    }
    // Week 6 resets both percentages and the alternating grip (even week).
    XCTAssertEqual(try engine.day(week: 6, weekday: "So").finger?.percentOfMax, 85)
    XCTAssertEqual(try engine.day(week: 6, weekday: "Do/Fr").finger?.grip, "O → H")
    XCTAssertEqual(try engine.day(week: 5, weekday: "Do/Fr").finger?.grip, "Open")
  }

  func testTaperFingerProtocols() throws {
    let engine = ProgressionEngine.standard

    for (weekday, grip) in [("Di", "Half"), ("Do/Fr", "Open")] {
      let week5 = try XCTUnwrap(try engine.day(week: 5, weekday: weekday).finger)
      XCTAssertEqual(week5.grip, grip)
      XCTAssertEqual(week5.protocolLabel, "Intermittierend 10 s an / 6 s Pause")
      XCTAssertEqual(week5.sets, 1)
      XCTAssertEqual(week5.hangsPerSet, .fixed(6))
      XCTAssertEqual(week5.durationSeconds, 10)
      XCTAssertEqual(week5.percentOfMax, 80)
      XCTAssertEqual(week5.rest, ProgressionRest.none)
      XCTAssertFalse(week5.isNewReferenceTest)

      let week10 = try XCTUnwrap(try engine.day(week: 10, weekday: weekday).finger)
      XCTAssertEqual(week10.grip, grip)
      XCTAssertEqual(week10.protocolLabel, "Max Hang")
      XCTAssertEqual(week10.sets, 3)
      XCTAssertEqual(week10.hangsPerSet, .fixed(1))
      XCTAssertEqual(week10.durationSeconds, 5)
      XCTAssertEqual(week10.percentOfMax, 80)
      XCTAssertEqual(week10.rest, .seconds(120))
    }

    let week14Tuesday = try XCTUnwrap(try engine.day(week: 14, weekday: "Di").finger)
    XCTAssertEqual(week14Tuesday.grip, "Open")
    XCTAssertEqual(week14Tuesday.protocolLabel, "Max Hang")
    XCTAssertEqual(week14Tuesday.sets, 3)
    XCTAssertEqual(week14Tuesday.hangsPerSet, .fixed(1))
    XCTAssertEqual(week14Tuesday.durationSeconds, 5)
    XCTAssertEqual(week14Tuesday.percentOfMax, 80)
    XCTAssertEqual(week14Tuesday.rest, .seconds(120))

    XCTAssertNil(try engine.day(week: 14, weekday: "Do/Fr").finger)
  }

  func testKontrastSundaysAndCampusOnlyDays() throws {
    let engine = ProgressionEngine.standard
    let sundayGrips = [11: "Half", 12: "Open", 13: "Half"]

    for week in 11...13 {
      let sunday = try XCTUnwrap(try engine.day(week: week, weekday: "So").finger)
      XCTAssertEqual(sunday.grip, sundayGrips[week])
      XCTAssertEqual(sunday.protocolLabel, "Max Hang")
      XCTAssertEqual(sunday.sets, 3)
      XCTAssertEqual(sunday.hangsPerSet, .fixed(1))
      XCTAssertEqual(sunday.durationSeconds, 5)
      XCTAssertEqual(sunday.percentOfMax, 90)
      XCTAssertEqual(sunday.rest, .seconds(120))
      XCTAssertFalse(sunday.isNewReferenceTest)

      for weekday in ["Di", "Do/Fr"] {
        let campus = try XCTUnwrap(try engine.day(week: week, weekday: weekday).finger)
        XCTAssertEqual(campus.grip, "Campus")
        XCTAssertEqual(
          campus.protocolLabel, "Power Slaps im Kontrast, kein separates Fingerboard")
        XCTAssertNil(campus.sets)
        XCTAssertNil(campus.hangsPerSet)
        XCTAssertNil(campus.durationSeconds)
        XCTAssertNil(campus.percentOfMax)
        XCTAssertNil(campus.rest)
        XCTAssertFalse(campus.isNewReferenceTest)
      }
    }
  }

  func testTestDaysUse7sMaxTestWithUnresolvedWeight() throws {
    let engine = ProgressionEngine.standard
    for tag in ProgressionOracle.testTags {
      let row = try XCTUnwrap(ProgressionOracle.row(tag: tag))
      let finger = try XCTUnwrap(
        try engine.day(week: row.week, weekday: row.weekday).finger,
        "tag \(tag) test day")
      XCTAssertEqual(finger.grip, "H + O")
      XCTAssertEqual(finger.protocolLabel, "7s-Max-Test")
      XCTAssertNil(finger.sets)
      XCTAssertNil(finger.hangsPerSet)
      XCTAssertEqual(finger.durationSeconds, 7)
      XCTAssertNil(finger.percentOfMax)
      XCTAssertEqual(finger.rest, .seconds(180))
      XCTAssertTrue(finger.isNewReferenceTest)
    }
  }

  func testMissingOrInvalidProtocolThrows() {
    let validLiftSpec = LinearBlockSpec(
      weekCount: 1,
      percentStepPerWeek: 0,
      repsStepPerWeek: 0,
      lanes: [
        ProgressionLane(
          weekday: "Di", startPercent: 65, sets: 4, startReps: 8, restSeconds: 180)
      ]
    )

    // Schedule lacks a protocol entry for a scheduled training day.
    let missingSchedule = FingerSchedule(weeks: [
      FingerScheduledWeek(days: [
        FingerScheduledDay(weekday: "Do/Fr", rule: .none)
      ])
    ])
    let missingEngine = ProgressionEngine(blocks: [
      ScheduledBlock(
        name: "Broken", startWeek: 1, rule: .linear(validLiftSpec),
        fingerRule: .schedule(missingSchedule))
    ])
    XCTAssertThrowsError(
      try missingEngine.day(block: "Broken", week: 1, weekday: "Di")
    ) { error in
      XCTAssertEqual(
        error as? ProgressionError,
        .missingFingerProtocol(block: "Broken", week: 1, day: "Di"))
    }

    // Invalid mechanical protocol: zero sets.
    let invalidMechanics = FingerSchedule(weeks: [
      FingerScheduledWeek(days: [
        FingerScheduledDay(
          weekday: "Di",
          rule: .prescription(
            FingerDaySpec(
              grip: "H/O",
              protocolSpec: .maxHang(
                sets: 0, hangs: 1, durationSeconds: 7, restSeconds: 120,
                alternatingGrip: true),
              percentOfMax: 85)))
      ])
    ])
    assertInvalidProtocol(
      fingerRule: .schedule(invalidMechanics), liftSpec: validLiftSpec)

    // Missing percentage for an intermittent protocol.
    let missingPercent = FingerSchedule(weeks: [
      FingerScheduledWeek(days: [
        FingerScheduledDay(
          weekday: "Di",
          rule: .prescription(
            FingerDaySpec(
              grip: "H → O",
              protocolSpec: .intermittent(
                sets: 2, hangs: .upTo(12), workSeconds: 10, pauseSeconds: 6,
                restSeconds: 240))))
      ])
    ])
    assertInvalidProtocol(
      fingerRule: .schedule(missingPercent), liftSpec: validLiftSpec)

    // Out-of-range percentage.
    let badPercent = FingerSchedule(weeks: [
      FingerScheduledWeek(days: [
        FingerScheduledDay(
          weekday: "Di",
          rule: .prescription(
            FingerDaySpec(
              grip: "Half",
              protocolSpec: .maxHang(
                sets: 3, hangs: 1, durationSeconds: 5, restSeconds: 120,
                alternatingGrip: false),
              percentOfMax: 120)))
      ])
    ])
    assertInvalidProtocol(
      fingerRule: .schedule(badPercent), liftSpec: validLiftSpec)

    // Linear finger schedule whose per-week percentages do not cover weekCount.
    var shortSpec = NormalLinearFingerSpec.standard
    shortSpec.maxHangPercents = [85, 87.5]
    assertInvalidProtocol(
      fingerRule: .normalLinear(shortSpec), liftSpec: validLiftSpec)

    // Explicit `.none` is a valid absence, distinct from a missing entry.
    let noneEngine = ProgressionEngine(blocks: [
      ScheduledBlock(
        name: "Rest", startWeek: 1, rule: .linear(validLiftSpec),
        fingerRule: .schedule(
          FingerSchedule(weeks: [
            FingerScheduledWeek(days: [FingerScheduledDay(weekday: "Di", rule: .none)])
          ])))
    ])
    XCTAssertNil(try? noneEngine.day(block: "Rest", week: 1, weekday: "Di").finger)
  }

  // MARK: - Helpers

  private func assertInvalidProtocol(
    fingerRule: FingerBlockRule, liftSpec: LinearBlockSpec,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let engine = ProgressionEngine(blocks: [
      ScheduledBlock(
        name: "Invalid", startWeek: 1, rule: .linear(liftSpec),
        fingerRule: fingerRule)
    ])
    XCTAssertThrowsError(
      try engine.day(block: "Invalid", week: 1, weekday: "Di"),
      file: file, line: line
    ) { error in
      guard case .invalidFingerProtocol = error as? ProgressionError else {
        return XCTFail("expected invalidFingerProtocol, got \(error)", file: file, line: line)
      }
    }
  }

  private func assertFinger(
    _ finger: FingerPrescription, matches oracle: OracleFinger, tag: Int,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    guard let grip = oracle.grip else {
      return XCTFail("tag \(tag) oracle grip is missing", file: file, line: line)
    }
    XCTAssertEqual(finger.grip, grip, "tag \(tag)", file: file, line: line)
    guard let label = oracle.protocolLabel else {
      return XCTFail("tag \(tag) oracle protocol label is missing", file: file, line: line)
    }
    XCTAssertEqual(finger.protocolLabel, label, "tag \(tag)", file: file, line: line)
    XCTAssertEqual(finger.sets, oracle.sets, "tag \(tag)", file: file, line: line)
    assertHangs(
      finger.hangsPerSet, matches: oracle.hangsPerSet, tag: tag, file: file, line: line)
    XCTAssertEqual(
      finger.durationSeconds, oracle.durationSeconds, "tag \(tag)", file: file, line: line)
    if let percent = oracle.percentOfMax {
      XCTAssertEqual(
        finger.percentOfMax ?? -1, percent * 100, accuracy: 0.0001, "tag \(tag)",
        file: file, line: line)
    } else {
      XCTAssertNil(finger.percentOfMax, "tag \(tag)", file: file, line: line)
    }
    XCTAssertEqual(
      finger.isNewReferenceTest, oracle.isNewReferenceTest, "tag \(tag)", file: file, line: line)
    assertRest(finger.rest, matches: oracle.rest, tag: tag, file: file, line: line)
  }

  private func assertHangs(
    _ actual: FingerHangs?, matches expected: OracleHangCount?, tag: Int,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    switch (actual, expected) {
    case (nil, nil):
      break
    case (.fixed(let actual), .fixed(let expected)):
      XCTAssertEqual(actual, expected, "tag \(tag)", file: file, line: line)
    case (.upTo(let actual), .upTo(let expected)):
      XCTAssertEqual(actual, expected, "tag \(tag)", file: file, line: line)
    default:
      XCTFail(
        "tag \(tag) hangs mismatch: \(String(describing: actual)) vs "
          + "\(String(describing: expected))",
        file: file, line: line)
    }
  }

  private func assertRest(
    _ actual: ProgressionRest?, matches expected: OracleRest?, tag: Int,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    switch (actual, expected) {
    case (nil, nil):
      break
    case (.some(let actual), .some(.minutes(let minutes))):
      XCTAssertEqual(actual, .seconds(minutes * 60), "tag \(tag)", file: file, line: line)
    case (.some(let actual), .some(.dash)):
      XCTAssertEqual(actual, ProgressionRest.none, "tag \(tag)", file: file, line: line)
    default:
      XCTFail(
        "tag \(tag) rest mismatch: \(String(describing: actual)) vs "
          + "\(String(describing: expected))",
        file: file, line: line)
    }
  }
}
