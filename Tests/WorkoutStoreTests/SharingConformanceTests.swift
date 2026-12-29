import Foundation
import WorkoutCore
import XCTest

@testable import WorkoutStore

/// Stage-0 spec conformance for shared-plan files (spec §6.2, ADR 0002).
/// Expected fields and values below are hand-written from the contract, not
/// derived from production constants or encoders.
final class SharingConformanceTests: XCTestCase {
  private func temporaryFileURL() throws -> URL {
    try TestScratch.makeRootDirectory()
      .appendingPathComponent("shared-plan-\(UUID().uuidString).json")
  }

  private func conformancePlan() -> Plan {
    Plan(
      name: "Shared Conformance Block",
      references: ["Back Squat": 142.5],
      weeks: [
        PlanWeek(
          number: 1,
          block: "hypertrophy",
          days: [
            TrainingDay(
              name: "Day A",
              exercises: [
                Exercise(
                  lift: "Back Squat",
                  sets: [
                    SetPrescription(
                      load: .percentOfReference(lift: "Back Squat", percent: 75),
                      reps: 5,
                      restSeconds: 180
                    )
                  ]
                )
              ]
            )
          ]
        )
      ]
    )
  }

  private var handWrittenSharedPlanJSON: String {
    """
    {
      "schemaVersion": 1,
      "plan": {
        "schemaVersion": 2,
        "name": "Hand-written shared block",
        "references": { "Back Squat": 140 },
        "weeks": []
      }
    }
    """
  }

  private func assertRefused(
    _ bytes: Data,
    expected: SharedPlanCodecError,
    file: StaticString = #filePath,
    line: UInt = #line
  ) throws {
    let url = try temporaryFileURL()
    defer { try? FileManager.default.removeItem(at: url) }
    try bytes.write(to: url)

    for decode in [
      { try SharedPlanCodec.decode(bytes) },
      { try SharedPlanCodec.read(from: url) },
    ] {
      var decoded: Plan?
      XCTAssertThrowsError(try { decoded = try decode() }(), file: file, line: line) { error in
        XCTAssertEqual(error as? SharedPlanCodecError, expected, file: file, line: line)
      }
      XCTAssertNil(decoded, "refused file must not return a partial plan", file: file, line: line)
    }
  }

  // MARK: - (a) UTF-8 JSON file, identity round-trip, schema version carried

  func testSharedPlanFileRoundTripsThroughDiskAsUTF8JSONCarryingSchemaVersion() throws {
    let plan = conformancePlan()
    let url = try temporaryFileURL()
    defer { try? FileManager.default.removeItem(at: url) }

    try SharedPlanCodec.write(plan, to: url)
    let onDisk = try Data(contentsOf: url)
    XCTAssertNotNil(String(data: onDisk, encoding: .utf8))

    let object = try XCTUnwrap(JSONSerialization.jsonObject(with: onDisk) as? [String: Any])
    XCTAssertEqual(Set(object.keys), ["schemaVersion", "plan"])
    XCTAssertEqual((object["schemaVersion"] as? NSNumber)?.intValue, 1)

    let planObject = try XCTUnwrap(object["plan"] as? [String: Any])
    XCTAssertEqual((planObject["schemaVersion"] as? NSNumber)?.intValue, 2)
    XCTAssertEqual(planObject["name"] as? String, "Shared Conformance Block")
    let references = try XCTUnwrap(planObject["references"] as? [String: Any])
    XCTAssertEqual((references["Back Squat"] as? NSNumber)?.doubleValue, 142.5)

    let weeks = try XCTUnwrap(planObject["weeks"] as? [[String: Any]])
    XCTAssertEqual(weeks.count, 1)
    let week = try XCTUnwrap(weeks.first)
    XCTAssertEqual((week["number"] as? NSNumber)?.intValue, 1)
    XCTAssertEqual(week["block"] as? String, "hypertrophy")
    let days = try XCTUnwrap(week["days"] as? [[String: Any]])
    let day = try XCTUnwrap(days.first)
    XCTAssertEqual(day["name"] as? String, "Day A")
    let exercises = try XCTUnwrap(day["exercises"] as? [[String: Any]])
    let exercise = try XCTUnwrap(exercises.first)
    XCTAssertEqual(exercise["lift"] as? String, "Back Squat")
    let sets = try XCTUnwrap(exercise["sets"] as? [[String: Any]])
    let set = try XCTUnwrap(sets.first)
    XCTAssertEqual((set["reps"] as? NSNumber)?.intValue, 5)
    XCTAssertEqual((set["restSeconds"] as? NSNumber)?.intValue, 180)
    let load = try XCTUnwrap(set["load"] as? [String: Any])
    let percentLoad = try XCTUnwrap(load["percentOfReference"] as? [String: Any])
    XCTAssertEqual(percentLoad["lift"] as? String, "Back Squat")
    XCTAssertEqual((percentLoad["percent"] as? NSNumber)?.doubleValue, 75)

    XCTAssertEqual(try SharedPlanCodec.decode(onDisk), plan)
    XCTAssertEqual(try SharedPlanCodec.read(from: url), plan)
  }

