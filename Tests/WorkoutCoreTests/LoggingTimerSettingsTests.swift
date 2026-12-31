import XCTest

@testable import WorkoutCore

/// Step 5.4 (d–g): rich logging/resume/history, adjustment application,
/// timestamp-driven exercise timer and payloads, and expanded user settings.
final class LoggingTimerSettingsTests: XCTestCase {
  private let start = Date(timeIntervalSince1970: 1_700_000_000)

  // MARK: - (d) rich logging, resume, previous performance, e1RM history

  private func benchPlan() -> (Plan, UUID) {
    let cycleID = UUID(uuidString: "AAAAAAAA-1111-2222-3333-444444444444")!
    let exercise = Exercise(
      lift: "Bench Press",
      setCount: .fixed(2),
      sets: [
        SetPrescription(
          load: .percentOfReference(lift: "Bench Press", percent: 80),
          reps: 5, restSeconds: 120, durationSeconds: nil, targetRIR: 2,
          note: "target note")
      ],
      restSeconds: .fixed(120),
      weightStepKg: 2.5,
      note: "exercise note"
    )
    let plan = Plan(
      name: "Log Plan",
      references: ["Bench Press": 100],
      weeks: [
        PlanWeek(
          number: 1, block: "Block A",
          days: [TrainingDay(name: "Day 1", exercises: [exercise])])
      ],
      adjustmentRuleEnabled: false, cycleID: cycleID, cycleNumber: 2
    )
    return (plan, cycleID)
  }

  func testRichSetLoggingKeepsTargetSnapshotImmutableAndRecordsActuals() throws {
    let (plan, cycleID) = benchPlan()
    var log = try SessionLog.start(
      plan: plan, weekNumber: 1, dayName: "Day 1",
      context: LoadContext(references: plan.references, bodyweightKg: 80),
      startedAt: start, bodyWeightKg: 82.5, notes: "session note")
    XCTAssertEqual(log.startedAt, start)
    XCTAssertEqual(log.weekNumber, 1)
    XCTAssertEqual(log.dayName, "Day 1")
    XCTAssertEqual(log.blockName, "Block A")
    XCTAssertEqual(log.cycleID, cycleID)
    XCTAssertEqual(log.cycleNumber, 2)
    XCTAssertEqual(log.bodyWeightKg, 82.5)
    XCTAssertEqual(log.notes, "session note")
    XCTAssertNil(log.completedAt)
    XCTAssertNil(log.endedAt)
    XCTAssertTrue(log.isInProgress)
    XCTAssertEqual(log.resumePosition, SessionResumePosition(exerciseIndex: 0, setIndex: 0))

    let exercise = try XCTUnwrap(log.exercises.first)
    XCTAssertEqual(exercise.lift, "Bench Press")
    XCTAssertEqual(exercise.kind, .weightReps)
    XCTAssertEqual(exercise.note, "exercise note")
    XCTAssertEqual(exercise.weightStepKg, 2.5)
    let originalTargets = exercise.sets
    // 80% of 100 kg = 80 kg, rounded to the exercise's 2.5 kg step.
    XCTAssertEqual(originalTargets.map { $0.targetKg }, [80, 80])
    XCTAssertEqual(originalTargets.map { $0.targetReps }, [5, 5])
    XCTAssertEqual(originalTargets.map { $0.targetRestSeconds }, [120, 120])
    XCTAssertEqual(originalTargets.map { $0.targetRIR }, [2, 2])
    XCTAssertEqual(originalTargets.map { $0.targetNote }, ["target note", "target note"])
    XCTAssertFalse(originalTargets[0].isRecorded)

    let completion1 = start.addingTimeInterval(60)
    XCTAssertTrue(
      log.recordSet(
        exerciseIndex: 0, setIndex: 0, actualKg: 82.5, actualReps: 5,
        actualDurationSeconds: nil, actualRIR: 1, completedAt: completion1,
        skipped: false, note: "felt good"))
    XCTAssertEqual(log.resumePosition, SessionResumePosition(exerciseIndex: 0, setIndex: 1))
    let first = log.exercises[0].sets[0]
    XCTAssertEqual(first.actualKg, 82.5)
    XCTAssertEqual(first.actualReps, 5)
    XCTAssertEqual(first.actualRIR, 1)
    XCTAssertEqual(first.completedAt, completion1)
    XCTAssertEqual(first.note, "felt good")
    XCTAssertFalse(first.isSkipped)
    XCTAssertTrue(first.isRecorded)
    XCTAssertEqual(first.targetKg, originalTargets[0].targetKg)
    XCTAssertEqual(first.targetReps, originalTargets[0].targetReps)
    XCTAssertEqual(first.targetRestSeconds, originalTargets[0].targetRestSeconds)
    XCTAssertEqual(first.targetRIR, originalTargets[0].targetRIR)
    XCTAssertEqual(first.targetNote, originalTargets[0].targetNote)

    let completion2 = start.addingTimeInterval(120)
    log.recordSet(
      exerciseIndex: 0, setIndex: 1, actualKg: nil, actualReps: nil,
      completedAt: completion2, skipped: true, note: "skipped due to pain")
    XCTAssertNil(log.resumePosition, "every set now has a recorded marker")
    XCTAssertTrue(log.isInProgress)
    XCTAssertEqual(log.exercises[0].sets[1].actualKg, nil)
    XCTAssertTrue(log.exercises[0].sets[1].isSkipped)
    XCTAssertEqual(log.exercises[0].sets[1].completedAt, completion2)
    XCTAssertEqual(log.exercises[0].sets[1].note, "skipped due to pain")
    XCTAssertEqual(log.exercises[0].sets[1].targetKg, 80)
    XCTAssertEqual(log.exercises[0].sets[1].targetReps, 5)

    // Resume while unfinished leaves the log intact and reports no next set.
    let resumed = try log.resume(at: start.addingTimeInterval(90))
    XCTAssertEqual(resumed.log, log)
    XCTAssertNil(resumed.position)

    // Invalid indexes are refused without mutating anything.
    XCTAssertFalse(log.recordSet(exerciseIndex: 9, setIndex: 0, actualReps: 5))
    XCTAssertFalse(log.recordSet(exerciseIndex: 0, setIndex: 9, actualReps: 5))
    XCTAssertEqual(log.exercises[0].sets, [first, log.exercises[0].sets[1]])

    // Complete session and confirm resume refuses completed history.
    log.completedAt = start.addingTimeInterval(600)
    log.endedAt = start.addingTimeInterval(600)
    XCTAssertFalse(log.isInProgress)
    XCTAssertNil(log.resumePosition)
    XCTAssertThrowsError(try log.resume()) { error in
      XCTAssertEqual(error as? SessionLogError, .sessionAlreadyCompleted)
    }

    let data = try JSONEncoder().encode(log)
    let decoded = try JSONDecoder().decode(SessionLog.self, from: data)
    XCTAssertEqual(decoded, log)
    XCTAssertEqual(decoded.exercises[0].sets[0].targetKg, 80)
    XCTAssertEqual(decoded.exercises[0].sets[0].actualKg, 82.5)
  }

