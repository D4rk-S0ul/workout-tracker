import XCTest

@testable import WorkoutCore

final class ProgressionPhasesTests: XCTestCase {
  func testTaperWeeksMatchOracle() throws {
    let engine = ProgressionEngine.standard
    let rows = ProgressionOracle.rows.filter { $0.block == "Taper" }
    XCTAssertEqual(rows.count, 9)
    for row in rows {
      let day = try engine.day(block: row.block, week: row.week, weekday: row.weekday)
      XCTAssertEqual(day.week, row.week)
      XCTAssertEqual(day.block, row.block)
      XCTAssertEqual(day.weekday, row.weekday)
      XCTAssertEqual(day.isTestDay, row.isTestDay, "tag \(row.tag) test flag")
      XCTAssertEqual(day.lifts.map(\.name), ["Klimmzug", "Bankdrücken"])
      assertLift(day.lifts[0], matches: row.pullUp)
      assertLift(day.lifts[1], matches: row.bench)
    }
  }

  func testTaperPrescriptionsExplicitly() throws {
    let engine = ProgressionEngine.standard
    let expected: [(week: Int, days: [(String, Double, Int, Int)])] = [
      (5, [("Di", 76, 2, 5), ("Do/Fr", 80, 2, 3)]),
      (10, [("Di", 87.5, 2, 2), ("Do/Fr", 92.5, 2, 1)]),
      (14, [("Di", 85, 2, 2), ("Do/Fr", 80, 2, 1)]),
    ]
    for week in expected {
      for (weekday, percent, sets, reps) in week.days {
        let day = try engine.day(block: "Taper", week: week.week, weekday: weekday)
        XCTAssertFalse(day.isTestDay)
        for lift in day.lifts {
          XCTAssertEqual(lift.percentOfReference, percent)
          XCTAssertEqual(lift.sets, sets)
          XCTAssertEqual(lift.reps, reps)
          XCTAssertEqual(lift.rest, .seconds(180))
          XCTAssertNil(lift.testLabel)
          XCTAssertNil(lift.contrast)
        }
      }
      let testDay = try engine.day(block: "Taper", week: week.week, weekday: "So")
      XCTAssertTrue(testDay.isTestDay)
      XCTAssertTrue(testDay.lifts.allSatisfy { $0.rest == .rangeSeconds(180...300) })
    }
  }

  func testKontrastWeeksMatchOracle() throws {
    let engine = ProgressionEngine.standard
    let rows = ProgressionOracle.rows.filter { $0.block == "Kontrast" }
    XCTAssertEqual(rows.count, 9)
    for row in rows {
      let day = try engine.day(block: row.block, week: row.week, weekday: row.weekday)
      XCTAssertEqual(day.week, row.week)
      XCTAssertEqual(day.block, row.block)
      XCTAssertEqual(day.weekday, row.weekday)
      XCTAssertFalse(day.isTestDay)
      XCTAssertEqual(day.lifts.map(\.name), ["Klimmzug", "Bankdrücken"])
      for (lift, oracle) in zip(day.lifts, [row.pullUp, row.bench]) {
        XCTAssertEqual(lift.percentOfReference ?? -1, oraclePercent(oracle) * 100, accuracy: 0.0001)
        XCTAssertEqual(lift.sets, oracle.sets)
        guard case .fixed(let reps) = oracle.reps else {
          return XCTFail("Kontrast row \(row.tag) has formula reps")
        }
        XCTAssertEqual(lift.reps, reps)
        XCTAssertEqual(
          lift.rest,
          .contrast(
            heavyToExplosiveSeconds: 240, nextComplexSeconds: 180, complexes: 3))
        XCTAssertEqual(lift.contrast?.label, oracle.explosive)
      }
    }
  }

