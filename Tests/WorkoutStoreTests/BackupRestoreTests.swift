import Foundation
import GRDB
import WorkoutCore
import XCTest

@testable import WorkoutStore

/// Step 3.5: a single versioned backup restores plans, logs and settings
/// atomically, and invalid files never change the destination (ADR 0002).
final class BackupRestoreTests: XCTestCase {
  private struct RawRecord: Equatable {
    let schemaVersion: Int
    let payload: Data
  }

  private struct RawStore: Equatable {
    let plans: [String: RawRecord]
    let logs: [String: RawRecord]
    let settings: [String: RawRecord]
  }

  private struct Fixture {
    let database: TemporaryStoreDatabase
    let store: WorkoutStore
    let fixedPlanID: UUID
    let rangedPlanID: UUID
    let fixedLogID: UUID
    let rangedLogID: UUID
    let fixedPlan: Plan
    let rangedPlan: Plan
    let fixedLog: SessionLog
    let rangedLog: SessionLog
    let settings: AdjustmentSettings
    let backupURL: URL
    let backupData: Data
  }

  private let setCountKey = "weeks[0].days[0].exercises[0].setCount"
  private let repsKey = "weeks[0].days[0].exercises[0].sets[0].reps"
  private let restKey = "weeks[0].days[0].exercises[0].sets[0].restSeconds"

  private func rawStore(_ database: TemporaryStoreDatabase) throws -> RawStore {
    func table(_ name: String) throws -> [String: RawRecord] {
      try database.writer.read { db in
        let rows = try Row.fetchAll(
          db, sql: "SELECT id, schema_version, payload FROM \(name) ORDER BY id"
        )
        var records: [String: RawRecord] = [:]
        for row in rows {
          let id: String = row["id"]
          let version: Int = row["schema_version"]
          let payload: Data = row["payload"]
          records[id] = RawRecord(schemaVersion: version, payload: payload)
        }
        return records
      }
    }
    return RawStore(
      plans: try table("plans"),
      logs: try table("session_logs"),
      settings: try table("settings")
    )
  }