  func testPreviousPerformanceAndEstimatedOneRepMaxHistory() throws {
    let first = SessionLog(
      id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
      startedAt: start,
      weekNumber: 1, dayName: "Day 1",
      exercises: [
        ExerciseLog(
          lift: "Bench Press",
          sets: [
            SetLog(
              targetKg: 80, targetReps: 5, targetRestSeconds: 120,
              actualKg: 80, actualReps: 5, actualRIR: 2,
              completedAt: start.addingTimeInterval(100)),
            SetLog(
              targetKg: 85, targetReps: 3, targetRestSeconds: 120,
              actualKg: 85, actualReps: 3, completedAt: start.addingTimeInterval(200)),
          ]),
        ExerciseLog(
          lift: "Squat",
          sets: [
            SetLog(
              targetKg: 100, targetReps: 5, targetRestSeconds: 180,
              actualKg: 100, actualReps: 5,
              completedAt: start.addingTimeInterval(300))
          ]),
      ],
      completedAt: start.addingTimeInterval(400))
    let second = SessionLog(
      id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
      startedAt: start.addingTimeInterval(1000),
      weekNumber: 2, dayName: "Day 1",
      exercises: [
        ExerciseLog(
          lift: "Bench Press",
          sets: [
            SetLog(
              targetKg: 82.5, targetReps: 4, targetRestSeconds: 120,
              actualKg: 82.5, actualReps: 4, actualRIR: 1,
              completedAt: start.addingTimeInterval(1100)),
            SetLog(
              targetKg: 90, targetReps: 1, targetRestSeconds: 120,
              completedAt: start.addingTimeInterval(1200), isSkipped: true,
              note: "skipped"),
          ]),
      ],
      completedAt: start.addingTimeInterval(1300))

    let logs = [second, first]
    let previousBeforeSecond = try XCTUnwrap(
      TrainingHistory.previousPerformance(
        for: "Bench Press", in: logs, before: start.addingTimeInterval(1000)))
    XCTAssertEqual(previousBeforeSecond.sessionID, first.id)
    XCTAssertEqual(previousBeforeSecond.actualKg, 85)
    XCTAssertEqual(previousBeforeSecond.actualReps, 3)
    XCTAssertEqual(
      try XCTUnwrap(previousBeforeSecond.estimatedOneRepMaxKg),
      LoadResolution.brzyckiOneRepMax(weightKg: 85, reps: 3), accuracy: 0.0001)
    XCTAssertEqual(previousBeforeSecond.targetKg, 85)
    XCTAssertEqual(previousBeforeSecond.targetReps, 3)

    let latest = try XCTUnwrap(
      TrainingHistory.previousPerformance(for: "Bench Press", in: logs))
    XCTAssertEqual(latest.sessionID, second.id)
    XCTAssertEqual(latest.actualKg, 82.5)
    XCTAssertEqual(latest.actualReps, 4)
    XCTAssertEqual(latest.actualRIR, 1)
    XCTAssertEqual(
      try XCTUnwrap(latest.estimatedOneRepMaxKg),
      LoadResolution.brzyckiOneRepMax(weightKg: 82.5, reps: 4), accuracy: 0.0001)

    // Skipped sets never become previous performance.
    let onlySkipped = SessionLog(
      id: UUID(), startedAt: start, weekNumber: 3, dayName: "Day 1",
      exercises: [
        ExerciseLog(
          lift: "Bench Press",
          sets: [
            SetLog(
              targetKg: 90, targetReps: 1, targetRestSeconds: 120,
              completedAt: start.addingTimeInterval(2000), isSkipped: true)
          ])
      ])
    XCTAssertEqual(
      TrainingHistory.previousPerformance(for: "Bench Press", in: [onlySkipped, first])?
        .sessionID, first.id)

    let history = TrainingHistory.estimatedOneRepMaxHistory(
      for: "Bench Press", in: logs)
    XCTAssertEqual(history.map { $0.date }, [
      start.addingTimeInterval(100),
      start.addingTimeInterval(200),
      start.addingTimeInterval(1100),
    ])
    XCTAssertEqual(history.map { $0.weightKg }, [80, 85, 82.5])
    XCTAssertEqual(history.map { $0.reps }, [5, 3, 4])
    XCTAssertEqual(
      history[0].estimatedKg,
      LoadResolution.brzyckiOneRepMax(weightKg: 80, reps: 5), accuracy: 0.0001)
    XCTAssertEqual(history.map { $0.sessionID }, [first.id, first.id, second.id])

    let all = TrainingHistory.estimatedOneRepMaxHistories(in: logs)
    XCTAssertEqual(Set(all.keys), ["Bench Press", "Squat"])
    XCTAssertEqual(all["Squat"]?.count, 1)
    XCTAssertEqual(
      try XCTUnwrap(all["Squat"]?.first?.estimatedKg),
      LoadResolution.brzyckiOneRepMax(weightKg: 100, reps: 5), accuracy: 0.0001)
  }