  func testHandWrittenSharedPlanJSONDecodesToItsLiteralValues() throws {
    let decoded = try SharedPlanCodec.decode(Data(handWrittenSharedPlanJSON.utf8))
    XCTAssertEqual(decoded.schemaVersion, 2)
    XCTAssertEqual(decoded.name, "Hand-written shared block")
    XCTAssertEqual(decoded.references, ["Back Squat": 140])
    XCTAssertEqual(decoded.weeks, [])
  }

  func testHandWrittenV1PlanInsideSharedFileDecodesValueIdentically() throws {
    let v1SharedPlanJSON = """
      {
        "schemaVersion": 1,
        "plan": {
          "schemaVersion": 1,
          "name": "Legacy shared block",
          "references": { "Back Squat": 137.5 },
          "weeks": [
            {
              "number": 1,
              "block": "hypertrophy",
              "days": [
                {
                  "name": "Legacy Day",
                  "isTestDay": false,
                  "exercises": [
                    {
                      "lift": "Back Squat",
                      "sets": [
                        {
                          "load": {
                            "percentOfReference": { "lift": "Back Squat", "percent": 70 }
                          },
                          "reps": 8,
                          "restSeconds": 180
                        }
                      ]
                    }
                  ]
                }
              ]
            }
          ]
        }
      }
      """
    let decoded = try SharedPlanCodec.decode(Data(v1SharedPlanJSON.utf8))
    XCTAssertEqual(decoded.schemaVersion, 1)
    XCTAssertEqual(decoded.name, "Legacy shared block")
    XCTAssertEqual(decoded.references, ["Back Squat": 137.5])
    XCTAssertEqual(decoded.weeks.count, 1)
    let week = try XCTUnwrap(decoded.weeks.first)
    XCTAssertEqual(week.number, 1)
    XCTAssertEqual(week.block, "hypertrophy")
    let day = try XCTUnwrap(week.days.first)
    XCTAssertEqual(day.name, "Legacy Day")
    XCTAssertFalse(day.isTestDay)
    let exercise = try XCTUnwrap(day.exercises.first)
    XCTAssertEqual(exercise.lift, "Back Squat")
    XCTAssertEqual(exercise.setCount, .fixed(1))
    let set = try XCTUnwrap(exercise.sets.first)
    XCTAssertEqual(set.load, .percentOfReference(lift: "Back Squat", percent: 70))
    XCTAssertEqual(set.reps, .fixed(8))
    XCTAssertEqual(set.restSeconds, .fixed(180))
  }

  func testUnsupportedPlanSchemaVersionInsideSharedFileIsRefused() throws {
    let unsupported = """
      {
        "schemaVersion": 1,
        "plan": {
          "schemaVersion": 3,
          "name": "Future block",
          "references": {},
          "weeks": []
        }
      }
      """
    try assertRefused(
      Data(unsupported.utf8),
      expected: .unsupportedSchemaVersion(found: 3, current: PlanFormat.currentSchemaVersion)
    )
  }

