import Foundation
import XCTest

@testable import WorkoutCore

/// Step 5.5: repeating a completed day keeps both attempts in history without
/// changing the plan, and the latest attempt drives continuing/adjustment.
final class SessionRepeatTests: XCTestCase {
  private let start = Date(timeIntervalSince1970: 1_700_000_000)

  private func sortedJSON<T: Encodable>(_ value: T) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(value)
  }

  private func repeatPlan() -> Plan {
    let bench = Exercise(
      lift: "Bench Press",
      setCount: .fixed(2),
      sets: [
        SetPrescription(
          load: .percentOfReference(lift: "Bench Press", percent: 80),
          reps: 5, restSeconds: 120, durationSeconds: nil, targetRIR: 2,
          note: "base set")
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
          load: .bodyweight, reps: 1, restSeconds: 90,
          durationSeconds: .fixed(7), targetRIR: 0, note: "7 s")
      ],
      restSeconds: .fixed(90),
      kind: .timedIntervals,
      note: "hang note"
    )
    return Plan(
      name: "Repeat Plan",
      references: ["Bench Press": 100],
      weeks: [
        PlanWeek(
          number: 1, block: "Block A",
          days: [
            TrainingDay(name: "Day 1", exercises: [bench, hang]),
            TrainingDay(name: "Day 2", exercises: [bench]),
          ]),
        PlanWeek(number: 2, block: "Block A", days: [TrainingDay(name: "Day 1", exercises: [bench])]),
      ],
      adjustmentRuleEnabled: true,
      cycleID: UUID(uuidString: "AAAAAAAA-1111-2222-3333-444444444444")!,
      cycleNumber: 2
    )
  }

  private func richCompletedSource() -> SessionLog {
    let planID = UUID(uuidString: "BBBBBBBB-1111-2222-3333-444444444444")!
    let completed = start.addingTimeInterval(600)
    return SessionLog(
      id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
      planID: planID,
      startedAt: start,
      weekNumber: 1,
      dayName: "Day 1",
      exercises: [
        ExerciseLog(
          lift: "Bench Press",
          sets: [
            SetLog(
              targetKg: 80, targetReps: 5, targetRestSeconds: 120,
              targetDurationSeconds: nil, targetRIR: 2, targetNote: "base set",
              adjustment: AdjustmentApplicationSnapshot(
                basePercent: 80, adjustedPercent: 75, reductionPercentagePoints: 5),
              actualKg: 82.5, actualReps: 4, actualRIR: 1,
              completedAt: start.addingTimeInterval(180), note: "failed set"),
            SetLog(
              targetKg: 82.5, targetReps: 5, targetRestSeconds: 120,
              targetDurationSeconds: nil, targetRIR: 2, targetNote: "base set",
              actualKg: 82.5, actualReps: 5,
              completedAt: start.addingTimeInterval(300)),
          ],
          weightStepKg: 2.5,
          kind: .weightReps,
          note: "press note"
        ),
        ExerciseLog(
          lift: "Hang",
          sets: [
            SetLog(
              targetKg: 80, targetReps: 1, targetRestSeconds: 90,
              targetDurationSeconds: 7, targetRIR: 0, targetNote: "7 s",
              actualKg: 80, actualDurationSeconds: 6.5, actualRIR: 0,
              completedAt: start.addingTimeInterval(420), note: "slipped")
          ],
          weightStepKg: 0.5,
          kind: .timedIntervals,
          note: "hang note",
          hangResults: [
            HangSetResult(
              grip: "Half", setIndex: 0, completedHangs: 11, failedHangs: 1,
              actualHoldSeconds: 6.5, targetHangs: 12, targetDurationSeconds: 7)
          ]
        ),
      ],
      completedAt: completed,
      endedAt: completed.addingTimeInterval(5),
      blockName: "Block A",
      cycleID: UUID(uuidString: "AAAAAAAA-1111-2222-3333-444444444444")!,
      cycleNumber: 2,
      bodyWeightKg: 80.5,
      notes: "first attempt"
    )
  }

  private func minimalPlan(planID: UUID) -> Plan {
    let exercise = Exercise(
      lift: "Bench Press",
      setCount: .fixed(1),
      sets: [
        SetPrescription(
          load: .percentOfReference(lift: "Bench Press", percent: 80),
          reps: 5, restSeconds: 120)
      ],
      restSeconds: .fixed(120)
    )
    return Plan(
      name: "Plan \(planID.uuidString)",
      references: ["Bench Press": 100],
      weeks: [
        PlanWeek(
          number: 1, block: "B",
          days: [TrainingDay(name: "Day 1", exercises: [exercise])])
      ],
      adjustmentRuleEnabled: true
    )
  }

  private func minimalLog(
    id: UUID,
    planID: UUID?,
    startedAt: Date,
    completedAt: Date?,
    weekNumber: Int = 1,
    dayName: String = "Day 1"
  ) -> SessionLog {
    SessionLog(
      id: id,
      planID: planID,
      startedAt: startedAt,
      weekNumber: weekNumber,
      dayName: dayName,
      exercises: [
        ExerciseLog(
          lift: "Bench Press",
          sets: [SetLog(targetKg: 80, targetReps: 5, targetRestSeconds: 120)])
      ],
      completedAt: completedAt,
      blockName: "B",
      cycleNumber: 1,
      bodyWeightKg: 80
    )
  }

  // MARK: - (a) repeat copies targets, clears actuals, leaves source/plan unchanged

  func testRepeatSessionCopiesTargetsClearsActualsAndLeavesSourceAndPlanUnchanged() throws {
    let plan = repeatPlan()
    let source = richCompletedSource()
    let sourceBytes = try sortedJSON(source)
    let planBytes = try sortedJSON(plan)

    let newID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    let repeatedStart = start.addingTimeInterval(3_600)
    let repeated = try SessionRepeat.repeatSession(
      source,
      id: newID,
      startedAt: repeatedStart,
      bodyWeightKg: 84,
      notes: "second attempt"
    )

    XCTAssertEqual(try sortedJSON(source), sourceBytes)
    XCTAssertEqual(try sortedJSON(plan), planBytes)
    XCTAssertEqual(repeated.id, newID)
    XCTAssertNotEqual(repeated.id, source.id)
    XCTAssertEqual(repeated.planID, source.planID)
    XCTAssertEqual(repeated.startedAt, repeatedStart)
    XCTAssertEqual(repeated.weekNumber, 1)
    XCTAssertEqual(repeated.dayName, "Day 1")
    XCTAssertEqual(repeated.blockName, "Block A")
    XCTAssertEqual(repeated.cycleID, source.cycleID)
    XCTAssertEqual(repeated.cycleNumber, 2)
    XCTAssertEqual(repeated.bodyWeightKg, 84)
    XCTAssertEqual(repeated.notes, "second attempt")
    XCTAssertEqual(repeated.repeatsSessionID, source.id)
    XCTAssertTrue(repeated.isInProgress)
    XCTAssertNil(repeated.completedAt)
    XCTAssertNil(repeated.endedAt)
    XCTAssertEqual(repeated.resumePosition, SessionResumePosition(exerciseIndex: 0, setIndex: 0))

    XCTAssertEqual(repeated.exercises.map(\.lift), ["Bench Press", "Hang"])
    XCTAssertEqual(repeated.exercises.map(\.kind), [.weightReps, .timedIntervals])
    XCTAssertEqual(repeated.exercises.map(\.weightStepKg), [2.5, 0.5])
    XCTAssertEqual(repeated.exercises.map(\.note), ["press note", "hang note"])
    XCTAssertNil(repeated.exercises[0].hangResults)
    XCTAssertNil(repeated.exercises[1].hangResults)
    XCTAssertEqual(repeated.exercises[0].sets.count, 2)
    XCTAssertEqual(repeated.exercises[1].sets.count, 1)

    for (newExercise, oldExercise) in zip(repeated.exercises, source.exercises) {
      for (newSet, oldSet) in zip(newExercise.sets, oldExercise.sets) {
        XCTAssertEqual(newSet.targetKg, oldSet.targetKg)
        XCTAssertEqual(newSet.targetReps, oldSet.targetReps)
        XCTAssertEqual(newSet.targetRestSeconds, oldSet.targetRestSeconds)
        XCTAssertEqual(newSet.targetDurationSeconds, oldSet.targetDurationSeconds)
        XCTAssertEqual(newSet.targetRIR, oldSet.targetRIR)
        XCTAssertEqual(newSet.targetNote, oldSet.targetNote)
        XCTAssertEqual(newSet.adjustment, oldSet.adjustment)
        XCTAssertNil(newSet.actualKg)
        XCTAssertNil(newSet.actualReps)
        XCTAssertNil(newSet.actualDurationSeconds)
        XCTAssertNil(newSet.actualRIR)
        XCTAssertNil(newSet.completedAt)
        XCTAssertNil(newSet.note)
        XCTAssertFalse(newSet.isSkipped)
        XCTAssertFalse(newSet.isRecorded)
      }
    }

    // Without overrides the source bodyweight is kept and notes start empty.
    let defaulted = try SessionRepeat.repeatSession(
      source, id: UUID(), startedAt: repeatedStart.addingTimeInterval(60))
    XCTAssertEqual(defaulted.bodyWeightKg, source.bodyWeightKg)
    XCTAssertNil(defaulted.notes)
  }

  func testRepeatingAnInProgressSessionThrowsTypedError() throws {
    let source = minimalLog(
      id: UUID(), planID: UUID(), startedAt: start, completedAt: nil)
    XCTAssertThrowsError(try SessionRepeat.repeatSession(source)) { error in
      XCTAssertEqual(error as? SessionRepeatError, .sourceNotCompleted)
    }
  }

  // MARK: - (b) latest completed selection, plan scoping and repeat chains

  func testRepeatLastSelectsNewestCompletedForPlanAndChainsRepeats() throws {
    let planA = UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000001")!
    let planB = UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000002")!
    let otherPlan = UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000003")!
    let oldA = minimalLog(
      id: UUID(), planID: planA, startedAt: start,
      completedAt: start.addingTimeInterval(60))
    let otherB = minimalLog(
      id: UUID(), planID: planB, startedAt: start.addingTimeInterval(1_000),
      completedAt: start.addingTimeInterval(1_060))
    let newestA = minimalLog(
      id: UUID(), planID: planA, startedAt: start.addingTimeInterval(500),
      completedAt: start.addingTimeInterval(650))
    let activeA = minimalLog(
      id: UUID(), planID: planA, startedAt: start.addingTimeInterval(2_000),
      completedAt: nil)
    let logs = [oldA, otherB, newestA, activeA]

    XCTAssertEqual(SessionRepeat.latestCompleted(in: logs, planID: planA), newestA)
    XCTAssertEqual(SessionRepeat.latestCompleted(in: logs, planID: planB), otherB)
    XCTAssertNil(SessionRepeat.latestCompleted(in: logs, planID: otherPlan))
    XCTAssertNil(try SessionRepeat.repeatLast(in: logs, planID: otherPlan))

    let firstRepeat = try XCTUnwrap(
      try SessionRepeat.repeatLast(
        in: logs, planID: planA, id: UUID(uuidString: "30000000-0000-0000-0000-000000000001")!,
        startedAt: start.addingTimeInterval(3_000)))
    XCTAssertEqual(firstRepeat.repeatsSessionID, newestA.id)
    XCTAssertEqual(firstRepeat.weekNumber, newestA.weekNumber)
    XCTAssertEqual(firstRepeat.dayName, newestA.dayName)
    XCTAssertTrue(firstRepeat.isInProgress)

    var completedRepeat = firstRepeat
    completedRepeat.completedAt = start.addingTimeInterval(3_600)
    let repeatedAgain = try SessionRepeat.repeatLast(
      in: logs + [completedRepeat], planID: planA,
      id: UUID(uuidString: "30000000-0000-0000-0000-000000000002")!,
      startedAt: start.addingTimeInterval(4_000))
    XCTAssertEqual(repeatedAgain?.repeatsSessionID, completedRepeat.id)
    XCTAssertNotEqual(repeatedAgain?.repeatsSessionID, newestA.id)
  }

  // MARK: - (d) both attempts stay in history, next day and adjustment use latest

  func testAdjustmentCountsOnlyLatestAttemptForRepeatedScheduledDay() throws {
    let exercise = Exercise(
      lift: "Bench Press",
      setCount: .fixed(1),
      sets: [
        SetPrescription(
          load: .percentOfReference(lift: "Bench Press", percent: 80),
          reps: 5, restSeconds: 120)
      ],
      restSeconds: .fixed(120)
    )
    let weeks = (1...4).map { number in
      PlanWeek(
        number: number, block: "Block",
        days: [TrainingDay(name: "Day 1", exercises: [exercise])])
    }
    let plan = Plan(
      name: "Repeat Adjustment", references: ["Bench Press": 100], weeks: weeks,
      adjustmentRuleEnabled: true)
    let settings = AdjustmentSettings(
      isEnabledGlobally: true, isEnabledPerPlan: true,
      reductionPercentagePoints: 5, missedDaysTrigger: 2)

    func attempt(
      week: Int, passed: Bool, at date: Date, repeating source: SessionLog? = nil,
      logs: [SessionLog] = []
    ) throws -> SessionLog {
      var log: SessionLog
      if let source {
        log = try SessionRepeat.repeatSession(source, startedAt: date)
      } else {
        log = try SessionLog.start(
          plan: plan, weekNumber: week, dayName: "Day 1",
          context: LoadContext(references: plan.references, bodyweightKg: 80),
          startedAt: date, settings: settings, logs: logs)
      }
      let target = try XCTUnwrap(log.exercises.first?.sets.first)
      log.recordSet(
        exerciseIndex: 0, setIndex: 0,
        actualKg: target.targetKg,
        actualReps: passed ? target.targetReps : target.targetReps - 1,
        completedAt: date.addingTimeInterval(60))
      log.completedAt = date.addingTimeInterval(120)
      return log
    }

    // Failed week 1, then a successful repeat: the repeat is the outcome, so
    // week 2 is only the first miss and week 3 stays at base 80%.
    let week1Failed = try attempt(
      week: 1, passed: false, at: start)
    let week1Repeat = try attempt(
      week: 1, passed: true, at: start.addingTimeInterval(86_400),
      repeating: week1Failed)
    let week1Logs = [week1Failed, week1Repeat]
    let week2Failed = try attempt(
      week: 2, passed: false, at: start.addingTimeInterval(2 * 86_400),
      logs: week1Logs)
    XCTAssertEqual(week2Failed.exercises.first?.sets.first?.targetKg, 80)
    let week3 = try attempt(
      week: 3, passed: false, at: start.addingTimeInterval(3 * 86_400),
      logs: week1Logs + [week2Failed])
    XCTAssertEqual(week3.exercises.first?.sets.first?.targetKg, 80)
    XCTAssertNil(week3.exercises.first?.sets.first?.adjustment)

    // Failed repeat on week 2 counts once: with week 1 cleared, week 3 is the
    // first miss (80%) and week 4 is reduced to 75%, not week 3.
    let week2Repeat = try attempt(
      week: 2, passed: false, at: start.addingTimeInterval(4 * 86_400),
      repeating: week2Failed)
    let logs = [week1Failed, week1Repeat, week2Failed, week2Repeat]
    let week3AfterRepeat = try attempt(
      week: 3, passed: false, at: start.addingTimeInterval(5 * 86_400),
      logs: logs)
    XCTAssertEqual(week3AfterRepeat.exercises.first?.sets.first?.targetKg, 80)
    let week4 = try attempt(
      week: 4, passed: false, at: start.addingTimeInterval(6 * 86_400),
      logs: logs + [week3AfterRepeat])
    XCTAssertEqual(week4.exercises.first?.sets.first?.targetKg, 75)
    XCTAssertEqual(
      week4.exercises.first?.sets.first?.adjustment,
      AdjustmentApplicationSnapshot(
        basePercent: 80, adjustedPercent: 75, reductionPercentagePoints: 5))
  }

  // MARK: - (e) repeat link round-trips; legacy logs keep their shape

  func testRepeatLinkRoundTripsAndLegacyLogsKeepLegacyShape() throws {
    let source = richCompletedSource()
    let repeated = try SessionRepeat.repeatSession(
      source, id: UUID(), startedAt: start.addingTimeInterval(1_000))
    let encoded = try sortedJSON(repeated)
    let decoded = try JSONDecoder().decode(SessionLog.self, from: encoded)
    XCTAssertEqual(decoded, repeated)
    XCTAssertEqual(decoded.repeatsSessionID, source.id)
    let payload = try XCTUnwrap(
      JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    XCTAssertEqual(
      payload["repeatsSessionID"] as? String, source.id.uuidString)

    let legacy = Data(
      """
      {
        "dayName": "Lower A",
        "exercises": [
          {
            "lift": "Back Squat",
            "sets": [
              { "targetKg": 101.5, "targetReps": 8, "targetRestSeconds": 180 }
            ]
          }
        ],
        "id": "11111111-1111-1111-1111-111111111111",
        "startedAt": 721692800,
        "weekNumber": 1
      }
      """.utf8)
    let legacyLog = try JSONDecoder().decode(SessionLog.self, from: legacy)
    XCTAssertNil(legacyLog.repeatsSessionID)
    let legacyReencoded = try sortedJSON(legacyLog)
    let reencodedObject = try XCTUnwrap(
      JSONSerialization.jsonObject(with: legacyReencoded) as? [String: Any])
    XCTAssertNil(reencodedObject["repeatsSessionID"])
    XCTAssertTrue(
      NSDictionary(dictionary: try object(legacy)).isEqual(to: reencodedObject),
      "legacy log re-encodes without adding the repeat field")
  }

  private func object(_ data: Data) throws -> [String: Any] {
    try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
  }
}