  // MARK: - (e) adjustment application from logged training days

  private func adjustmentPlan(flag: Bool = true) -> Plan {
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
    let weeks = (1...6).map { number in
      PlanWeek(
        number: number, block: "Block",
        days: [
          TrainingDay(
            name: "Day 1", isTestDay: number == 5, exercises: [exercise])
        ])
    }
    return Plan(
      name: "Adjustment Plan", references: ["Bench Press": 100], weeks: weeks,
      adjustmentRuleEnabled: flag)
  }

  private func adjustedSettings(
    globally: Bool = true, perPlan: Bool = true, reduction: Double = 5
  ) -> AdjustmentSettings {
    AdjustmentSettings(
      isEnabledGlobally: globally, isEnabledPerPlan: perPlan,
      reductionPercentagePoints: reduction, missedDaysTrigger: 2)
  }

  private func startAdjustmentLog(
    plan: Plan, week: Int, logs: [SessionLog], settings: AdjustmentSettings,
    failed: Bool, skipped: Bool = false
  ) throws -> SessionLog {
    var log = try SessionLog.start(
      plan: plan, weekNumber: week, dayName: "Day 1",
      context: LoadContext(references: plan.references, bodyweightKg: 80),
      startedAt: start.addingTimeInterval(Double(week) * 86_400),
      settings: settings, logs: logs)
    let target = try XCTUnwrap(log.exercises.first?.sets.first)
    log.recordSet(
      exerciseIndex: 0, setIndex: 0,
      actualKg: target.targetKg,
      actualReps: failed ? target.targetReps - 1 : target.targetReps,
      completedAt: start.addingTimeInterval(Double(week) * 86_400 + 3600),
      skipped: skipped)
    log.completedAt = start.addingTimeInterval(Double(week) * 86_400 + 4000)
    return log
  }

