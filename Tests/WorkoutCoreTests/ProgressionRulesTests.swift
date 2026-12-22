import XCTest

@testable import WorkoutCore

final class ProgressionRulesTests: XCTestCase {
  func testHypertrophieMatchesOracle() throws {
    let engine = ProgressionEngine.standard
    let rows = ProgressionOracle.rows.filter { $0.block == "Hypertrophie" }
    XCTAssertEqual(rows.count, 12)
    for row in rows {
      let day = try engine.day(block: row.block, week: row.week, weekday: row.weekday)
      assertWorkingDay(day, matches: row)
    }
  }

  func testMaximalkraftMatchesOracle() throws {
    let engine = ProgressionEngine.standard
    let rows = ProgressionOracle.rows.filter { $0.block == "Maximalkraft" }
    XCTAssertEqual(rows.count, 12)
    for row in rows {
      let day = try engine.day(block: row.block, week: row.week, weekday: row.weekday)
      assertWorkingDay(day, matches: row)
    }
  }

  func testHypertrophiePercentSetAndRepSequence() throws {
    let engine = ProgressionEngine.standard
    let expected: [(week: Int, percent: Double, reps: Int)] = [
      (1, 65, 12), (2, 70, 10), (3, 75, 8), (4, 80, 6),
    ]
    for item in expected {
      for weekday in ["Di", "Do/Fr", "So"] {
        let day = try engine.day(block: "Hypertrophie", week: item.week, weekday: weekday)
        XCTAssertEqual(day.lifts.count, 2)
        for lift in day.lifts {
          XCTAssertEqual(lift.percentOfReference, item.percent)
          XCTAssertEqual(lift.sets, 4)
          XCTAssertEqual(lift.reps, item.reps)
          XCTAssertEqual(lift.rest, .seconds(180))
        }
      }
    }
  }

  func testMaximalkraftLaneIncrementsPerWeek() throws {
    let engine = ProgressionEngine.standard
    let lanes: [(weekday: String, base: Double, sets: Int, reps: Int)] = [
      ("Di", 80, 4, 6), ("Do/Fr", 85, 4, 4), ("So", 91.25, 3, 2),
    ]
    for lane in lanes {
      for weekOffset in 0..<4 {
        let day = try engine.day(
          block: "Maximalkraft", week: 6 + weekOffset, weekday: lane.weekday)
        for lift in day.lifts {
          XCTAssertEqual(
            lift.percentOfReference ?? -1, lane.base + Double(weekOffset) * 1.5,
            accuracy: 0.0001)
          XCTAssertEqual(lift.sets, lane.sets)
          XCTAssertEqual(lift.reps, lane.reps)
          XCTAssertEqual(lift.rest, .seconds(180))
        }
      }
    }
  }

  func testGeneratedWeekHasAllLanesInOrder() throws {
    let week = try ProgressionEngine.standard.week(1)
    XCTAssertEqual(week.number, 1)
    XCTAssertEqual(week.block, "Hypertrophie")
    XCTAssertEqual(week.days.map(\.weekday), ["Di", "Do/Fr", "So"])
    XCTAssertTrue(week.days.allSatisfy { !$0.isTestDay })
  }

  func testUnknownBlockWeekAndDayThrowTypedErrors() {
    let engine = ProgressionEngine.standard
    XCTAssertThrowsError(try engine.day(block: "Unbekannt", week: 1, weekday: "Di")) { error in
      XCTAssertEqual(error as? ProgressionError, .unknownBlock("Unbekannt"))
    }
    XCTAssertThrowsError(try engine.day(block: "Hypertrophie", week: 5, weekday: "Di")) {
      error in
      XCTAssertEqual(
        error as? ProgressionError, .unknownWeek(block: "Hypertrophie", week: 5))
    }
    XCTAssertThrowsError(try engine.day(block: "Hypertrophie", week: 1, weekday: "Mo")) {
      error in
      XCTAssertEqual(
        error as? ProgressionError,
        .unknownDay(block: "Hypertrophie", week: 1, day: "Mo"))
    }
    XCTAssertThrowsError(try engine.day(week: 15, weekday: "Di")) { error in
      XCTAssertEqual(error as? ProgressionError, .unknownPlanWeek(week: 15))
    }
  }

