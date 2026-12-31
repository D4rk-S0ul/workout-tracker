import Foundation
import GRDB
import WorkoutCore
import XCTest

@testable import WorkoutStore

/// Step 5.4 (h): the rich plan/log/settings fields persist, share and back up
/// byte-identically, while seeded legacy v1/v2 payload bytes still load
/// unchanged through the store.
final class Stage2PersistenceTests: XCTestCase {
  private let planID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
  private let logID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
  private let date = Date(timeIntervalSince1970: 1_700_000_000)
  private let sentinelNote = "SESSION-LOG-ONLY-NOTE-9F2C"

  private func richPlan() -> Plan {
    let cycleID = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!
    let previousCycleID = UUID(uuidString: "DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")!
    let bench = Exercise(
      lift: "Bench Press",
      setCount: .fixed(2),
      sets: [
        SetPrescription(
          load: .percentOfReference(lift: "Bench Press", percent: 80),
          reps: .fixed(5), restSeconds: .fixed(120), targetRIR: 2, note: "target note")
      ],
      restSeconds: .fixed(120),
      weightStepKg: 2.5,
      note: "press note"
    )
    let hang = Exercise(
      lift: "Hang",
      setCount: .fixed(1),
      sets: [
        SetPrescription(
          load: .percentOfReference(lift: "Half", percent: 80),
          reps: .fixed(1), restSeconds: .fixed(90), durationSeconds: .fixed(7),
          targetRIR: 0, note: "7 s max")
      ],
      restSeconds: .fixed(90),
      kind: .timedIntervals,
      variants: [
        ExerciseVariant(name: "Half", referenceKey: "Half", order: 1),
        ExerciseVariant(name: "Open", referenceKey: "Open", order: 2),
      ],
      variantSchedule: .alternatingWithinSet,
      intervalPauseSeconds: .fixed(6),
      preStartCountdownSeconds: 4
    )
    let block = PlanBlockDefinition(
      name: "Strength",
      weekCount: 2,
      baseDays: [
        TrainingDay(
          name: "Day 1",
          exercises: [bench, hang],
          suggestedWeekday: 2,
          groups: [
            ExerciseGrouping(
              kind: .contrastPair, exerciseNames: ["Bench Press", "Hang"],
              intraPairPauseSeconds: 30)
          ],
          notes: "base day notes")
      ],
      progression: BlockProgressionRule(
        percentPointStepPerWeek: 2,
        referenceGrowthPercentPerWeek: 1.5,
        deloadVolumeScale: 0.5,
        deloadIntensityScale: 0.9,
        weekOverrides: [
          WeekProgressionOverride(weekOffset: 1, kind: .deload, label: "Deload")
        ]
      )
    )
    return Plan(
      name: "Rich Stored Plan",
      references: ["Bench Press": 100, "Half": 50, "Open": 45],
      weeks: [],
      blocks: [block],
      referenceRecords: [
        "Half": ReferenceValue(
          kg: 52, kind: .estimated, date: date, source: "test day",
          appliesToTotalLoad: true, referenceBodyweightKg: 80,
          estimatedFromWeightKg: 47, estimatedFromReps: 5)
      ],
      adjustmentRuleEnabled: true,
      cycleID: cycleID,
      cycleNumber: 2,
      defaultRestSeconds: 120,
      cycleHistory: [
        PlanCycleSnapshot(
          cycleID: previousCycleID, cycleNumber: 1, references: ["Bench Press": 95])
      ]
    )
  }

  private func richLog(for plan: Plan) throws -> SessionLog {
    var log = try SessionLog.start(
      plan: plan, planID: planID, weekNumber: 1, dayName: "Day 1",
      context: LoadContext(references: plan.effectiveReferences, bodyweightKg: 80),
      id: logID, startedAt: date, bodyWeightKg: 81.5, notes: sentinelNote)
    XCTAssertTrue(
      log.recordSet(
        exerciseIndex: 0, setIndex: 0, actualKg: 82.5, actualReps: 5,
        actualRIR: 1, completedAt: date.addingTimeInterval(60), note: "felt strong"))
    XCTAssertTrue(
      log.recordSet(
        exerciseIndex: 0, setIndex: 1, completedAt: date.addingTimeInterval(120),
        skipped: true, note: "skipped due to pain"))
    XCTAssertTrue(
      log.recordSet(
        exerciseIndex: 1, setIndex: 0, actualDurationSeconds: 6.5, actualRIR: 0,
        completedAt: date.addingTimeInterval(200)))
    log.completedAt = date.addingTimeInterval(240)
    log.endedAt = date.addingTimeInterval(245)
    return log
  }