  func testAdjustmentAppliesAfterTwoMissedDaysIsNonCumulativeAndResetsOnTestDay() throws {
    let plan = adjustmentPlan()
    let settings = adjustedSettings()
    XCTAssertTrue(AdjustmentApplication.isActive(settings: settings, plan: plan))

    var logs: [SessionLog] = []
    // Weeks 1 and 2 are missed (actual reps below target); no adjustment yet.
    let week1 = try startAdjustmentLog(
      plan: plan, week: 1, logs: logs, settings: settings, failed: true)
    XCTAssertEqual(week1.exercises.first?.sets.first?.targetKg, 80)
    XCTAssertNil(week1.exercises.first?.sets.first?.adjustment)
    logs.append(week1)
    let week2 = try startAdjustmentLog(
      plan: plan, week: 2, logs: logs, settings: settings, failed: true)
    XCTAssertEqual(week2.exercises.first?.sets.first?.targetKg, 80)
    XCTAssertNil(week2.exercises.first?.sets.first?.adjustment)
    logs.append(week2)

    // Week 3 reduced to 75% and snapshot records the applied adjustment.
    let week3 = try startAdjustmentLog(
      plan: plan, week: 3, logs: logs, settings: settings, failed: true)
    XCTAssertEqual(week3.exercises.first?.sets.first?.targetKg, 75)
    XCTAssertEqual(
      week3.exercises.first?.sets.first?.adjustment,
      AdjustmentApplicationSnapshot(
        basePercent: 80, adjustedPercent: 75, reductionPercentagePoints: 5))
    logs.append(week3)

    // Week 4: missed again, but reduction stays 5 points (not cumulative).
    let week4 = try startAdjustmentLog(
      plan: plan, week: 4, logs: logs, settings: settings, failed: true)
    XCTAssertEqual(week4.exercises.first?.sets.first?.targetKg, 75)
    XCTAssertEqual(
      week4.exercises.first?.sets.first?.adjustment?.adjustedPercent, 75)
    XCTAssertEqual(
      week4.exercises.first?.sets.first?.adjustment?.reductionPercentagePoints, 5)

    // Marking before the test day: weeks 3 and 4 are visibly adjusted.
    let markedBeforeTest = AdjustmentApplication.adjustedDays(
      in: plan, logs: logs, settings: settings)
    XCTAssertEqual(
      markedBeforeTest,
      [
        AdjustedPlanDay(weekNumber: 3, dayName: "Day 1", adjustedLifts: ["Bench Press"]),
        AdjustedPlanDay(weekNumber: 4, dayName: "Day 1", adjustedLifts: ["Bench Press"]),
      ])
    XCTAssertEqual(plan.adjustedDays(logs: logs, settings: settings), markedBeforeTest)
    logs.append(week4)

    // Week 5 is the test day: no reduction and it resets adjustment state.
    let week5 = try startAdjustmentLog(
      plan: plan, week: 5, logs: logs, settings: settings, failed: false)
    XCTAssertEqual(week5.exercises.first?.sets.first?.targetKg, 80)
    XCTAssertNil(week5.exercises.first?.sets.first?.adjustment)
    logs.append(week5)

    // Week 6 returns to base 80% after the test day reset.
    let week6 = try startAdjustmentLog(
      plan: plan, week: 6, logs: logs, settings: settings, failed: false)
    XCTAssertEqual(week6.exercises.first?.sets.first?.targetKg, 80)
    XCTAssertNil(week6.exercises.first?.sets.first?.adjustment)
    logs.append(week6)

    let markedAll = AdjustmentApplication.adjustedDays(
      in: plan, logs: logs, settings: settings)
    XCTAssertEqual(markedAll.map(\.weekNumber), [3, 4])
  }

  func testAdjustmentIsGatedByGlobalPerPlanAndPlanToggle() throws {
    let plan = adjustmentPlan()
    let failedLogs = [
      try startAdjustmentLog(
        plan: plan, week: 1, logs: [], settings: adjustedSettings(), failed: true),
      try startAdjustmentLog(
        plan: plan, week: 2, logs: [], settings: adjustedSettings(), failed: true),
    ]
    // Sanity: with all gates on, week 3 is reduced.
    let active = try startAdjustmentLog(
      plan: plan, week: 3, logs: failedLogs, settings: adjustedSettings(),
      failed: false)
    XCTAssertEqual(active.exercises.first?.sets.first?.targetKg, 75)
    XCTAssertNotNil(active.exercises.first?.sets.first?.adjustment)

    let globalOff = adjustedSettings(globally: false, perPlan: true)
    XCTAssertFalse(AdjustmentApplication.isActive(settings: globalOff, plan: plan))
    let logGlobalOff = try startAdjustmentLog(
      plan: plan, week: 3, logs: failedLogs, settings: globalOff, failed: false)
    XCTAssertEqual(logGlobalOff.exercises.first?.sets.first?.targetKg, 80)
    XCTAssertNil(logGlobalOff.exercises.first?.sets.first?.adjustment)

    let perPlanOff = adjustedSettings(globally: true, perPlan: false)
    XCTAssertFalse(AdjustmentApplication.isActive(settings: perPlanOff, plan: plan))
    let logPerPlanOff = try startAdjustmentLog(
      plan: plan, week: 3, logs: failedLogs, settings: perPlanOff, failed: false)
    XCTAssertEqual(logPerPlanOff.exercises.first?.sets.first?.targetKg, 80)
    XCTAssertNil(logPerPlanOff.exercises.first?.sets.first?.adjustment)

    let planOff = adjustmentPlan(flag: false)
    let logPlanOff = try startAdjustmentLog(
      plan: planOff, week: 3, logs: failedLogs, settings: adjustedSettings(),
      failed: false)
    XCTAssertEqual(logPlanOff.exercises.first?.sets.first?.targetKg, 80)
    XCTAssertNil(logPlanOff.exercises.first?.sets.first?.adjustment)

    // Configurable reduction amount is applied instead of a fixed 5.
    let seven = adjustedSettings(reduction: 7.5)
    let logReduced = try startAdjustmentLog(
      plan: plan, week: 3, logs: failedLogs, settings: seven, failed: false)
    XCTAssertEqual(logReduced.exercises.first?.sets.first?.targetKg, 72.5)
    XCTAssertEqual(
      logReduced.exercises.first?.sets.first?.adjustment,
      AdjustmentApplicationSnapshot(
        basePercent: 80, adjustedPercent: 72.5, reductionPercentagePoints: 7.5))

    // An in-progress unrecorded session is not counted as a missed day.
    let unrecorded = try SessionLog.start(
      plan: plan, weekNumber: 1, dayName: "Day 1",
      context: LoadContext(references: plan.references, bodyweightKg: 80),
      settings: adjustedSettings(), logs: [])
    let unrecorded2 = try SessionLog.start(
      plan: plan, weekNumber: 2, dayName: "Day 1",
      context: LoadContext(references: plan.references, bodyweightKg: 80),
      settings: adjustedSettings(), logs: [])
    let afterUnrecorded = try startAdjustmentLog(
      plan: plan, week: 3, logs: [unrecorded, unrecorded2],
      settings: adjustedSettings(), failed: false)
    XCTAssertEqual(afterUnrecorded.exercises.first?.sets.first?.targetKg, 80)
    XCTAssertNil(afterUnrecorded.exercises.first?.sets.first?.adjustment)
  }

