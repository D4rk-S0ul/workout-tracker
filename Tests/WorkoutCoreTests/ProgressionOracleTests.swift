import XCTest

final class ProgressionOracleTests: XCTestCase {
  private enum SheetExpectation: Equatable {
    case number(Double)
    case text(String)
    case formulaUnresolved
    case absent
  }

  // MARK: - Oracle fixture sanity

  func testOracleCoversAll42RowsAndSheetBlocks() {
    let rows = ProgressionOracle.rows
    XCTAssertEqual(rows.count, 42)
    XCTAssertEqual(rows.map(\.tag), Array(1...42))
    XCTAssertEqual(rows.map(\.week), (1...14).flatMap { Array(repeating: $0, count: 3) })
    XCTAssertEqual(rows.map(\.weekday), Array(repeating: ["Di", "Do/Fr", "So"], count: 14).flatMap { $0 })

    let expectedBlocks: [(ClosedRange<Int>, String)] = [
      (1...4, "Hypertrophie"), (5...5, "Taper"), (6...9, "Maximalkraft"),
      (10...10, "Taper"), (11...13, "Kontrast"), (14...14, "Taper"),
    ]
    for (weeks, block) in expectedBlocks {
      XCTAssertTrue(
        rows.filter { weeks.contains($0.week) }.allSatisfy { $0.block == block },
        "weeks \(weeks) should be \(block)"
      )
    }

    let flagged = rows.filter(\.isTestDay).map(\.tag)
    XCTAssertEqual(flagged, Array(ProgressionOracle.testTags).sorted())
    XCTAssertEqual(flagged, [15, 30, 42])
    for row in rows where row.isTestDay {
      XCTAssertNil(row.pullUp.sets)
      XCTAssertNil(row.bench.sets)
      XCTAssertEqual(row.pullUp.reps, .formulaUnresolved)
      XCTAssertEqual(row.bench.reps, .formulaUnresolved)
      guard let finger = row.finger, case .test(let label) = row.pullUp.intensity else {
        return XCTFail("test day \(row.tag) lacks a test label")
      }
      XCTAssertEqual(label.contains("Test"), true)
      XCTAssertEqual(finger.grip, "H + O")
      XCTAssertEqual(finger.protocolLabel, "7s-Max-Test")
      XCTAssertEqual(finger.durationSeconds, 7)
      XCTAssertNil(finger.percentOfMax)
      XCTAssertTrue(finger.isNewReferenceTest)
    }
  }

  // MARK: - Oracle matches the workbook independently

  func testEveryLiteralPrescriptionMatchesWorkbook() throws {
    let workbook = try SheetWorkbookReader.loadPlanSheet(
      at: SheetWorkbookReader.defaultPlanSheetPath())
    let mismatches = verify(workbook: workbook, rows: ProgressionOracle.rows)
    XCTAssertEqual(mismatches, [], mismatches.joined(separator: "\n"))
  }

  func testReadWorkbookCellsIgnoringOracleCode() throws {
    // Spot checks of the raw extractor itself, independent of the fixture:
    // shared strings, numbers, numeric-looking text and merged rest expansion.
    let workbook = try SheetWorkbookReader.loadPlanSheet(
      at: SheetWorkbookReader.defaultPlanSheetPath())
    XCTAssertEqual(workbook.rawCell("G4")?.literalText.flatMap(Double.init), 0.65)
    XCTAssertEqual(workbook.rawCell("V4")?.literalText, "Max Hang (H/O abwechselnd)")
    XCTAssertEqual(workbook.rawCell("V5")?.literalText, "Intermittierend 10 s an / 6 s Pause")
    XCTAssertEqual(workbook.rawCell("Z18")?.literalText, "Neu →")
    XCTAssertEqual(workbook.resolvedLiteral("X5"), "bis 12")
  }

  func testMergedRestCellsAreExpanded() throws {
    let workbook = try SheetWorkbookReader.loadPlanSheet(
      at: SheetWorkbookReader.defaultPlanSheetPath())
    // K4:K15 is one merged cell; K5 is not physically in the XML.
    XCTAssertNil(workbook.rawCell("K5"))
    XCTAssertEqual(workbook.mergeOrigin(of: "K5"), "K4")
    for row in 5...15 {
      XCTAssertEqual(workbook.resolvedLiteral("K\(row)"), "3", "K\(row) merged rest")
    }
    // R4:R15, R16:R17, K19:K30, R19:R30, K31:K32, R31:R32 and R43:R44 too.
    XCTAssertEqual(workbook.resolvedLiteral("R15"), "3")
    XCTAssertEqual(workbook.resolvedLiteral("R17"), "3")
    XCTAssertEqual(workbook.resolvedLiteral("K30"), "3")
    XCTAssertEqual(workbook.resolvedLiteral("R24"), "3")
    XCTAssertEqual(workbook.resolvedLiteral("K32"), "3")
    XCTAssertEqual(workbook.resolvedLiteral("K44"), "3")
    XCTAssertEqual(workbook.resolvedLiteral("R44"), "3")
    // A horizontal protocol merge (V34:AC34) must not leak into finger fields.
    XCTAssertNil(workbook.rawCell("W34"))
    XCTAssertNil(workbook.resolvedCell("W34"))
    XCTAssertNil(workbook.resolvedCell("AC34"))
    XCTAssertEqual(workbook.rawCell("V34")?.literalText, "Power Slaps im Kontrast, kein separates Fingerboard")
  }