  private func richSettings() -> AdjustmentSettings {
    var settings = AdjustmentSettings(
      isEnabledGlobally: true, isEnabledPerPlan: true,
      reductionPercentagePoints: 7.5, missedDaysTrigger: 3,
      defaultRestSeconds: 150, countdownSeconds: 5,
      soundCuesEnabled: false, hapticCuesEnabled: false,
      roundingStepKg: 1.25)
    XCTAssertTrue(settings.recordBodyWeight(82.5, at: date))
    XCTAssertTrue(settings.recordBodyWeight(81.5, at: date.addingTimeInterval(86_400)))
    return settings
  }

  private func rawPayload(
    _ database: TemporaryStoreDatabase, table: String, id: String
  ) throws -> Data? {
    try database.writer.read { db in
      try Data.fetchOne(
        db, sql: "SELECT payload FROM \(table) WHERE id = ?", arguments: [id])
    }
  }

  private func object(_ data: Data) throws -> [String: Any] {
    try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
  }

  func testRichPlanLogAndSettingsPersistShareAndBackUpWithNewFields() throws {
    let database = try TemporaryStoreDatabase()
    let store = WorkoutStore(writer: database.writer)
    try store.runMigrations()
    let plans = GRDBPlanRepository(writer: database.writer)
    let logs = GRDBSessionLogRepository(writer: database.writer)
    let settingsRepo = GRDBSettingsRepository(writer: database.writer)

    let plan = richPlan()
    let log = try richLog(for: plan)
    let settings = richSettings()
    let logEncoding = JSONEncoder()
    logEncoding.outputFormatting = [.sortedKeys]
    let expectedLogBytes = try logEncoding.encode(log)
    try plans.save(plan, id: planID)
    try logs.save(log)
    try settingsRepo.save(settings)

    let planBytes = try XCTUnwrap(
      try rawPayload(database, table: "plans", id: planID.uuidString))
    let logBytes = try XCTUnwrap(
      try rawPayload(database, table: "session_logs", id: logID.uuidString))
    XCTAssertEqual(logBytes, expectedLogBytes)

    // New plan fields actually reach the stored payload.
    let planObject = try object(planBytes)
    XCTAssertNotNil(planObject["blocks"])
    XCTAssertNotNil(planObject["referenceRecords"])
    XCTAssertEqual(planObject["adjustmentRuleEnabled"] as? Bool, true)
    XCTAssertEqual(planObject["cycleNumber"] as? NSNumber, 2)
    XCTAssertEqual(planObject["defaultRestSeconds"] as? NSNumber, 120)
    XCTAssertNotNil(planObject["cycleHistory"])

    // Reloading yields the full rich values, including actuals, RIR and notes.
    let reloadedPlan = try XCTUnwrap(try plans.plan(id: planID)).plan
    let reloadedLog = try XCTUnwrap(try logs.log(id: logID))
    let reloadedSettings = try settingsRepo.load()
    XCTAssertEqual(reloadedPlan, plan)
    XCTAssertEqual(reloadedLog, log)
    XCTAssertEqual(reloadedSettings, settings)
    XCTAssertEqual(reloadedLog.exercises[0].sets[0].actualKg, 82.5)
    XCTAssertEqual(reloadedLog.exercises[0].sets[0].actualReps, 5)
    XCTAssertEqual(reloadedLog.exercises[0].sets[0].actualRIR, 1)
    XCTAssertEqual(reloadedLog.exercises[0].sets[0].note, "felt strong")
    XCTAssertEqual(reloadedLog.exercises[0].sets[0].targetKg, 80)
    XCTAssertEqual(reloadedLog.exercises[0].sets[0].targetRIR, 2)
    XCTAssertTrue(reloadedLog.exercises[0].sets[1].isSkipped)
    XCTAssertEqual(reloadedLog.exercises[1].sets[0].actualDurationSeconds, 6.5)
    XCTAssertEqual(reloadedLog.exercises[1].kind, .timedIntervals)
    XCTAssertEqual(reloadedLog.cycleID, plan.cycleID)
    XCTAssertEqual(reloadedLog.cycleNumber, 2)
    XCTAssertEqual(reloadedLog.bodyWeightKg, 81.5)
    XCTAssertEqual(reloadedLog.notes, sentinelNote)
    XCTAssertEqual(reloadedSettings.defaultRestSeconds, 150)
    XCTAssertEqual(reloadedSettings.countdownSeconds, 5)
    XCTAssertEqual(reloadedSettings.soundCuesEnabled, false)
    XCTAssertEqual(reloadedSettings.hapticCuesEnabled, false)
    XCTAssertEqual(reloadedSettings.roundingStepKg, 1.25)
    XCTAssertEqual(reloadedSettings.bodyWeightHistory.count, 2)

    // Sharing carries all new plan fields but no log data.
    let sharedBytes = try store.sharedPlanData(id: planID)
    let sharedPlan = try SharedPlanCodec.decode(sharedBytes)
    XCTAssertEqual(sharedPlan, plan)
    let sharedText = try XCTUnwrap(String(data: sharedBytes, encoding: .utf8))
    XCTAssertTrue(sharedText.contains("Rich Stored Plan"))
    XCTAssertTrue(sharedText.contains("referenceRecords"))
    XCTAssertTrue(sharedText.contains("cycleHistory"))
    XCTAssertFalse(sharedText.contains(logID.uuidString))
    XCTAssertFalse(sharedText.contains(sentinelNote))
    XCTAssertFalse(sharedText.contains("felt strong"))

    // Backup/restore preserves all rich payload bytes and values.
    let backupURL = database.directory.appendingPathComponent("rich-backup.json")
    try store.writeBackup(to: backupURL)
    let destination = try TemporaryStoreDatabase()
    let destinationStore = WorkoutStore(writer: destination.writer)
    try destinationStore.runMigrations()
    try destinationStore.restoreBackup(from: backupURL)

    let restoredPlanBytes = try XCTUnwrap(
      try rawPayload(destination, table: "plans", id: planID.uuidString))
    let restoredLogBytes = try XCTUnwrap(
      try rawPayload(destination, table: "session_logs", id: logID.uuidString))
    XCTAssertEqual(restoredPlanBytes, planBytes)
    XCTAssertEqual(restoredLogBytes, logBytes)
    XCTAssertEqual(
      try GRDBPlanRepository(writer: destination.writer).plan(id: planID)?.plan, plan)
    XCTAssertEqual(try GRDBSessionLogRepository(writer: destination.writer).log(id: logID), log)
    XCTAssertEqual(try GRDBSettingsRepository(writer: destination.writer).load(), settings)
  }