  // MARK: - (f) exercise timer, cues, failure capture, timer payloads

  private func intervalTimer() throws -> ExerciseTimerState {
    let config = ExerciseTimerConfiguration(
      exerciseName: "Hang", setInfo: "Set 1 of 3", countdownSeconds: 3,
      workSeconds: 10, restSeconds: 6, repetitions: 2, includeTrailingRest: false)
    return try ExerciseTimerState(configuration: config, startTimestamp: 100)
  }

  func testExerciseTimerPhasesCountdownWorkRestAndFinish() throws {
    let timer = try intervalTimer()
    XCTAssertEqual(timer.phaseKinds, [.countdown, .work, .rest, .work])
    XCTAssertEqual(timer.phaseDurations, [3, 10, 6, 10])
    XCTAssertEqual(timer.phaseEndTimestamps, [103, 113, 119, 129])
    XCTAssertEqual(timer.totalDurationSeconds, 29)

    let atStart = timer.snapshot(at: 100)
    XCTAssertEqual(atStart.phase, .countdown)
    XCTAssertEqual(atStart.phaseIndex, 0)
    XCTAssertEqual(atStart.remainingSeconds, 29)
    XCTAssertEqual(atStart.elapsedSeconds, 0)
    XCTAssertEqual(atStart.phaseRemainingSeconds, 3)
    XCTAssertEqual(atStart.phaseElapsedSeconds, 0)

    let countdown = timer.snapshot(at: 101)
    XCTAssertEqual(countdown.phase, .countdown)
    XCTAssertEqual(countdown.phaseRemainingSeconds, 2)
    XCTAssertEqual(countdown.elapsedSeconds, 1)

    let atWork = timer.snapshot(at: 103)
    XCTAssertEqual(atWork.phase, .work)
    XCTAssertEqual(atWork.phaseIndex, 1)
    XCTAssertEqual(atWork.phaseRemainingSeconds, 10)
    XCTAssertEqual(atWork.remainingSeconds, 26)
    XCTAssertEqual(atWork.elapsedSeconds, 3)

    let midWork = timer.snapshot(at: 110)
    XCTAssertEqual(midWork.phase, .work)
    XCTAssertEqual(midWork.phaseElapsedSeconds, 7)
    XCTAssertEqual(midWork.phaseRemainingSeconds, 3)
    XCTAssertEqual(midWork.remainingSeconds, 19)

    let atRest = timer.snapshot(at: 113)
    XCTAssertEqual(atRest.phase, .rest)
    XCTAssertEqual(atRest.phaseIndex, 2)
    XCTAssertEqual(atRest.phaseRemainingSeconds, 6)
    XCTAssertEqual(atRest.remainingSeconds, 16)

    let midRest = timer.snapshot(at: 116)
    XCTAssertEqual(midRest.phase, .rest)
    XCTAssertEqual(midRest.phaseElapsedSeconds, 3)
    XCTAssertEqual(midRest.phaseRemainingSeconds, 3)

    let secondWork = timer.snapshot(at: 119)
    XCTAssertEqual(secondWork.phase, .work)
    XCTAssertEqual(secondWork.phaseIndex, 3)
    XCTAssertEqual(secondWork.phaseRemainingSeconds, 10)
    XCTAssertEqual(secondWork.remainingSeconds, 10)

    let finished = timer.snapshot(at: 129)
    XCTAssertTrue(finished.isFinished)
    XCTAssertEqual(finished.phase, .finished)
    XCTAssertEqual(finished.phaseIndex, 4)
    XCTAssertEqual(finished.remainingSeconds, 0)
    XCTAssertEqual(finished.elapsedSeconds, 29)
  }