  func testKontrastExplosiveWorkAndRestDetails() throws {
    let engine = ProgressionEngine.standard
    for week in 11...13 {
      let tuesday = try engine.day(block: "Kontrast", week: week, weekday: "Di")
      let pullUp = try XCTUnwrap(tuesday.lifts.first { $0.name == "Klimmzug" })
      XCTAssertEqual(pullUp.percentOfReference, 87.5)
      XCTAssertEqual(pullUp.sets, 3)
      XCTAssertEqual(pullUp.reps, 3)
      XCTAssertEqual(pullUp.contrast?.name, "Power Slaps")
      XCTAssertEqual(pullUp.contrast?.reps, 4)
      XCTAssertEqual(pullUp.contrast?.repsPerHand, 2)
      XCTAssertEqual(pullUp.contrast?.label, "Power Slaps × 4 (2 je Hand)")

      let bench = try XCTUnwrap(tuesday.lifts.first { $0.name == "Bankdrücken" })
      XCTAssertEqual(bench.percentOfReference, 80)
      XCTAssertEqual(bench.sets, 3)
      XCTAssertEqual(bench.reps, 4)
      XCTAssertEqual(bench.contrast?.name, "Plyo-Liegestütz")
      XCTAssertEqual(bench.contrast?.reps, 4)
      XCTAssertNil(bench.contrast?.repsPerHand)
      XCTAssertEqual(bench.contrast?.label, "Plyo-Liegestütz × 4")

      let sunday = try engine.day(block: "Kontrast", week: week, weekday: "So")
      let sundayPullUp = try XCTUnwrap(sunday.lifts.first { $0.name == "Klimmzug" })
      XCTAssertEqual(sundayPullUp.contrast?.name, "Expl. Klimmzug")
      XCTAssertEqual(sundayPullUp.contrast?.reps, 4)
      XCTAssertEqual(sundayPullUp.contrast?.label, "Expl. Klimmzug × 4")
      let sundayBench = try XCTUnwrap(sunday.lifts.first { $0.name == "Bankdrücken" })
      XCTAssertEqual(sundayBench.contrast?.label, "Plyo-Liegestütz × 4")

      for weekday in ["Do/Fr"] {
        let other = try engine.day(block: "Kontrast", week: week, weekday: weekday)
        XCTAssertEqual(
          other.lifts[0].contrast?.label, "Power Slaps × 4 (2 je Hand)")
        XCTAssertEqual(other.lifts[1].contrast?.label, "Plyo-Liegestütz × 4")
      }
      for day in [tuesday, sunday] {
        for lift in day.lifts {
          XCTAssertEqual(
            lift.rest,
            .contrast(
              heavyToExplosiveSeconds: 240, nextComplexSeconds: 180, complexes: 3))
        }
      }
    }
  }

  func testTestDaysFlaggedWithUnresolvedWorkingLoads() throws {
    let engine = ProgressionEngine.standard
    for tag in ProgressionOracle.testTags {
      let row = try XCTUnwrap(ProgressionOracle.row(tag: tag))
      let day = try engine.day(block: row.block, week: row.week, weekday: row.weekday)
      XCTAssertTrue(day.isTestDay, "tag \(tag) must be flagged as a test day")
      let week = try engine.week(row.week)
      XCTAssertEqual(week.days.filter(\.isTestDay).map(\.weekday), ["So"])
      for lift in day.lifts {
        XCTAssertNil(lift.percentOfReference, "tag \(tag) must not invent a working load")
        XCTAssertNil(lift.sets)
        XCTAssertNil(lift.reps)
        XCTAssertNil(lift.contrast)
        XCTAssertEqual(lift.rest, .rangeSeconds(180...300))
        guard case .test(let label) = oracleIntensity(row, liftName: lift.name) else {
          return XCTFail("expected test label on tag \(tag)")
        }
        XCTAssertEqual(lift.testLabel, label)
      }
    }
    // Non-test days in the same weeks are not flagged.
    for week in [5, 10, 14] {
      for weekday in ["Di", "Do/Fr"] {
        let day = try engine.day(week: week, weekday: weekday)
        XCTAssertFalse(day.isTestDay)
      }
    }
  }

