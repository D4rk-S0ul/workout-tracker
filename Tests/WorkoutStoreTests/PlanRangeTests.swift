import Foundation
import GRDB
import WorkoutCore
import XCTest

@testable import WorkoutStore

/// Step 3.2: numeric prescriptions (set count, reps, rest) may be fixed or
/// inclusive ranges without losing stored v1 plans or logs (spec §5.4).
final class PlanRangeTests: XCTestCase {
  private func rangedPlan() -> Plan {
    Plan(
      name: "Ranged Hypertrophy Block",
      references: ["Back Squat": 140],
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
                  setCount: .range(PrescriptionRange(lower: 4, upper: 5)),
                  sets: [
                    SetPrescription(
                      load: .percentOfReference(lift: "Back Squat", percent: 75),
                      reps: .range(PrescriptionRange(lower: 3, upper: 5)),
                      restSeconds: .range(PrescriptionRange(lower: 120, upper: 180))
                    )
                  ]
                ),
                Exercise(
                  lift: "Pull-ups",
                  setCount: .fixed(1),
                  sets: [
                    SetPrescription(
                      load: .bodyweight,
                      reps: .fixed(8),
                      restSeconds: .fixed(120)
                    )
                  ]
                ),
              ]
            )
          ]
        )
      ]
    )
  }

  private func planWithUnresolvedRange(
    field: PrescriptionField,
    range: PrescriptionRange
  ) -> Plan {
    let setCount: IntPrescription = field == .setCount ? .range(range) : .fixed(1)
    let reps: IntPrescription = field == .reps ? .range(range) : 5
    let rest: IntPrescription = field == .restSeconds ? .range(range) : 60
    return Plan(
      name: "Unresolved range",
      references: [:],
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
                  setCount: setCount,
                  sets: [
                    SetPrescription(load: .bodyweight, reps: reps, restSeconds: rest)
                  ]
                )
              ]
            )
          ]
        )
      ]
    )
  }

  private func rawSessionLogPayload(
    _ database: TemporaryStoreDatabase,
    id: UUID
  ) throws -> Data? {
    try database.writer.read { db in
      try Data.fetchOne(
        db, sql: "SELECT payload FROM session_logs WHERE id = ?", arguments: [id.uuidString]
      )
    }
  }

  private func rawPlanPayload(
    _ database: TemporaryStoreDatabase,
    id: UUID
  ) throws -> Data? {
    try database.writer.read { db in
      try Data.fetchOne(
        db, sql: "SELECT payload FROM plans WHERE id = ?", arguments: [id.uuidString]
      )
    }
  }

  // MARK: - fixed plans keep the v1 payload shape and round-trip unchanged

  func testFixedOnlyPlansRoundTripUnchangedThroughPlanCodec() throws {
    let plan = TestPlans.valid()
    let data = try PlanCodec.encode(plan)
    XCTAssertEqual(try PlanCodec.decode(data), plan)

    let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    XCTAssertEqual(
      (object["schemaVersion"] as? NSNumber)?.intValue, PlanFormat.currentSchemaVersion
    )
    let weeks = try XCTUnwrap(object["weeks"] as? [[String: Any]])
    let days = try XCTUnwrap(weeks.first?["days"] as? [[String: Any]])
    let exercises = try XCTUnwrap(days.first?["exercises"] as? [[String: Any]])
    let exercise = try XCTUnwrap(exercises.first)
    XCTAssertNil(exercise["setCount"], "matching fixed set count stays implicit in sets length")
    let sets = try XCTUnwrap(exercise["sets"] as? [[String: Any]])
    let set = try XCTUnwrap(sets.first)
    XCTAssertNotNil(set["reps"] as? NSNumber)
    XCTAssertNotNil(set["restSeconds"] as? NSNumber)

    // A v1 payload has the same fixed-only JSON shape and still decodes.
    var v1Plan = TestPlans.valid()
    v1Plan.schemaVersion = 1
    XCTAssertEqual(try PlanCodec.decode(try PlanCodec.encode(v1Plan)), v1Plan)
  }

  // MARK: - ranges round-trip with schema version carried

  func testRangedPlanRoundTripsThroughPlanCodecWithSchemaVersionCarried() throws {
    let plan = rangedPlan()
    let data = try PlanCodec.encode(plan)

    let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    XCTAssertEqual((object["schemaVersion"] as? NSNumber)?.intValue, 2)

    let weeks = try XCTUnwrap(object["weeks"] as? [[String: Any]])
    let days = try XCTUnwrap(weeks.first?["days"] as? [[String: Any]])
    let exercises = try XCTUnwrap(days.first?["exercises"] as? [[String: Any]])
    let rangedExercise = try XCTUnwrap(exercises.first)
    let setCount = try XCTUnwrap(rangedExercise["setCount"] as? [String: Any])
    XCTAssertEqual((setCount["lower"] as? NSNumber)?.intValue, 4)
    XCTAssertEqual((setCount["upper"] as? NSNumber)?.intValue, 5)
    let sets = try XCTUnwrap(rangedExercise["sets"] as? [[String: Any]])
    let set = try XCTUnwrap(sets.first)
    let reps = try XCTUnwrap(set["reps"] as? [String: Any])
    XCTAssertEqual((reps["lower"] as? NSNumber)?.intValue, 3)
    XCTAssertEqual((reps["upper"] as? NSNumber)?.intValue, 5)
    let rest = try XCTUnwrap(set["restSeconds"] as? [String: Any])
    XCTAssertEqual((rest["lower"] as? NSNumber)?.intValue, 120)
    XCTAssertEqual((rest["upper"] as? NSNumber)?.intValue, 180)

    let decoded = try PlanCodec.decode(data)
    XCTAssertEqual(decoded, plan)
    XCTAssertEqual(decoded.schemaVersion, PlanFormat.currentSchemaVersion)
    XCTAssertEqual(
      decoded.weeks[0].days[0].exercises[0].setCount, .range(PrescriptionRange(lower: 4, upper: 5)))
    XCTAssertEqual(
      decoded.weeks[0].days[0].exercises[0].sets[0].reps,
      .range(PrescriptionRange(lower: 3, upper: 5)))

    let range = PrescriptionRange(lower: 4, upper: 5)
    XCTAssertTrue(range.contains(4))
    XCTAssertTrue(range.contains(5))
    XCTAssertFalse(range.contains(3))
    XCTAssertFalse(range.contains(6))
  }

  // MARK: - seeded v1 store migrates plans, leaves logs byte-identical

  func testSeededV1StoreMigratesPlanAndPreservesLogPayloadBytes() throws {
    let database = try TemporaryStoreDatabase()
    let v1OnlyStore = WorkoutStore(
      writer: database.writer, migrations: [WorkoutStore.schemaMigrations[0]]
    )
    XCTAssertTrue(try v1OnlyStore.runMigrations())

    let planID = UUID(uuidString: "44444444-4444-4444-4444-444444444444")!
    let logID = UUID(uuidString: "55555555-5555-5555-5555-555555555555")!
    var v1Plan = TestPlans.valid()
    v1Plan.schemaVersion = 1
    let log = try SessionLog.start(
      plan: v1Plan,
      weekNumber: 1,
      dayName: "Lower A",
      context: LoadContext(references: v1Plan.references, bodyweightKg: 82.5),
      id: logID,
      startedAt: Date(timeIntervalSince1970: 1_700_000_000)
    )
    try GRDBPlanRepository(writer: database.writer).save(v1Plan, id: planID)
    try GRDBSessionLogRepository(writer: database.writer).save(log)
    let planPayloadBefore = try XCTUnwrap(try rawPlanPayload(database, id: planID))
    let logPayloadBefore = try XCTUnwrap(try rawSessionLogPayload(database, id: logID))
    XCTAssertEqual(logPayloadBefore, try GRDBSessionLogRepository.encode(log))

    let store = WorkoutStore(writer: database.writer)
    XCTAssertTrue(try store.runMigrations())

    let applied = try database.writer.read { db in
      try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations ORDER BY rowid")
    }
    XCTAssertEqual(applied, ["v1_initial_schema", "v2_adjustment_settings"])

    let plans = GRDBPlanRepository(writer: database.writer)
    let stored = try XCTUnwrap(try plans.plan(id: planID))
    XCTAssertEqual(stored.plan, v1Plan)
    XCTAssertEqual(stored.plan.name, "14-week climbing block")
    XCTAssertEqual(stored.plan.references["Back Squat"], 140)
    XCTAssertEqual(stored.plan.weeks[0].days[0].exercises[0].sets[0].reps, 8)
    XCTAssertEqual(stored.plan.weeks[0].days[0].exercises[0].sets[0].restSeconds, 180)

    let rowVersion = try database.writer.read { db in
      try Int.fetchOne(
        db, sql: "SELECT schema_version FROM plans WHERE id = ?", arguments: [planID.uuidString]
      )
    }
    XCTAssertEqual(rowVersion, 1)
    XCTAssertEqual(try rawPlanPayload(database, id: planID), planPayloadBefore)

    let logs = GRDBSessionLogRepository(writer: database.writer)
    XCTAssertEqual(try logs.log(id: logID), log)
    XCTAssertEqual(try rawSessionLogPayload(database, id: logID), logPayloadBefore)

    XCTAssertFalse(try store.runMigrations())
    XCTAssertEqual(try rawPlanPayload(database, id: planID), planPayloadBefore)
    XCTAssertEqual(try rawSessionLogPayload(database, id: logID), logPayloadBefore)
    XCTAssertEqual(try plans.plan(id: planID), stored)
  }

  // MARK: - invalid ranges refused by validation and decode

  func testInvalidRangesRefusedByValidationAndDecode() throws {
    let invalidRanges = [
      PrescriptionRange(lower: 0, upper: 3),
      PrescriptionRange(lower: 5, upper: 4),
    ]
    for field in [PrescriptionField.setCount, .reps, .restSeconds] {
      for invalid in invalidRanges {
        let plan = planWithUnresolvedRange(field: field, range: invalid)
        let issues = PlanValidator.validate(plan)
        let found = issues.contains { issue in
          guard case .invalidRange(_, let lower, let upper) = issue else { return false }
          return lower == invalid.lower && upper == invalid.upper
        }
        XCTAssertTrue(found, "\(field) \(invalid) was not rejected by validation")

        let data = try PlanCodec.encode(plan)
        XCTAssertThrowsError(try PlanCodec.decode(data)) { error in
          guard let serializationError = error as? PlanSerializationError,
            case .invalidRange(_, let lower, let upper) = serializationError
          else {
            return XCTFail("expected invalidRange, got \(error)")
          }
          XCTAssertEqual(lower, invalid.lower)
          XCTAssertEqual(upper, invalid.upper)
        }
      }
    }
  }

  // MARK: - SessionLog refuses an unresolved range

  func testStartingSessionLogWithUnresolvedRangeThrowsTypedError() {
    let cases: [(PrescriptionField, PrescriptionRange)] = [
      (.setCount, PrescriptionRange(lower: 4, upper: 5)),
      (.reps, PrescriptionRange(lower: 3, upper: 5)),
      (.restSeconds, PrescriptionRange(lower: 120, upper: 180)),
    ]
    for (field, range) in cases {
      let plan = planWithUnresolvedRange(field: field, range: range)
      XCTAssertThrowsError(
        try SessionLog.start(
          plan: plan,
          weekNumber: 1,
          dayName: "Day A",
          context: LoadContext(bodyweightKg: 82.5),
          id: UUID(),
          startedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
      ) { error in
        XCTAssertEqual(
          error as? SessionLogError,
          .unresolvedRange(
            lift: "Back Squat", field: field, lower: range.lower, upper: range.upper
          )
        )
      }
    }
  }
}
