import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// Test-only reader for the reference workbook. It deliberately knows nothing
/// about the progression engine: it unzips the `.xlsx`, parses the XML parts,
/// and exposes raw cells plus merged-cell expansion. Any mismatch against the
/// hand-written oracle fixture is reported as a test failure.
enum SheetWorkbookError: Error, CustomStringConvertible, Equatable {
  case fileNotFound(String)
  case unzipFailed(entry: String, status: Int32)
  case malformedXML(entry: String)
  case malformedReference(String)

  var description: String {
    switch self {
    case .fileNotFound(let path):
      return "workbook not found at \(path)"
    case .unzipFailed(let entry, let status):
      return "unzip failed for \(entry) (status \(status))"
    case .malformedXML(let entry):
      return "malformed XML in \(entry)"
    case .malformedReference(let ref):
      return "malformed cell reference \(ref)"
    }
  }
}

struct SheetCell: Equatable {
  enum Kind: Equatable {
    case literal(String)
    case formula(cachedValue: String?)
  }

  var kind: Kind

  var isFormula: Bool {
    if case .formula = kind { return true }
    return false
  }

  var cachedFormulaValue: String? {
    if case .formula(let cached) = kind { return cached }
    return nil
  }

  var literalText: String? {
    if case .literal(let text) = kind { return text }
    return nil
  }

  var isQuestionMark: Bool { cachedFormulaValue == "?" }
}

struct SheetWorkbook {
  /// Cells physically present in the XML (no merged expansion).
  let rawCells: [String: SheetCell]
  /// Every merged range as written (`K4:K15`).
  let mergedRanges: [String]
  /// Covered cell reference -> top-left origin reference.
  let mergeOrigins: [String: String]
  /// Whether a cell or merged cell has a literal value (used by tests that
  /// check every literal Plan-sheet prescription against the fixture).
  let sheetRows: ClosedRange<Int>

  func rawCell(_ ref: String) -> SheetCell? { rawCells[ref] }

  /// Raw cell, or the origin cell when `ref` is covered by a merge. This is
  /// how merged rest cells are expanded to every row they cover.
  func displayCell(_ ref: String) -> SheetCell? {
    if let cell = rawCells[ref] { return cell }
    if let origin = mergeOrigins[ref] { return rawCells[origin] }
    return nil
  }

  /// A prescription field lookup: a raw cell, or a cell covered by a
  /// same-column vertical merge (the merged rest cells). Horizontal merges
  /// (a protocol label spanning V:AC) do not turn into values for the other
  /// columns of the span.
  func resolvedCell(_ ref: String) -> SheetCell? {
    if let cell = rawCells[ref] { return cell }
    if let origin = mergeOrigins[ref],
      SheetReference.column(of: origin) == SheetReference.column(of: ref)
    {
      return rawCells[origin]
    }
    return nil
  }

  func resolvedLiteral(_ ref: String) -> String? { resolvedCell(ref)?.literalText }

  func displayValue(_ ref: String) -> String? { displayCell(ref)?.literalText }

  func isMergedCovered(_ ref: String) -> Bool { mergeOrigins[ref] != nil }

  func mergeOrigin(of ref: String) -> String? { mergeOrigins[ref] }

  /// All raw formula cells on the Plansheet rows, in stable order.
  func formulaCells(from firstRow: Int, through lastRow: Int) -> Set<String> {
    var result: Set<String> = []
    for (ref, cell) in rawCells where cell.isFormula {
      if let row = SheetReference.row(of: ref), (firstRow...lastRow).contains(row) {
        result.insert(ref)
      }
    }
    return result
  }

  func questionMarkCells(from firstRow: Int, through lastRow: Int) -> Set<String> {
    var result: Set<String> = []
    for (ref, cell) in rawCells where cell.isQuestionMark {
      if let row = SheetReference.row(of: ref), (firstRow...lastRow).contains(row) {
        result.insert(ref)
      }
    }
    return result
  }
}

enum SheetReference {
  static func row(of ref: String) -> Int? {
    let digits = ref.drop(while: { $0.isLetter })
    return Int(digits)
  }

  static func column(of ref: String) -> String? {
    let letters = String(ref.prefix(while: { $0.isLetter }))
    return letters.isEmpty ? nil : letters
  }

  static func columnIndex(_ letters: String) -> Int? {
    guard !letters.isEmpty, letters.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
    var value = 0
    for scalar in letters.uppercased().unicodeScalars {
      value = value * 26 + Int(scalar.value) - 64
    }
    return value
  }

  static func columnLetters(_ index: Int) -> String {
    var n = index
    var letters = ""
    while n > 0 {
      let remainder = (n - 1) % 26
      letters = String(UnicodeScalar(65 + remainder)!) + letters
      n = (n - 1) / 26
    }
    return letters
  }

  static func parse(_ ref: String) throws -> (column: Int, row: Int) {
    guard let row = row(of: ref), let letters = column(of: ref),
      let col = columnIndex(letters)
    else { throw SheetWorkbookError.malformedReference(ref) }
    return (col, row)
  }
}

