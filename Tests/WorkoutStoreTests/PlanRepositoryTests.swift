import Foundation
import GRDB
import WorkoutCore
import XCTest

@testable import WorkoutStore

/// Realistic sample plan fixture for the store tests, mirroring the core
/// LoggingModel fixture (two weeks covering all four LoadBasis cases).
enum TestPlans {
  static func valid() -> Plan {
    Plan(
      name: "14-week climbing block",
      references: ["Back Squat": 140, "Bench Press": 100, "Deadlift": 180],
      weeks: [
        PlanWeek(
          number: 1,
          block: "hypertrophy",
          days: [
            TrainingDay(
              name: "Lower A",
              exercises: [
                Exercise(
                  lift: "Back Squat",
                  sets: [
                    SetPrescription(
                      load: .percentOfReference(lift: "Back Squat", percent: 72.5), reps: 8,
                      restSeconds: 180
                    ),
                    SetPrescription(load: .absoluteKg(102.5), reps: 8, restSeconds: 180),
                  ]
                ),
                Exercise(
                  lift: "Pull-ups",
                  sets: [SetPrescription(load: .bodyweight, reps: 6, restSeconds: 120)]
                ),
              ]
            ),
            TrainingDay(
              name: "Upper A",
              exercises: [
                Exercise(
                  lift: "Bench Press",
                  sets: [
                    SetPrescription(
                      load: .percentOfReference(lift: "Bench Press", percent: 80), reps: 5,
                      restSeconds: 240
                    )
                  ]
                ),
                Exercise(
                  lift: "Weighted dip",
                  sets: [
                    SetPrescription(load: .percentOfTotalLoad(percent: 60), reps: 6, restSeconds: 150)
                  ]
                ),
              ]
            ),
          ]
        ),
        PlanWeek(
          number: 2,
          block: "test",
          days: [
            TrainingDay(
              name: "Test day",
              isTestDay: true,
              exercises: [
                Exercise(
                  lift: "Deadlift",
                  sets: [
                    SetPrescription(
                      load: .percentOfReference(lift: "Deadlift", percent: 85), reps: 3,
                      restSeconds: 300
                    )
                  ]
                ),
              ]
            ),
          ]
        ),
      ]
    )
  }
}

final class PlanRepositoryTests: XCTestCase {
  private func makeDatabase() throws -> (TemporaryStoreDatabase, GRDBPlanRepository) {
    let database = try TemporaryStoreDatabase()
    try WorkoutStore(writer: database.writer).runMigrations()
    return (database, GRDBPlanRepository(writer: database.writer))
  }

  private func makeGeneratedPlan() throws -> Plan {
    let snapshot = ConfirmedReferenceSnapshot(
      bodyweightKg: 75,
      lifts: [
        "Klimmzug": .totalLoadOneRepMaxKg(125),
        "Bankdrücken": .oneRepMaxKg(100),
      ],
      fingerAddedKg: ["Half": 30, "Open": 20]
    )
    let references = ConfirmedReferenceSet(start: snapshot, day15: snapshot, day30: snapshot)
    return try ProgressionPlanBuilder.makePlan(
      name: "Generated 14-week block",
      references: references
    )
  }

  func testSaveFetchListDeleteRoundTrip() throws {
    let (database, repository) = try makeDatabase()
    _ = database
    let planA = TestPlans.valid()
    let planB = try makeGeneratedPlan()
    XCTAssertEqual(planB.weeks.count, 14)
    let idA = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
    let idB = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!

    try repository.save(planA, id: idA)
    try repository.save(planB, id: idB)

    XCTAssertEqual(try repository.plan(id: idA), StoredPlan(id: idA, plan: planA))
    let storedB = try XCTUnwrap(try repository.plan(id: idB))
    XCTAssertEqual(storedB.id, idB)
    XCTAssertEqual(storedB.plan, planB)
    XCTAssertEqual(storedB.plan.schemaVersion, PlanFormat.currentSchemaVersion)

    let listed = try repository.list()
    XCTAssertEqual(listed, [StoredPlan(id: idA, plan: planA), StoredPlan(id: idB, plan: planB)])

    try repository.delete(id: idA)
    XCTAssertNil(try repository.plan(id: idA))
    XCTAssertEqual(try repository.list(), [StoredPlan(id: idB, plan: planB)])

    try repository.delete(id: idB)
    XCTAssertTrue(try repository.list().isEmpty)
  }

  func testMissingIdReturnsNil() throws {
    let (database, repository) = try makeDatabase()
    _ = database
    XCTAssertNil(try repository.plan(id: UUID()))
  }

  func testSaveUpdatesExistingPlan() throws {
    let (database, repository) = try makeDatabase()
    _ = database
    let id = UUID()
    var plan = TestPlans.valid()
    try repository.save(plan, id: id)

    plan.name = "Edited block"
    plan.references["Back Squat"] = 160
    plan.weeks[0].days[0].exercises[0].sets[0].reps = 5
    try repository.save(plan, id: id)

    XCTAssertEqual(try repository.plan(id: id), StoredPlan(id: id, plan: plan))
    XCTAssertEqual(try repository.list().count, 1)
  }

  func testMalformedAndUnsupportedSchemaPayloadsThrowTypedErrors() throws {
    let (database, repository) = try makeDatabase()
    let unsupportedID = UUID()
    let malformedID = UUID()
    let payload = try PlanCodec.encode(TestPlans.valid())

    try database.writer.write { db in
      try db.execute(
        sql: "INSERT INTO plans (id, schema_version, payload) VALUES (?, ?, ?)",
        arguments: [unsupportedID.uuidString, 99, payload]
      )
      try db.execute(
        sql: "INSERT INTO plans (id, schema_version, payload) VALUES (?, ?, ?)",
        arguments: [
          malformedID.uuidString, PlanFormat.currentSchemaVersion, Data("{not json".utf8),
        ]
      )
    }

    XCTAssertThrowsError(try repository.plan(id: unsupportedID)) { error in
      XCTAssertEqual(
        error as? PlanSerializationError,
        .unsupportedSchemaVersion(found: 99, current: PlanFormat.currentSchemaVersion)
      )
    }
    XCTAssertThrowsError(try repository.plan(id: malformedID)) { error in
      XCTAssertEqual(error as? WorkoutStoreError, .invalidPlanPayload(id: malformedID))
    }
  }
}