  func testExerciseTimerPauseResumeAbortAndPersistence() throws {
    var timer = try ExerciseTimerState(
      configuration: ExerciseTimerConfiguration(
        exerciseName: "Hang", countdownSeconds: 3, workSeconds: 10,
        restSeconds: 6, repetitions: 2),
      startTimestamp: 100)
    let beforePause = timer.snapshot(at: 105)
    XCTAssertEqual(beforePause.phase, .work)
    XCTAssertEqual(beforePause.phaseElapsedSeconds, 2)
    XCTAssertFalse(beforePause.isPaused)

    timer.pause(at: 105)
    let paused = timer.snapshot(at: 120)
    XCTAssertTrue(paused.isPaused)
    XCTAssertEqual(paused.phase, .work)
    XCTAssertEqual(paused.phaseRemainingSeconds, 8)
    XCTAssertEqual(paused.remainingSeconds, 24)
    XCTAssertEqual(paused.elapsedSeconds, 5)
    // Pausing twice does not move the pause point.
    timer.pause(at: 125)
    XCTAssertEqual(timer.pausedAt, 105)

    let pausedCues = ExerciseTimerCues.cues(previous: beforePause, current: paused)
    XCTAssertTrue(pausedCues.contains(.paused))

    timer.resume(at: 120)
    let resumed = timer.snapshot(at: 120)
    XCTAssertFalse(resumed.isPaused)
    XCTAssertEqual(resumed.phase, .work)
    XCTAssertEqual(resumed.phaseRemainingSeconds, 8)
    XCTAssertEqual(resumed.remainingSeconds, 24)
    XCTAssertEqual(resumed.elapsedSeconds, 5)
    let resumedCues = ExerciseTimerCues.cues(previous: paused, current: resumed)
    XCTAssertTrue(resumedCues.contains(.resumed))
    XCTAssertFalse(resumedCues.contains(.paused))

    // The paused state survives encode/decode and continues after resume.
    let resumedData = try JSONEncoder().encode(timer)
    let decoded = try JSONDecoder().decode(ExerciseTimerState.self, from: resumedData)
    XCTAssertEqual(decoded, timer)
    XCTAssertEqual(decoded.snapshot(at: 125).phaseRemainingSeconds, 3, accuracy: 0.0001)

    timer.abort(at: 121)
    let aborted = timer.snapshot(at: 130)
    XCTAssertTrue(aborted.isCancelled)
    XCTAssertTrue(aborted.isFinished)
    XCTAssertEqual(aborted.phase, .finished)
    XCTAssertFalse(ExerciseTimerCues.cues(previous: resumed, current: aborted).isEmpty)
  }

  func testExerciseTimerCuesForCountdownPhaseChangesAndLastThreeSeconds() throws {
    let timer = try intervalTimer()
    let startSnap = timer.snapshot(at: 100)
    let countdownSnap = timer.snapshot(at: 101)
    let countdownCues = ExerciseTimerCues.cues(previous: startSnap, current: countdownSnap)
    XCTAssertTrue(countdownCues.contains(.countdownTick(remainingSecond: 2)))
    XCTAssertTrue(
      countdownCues.contains(.lastThreeSeconds(phase: .countdown, remainingSecond: 2)))

    let workBoundary = timer.snapshot(at: 103)
    let boundaryCues = ExerciseTimerCues.cues(
      previous: timer.snapshot(at: 102), current: workBoundary)
    XCTAssertTrue(
      boundaryCues.contains(.phaseChanged(from: .countdown, to: .work)))

    let workLastThree = ExerciseTimerCues.cues(
      previous: timer.snapshot(at: 109), current: timer.snapshot(at: 110))
    XCTAssertTrue(
      workLastThree.contains(.lastThreeSeconds(phase: .work, remainingSecond: 3)))
    let restLastThree = ExerciseTimerCues.cues(
      previous: timer.snapshot(at: 115), current: timer.snapshot(at: 116))
    XCTAssertTrue(
      restLastThree.contains(.lastThreeSeconds(phase: .rest, remainingSecond: 3)))

    let finishedCues = ExerciseTimerCues.cues(
      previous: timer.snapshot(at: 128), current: timer.snapshot(at: 129))
    XCTAssertTrue(finishedCues.contains(.finished))
  }

  func testTimerCuesIncludePhaseChangeAndLastThreeSeconds() throws {
    let timer = try intervalTimer()
    // A single-second tick over the last three seconds yields the cue once.
    let cue = ExerciseTimerCues.cues(
      previous: timer.snapshot(at: 109), current: timer.snapshot(at: 110))
    XCTAssertEqual(
      cue, [.lastThreeSeconds(phase: .work, remainingSecond: 3)])
  }