  private func makeRangedSourcePlan() -> Plan {
    Plan(
      name: "Ranged Full Backup Plan",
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
                )
              ]
            )
          ]
        )
      ]
    )
  }

  private func makeFixture() throws -> Fixture {
    let database = try TemporaryStoreDatabase()
    let store = WorkoutStore(writer: database.writer)
    try store.runMigrations()

    let fixedPlan = TestPlans.valid()
    let rangedPlan = try PlanImporter.importPlan(
      from: SharedPlanCodec.encode(makeRangedSourcePlan()),
      picks: [setCountKey: 5, repsKey: 4, restKey: 150]
    )

    let fixedPlanID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    let rangedPlanID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    let fixedLogID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
    let rangedLogID = UUID(uuidString: "44444444-4444-4444-4444-444444444444")!

    let fixedLog = try SessionLog.start(
      plan: fixedPlan,
      weekNumber: 1,
      dayName: "Lower A",
      context: LoadContext(references: fixedPlan.references, bodyweightKg: 82.5),
      id: fixedLogID,
      startedAt: Date(timeIntervalSince1970: 1_700_000_000)
    )
    let rangedLog = try SessionLog.start(
      plan: rangedPlan,
      weekNumber: 1,
      dayName: "Day A",
      context: LoadContext(references: rangedPlan.references, bodyweightKg: 82.5),
      id: rangedLogID,
      startedAt: Date(timeIntervalSince1970: 1_700_000_100)
    )

    let settings = AdjustmentSettings(
      isEnabledGlobally: true,
      isEnabledPerPlan: true,
      reductionPercentagePoints: 7.5,
      missedDaysTrigger: 3
    )

    try GRDBPlanRepository(writer: database.writer).save(fixedPlan, id: fixedPlanID)
    try GRDBPlanRepository(writer: database.writer).save(rangedPlan, id: rangedPlanID)
    try GRDBSessionLogRepository(writer: database.writer).save(fixedLog)
    try GRDBSessionLogRepository(writer: database.writer).save(rangedLog)
    try GRDBSettingsRepository(writer: database.writer).save(settings)

    let backupURL = database.directory.appendingPathComponent("workout-backup.json")
    try store.writeBackup(to: backupURL)
    let backupData = try Data(contentsOf: backupURL)

    return Fixture(
      database: database,
      store: store,
      fixedPlanID: fixedPlanID,
      rangedPlanID: rangedPlanID,
      fixedLogID: fixedLogID,
      rangedLogID: rangedLogID,
      fixedPlan: fixedPlan,
      rangedPlan: rangedPlan,
      fixedLog: fixedLog,
      rangedLog: rangedLog,
      settings: settings,
      backupURL: backupURL,
      backupData: backupData
    )
  }

  // MARK: - full backup restores plans, logs, settings and raw payload bytes

  func testFullBackupFileRestoresAllPlansLogsSettingsIntoFreshStore() throws {
    let fixture = try makeFixture()

    let object = try XCTUnwrap(
      JSONSerialization.jsonObject(with: fixture.backupData) as? [String: Any]
    )
    XCTAssertEqual((object["schemaVersion"] as? NSNumber)?.intValue, 1)
    XCTAssertNotNil(object["plans"])
    XCTAssertNotNil(object["sessionLogs"])
    XCTAssertNotNil(object["settings"])

    let destination = try TemporaryStoreDatabase()
    let destinationStore = WorkoutStore(writer: destination.writer)
    XCTAssertTrue(try destinationStore.runMigrations())
    try destinationStore.restoreBackup(from: fixture.backupURL)

    let plans = GRDBPlanRepository(writer: destination.writer)
    XCTAssertEqual(try plans.list().count, 2)
    XCTAssertEqual(
      try plans.plan(id: fixture.fixedPlanID),
      StoredPlan(id: fixture.fixedPlanID, plan: fixture.fixedPlan)
    )
    XCTAssertEqual(
      try plans.plan(id: fixture.rangedPlanID),
      StoredPlan(id: fixture.rangedPlanID, plan: fixture.rangedPlan)
    )
    XCTAssertEqual(
      PlanImporter.picks(in: try XCTUnwrap(try plans.plan(id: fixture.rangedPlanID)).plan),
      [setCountKey: 5, repsKey: 4, restKey: 150]
    )

    let logs = GRDBSessionLogRepository(writer: destination.writer)
    XCTAssertEqual(try logs.list().count, 2)
    XCTAssertEqual(try logs.log(id: fixture.fixedLogID), fixture.fixedLog)
    XCTAssertEqual(try logs.log(id: fixture.rangedLogID), fixture.rangedLog)

    // Hand-computed snapshot targets.
    let fixedSquat = try XCTUnwrap(fixture.fixedLog.exercises.first)
    XCTAssertEqual(fixedSquat.lift, "Back Squat")
    XCTAssertEqual(
      fixedSquat.sets,
      [
        SetLog(targetKg: 101.5, targetReps: 8, targetRestSeconds: 180),
        SetLog(targetKg: 102.5, targetReps: 8, targetRestSeconds: 180),
      ]
    )
    let fixedPullUps = try XCTUnwrap(fixture.fixedLog.exercises.dropFirst().first)
    XCTAssertEqual(
      fixedPullUps.sets,
      [SetLog(targetKg: 82.5, targetReps: 6, targetRestSeconds: 120)]
    )
    let rangedSquat = try XCTUnwrap(fixture.rangedLog.exercises.first)
    XCTAssertEqual(
      rangedSquat.sets,
      Array(
        repeating: SetLog(targetKg: 105, targetReps: 4, targetRestSeconds: 150),
        count: 5
      )
    )

    let settings = GRDBSettingsRepository(writer: destination.writer)
    XCTAssertEqual(try settings.load(), fixture.settings)
    XCTAssertTrue(try settings.load().isActive)
    XCTAssertEqual(try settings.load().reductionPercentagePoints, 7.5)
    XCTAssertEqual(try settings.load().missedDaysTrigger, 3)

    let sourceRaw = try rawStore(fixture.database)
    let destinationRaw = try rawStore(destination)
    XCTAssertEqual(destinationRaw.plans, sourceRaw.plans)
    XCTAssertEqual(destinationRaw.logs, sourceRaw.logs)
    XCTAssertEqual(destinationRaw.settings, sourceRaw.settings)
    XCTAssertEqual(
      try destination.writer.read { db in
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM plans")
      }, 2)
    XCTAssertEqual(
      try destination.writer.read { db in
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM session_logs")
      }, 2)
    XCTAssertEqual(
      try destination.writer.read { db in
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM settings")
      }, 1)
  }

  // MARK: - invalid files refused before the destination changes

  private func assertRefusedBeforeChange(
    _ bytes: Data,
    expected: BackupError,
    destination: TemporaryStoreDatabase,
    store: WorkoutStore,
    file: StaticString = #filePath,
    line: UInt = #line
  ) throws {
    let before = try rawStore(destination)
    XCTAssertThrowsError(try store.restoreBackup(bytes), file: file, line: line) { error in
      XCTAssertEqual(error as? BackupError, expected, file: file, line: line)
    }
    XCTAssertEqual(try rawStore(destination), before, file: file, line: line)
  }

  func testInvalidBackupFilesThrowTypedErrorsBeforeChangingDestination() throws {
    let fixture = try makeFixture()
    let destination = try TemporaryStoreDatabase()
    let store = WorkoutStore(writer: destination.writer)
    try store.runMigrations()
    let oldPlanID = UUID(uuidString: "55555555-5555-5555-5555-555555555555")!
    let oldPlan = Plan(
      name: "Existing Destination Plan",
      references: ["Back Squat": 100],
      weeks: [
        PlanWeek(
          number: 1,
          block: "hypertrophy",
          days: [
            TrainingDay(
              name: "Day Old",
              exercises: [
                Exercise(
                  lift: "Back Squat",
                  sets: [SetPrescription(load: .absoluteKg(60), reps: 8, restSeconds: 90)]
                )
              ]
            )
          ]
        )
      ]
    )
    try GRDBPlanRepository(writer: destination.writer).save(oldPlan, id: oldPlanID)
    let oldLog = try SessionLog.start(
      plan: oldPlan,
      weekNumber: 1,
      dayName: "Day Old",
      context: LoadContext(bodyweightKg: 82.5),
      id: UUID(uuidString: "66666666-6666-6666-6666-666666666666")!,
      startedAt: Date(timeIntervalSince1970: 1_600_000_000)
    )
    try GRDBSessionLogRepository(writer: destination.writer).save(oldLog)
    try GRDBSettingsRepository(writer: destination.writer).save(
      AdjustmentSettings(
        isEnabledGlobally: false, isEnabledPerPlan: true,
        reductionPercentagePoints: 3, missedDaysTrigger: 5
      )
    )
    let before = try rawStore(destination)

    try assertRefusedBeforeChange(
      Data(), expected: .emptyFile, destination: destination, store: store
    )
    try assertRefusedBeforeChange(
      fixture.backupData.prefix(fixture.backupData.count / 2),
      expected: .malformedFile, destination: destination, store: store
    )
    try assertRefusedBeforeChange(
      Data("{not json".utf8), expected: .malformedFile, destination: destination, store: store
    )

    let validObject = try XCTUnwrap(
      JSONSerialization.jsonObject(with: fixture.backupData) as? [String: Any]
    )
    for version in [0, 2] {
      var object = validObject
      object["schemaVersion"] = version
      let bytes = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
      try assertRefusedBeforeChange(
        bytes,
        expected: .unsupportedSchemaVersion(found: version, current: 1),
        destination: destination,
        store: store
      )
    }

    // Structurally valid JSON with a tampered plan payload fails validation
    // before the transaction starts, leaving the destination untouched.
    var tampered = validObject
    let backupPlans = try XCTUnwrap(tampered["plans"] as? [[String: Any]])
    tampered["plans"] = backupPlans.map { record -> [String: Any] in
      var copy = record
      copy["payload"] = Data("{not a plan".utf8).base64EncodedString()
      return copy
    }
    let tamperedBytes = try JSONSerialization.data(withJSONObject: tampered, options: [.sortedKeys])
    let tamperedID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    try assertRefusedBeforeChange(
      tamperedBytes,
      expected: .invalidPlanPayload(id: tamperedID),
      destination: destination,
      store: store
    )

    XCTAssertEqual(try rawStore(destination), before)
  }

  // MARK: - replacing a non-empty store; failure rolls back atomically

  func testRestoringOverNonEmptyStoreReplacesEverythingAndFailureRollsBack() throws {
    let fixture = try makeFixture()
    let destination = try TemporaryStoreDatabase()
    let store = WorkoutStore(writer: destination.writer)
    try store.runMigrations()

    let oldPlanID = UUID(uuidString: "77777777-7777-7777-7777-777777777777")!
    let oldPlan = Plan(
      name: "Old Destination Plan",
      references: ["Deadlift": 160],
      weeks: [
        PlanWeek(
          number: 1,
          block: "hypertrophy",
          days: [
            TrainingDay(
              name: "Old Day",
              exercises: [
                Exercise(
                  lift: "Deadlift",
                  sets: [SetPrescription(load: .absoluteKg(100), reps: 5, restSeconds: 120)]
                )
              ]
            )
          ]
        )
      ]
    )
    let oldLog = try SessionLog.start(
      plan: oldPlan,
      weekNumber: 1,
      dayName: "Old Day",
      context: LoadContext(bodyweightKg: 82.5),
      id: UUID(uuidString: "88888888-8888-8888-8888-888888888888")!,
      startedAt: Date(timeIntervalSince1970: 1_500_000_000)
    )
    let oldSettings = AdjustmentSettings(
      isEnabledGlobally: true, isEnabledPerPlan: false,
      reductionPercentagePoints: 10, missedDaysTrigger: 4
    )
    try GRDBPlanRepository(writer: destination.writer).save(oldPlan, id: oldPlanID)
    try GRDBSessionLogRepository(writer: destination.writer).save(oldLog)
    try GRDBSettingsRepository(writer: destination.writer).save(oldSettings)

    try store.restoreBackup(fixture.backupData)

    let plans = GRDBPlanRepository(writer: destination.writer)
    let logs = GRDBSessionLogRepository(writer: destination.writer)
    let settings = GRDBSettingsRepository(writer: destination.writer)
    XCTAssertNil(try plans.plan(id: oldPlanID))
    XCTAssertNil(try logs.log(id: oldLog.id))
    XCTAssertEqual(try plans.list().count, 2)
    XCTAssertEqual(try logs.list().count, 2)
    XCTAssertEqual(try settings.load(), fixture.settings)
    XCTAssertEqual(
      try rawStore(destination).plans, try rawStore(fixture.database).plans
    )
    XCTAssertEqual(
      try rawStore(destination).logs, try rawStore(fixture.database).logs
    )

    // Force a failure after the transaction has already deleted prior rows and
    // inserted plans: the log insert aborts and the whole restore rolls back.
    try destination.writer.write { db in
      try db.execute(
        sql: """
          CREATE TRIGGER fail_session_log_insert
          BEFORE INSERT ON session_logs
          BEGIN
            SELECT RAISE(ABORT, 'forced log insert failure');
          END
          """
      )
    }
    let beforeFailure = try rawStore(destination)
    XCTAssertThrowsError(try store.restoreBackup(fixture.backupData))
    XCTAssertEqual(try rawStore(destination), beforeFailure)
    XCTAssertEqual(try plans.list().count, 2)
    XCTAssertEqual(try logs.list().count, 2)
    XCTAssertEqual(try settings.load(), fixture.settings)
  }

  // MARK: - single-plan sharing still excludes logs

  func testSinglePlanShareFromBackedUpStoreStillContainsNoLogs() throws {
    let fixture = try makeFixture()
    let shareData = try fixture.store.sharedPlanData(id: fixture.fixedPlanID)
    let text = try XCTUnwrap(String(data: shareData, encoding: .utf8))
    XCTAssertTrue(text.contains("14-week climbing block"))
    XCTAssertFalse(text.contains(fixture.fixedLogID.uuidString))
    XCTAssertFalse(text.contains(fixture.rangedLogID.uuidString))
    XCTAssertFalse(text.contains("\"dayName\""))
    XCTAssertFalse(text.contains("\"startedAt\""))
    XCTAssertFalse(text.contains("targetKg"))
    XCTAssertFalse(text.contains("\"sessionLogs\""))
    XCTAssertFalse(text.contains("session_logs"))
    XCTAssertEqual(try SharedPlanCodec.decode(shareData), fixture.fixedPlan)
  }
}