  private let legacyPlanV2 = """
    {
      "name": "Seeded Legacy Plan",
      "references": { "Bench Press": 100 },
      "schemaVersion": 2,
      "weeks": [
        {
          "block": "Block",
          "days": [
            {
              "exercises": [
                {
                  "lift": "Bench Press",
                  "sets": [
                    {
                      "load": {
                        "percentOfReference": { "lift": "Bench Press", "percent": 80 }
                      },
                      "reps": 5,
                      "restSeconds": 120
                    }
                  ]
                }
              ],
              "isTestDay": false,
              "name": "Day 1"
            }
          ],
          "number": 1
        }
      ]
    }
    """

  private let legacyLogV1 = """
    {
      "dayName": "Day 1",
      "exercises": [
        {
          "lift": "Bench Press",
          "sets": [
            { "targetKg": 80, "targetReps": 5, "targetRestSeconds": 120 }
          ]
        }
      ],
      "id": "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB",
      "planID": "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA",
      "startedAt": 721692800,
      "weekNumber": 1
    }
    """

  private let legacySettingsV1 = """
    {"schemaVersion":1,"settings":{"isEnabledGlobally":true,"isEnabledPerPlan":true,"missedDaysTrigger":2,"reductionPercentagePoints":5}}
    """

  func testSeededLegacyPlanLogAndSettingsBytesLoadUnchangedThroughStore() throws {
    let database = try TemporaryStoreDatabase()
    let store = WorkoutStore(writer: database.writer)
    try store.runMigrations()

    let planBytes = Data(legacyPlanV2.utf8)
    let logBytes = Data(legacyLogV1.utf8)
    let settingsBytes = Data(legacySettingsV1.utf8)
    try database.writer.write { db in
      try db.execute(
        sql: "INSERT INTO plans (id, schema_version, payload) VALUES (?, ?, ?)",
        arguments: [planID.uuidString, 2, planBytes])
      try db.execute(
        sql: "INSERT INTO session_logs (id, schema_version, payload) VALUES (?, ?, ?)",
        arguments: [logID.uuidString, 1, logBytes])
      try db.execute(
        sql: "UPDATE settings SET payload = ? WHERE id = ?",
        arguments: [settingsBytes, GRDBSettingsRepository.recordID])
    }

    let storedPlan = try XCTUnwrap(
      try GRDBPlanRepository(writer: database.writer).plan(id: planID))
    XCTAssertEqual(storedPlan.plan.name, "Seeded Legacy Plan")
    XCTAssertNil(storedPlan.plan.blocks)
    XCTAssertEqual(storedPlan.plan.cycleNumber, 1)
    XCTAssertEqual(storedPlan.plan.cycleHistory, [])
    let legacyExercise = try XCTUnwrap(
      storedPlan.plan.weeks.first?.days.first?.exercises.first)
    XCTAssertEqual(legacyExercise.kind, .weightReps)
    XCTAssertEqual(legacyExercise.weightStepKg, 0.5)
    XCTAssertEqual(legacyExercise.variants, [])
    XCTAssertNil(legacyExercise.variantSchedule)

    let storedLog = try XCTUnwrap(try GRDBSessionLogRepository(writer: database.writer).log(id: logID))
    XCTAssertEqual(storedLog.startedAt, date)
    XCTAssertNil(storedLog.completedAt)
    XCTAssertNil(storedLog.cycleID)
    XCTAssertNil(storedLog.bodyWeightKg)
    XCTAssertNil(storedLog.notes)
    XCTAssertEqual(storedLog.exercises.first?.sets.first?.targetKg, 80)
    XCTAssertNil(storedLog.exercises.first?.sets.first?.actualKg)
    XCTAssertEqual(storedLog.exercises.first?.kind, .weightReps)

    let settings = try GRDBSettingsRepository(writer: database.writer).load()
    XCTAssertTrue(settings.isEnabledGlobally)
    XCTAssertTrue(settings.isEnabledPerPlan)
    XCTAssertEqual(settings.reductionPercentagePoints, 5)
    XCTAssertEqual(settings.defaultRestSeconds, 90)
    XCTAssertEqual(settings.countdownSeconds, 3)
    XCTAssertTrue(settings.soundCuesEnabled)
    XCTAssertTrue(settings.hapticCuesEnabled)
    XCTAssertEqual(settings.roundingStepKg, 0.5)
    XCTAssertNil(settings.currentBodyWeightKg)
    XCTAssertEqual(settings.bodyWeightHistory, [])

    // Reading legacy rows never rewrites their bytes, and re-encoding keeps the
    // legacy shape without adding new fields.
    XCTAssertEqual(
      try rawPayload(database, table: "plans", id: planID.uuidString), planBytes)
    XCTAssertEqual(
      try rawPayload(database, table: "session_logs", id: logID.uuidString), logBytes)
    XCTAssertEqual(
      try rawPayload(database, table: "settings", id: GRDBSettingsRepository.recordID),
      settingsBytes)

    let reencodedPlan = try PlanCodec.encode(storedPlan.plan)
    XCTAssertTrue((try object(reencodedPlan) as NSDictionary).isEqual(try object(planBytes)))
    let logEncoder = JSONEncoder()
    logEncoder.outputFormatting = [.sortedKeys]
    let reencodedLog = try logEncoder.encode(storedLog)
    XCTAssertTrue((try object(reencodedLog) as NSDictionary).isEqual(try object(logBytes)))
    let reencodedSettings = try SettingsCodec.encode(settings)
    XCTAssertTrue(
      (try object(reencodedSettings) as NSDictionary).isEqual(try object(settingsBytes)))
  }
}