  func testFailureCaptureAndHangCounts() throws {
    var timer = try ExerciseTimerState(
      configuration: ExerciseTimerConfiguration(
        exerciseName: "Hang", countdownSeconds: 0, workSeconds: 10,
        restSeconds: 6, repetitions: 3),
      startTimestamp: 0)
    // At t=22 the second work phase is 6 s in; one hang completed before it.
    let failure = timer.captureFailure(at: 22, grip: "Half", setIndex: 1)
    XCTAssertEqual(failure.grip, "Half")
    XCTAssertEqual(failure.setIndex, 1)
    XCTAssertEqual(failure.completedHangs, 1)
    XCTAssertEqual(failure.failedHangs, 1)
    XCTAssertEqual(failure.actualHoldSeconds, 6)
    XCTAssertEqual(failure.targetHangs, 3)
    XCTAssertEqual(failure.targetDurationSeconds, 10)
    XCTAssertEqual(failure.countText, "1/1")
    XCTAssertTrue(timer.snapshot(at: 22).isCancelled)
    XCTAssertEqual(timer.result(at: 30, grip: "Open", setIndex: 9), failure)
    let failedData = try JSONEncoder().encode(failure)
    XCTAssertEqual(try JSONDecoder().decode(HangSetResult.self, from: failedData), failure)

    let completeTimer = try ExerciseTimerState(
      configuration: ExerciseTimerConfiguration(
        exerciseName: "Hang", countdownSeconds: 0, workSeconds: 10,
        restSeconds: 6, repetitions: 3),
      startTimestamp: 0)
    let completed = completeTimer.result(at: 43, grip: "Open", setIndex: 0)
    XCTAssertEqual(completed.completedHangs, 3)
    XCTAssertEqual(completed.failedHangs, 0)
    XCTAssertEqual(completed.actualHoldSeconds, 30)
    XCTAssertEqual(completed.countText, "3/0")
  }

  func testRestNotificationAndLiveActivityPayloadsIncludingStaleHandling() throws {
    let timer = try RestTimerState(durationSeconds: 120, startTimestamp: 1000)
    let restStart = Date(timeIntervalSince1970: 1000)
    let state = RestActivityState(
      timer: timer, restStartedAt: restStart, exerciseName: "Bench Press",
      setInfo: "Set 2 of 3")
    XCTAssertEqual(state.restStartedAt, restStart)
    XCTAssertEqual(state.restEndsAt, restStart.addingTimeInterval(120))
    XCTAssertEqual(state.totalRestSeconds, 120)
    XCTAssertEqual(state.remainingSeconds(at: restStart.addingTimeInterval(30)), 90)
    XCTAssertEqual(state.remainingSeconds(at: restStart.addingTimeInterval(120)), 0)
    XCTAssertEqual(
      state.staleDate, restStart.addingTimeInterval(8 * 60 * 60))
    XCTAssertFalse(state.isStale(at: state.staleDate.addingTimeInterval(-1)))
    XCTAssertTrue(state.isStale(at: state.staleDate))
    XCTAssertFalse(state.shouldEndOnForeground(at: restStart.addingTimeInterval(30)))
    XCTAssertTrue(state.shouldEndOnForeground(at: state.restEndsAt))
    XCTAssertTrue(state.shouldEndOnForeground(at: state.staleDate.addingTimeInterval(1)))

    XCTAssertEqual(
      RestActivityPolicy.start(
        timer: timer, restStartedAt: restStart, exerciseName: "Bench Press",
        setInfo: "Set 2 of 3"),
      .start(state))
    XCTAssertEqual(
      RestActivityPolicy.reconcile(state, at: restStart.addingTimeInterval(30)),
      .update(state))
    XCTAssertEqual(
      RestActivityPolicy.reconcile(state, at: state.restEndsAt),
      .end(identifier: RestActivityPolicy.defaultIdentifier, at: state.restEndsAt))
    XCTAssertEqual(
      RestActivityPolicy.reconcile(state, at: state.staleDate.addingTimeInterval(1)),
      .end(
        identifier: RestActivityPolicy.defaultIdentifier,
        at: state.staleDate.addingTimeInterval(1)))
    XCTAssertEqual(
      RestActivityPolicy.end(at: restStart.addingTimeInterval(5)),
      .end(
        identifier: RestActivityPolicy.defaultIdentifier,
        at: restStart.addingTimeInterval(5)))

    let notification = RestNotificationPlanner.plan(
      restEndsAt: restStart.addingTimeInterval(120), exerciseName: "Bench Press",
      setInfo: "Set 2 of 3", soundEnabled: true)
    XCTAssertEqual(notification.identifier, RestNotificationPlanner.defaultIdentifier)
    XCTAssertEqual(notification.title, "Rest complete")
    XCTAssertEqual(notification.body, "Bench Press · Set 2 of 3")
    XCTAssertEqual(notification.fireDate, restStart.addingTimeInterval(120))
    XCTAssertTrue(notification.soundEnabled)
    XCTAssertTrue(notification.replacesPending)

    let shifted = RestNotificationPlanner.plan(
      for: timer, shiftRestStartTo: Date(timeIntervalSince1970: 1105),
      exerciseName: "Bench Press", setInfo: "Set 2 of 3", soundEnabled: false)
    XCTAssertEqual(shifted.fireDate, Date(timeIntervalSince1970: 1225))
    XCTAssertFalse(shifted.soundEnabled)
    XCTAssertEqual(
      RestNotificationPlanner.plan(
        restEndsAt: restStart, exerciseName: "", setInfo: "", soundEnabled: false).body,
      "Rest")

    let stateData = try JSONEncoder().encode(state)
    XCTAssertEqual(try JSONDecoder().decode(RestActivityState.self, from: stateData), state)
  }

  // MARK: - (g) expanded user settings and bodyweight history