  func testTestOnlyBlockUsesItsOwnWeekCountAndPercentStep() throws {
    // Deliberately unlike the sheet: 3 weeks, +2.5 percentage points/week,
    // -1 rep/week, two custom lanes. The engine must compute these inputs.
    let spec = LinearBlockSpec(
      weekCount: 3,
      percentStepPerWeek: 2.5,
      repsStepPerWeek: -1,
      lanes: [
        ProgressionLane(
          weekday: "Mo", startPercent: 50, sets: 5, startReps: 10, restSeconds: 90),
        ProgressionLane(
          weekday: "Mi", startPercent: 60, sets: 3, startReps: 8, restSeconds: 120),
      ]
    )
    let engine = ProgressionEngine(blocks: [
      ScheduledBlock(name: "Testblock", startWeek: 1, rule: .linear(spec))
    ])

    let week1Monday = try engine.day(block: "Testblock", week: 1, weekday: "Mo")
    XCTAssertEqual(week1Monday.lifts.map(\.name), ["Klimmzug", "Bankdrücken"])
    for lift in week1Monday.lifts {
      XCTAssertEqual(lift.percentOfReference, 50)
      XCTAssertEqual(lift.sets, 5)
      XCTAssertEqual(lift.reps, 10)
      XCTAssertEqual(lift.rest, .seconds(90))
    }

    let week3Monday = try engine.day(block: "Testblock", week: 3, weekday: "Mo")
    for lift in week3Monday.lifts {
      XCTAssertEqual(lift.percentOfReference, 55)
      XCTAssertEqual(lift.reps, 8)
    }
    let week3Wednesday = try engine.day(block: "Testblock", week: 3, weekday: "Mi")
    for lift in week3Wednesday.lifts {
      XCTAssertEqual(lift.percentOfReference, 65)
      XCTAssertEqual(lift.sets, 3)
      XCTAssertEqual(lift.reps, 6)
    }

    // The test-only block really has 3 weeks: a 4th week is refused, not
    // silently borrowed from the sheet's 14-week schedule.
    XCTAssertThrowsError(try engine.day(block: "Testblock", week: 4, weekday: "Mo")) {
      error in
      XCTAssertEqual(
        error as? ProgressionError, .unknownWeek(block: "Testblock", week: 4))
    }
    XCTAssertNotEqual(engine.blocks, ProgressionEngine.standard.blocks)
  }

  // MARK: - Oracle comparison helpers

  private func assertWorkingDay(
    _ day: PrescribedDay, matches row: OracleRow,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    XCTAssertEqual(day.week, row.week, file: file, line: line)
    XCTAssertEqual(day.block, row.block, file: file, line: line)
    XCTAssertEqual(day.weekday, row.weekday, file: file, line: line)
    XCTAssertFalse(day.isTestDay, file: file, line: line)
    XCTAssertEqual(day.lifts.map(\.name), ["Klimmzug", "Bankdrücken"], file: file, line: line)
    assertWorkingLift(day.lifts[0], matches: row.pullUp, file: file, line: line)
    assertWorkingLift(day.lifts[1], matches: row.bench, file: file, line: line)
  }

  private func assertWorkingLift(
    _ lift: PrescribedLift, matches oracle: OracleLift,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    switch oracle.intensity {
    case .percent(let fraction):
      XCTAssertEqual(
        lift.percentOfReference ?? -1, fraction * 100, accuracy: 0.0001, file: file, line: line)
    case .test(let label):
      XCTFail("unexpected test-day lift \(label) in working-rules test", file: file, line: line)
    }
    switch oracle.reps {
    case .fixed(let reps):
      XCTAssertEqual(lift.reps, reps, file: file, line: line)
    case .formulaUnresolved:
      XCTFail("test-day formula in working-rules test", file: file, line: line)
    }
    XCTAssertEqual(lift.sets, oracle.sets, file: file, line: line)
    switch oracle.rest {
    case .minutes(let minutes):
      XCTAssertEqual(lift.rest, .seconds(minutes * 60), file: file, line: line)
    default:
      XCTFail(
        "unexpected non-minute rest \(oracle.rest) in working-rules test",
        file: file, line: line)
    }
    XCTAssertNil(lift.testLabel, file: file, line: line)
  }
}