  // MARK: - Unresolved cells are recorded, never treated as literals

  func testFormulaDerivedCellsAreUnresolved() throws {
    let workbook = try SheetWorkbookReader.loadPlanSheet(
      at: SheetWorkbookReader.defaultPlanSheetPath())
    let expected = expectedFormulaCells()
    XCTAssertEqual(workbook.formulaCells(from: 4, through: 45), expected)
    XCTAssertEqual(expected.count, 230)

    // No formula-derived cell is a fixture literal; formula caches are never
    // asserted as the prescription.
    for ref in expected {
      XCTAssertTrue(workbook.rawCell(ref)?.isFormula == true, "\(ref) should be a formula")
    }
    for row in ProgressionOracle.rows {
      for column in ["H", "O", "AA", "AB", "AD", "AE"] {
        let expectation = expectedValue(for: row, column: column, rowNumber: row.tag + 3)
        XCTAssertEqual(expectation, .absent, "\(column)\(row.tag + 3) is formula-derived")
      }
    }
  }

  func testQuestionMarkCellsAreRecordedUnresolved() throws {
    let workbook = try SheetWorkbookReader.loadPlanSheet(
      at: SheetWorkbookReader.defaultPlanSheetPath())
    let found = workbook.questionMarkCells(from: 4, through: 45)
    XCTAssertEqual(found, ProgressionOracle.questionMarkCells)
    XCTAssertEqual(found.count, 34)
    for ref in found {
      XCTAssertEqual(workbook.rawCell(ref)?.cachedFormulaValue, "?")
      XCTAssertTrue(workbook.rawCell(ref)?.isQuestionMark == true)
    }
  }

  func testTestDayFormulaRepsAndWeightsStayUnresolved() throws {
    let workbook = try SheetWorkbookReader.loadPlanSheet(
      at: SheetWorkbookReader.defaultPlanSheetPath())
    for tag in ProgressionOracle.testTags {
      guard let row = ProgressionOracle.row(tag: tag) else { return XCTFail("missing tag \(tag)") }
      let sheetRow = tag + 3
      XCTAssertNotNil(workbook.rawCell("J\(sheetRow)")?.cachedFormulaValue)
      XCTAssertNotNil(workbook.rawCell("Q\(sheetRow)")?.cachedFormulaValue)
      XCTAssertEqual(row.pullUp.reps, .formulaUnresolved)
      XCTAssertEqual(row.bench.reps, .formulaUnresolved)
      let values = expectedRowValues(row)
      XCTAssertEqual(values["J\(sheetRow)"], .formulaUnresolved)
      XCTAssertEqual(values["Q\(sheetRow)"], .formulaUnresolved)
    }
  }

  // MARK: - Extractor / fixture failure behavior

  func testMissingWorkbookThrows() {
    XCTAssertThrowsError(
      try SheetWorkbookReader.loadPlanSheet(at: "/nonexistent/Krafttraining.xlsx")
    ) { error in
      guard case SheetWorkbookError.fileNotFound = error else {
        return XCTFail("expected fileNotFound, got \(error)")
      }
    }
  }

  func testOracleComparisonFailsOnMissingOrChangedCell() throws {
    let workbook = try SheetWorkbookReader.loadPlanSheet(
      at: SheetWorkbookReader.defaultPlanSheetPath())
    XCTAssertEqual(verify(workbook: workbook, rows: ProgressionOracle.rows), [])

    var missingCells = workbook.rawCells
    missingCells.removeValue(forKey: "G4")
    let missingWorkbook = SheetWorkbook(
      rawCells: missingCells, mergedRanges: workbook.mergedRanges,
      mergeOrigins: workbook.mergeOrigins, sheetRows: workbook.sheetRows
    )
    let missingMismatches = verify(workbook: missingWorkbook, rows: ProgressionOracle.rows)
    XCTAssertTrue(
      missingMismatches.contains { $0.hasPrefix("G4:") },
      "missing cell must fail: \(missingMismatches.prefix(3))"
    )

    var changedCells = workbook.rawCells
    changedCells["G4"] = SheetCell(kind: .literal("0.66"))
    let changedWorkbook = SheetWorkbook(
      rawCells: changedCells, mergedRanges: workbook.mergedRanges,
      mergeOrigins: workbook.mergeOrigins, sheetRows: workbook.sheetRows
    )
    let changedMismatches = verify(workbook: changedWorkbook, rows: ProgressionOracle.rows)
    XCTAssertTrue(
      changedMismatches.contains { $0.hasPrefix("G4:") },
      "changed cell must fail: \(changedMismatches.prefix(3))"
    )
  }