  func testStandardEngineCoversAll14WeeksAndDays() throws {
    let weeks = try ProgressionEngine.standard.allWeeks()
    XCTAssertEqual(weeks.map(\.number), Array(1...14))
    let expectedBlocks: [Int: String] = [
      1: "Hypertrophie", 2: "Hypertrophie", 3: "Hypertrophie", 4: "Hypertrophie",
      5: "Taper", 6: "Maximalkraft", 7: "Maximalkraft", 8: "Maximalkraft",
      9: "Maximalkraft", 10: "Taper", 11: "Kontrast", 12: "Kontrast", 13: "Kontrast",
      14: "Taper",
    ]
    for week in weeks {
      XCTAssertEqual(week.block, expectedBlocks[week.number])
      XCTAssertEqual(week.days.map(\.weekday), ["Di", "Do/Fr", "So"])
      XCTAssertTrue(week.days.allSatisfy { $0.block == week.block })
    }
  }

  func testUnknownPhaseWeekAndDayThrowTypedErrors() {
    let engine = ProgressionEngine.standard
    XCTAssertThrowsError(try engine.day(block: "Deload", week: 5, weekday: "Di")) { error in
      XCTAssertEqual(error as? ProgressionError, .unknownBlock("Deload"))
    }
    XCTAssertThrowsError(try engine.day(block: "Taper", week: 6, weekday: "Di")) { error in
      XCTAssertEqual(error as? ProgressionError, .unknownWeek(block: "Taper", week: 6))
    }
    XCTAssertThrowsError(try engine.day(block: "Kontrast", week: 10, weekday: "Di")) {
      error in
      XCTAssertEqual(error as? ProgressionError, .unknownWeek(block: "Kontrast", week: 10))
    }
    XCTAssertThrowsError(try engine.day(block: "Taper", week: 5, weekday: "Mo")) { error in
      XCTAssertEqual(
        error as? ProgressionError, .unknownDay(block: "Taper", week: 5, day: "Mo"))
    }
    XCTAssertThrowsError(try engine.day(block: "Kontrast", week: 11, weekday: "Mo")) {
      error in
      XCTAssertEqual(
        error as? ProgressionError, .unknownDay(block: "Kontrast", week: 11, day: "Mo"))
    }
  }

  // MARK: - Helpers

  private func oraclePercent(_ lift: OracleLift) -> Double {
    guard case .percent(let value) = lift.intensity else { return -1 }
    return value
  }

  private func oracleIntensity(_ row: OracleRow, liftName: String) -> OracleIntensity {
    liftName == "Klimmzug" ? row.pullUp.intensity : row.bench.intensity
  }

  private func assertLift(
    _ lift: PrescribedLift, matches oracle: OracleLift,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    switch oracle.intensity {
    case .percent(let fraction):
      XCTAssertEqual(
        lift.percentOfReference ?? -1, fraction * 100, accuracy: 0.0001, file: file, line: line)
      XCTAssertNil(lift.testLabel, file: file, line: line)
      guard case .fixed(let reps) = oracle.reps, let sets = oracle.sets else {
        return XCTFail("working row has no literal sets/reps", file: file, line: line)
      }
      XCTAssertEqual(lift.sets, sets, file: file, line: line)
      XCTAssertEqual(lift.reps, reps, file: file, line: line)
      XCTAssertEqual(lift.rest, .seconds(restMinutes(oracle) * 60), file: file, line: line)
    case .test(let label):
      XCTAssertNil(lift.percentOfReference, file: file, line: line)
      XCTAssertNil(lift.sets, file: file, line: line)
      XCTAssertNil(lift.reps, file: file, line: line)
      XCTAssertEqual(lift.testLabel, label, file: file, line: line)
      guard case .minutesRange(let range) = oracle.rest else {
        return XCTFail("test row lacks rest range", file: file, line: line)
      }
      XCTAssertEqual(
        lift.rest,
        .rangeSeconds((range.lowerBound * 60)...(range.upperBound * 60)),
        file: file, line: line)
    }
    XCTAssertNil(lift.contrast, file: file, line: line)
  }

  private func restMinutes(_ oracle: OracleLift) -> Int {
    if case .minutes(let minutes) = oracle.rest { return minutes }
    return -1
  }
}