enum SheetWorkbookReader {
  static func defaultPlanSheetPath() -> String {
    let source = URL(fileURLWithPath: #filePath)
    let root = source.deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent()
    let bySource = root.appendingPathComponent("reference/Krafttraining.xlsx").path
    if FileManager.default.fileExists(atPath: bySource) { return bySource }
    return FileManager.default.currentDirectoryPath + "/reference/Krafttraining.xlsx"
  }

  static func loadPlanSheet(at path: String) throws -> SheetWorkbook {
    guard FileManager.default.fileExists(atPath: path) else {
      throw SheetWorkbookError.fileNotFound(path)
    }
    let sharedStringsData = try unzip(path: path, entry: "xl/sharedStrings.xml")
    let sharedStrings = try parseSharedStrings(sharedStringsData)
    let sheetData = try unzip(path: path, entry: "xl/worksheets/sheet1.xml")
    let (cells, mergedRanges) = try parseSheet(sheetData, sharedStrings: sharedStrings)
    let origins = try expandMerges(mergedRanges)
    return SheetWorkbook(
      rawCells: cells,
      mergedRanges: mergedRanges,
      mergeOrigins: origins,
      sheetRows: 4...45
    )
  }

  private static func unzip(path: String, entry: String) throws -> Data {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = ["unzip", "-p", path, entry]
    let stdout = Pipe()
    process.standardOutput = stdout
    let stderr = Pipe()
    process.standardError = stderr
    do {
      try process.run()
    } catch {
      throw SheetWorkbookError.unzipFailed(entry: entry, status: -1)
    }
    // Drain stdout before waiting so a large part cannot fill the pipe buffer.
    let data = stdout.fileHandleForReading.readDataToEndOfFile()
    _ = stderr.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      throw SheetWorkbookError.unzipFailed(entry: entry, status: process.terminationStatus)
    }
    return data
  }

  private static func parseSharedStrings(_ data: Data) throws -> [String] {
    let parser = XMLParser(data: data)
    let delegate = SharedStringsParser()
    parser.delegate = delegate
    guard parser.parse() else { throw SheetWorkbookError.malformedXML(entry: "xl/sharedStrings.xml") }
    return delegate.strings
  }

  private static func parseSheet(
    _ data: Data, sharedStrings: [String]
  ) throws -> (cells: [String: SheetCell], merges: [String]) {
    let parser = XMLParser(data: data)
    let delegate = SheetXMLParser(sharedStrings: sharedStrings)
    parser.delegate = delegate
    guard parser.parse() else { throw SheetWorkbookError.malformedXML(entry: "xl/worksheets/sheet1.xml") }
    return (delegate.cells, delegate.merges)
  }

  private static func expandMerges(_ ranges: [String]) throws -> [String: String] {
    var origins: [String: String] = [:]
    for range in ranges {
      let parts = range.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
      guard parts.count == 1 || parts.count == 2 else {
        throw SheetWorkbookError.malformedReference(range)
      }
      let start = try SheetReference.parse(parts[0])
      let end = try parts.count == 2 ? SheetReference.parse(parts[1]) : start
      let origin = parts[0]
      for row in min(start.row, end.row)...max(start.row, end.row) {
        for col in min(start.column, end.column)...max(start.column, end.column) {
          let ref = "\(SheetReference.columnLetters(col))\(row)"
          if ref != origin { origins[ref] = origin }
        }
      }
    }
    return origins
  }
}

private final class SharedStringsParser: NSObject, XMLParserDelegate {
  var strings: [String] = []
  private var current = ""
  private var inSharedString = false
  private var inText = false

  func parser(
    _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
    qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]
  ) {
    if elementName == "si" {
      current = ""
      inSharedString = true
    } else if elementName == "t" && inSharedString {
      inText = true
    }
  }

  func parser(_ parser: XMLParser, foundCharacters string: String) {
    if inText { current += string }
  }

  func parser(
    _ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
    qualifiedName qName: String?
  ) {
    if elementName == "t" {
      inText = false
    } else if elementName == "si" {
      strings.append(current)
      inSharedString = false
    }
  }
}

private final class SheetXMLParser: NSObject, XMLParserDelegate {
  let sharedStrings: [String]
  var cells: [String: SheetCell] = [:]
  var merges: [String] = []

  private var cellRef: String?
  private var cellType: String?
  private var sawFormula = false
  private var valueText = ""
  private var hasValue = false
  private var inlineText = ""
  private var inValue = false
  private var inInlineText = false

  init(sharedStrings: [String]) {
    self.sharedStrings = sharedStrings
  }

  func parser(
    _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
    qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]
  ) {
    switch elementName {
    case "c":
      cellRef = attributeDict["r"]
      cellType = attributeDict["t"]
      sawFormula = false
      valueText = ""
      hasValue = false
      inlineText = ""
    case "f":
      if cellRef != nil { sawFormula = true }
    case "v":
      if cellRef != nil {
        inValue = true
        hasValue = true
        valueText = ""
      }
    case "t":
      if cellRef != nil && cellType == "inlineStr" { inInlineText = true }
    case "mergeCell":
      if let ref = attributeDict["ref"] { merges.append(ref) }
    default:
      break
    }
  }

  func parser(_ parser: XMLParser, foundCharacters string: String) {
    if inValue { valueText += string }
    if inInlineText { inlineText += string }
  }

  func parser(
    _ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
    qualifiedName qName: String?
  ) {
    switch elementName {
    case "v":
      inValue = false
    case "t":
      inInlineText = false
    case "c":
      guard let ref = cellRef else { return }
      if sawFormula {
        let cached = hasValue && !valueText.isEmpty ? valueText : nil
        cells[ref] = SheetCell(kind: .formula(cachedValue: cached))
      } else if hasValue || cellType == "inlineStr" {
        let text: String
        if cellType == "s" {
          let index = Int(valueText.trimmingCharacters(in: .whitespacesAndNewlines))
          text = index.flatMap { sharedStrings.indices.contains($0) ? sharedStrings[$0] : nil }
            ?? valueText
        } else if cellType == "inlineStr" {
          text = inlineText
        } else {
          text = valueText
        }
        cells[ref] = SheetCell(kind: .literal(text))
      }
      cellRef = nil
      cellType = nil
    default:
      break
    }
  }
}