  // MARK: - Comparison

  private func verify(workbook: SheetWorkbook, rows: [OracleRow]) -> [String] {
    var mismatches: [String] = []
    for row in rows {
      for (ref, expected) in expectedRowValues(row) {
        let actual = workbookValue(workbook, ref: ref)
        if actual != expected {
          mismatches.append("\(ref): expected \(expected), got \(actual)")
        }
      }
    }
    return mismatches.sorted()
  }

  private func workbookValue(_ workbook: SheetWorkbook, ref: String) -> SheetExpectation {
    guard let cell = workbook.resolvedCell(ref) else { return .absent }
    switch cell.kind {
    case .formula:
      return .formulaUnresolved
    case .literal(let text):
      if let value = Double(text) { return .number(value) }
      return .text(text)
    }
  }

  private func expectedRowValues(_ row: OracleRow) -> [String: SheetExpectation] {
    let sheetRow = row.tag + 3
    var values: [String: SheetExpectation] = [:]
    func set(_ value: SheetExpectation, column: String) {
      values["\(column)\(sheetRow)"] = value
    }

    set(.number(Double(row.tag)), column: "B")
    set(.number(Double(row.week)), column: "C")
    set(.text(row.block), column: "D")
    set(.text(row.weekday), column: "E")

    let liftColumns: [(lift: OracleLift, intensity: String, sets: String, reps: String, rest: String, explosive: String)] = [
      (row.pullUp, "G", "I", "J", "K", "L"),
      (row.bench, "N", "P", "Q", "R", "S"),
    ]
    for item in liftColumns {
      let lift = item.lift
      set(intensityExpectation(lift.intensity), column: item.intensity)
      if let sets = lift.sets {
        set(.number(Double(sets)), column: item.sets)
      } else {
        set(.absent, column: item.sets)
      }
      switch lift.reps {
      case .fixed(let reps): set(.number(Double(reps)), column: item.reps)
      case .formulaUnresolved: set(.formulaUnresolved, column: item.reps)
      }
      set(restExpectation(lift.rest), column: item.rest)
      if let explosive = lift.explosive {
        set(.text(explosive), column: item.explosive)
      } else {
        set(.absent, column: item.explosive)
      }
    }

    if let finger = row.finger {
      set(finger.grip.map(SheetExpectation.text) ?? .absent, column: "U")
      set(finger.protocolLabel.map(SheetExpectation.text) ?? .absent, column: "V")
      set(finger.sets.map { .number(Double($0)) } ?? .absent, column: "W")
      if let hangs = finger.hangsPerSet {
        switch hangs {
        case .fixed(let count): set(.number(Double(count)), column: "X")
        case .upTo(let count): set(.text("bis \(count)"), column: "X")
        }
      } else {
        set(.absent, column: "X")
      }
      set(finger.durationSeconds.map { .number(Double($0)) } ?? .absent, column: "Y")
      if finger.isNewReferenceTest {
        set(.text("Neu →"), column: "Z")
      } else {
        set(finger.percentOfMax.map { .number($0) } ?? .absent, column: "Z")
      }
      set(finger.rest.map(restExpectation) ?? .absent, column: "AC")
    } else {
      for column in ["U", "V", "W", "X", "Y", "Z", "AC"] {
        set(.absent, column: column)
      }
    }
    return values
  }

  private func expectedValue(
    for row: OracleRow, column: String, rowNumber: Int
  ) -> SheetExpectation {
    expectedRowValues(row)["\(column)\(rowNumber)"] ?? .absent
  }

  private func intensityExpectation(_ intensity: OracleIntensity) -> SheetExpectation {
    switch intensity {
    case .percent(let value): return .number(value)
    case .test(let label): return .text(label)
    }
  }

  private func restExpectation(_ rest: OracleRest) -> SheetExpectation {
    switch rest {
    case .minutes(let minutes): return .number(Double(minutes))
    case .minutesRange, .contrast, .dash: return .text(rest.cellText)
    }
  }

  private func expectedFormulaCells() -> Set<String> {
    var refs: Set<String> = []
    func add(_ column: String, _ rows: [Int]) {
      for row in rows { refs.insert("\(column)\(row)") }
    }
    let hORows = (4...44).filter { $0 != 18 && $0 != 33 }
    add("H", hORows)
    add("O", hORows)
    add("J", [18, 33, 45])
    add("Q", [18, 33, 45])
    let aaMissing: Set<Int> = [17, 32, 34, 35, 37, 38, 39, 40, 41, 43, 44]
    add("AA", (4...45).filter { !aaMissing.contains($0) })
    let abMissing: Set<Int> = [16, 31, 34, 35, 36, 37, 38, 40, 41, 42, 44]
    add("AB", (4...45).filter { !abMissing.contains($0) })
    add("AD", Array(4...45))
    add("AE", Array(4...45))
    return refs
  }
}