  func testSettingsDefaultsAndConfigurableValuesRoundTrip() throws {
    let defaults = AdjustmentSettings()
    XCTAssertFalse(defaults.isEnabledGlobally)
    XCTAssertFalse(defaults.isEnabledPerPlan)
    XCTAssertEqual(defaults.reductionPercentagePoints, 5)
    XCTAssertEqual(defaults.missedDaysTrigger, 2)
    XCTAssertEqual(defaults.defaultRestSeconds, 90)
    XCTAssertEqual(defaults.countdownSeconds, 3)
    XCTAssertTrue(defaults.soundCuesEnabled)
    XCTAssertTrue(defaults.hapticCuesEnabled)
    XCTAssertEqual(defaults.roundingStepKg, 0.5)
    XCTAssertNil(defaults.currentBodyWeightKg)
    XCTAssertEqual(defaults.bodyWeightHistory, [])

    var settings = AdjustmentSettings(
      isEnabledGlobally: true, isEnabledPerPlan: true,
      reductionPercentagePoints: 7.5, missedDaysTrigger: 3,
      defaultRestSeconds: 150, countdownSeconds: 5,
      soundCuesEnabled: false, hapticCuesEnabled: false,
      roundingStepKg: 1.25)
    let day1 = Date(timeIntervalSince1970: 1_700_000_000)
    let day2 = day1.addingTimeInterval(86_400)
    let day3 = day2.addingTimeInterval(86_400)
    XCTAssertTrue(settings.recordBodyWeight(82.5, at: day2))
    XCTAssertTrue(settings.recordBodyWeight(80.5, at: day1))
    XCTAssertTrue(settings.recordBodyWeight(81.5, at: day3))
    XCTAssertEqual(settings.currentBodyWeightKg, 81.5)
    XCTAssertEqual(settings.latestBodyWeightKg, 81.5)
    XCTAssertEqual(settings.bodyWeightHistory.map(\.date), [day1, day2, day3])
    XCTAssertEqual(settings.bodyWeightHistory.map(\.weightKg), [80.5, 82.5, 81.5])
    XCTAssertEqual(settings.bodyWeight(on: day1), 80.5)
    XCTAssertEqual(settings.bodyWeight(on: day2), 82.5)
    XCTAssertEqual(settings.bodyWeight(on: day3.addingTimeInterval(10)), 81.5)
    XCTAssertFalse(settings.recordBodyWeight(0, at: day3))
    XCTAssertFalse(settings.recordBodyWeight(-10, at: day3))
    XCTAssertFalse(settings.recordBodyWeight(.nan, at: day3))
    XCTAssertEqual(settings.bodyWeightHistory.count, 3)

    let data = try JSONEncoder().encode(settings)
    let decoded = try JSONDecoder().decode(AdjustmentSettings.self, from: data)
    XCTAssertEqual(decoded, settings)
    let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    XCTAssertEqual((object["defaultRestSeconds"] as? NSNumber)?.intValue, 150)
    XCTAssertEqual((object["countdownSeconds"] as? NSNumber)?.intValue, 5)
    XCTAssertEqual(object["soundCuesEnabled"] as? Bool, false)
    XCTAssertEqual(object["hapticCuesEnabled"] as? Bool, false)
    XCTAssertEqual((object["roundingStepKg"] as? NSNumber)?.doubleValue, 1.25)
    XCTAssertEqual((object["currentBodyWeightKg"] as? NSNumber)?.doubleValue, 81.5)
    XCTAssertNotNil(object["bodyWeightHistory"])
  }

  func testDefaultSettingsKeepLegacyPayloadShapeAndV1PayloadDecodes() throws {
    let defaultData = try SettingsCodec.encode(AdjustmentSettings())
    let object = try XCTUnwrap(
      JSONSerialization.jsonObject(with: defaultData) as? [String: Any])
    XCTAssertEqual((object["schemaVersion"] as? NSNumber)?.intValue, 1)
    let stored = try XCTUnwrap(object["settings"] as? [String: Any])
    XCTAssertEqual(
      Set(stored.keys),
      [
        "isEnabledGlobally", "isEnabledPerPlan", "reductionPercentagePoints",
        "missedDaysTrigger",
      ])

    let legacy = Data(
      """
      {"schemaVersion":1,"settings":{"isEnabledGlobally":true,"isEnabledPerPlan":false,"missedDaysTrigger":4,"reductionPercentagePoints":6}}
      """.utf8)
    let decoded = try SettingsCodec.decode(legacy)
    XCTAssertTrue(decoded.isEnabledGlobally)
    XCTAssertFalse(decoded.isEnabledPerPlan)
    XCTAssertEqual(decoded.reductionPercentagePoints, 6)
    XCTAssertEqual(decoded.missedDaysTrigger, 4)
    XCTAssertEqual(decoded.defaultRestSeconds, 90)
    XCTAssertEqual(decoded.countdownSeconds, 3)
    XCTAssertTrue(decoded.soundCuesEnabled)
    XCTAssertTrue(decoded.hapticCuesEnabled)
    XCTAssertEqual(decoded.roundingStepKg, 0.5)
    XCTAssertNil(decoded.currentBodyWeightKg)
    XCTAssertTrue(decoded.bodyWeightHistory.isEmpty)
  }
}