  // MARK: - (b) strict refusal, no partial plan

  func testEmptyTruncatedMalformedAndUnsupportedVersionFilesThrowTypedErrors() throws {
    let valid = Data(handWrittenSharedPlanJSON.utf8)
    let truncated = valid.prefix(valid.count / 2)

    try assertRefused(Data(), expected: .emptyFile)
    try assertRefused(Data(truncated), expected: .malformedFile)
    try assertRefused(Data("not a shared plan".utf8), expected: .malformedFile)

    let current = SharedPlanFormat.currentSchemaVersion
    for version in [0, current + 1] {
      let json = """
        {
          "schemaVersion": \(version),
          "plan": {
            "schemaVersion": 2,
            "name": "Refused version",
            "references": {},
            "weeks": []
          }
        }
        """
      try assertRefused(
        Data(json.utf8),
        expected: .unsupportedSchemaVersion(found: version, current: current)
      )
    }
  }

  // MARK: - (c) sharing bytes exclude the sender's logs

  func testSharingBytesBuiltFromStoreContainPlanValuesButNoSessionLogData() throws {
    let database = try TemporaryStoreDatabase()
    let store = WorkoutStore(writer: database.writer)
    try store.runMigrations()
    let plans = GRDBPlanRepository(writer: database.writer)
    let logs = GRDBSessionLogRepository(writer: database.writer)

    let planID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
    let logID = UUID(uuidString: "DEADBEEF-1111-2222-3333-444444444444")!
    let sentinelDayName = "LOG-ONLY-SENTINEL-DAY-7F3A"
    let sentinelLift = "LOG-ONLY-SENTINEL-LIFT-51D2"
    let plan = conformancePlan()
    let log = SessionLog(
      id: logID,
      startedAt: Date(timeIntervalSince1970: 1_700_000_000),
      weekNumber: 7,
      dayName: sentinelDayName,
      exercises: [
        ExerciseLog(
          lift: sentinelLift,
          sets: [SetLog(targetKg: 912.5, targetReps: 37, targetRestSeconds: 999)]
        )
      ]
    )

    try plans.save(plan, id: planID)
    try logs.save(log)
    XCTAssertEqual(try logs.log(id: logID), log)

    let data = try store.sharedPlanData(id: planID)
    let text = try XCTUnwrap(String(data: data, encoding: .utf8))

    XCTAssertEqual(try SharedPlanCodec.decode(data), plan)
    XCTAssertTrue(text.contains("Shared Conformance Block"))
    XCTAssertTrue(text.contains("Back Squat"))
    XCTAssertTrue(text.contains("142.5"))

    XCTAssertFalse(text.contains(logID.uuidString))
    XCTAssertFalse(text.contains(logID.uuidString.lowercased()))
    XCTAssertFalse(text.contains(sentinelDayName))
    XCTAssertFalse(text.contains(sentinelLift))
    XCTAssertFalse(text.contains("912.5"))
    XCTAssertFalse(text.contains("999"))
    let logPayload = try GRDBSessionLogRepository.encode(log)
    let logPayloadText = try XCTUnwrap(String(data: logPayload, encoding: .utf8))
    XCTAssertFalse(text.contains(logPayloadText))

    let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    XCTAssertEqual(Set(object.keys), ["schemaVersion", "plan"])
  }

  func testSharingUnknownPlanThrowsTypedError() throws {
    let database = try TemporaryStoreDatabase()
    let store = WorkoutStore(writer: database.writer)
    try store.runMigrations()
    let missingID = UUID()

    XCTAssertThrowsError(try store.sharedPlanData(id: missingID)) { error in
      XCTAssertEqual(error as? PlanSharingError, .planNotFound(id: missingID))
    }
  }
}
