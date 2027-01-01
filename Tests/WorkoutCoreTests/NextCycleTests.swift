import Foundation
import XCTest

@testable import WorkoutCore

/// Step 5.6: automatic next-cycle suggestion after a cycle finishes and
/// carry-over of the final test 1RM into the new cycle's start references/start
/// test, with confirmation before any reference changes.
final class NextCycleTests: XCTestCase {
  private let start = Date(timeIntervalSince1970: 1_700_000_000)
  private let planID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
  private let otherPlanID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
  private let cycleA = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!
  private let cycleB = UUID(uuidString: "DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")!
  private let cycleC = UUID(uuidString: "EEEEEEEE-EEEE-EEEE-EEEE-EEEEEEEEEEEE")!

  private func sortedJSON<T: Encodable>(_ value: T) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(value)
  }

  private func benchExercise(percent: Double = 80) -> Exercise {
    Exercise(
      lift: "Bench Press",
      setCount: .fixed(1),
      sets: [
        SetPrescription(
          load: .percentOfReference(lift: "Bench Press", percent: percent),
          reps: 5, restSeconds: 120)
      ],
      restSeconds: .fixed(120)
    )
  }

  private func simplePlan(
    startTest: Bool,
    finalTest: Bool,
    cycleID: UUID? = nil,
    cycleNumber: Int = 1,
    references: [String: Double] = ["Bench Press": 100],
    referenceRecords: [String: ReferenceValue]? = nil
  ) -> Plan {
    let bench = benchExercise()
    var week1Days: [TrainingDay] = []
    if startTest {
      week1Days.append(
        TrainingDay(name: "Start Test", isTestDay: true, exercises: [bench]))
    }
    week1Days.append(TrainingDay(name: "Day 1", exercises: [bench]))
    var week2Days = [TrainingDay(name: "Day 1", exercises: [bench])]
    if finalTest {
      week2Days.append(
        TrainingDay(name: "Final Test", isTestDay: true, exercises: [bench]))
    }
    return Plan(
      name: "Cycle Plan",
      references: references,
      weeks: [
        PlanWeek(number: 1, block: "Start", days: week1Days),
        PlanWeek(number: 2, block: "Build", days: week2Days),
      ],
      referenceRecords: referenceRecords,
      cycleID: cycleID ?? cycleA,
      cycleNumber: cycleNumber
    )
  }

  private func makeLog(
    planID: UUID?,
    week: Int,
    day: String,
    cycleID: UUID?,
    cycleNumber: Int?,
    id: UUID = UUID(),
    startedAt: Date,
    completedAt: Date?,
    exercises: [ExerciseLog] = [],
    bodyWeightKg: Double? = nil
  ) -> SessionLog {
    SessionLog(
      id: id, planID: planID, startedAt: startedAt, weekNumber: week, dayName: day,
      exercises: exercises, completedAt: completedAt, cycleID: cycleID,
      cycleNumber: cycleNumber, bodyWeightKg: bodyWeightKg)
  }

  // MARK: - (a) completion detection and automatic suggestion

  func testSuggestionRequiresCompletedLatestFinalAttemptInCurrentCycle() throws {
    let plan = simplePlan(startTest: false, finalTest: false)
    let finalTime = start.addingTimeInterval(20 * 86_400)
    let finalID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!

    var logs: [SessionLog] = []
    XCTAssertNil(PlanCycle.nextCycleSuggestion(for: plan, planID: planID, logs: logs))
    XCTAssertFalse(PlanCycle.isCycleComplete(for: plan, planID: planID, logs: logs))

    // An in-progress final day is not finished.
    logs.append(
      makeLog(
        planID: planID, week: 2, day: "Day 1", cycleID: cycleA, cycleNumber: 1,
        startedAt: finalTime, completedAt: nil))
    XCTAssertNil(PlanCycle.nextCycleSuggestion(for: plan, planID: planID, logs: logs))

    // Other plans, previous cycles, other cycle numbers and nil-cycle logs are ignored.
    logs.append(
      makeLog(
        planID: otherPlanID, week: 2, day: "Day 1", cycleID: cycleA, cycleNumber: 1,
        startedAt: finalTime.addingTimeInterval(10),
        completedAt: finalTime.addingTimeInterval(20)))
    logs.append(
      makeLog(
        planID: planID, week: 2, day: "Day 1", cycleID: cycleB, cycleNumber: 1,
        startedAt: finalTime.addingTimeInterval(30),
        completedAt: finalTime.addingTimeInterval(40)))
    logs.append(
      makeLog(
        planID: planID, week: 2, day: "Day 1", cycleID: cycleA, cycleNumber: 2,
        startedAt: finalTime.addingTimeInterval(50),
        completedAt: finalTime.addingTimeInterval(60)))
    logs.append(
      makeLog(
        planID: planID, week: 2, day: "Day 1", cycleID: nil, cycleNumber: 1,
        startedAt: finalTime.addingTimeInterval(70),
        completedAt: finalTime.addingTimeInterval(80)))
    XCTAssertNil(PlanCycle.nextCycleSuggestion(for: plan, planID: planID, logs: logs))

    let completedAt = finalTime.addingTimeInterval(3600)
    logs.append(
      makeLog(
        planID: planID, week: 2, day: "Day 1", cycleID: cycleA, cycleNumber: 1,
        id: finalID, startedAt: finalTime, completedAt: completedAt))

    let suggestion = try XCTUnwrap(
      PlanCycle.nextCycleSuggestion(for: plan, planID: planID, logs: logs))
    XCTAssertTrue(PlanCycle.isCycleComplete(for: plan, planID: planID, logs: logs))
    XCTAssertEqual(suggestion.planID, planID)
    XCTAssertEqual(suggestion.fromCycleID, cycleA)
    XCTAssertEqual(suggestion.fromCycleNumber, 1)
    XCTAssertEqual(suggestion.nextCycleNumber, 2)
    XCTAssertEqual(suggestion.finalWeekNumber, 2)
    XCTAssertEqual(suggestion.finalDayName, "Day 1")
    XCTAssertEqual(suggestion.finalSessionID, finalID)
    XCTAssertEqual(suggestion.finalCompletedAt, completedAt)
    XCTAssertNil(suggestion.finalTestWeekNumber)
    XCTAssertNil(suggestion.finalTestDayName)
    XCTAssertNil(suggestion.finalTestSessionID)
    XCTAssertNil(suggestion.testDate)
    XCTAssertEqual(suggestion.testResults, [])
    XCTAssertEqual(suggestion.referenceProposals, [])
    XCTAssertEqual(suggestion.startTestDays, [])
    XCTAssertFalse(suggestion.requiresConfirmation)
  }

  func testRepeatOfFinalTestDayControlsCompletionAndTestResults() throws {
    let plan = simplePlan(startTest: false, finalTest: true)
    let sourceID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    let repeatID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
    let firstDay = start.addingTimeInterval(10 * 86_400)
    let firstResultDate = firstDay.addingTimeInterval(1800)
    var source = makeLog(
      planID: planID, week: 2, day: "Final Test", cycleID: cycleA, cycleNumber: 1,
      id: sourceID, startedAt: firstDay, completedAt: firstDay.addingTimeInterval(3600))
    XCTAssertTrue(
      source.recordTestResult(
        TestResult(
          lift: "Bench Press", date: firstResultDate, directOneRepMaxKg: 110,
          source: "cycle final test")))
    let sourceBytes = try sortedJSON(source)

    let firstSuggestion = try XCTUnwrap(
      PlanCycle.nextCycleSuggestion(for: plan, planID: planID, logs: [source]))
    XCTAssertEqual(firstSuggestion.finalSessionID, sourceID)
    XCTAssertEqual(firstSuggestion.finalTestSessionID, sourceID)
    XCTAssertEqual(firstSuggestion.testResults.count, 1)
    XCTAssertEqual(firstSuggestion.referenceProposals.first?.proposedKg, 110)

    // A fresh attempt of the final day clears prior test results and, while in
    // progress, keeps the cycle open.
    var repeatLog = try SessionRepeat.repeatSession(
      source, id: repeatID, startedAt: firstDay.addingTimeInterval(86_400))
    XCTAssertNil(repeatLog.testResults)
    XCTAssertNil(
      PlanCycle.nextCycleSuggestion(for: plan, planID: planID, logs: [source, repeatLog]))
    XCTAssertEqual(try sortedJSON(source), sourceBytes)

    let repeatResultDate = firstDay.addingTimeInterval(86_400 + 1800)
    let repeatResult = TestResult(
      lift: "Bench Press", date: repeatResultDate, directOneRepMaxKg: 115,
      source: "cycle final test")
    XCTAssertTrue(repeatLog.recordTestResult(repeatResult))
    repeatLog.completedAt = firstDay.addingTimeInterval(86_400 + 3600)
    repeatLog.endedAt = repeatLog.completedAt

    let suggestion = try XCTUnwrap(
      PlanCycle.nextCycleSuggestion(for: plan, planID: planID, logs: [source, repeatLog]))
    XCTAssertEqual(suggestion.finalSessionID, repeatID)
    XCTAssertEqual(suggestion.finalTestSessionID, repeatID)
    XCTAssertEqual(suggestion.testDate, repeatLog.completedAt)
    XCTAssertEqual(suggestion.testResults, [repeatResult])
    XCTAssertEqual(suggestion.referenceProposals.count, 1)
    XCTAssertEqual(suggestion.referenceProposals.first?.proposedKg, 115)
    XCTAssertEqual(suggestion.referenceProposals.first?.previousKg, 100)
    XCTAssertEqual(try sortedJSON(source), sourceBytes)
  }

  // MARK: - (b) final test extraction and proposals

  func testExplicitFinalTestResultsTakePrecedenceAndInvalidResultsAreIgnored() throws {
    let plan = simplePlan(
      startTest: false, finalTest: true, references: [
        "Bench Press": 100, "Squat": 120, "Deadlift": 150,
      ])
    let testDate = start.addingTimeInterval(15 * 86_400)
    var log = makeLog(
      planID: planID, week: 2, day: "Final Test", cycleID: cycleA, cycleNumber: 1,
      startedAt: testDate, completedAt: testDate.addingTimeInterval(3600))

    XCTAssertFalse(
      log.recordTestResult(
        TestResult(lift: "  ", date: testDate, directOneRepMaxKg: 50)))
    XCTAssertTrue(
      log.recordTestResult(
        TestResult(lift: " Bench Press ", date: testDate, directOneRepMaxKg: 110,
          source: "first attempt")))
    XCTAssertTrue(
      log.recordTestResult(
        TestResult(
          lift: "Bench Press", date: testDate, directOneRepMaxKg: 115,
          source: "final attempt")))
    XCTAssertTrue(
      log.recordTestResult(
        TestResult(
          lift: "Squat", date: testDate, weightKg: 90, reps: 5, source: "3RM test")))
    XCTAssertTrue(
      log.recordTestResult(
        TestResult(
          lift: "Deadlift", date: testDate, directOneRepMaxKg: -5, source: "bad")))

    let suggestion = try XCTUnwrap(
      PlanCycle.nextCycleSuggestion(for: plan, planID: planID, logs: [log]))
    XCTAssertEqual(
      suggestion.testResults.map(\.lift), ["Bench Press", "Deadlift", "Squat"])
    XCTAssertEqual(
      suggestion.referenceProposals.map(\.lift), ["Bench Press", "Squat"])

    // Hand-computed: 90 / (1.0278 - 0.0278 * 5) = 101.260126...
    let bench = suggestion.referenceProposals[0]
    XCTAssertEqual(bench.previousKg, 100)
    XCTAssertEqual(bench.proposedKg, 115)
    XCTAssertEqual(bench.kind, .direct)
    XCTAssertEqual(bench.source, "final attempt")
    XCTAssertNil(bench.brzyckiEstimateKg)

    let squat = suggestion.referenceProposals[1]
    XCTAssertEqual(squat.previousKg, 120)
    XCTAssertEqual(squat.proposedKg, 101.260126, accuracy: 0.0001)
    XCTAssertEqual(squat.kind, .estimated)
    XCTAssertEqual(squat.weightKg, 90)
    XCTAssertEqual(squat.reps, 5)
    XCTAssertEqual(try XCTUnwrap(squat.brzyckiEstimateKg), 101.260126, accuracy: 0.0001)
    XCTAssertTrue(suggestion.requiresConfirmation)
  }

  func testFallbackActualSetsDeriveBestDirectAndBrzyckiResultsIncludingTotalLoad() throws {
    let bench = Exercise(
      lift: "Bench Press",
      setCount: .fixed(2),
      sets: [
        SetPrescription(
          load: .percentOfReference(lift: "Bench Press", percent: 90),
          reps: 1, restSeconds: 180)
      ],
      restSeconds: .fixed(180)
    )
    let pullUp = Exercise(
      lift: "Pull-up",
      setCount: .fixed(1),
      sets: [
        SetPrescription(load: .percentOfTotalLoad(percent: 90), reps: 3, restSeconds: 180)
      ],
      restSeconds: .fixed(180),
      kind: .bodyweightPlusAdded
    )
    let plan = Plan(
      name: "Fallback Plan",
      references: ["Bench Press": 100, "Pull-up": 105],
      weeks: [
        PlanWeek(
          number: 1, block: "Start",
          days: [TrainingDay(name: "Day 1", exercises: [bench, pullUp])]),
        PlanWeek(
          number: 2, block: "Test",
          days: [
            TrainingDay(
              name: "Final Test", isTestDay: true, exercises: [bench, pullUp])
          ]),
      ],
      referenceRecords: [
        "Pull-up": ReferenceValue(
          kg: 105, appliesToTotalLoad: true, referenceBodyweightKg: 80)
      ],
      cycleID: cycleA,
      cycleNumber: 1
    )
    let testDate = start.addingTimeInterval(15 * 86_400)
    let benchLog = ExerciseLog(
      lift: "Bench Press",
      sets: [
        SetLog(
          targetKg: 90, targetReps: 1, targetRestSeconds: 180,
          actualKg: 90, actualReps: 1, completedAt: testDate),
        SetLog(
          targetKg: 90, targetReps: 5, targetRestSeconds: 180,
          actualKg: 90, actualReps: 5, completedAt: testDate.addingTimeInterval(60)),
        SetLog(
          targetKg: 200, targetReps: 1, targetRestSeconds: 180,
          actualKg: 200, actualReps: 1, completedAt: testDate.addingTimeInterval(90),
          isSkipped: true),
      ]
    )
    let pullLog = ExerciseLog(
      lift: "Pull-up",
      sets: [
        SetLog(
          targetKg: 14, targetReps: 3, targetRestSeconds: 180,
          actualKg: 20, actualReps: 3, completedAt: testDate.addingTimeInterval(120))
      ],
      kind: .bodyweightPlusAdded
    )
    let log = makeLog(
      planID: planID, week: 2, day: "Final Test", cycleID: cycleA, cycleNumber: 1,
      startedAt: testDate, completedAt: testDate.addingTimeInterval(3600),
      exercises: [benchLog, pullLog], bodyWeightKg: 80)

    let suggestion = try XCTUnwrap(
      PlanCycle.nextCycleSuggestion(for: plan, planID: planID, logs: [log]))
    XCTAssertEqual(suggestion.testResults.map(\.lift), ["Bench Press", "Pull-up"])
    XCTAssertEqual(suggestion.referenceProposals.map(\.lift), ["Bench Press", "Pull-up"])

    // Bench: best set is 90 kg x 5 (Brzycki 101.260126) over the 90 kg single.
    let benchResult = suggestion.testResults[0]
    XCTAssertNil(benchResult.directOneRepMaxKg)
    XCTAssertEqual(try XCTUnwrap(benchResult.weightKg), 90)
    XCTAssertEqual(benchResult.reps, 5)
    XCTAssertEqual(benchResult.appliesToTotalLoad, false)
    XCTAssertEqual(suggestion.referenceProposals[0].proposedKg, 101.260126, accuracy: 0.0001)
    XCTAssertEqual(suggestion.referenceProposals[0].kind, .estimated)

    // Pull-up: total load = 80 + 20 = 100 kg; 100 kg x 3 -> 105.887335...
    let pullResult = suggestion.testResults[1]
    XCTAssertEqual(pullResult.appliesToTotalLoad, true)
    XCTAssertEqual(pullResult.bodyweightKg, 80)
    XCTAssertEqual(try XCTUnwrap(pullResult.weightKg), 100)
    XCTAssertEqual(pullResult.reps, 3)
    let pullProposal = suggestion.referenceProposals[1]
    XCTAssertEqual(pullProposal.previousKg, 105)
    XCTAssertEqual(pullProposal.proposedKg, 105.887335, accuracy: 0.0001)
    XCTAssertTrue(pullProposal.appliesToTotalLoad)
    XCTAssertEqual(pullProposal.referenceBodyweightKg, 80)
  }

  // MARK: - (d) confirmation, restart, carry-over and stale suggestion

  func testAcceptRequiresConfirmationAndCarriesFinalTestIntoNewCycle() throws {
    let plan = simplePlan(startTest: true, finalTest: true)
    let finalDate = start.addingTimeInterval(15 * 86_400)
    var testLog = makeLog(
      planID: planID, week: 2, day: "Final Test", cycleID: cycleA, cycleNumber: 1,
      startedAt: finalDate, completedAt: finalDate,
      exercises: [
        ExerciseLog(
          lift: "Bench Press",
          sets: [
            SetLog(
              targetKg: 115, targetReps: 1, targetRestSeconds: 180,
              actualKg: 115, actualReps: 1, completedAt: finalDate)
          ])
      ])
    let result = TestResult(
      lift: "Bench Press", date: finalDate, directOneRepMaxKg: 115,
      source: "cycle final test")
    XCTAssertTrue(testLog.recordTestResult(result))

    let suggestion = try XCTUnwrap(
      PlanCycle.nextCycleSuggestion(for: plan, planID: planID, logs: [testLog]))
    XCTAssertTrue(suggestion.requiresConfirmation)
    XCTAssertEqual(suggestion.startTestDays, [
      PlanDayReference(weekNumber: 1, dayName: "Start Test")
    ])

    let planBytesBefore = try sortedJSON(plan)
    let logBytesBefore = try sortedJSON(testLog)
    XCTAssertThrowsError(
      try PlanCycle.acceptNextCycleSuggestion(
        suggestion, for: plan, newCycleID: cycleB, confirmed: false)
    ) { error in
      XCTAssertEqual(
        error as? ReferenceUpdateError, .confirmationRequired(lift: "*"))
    }
    XCTAssertEqual(try sortedJSON(plan), planBytesBefore)
    XCTAssertEqual(try sortedJSON(testLog), logBytesBefore)

    let restarted = try PlanCycle.acceptNextCycleSuggestion(
      suggestion, for: plan, newCycleID: cycleB, confirmed: true)
    XCTAssertEqual(restarted.cycleID, cycleB)
    XCTAssertEqual(restarted.cycleNumber, 2)
    XCTAssertEqual(restarted.referenceKg(for: "Bench Press"), 115)
    let record = try XCTUnwrap(restarted.referenceRecords?["Bench Press"])
    XCTAssertEqual(record.kg, 115)
    XCTAssertEqual(record.kind, .direct)
    XCTAssertEqual(record.date, finalDate)
    XCTAssertEqual(record.source, "cycle final test")
    XCTAssertFalse(record.appliesToTotalLoad)
    XCTAssertNil(record.estimatedFromWeightKg)
    XCTAssertNil(record.estimatedFromReps)

    XCTAssertEqual(restarted.cycleHistory.count, 1)
    let snapshot = try XCTUnwrap(restarted.cycleHistory.last)
    XCTAssertEqual(snapshot.cycleID, cycleA)
    XCTAssertEqual(snapshot.cycleNumber, 1)
    XCTAssertEqual(snapshot.references, ["Bench Press": 100])
    XCTAssertNil(snapshot.cycleCarryOver)

    let carryOver = try XCTUnwrap(restarted.cycleCarryOver)
    XCTAssertEqual(carryOver.fromCycleNumber, 1)
    XCTAssertEqual(carryOver.fromCycleID, cycleA)
    XCTAssertEqual(carryOver.sourceSessionID, testLog.id)
    XCTAssertEqual(carryOver.sourceWeekNumber, 2)
    XCTAssertEqual(carryOver.sourceDayName, "Final Test")
    XCTAssertEqual(carryOver.testDate, finalDate)
    XCTAssertEqual(carryOver.testResults, [result])
    XCTAssertEqual(carryOver.startTestDays, [
      PlanDayReference(weekNumber: 1, dayName: "Start Test")
    ])

    XCTAssertTrue(
      PlanCycle.isStartTestSatisfied(
        weekNumber: 1, dayName: "Start Test", in: restarted))
    XCTAssertFalse(
      PlanCycle.isStartTestSatisfied(weekNumber: 1, dayName: "Day 1", in: restarted))
    XCTAssertFalse(
      PlanCycle.isStartTestSatisfied(
        weekNumber: 2, dayName: "Final Test", in: restarted))
    XCTAssertEqual(try sortedJSON(testLog), logBytesBefore)

    // The new cycle resolves loads from the carried reference.
    let nextLog = try SessionLog.start(
      plan: restarted, planID: planID, weekNumber: 1, dayName: "Day 1",
      context: LoadContext(references: restarted.references, bodyweightKg: 80),
      startedAt: finalDate.addingTimeInterval(86_400))
    XCTAssertEqual(nextLog.exercises.first?.sets.first?.targetKg, 92)
    XCTAssertEqual(nextLog.cycleID, cycleB)
    XCTAssertEqual(nextLog.cycleNumber, 2)
  }

  // MARK: - (e) no final test results still suggests the next cycle

  func testCycleWithoutFinalTestStartsNextCycleWithoutChangingReferences() throws {
    let plan = simplePlan(startTest: true, finalTest: false)
    let finalDate = start.addingTimeInterval(10 * 86_400)
    let finalLog = makeLog(
      planID: planID, week: 2, day: "Day 1", cycleID: cycleA, cycleNumber: 1,
      startedAt: finalDate, completedAt: finalDate.addingTimeInterval(3600))
    let suggestion = try XCTUnwrap(
      PlanCycle.nextCycleSuggestion(for: plan, planID: planID, logs: [finalLog]))
    XCTAssertEqual(suggestion.startTestDays, [
      PlanDayReference(weekNumber: 1, dayName: "Start Test")
    ])
    XCTAssertNil(suggestion.finalTestWeekNumber)
    XCTAssertNil(suggestion.finalTestDayName)
    XCTAssertNil(suggestion.finalTestSessionID)
    XCTAssertNil(suggestion.testDate)
    XCTAssertEqual(suggestion.testResults, [])
    XCTAssertEqual(suggestion.referenceProposals, [])
    XCTAssertFalse(suggestion.requiresConfirmation)

    let restarted = try PlanCycle.acceptNextCycleSuggestion(
      suggestion, for: plan, newCycleID: cycleB)
    XCTAssertEqual(restarted.cycleID, cycleB)
    XCTAssertEqual(restarted.cycleNumber, 2)
    XCTAssertEqual(restarted.references, ["Bench Press": 100])
    XCTAssertNil(restarted.cycleCarryOver)
    XCTAssertFalse(
      PlanCycle.isStartTestSatisfied(
        weekNumber: 1, dayName: "Start Test", in: restarted))
    XCTAssertEqual(restarted.cycleHistory.first?.references, ["Bench Press": 100])
  }

  func testAcceptRefusesStaleSuggestionWithoutMutatingPlan() throws {
    let plan = simplePlan(startTest: false, finalTest: false)
    let finalDate = start.addingTimeInterval(10 * 86_400)
    let finalLog = makeLog(
      planID: planID, week: 2, day: "Day 1", cycleID: cycleA, cycleNumber: 1,
      startedAt: finalDate, completedAt: finalDate.addingTimeInterval(3600))
    let suggestion = try XCTUnwrap(
      PlanCycle.nextCycleSuggestion(for: plan, planID: planID, logs: [finalLog]))
    let restarted = try PlanCycle.acceptNextCycleSuggestion(
      suggestion, for: plan, newCycleID: cycleB)
    let restartedBytes = try sortedJSON(restarted)

    XCTAssertThrowsError(
      try PlanCycle.acceptNextCycleSuggestion(
        suggestion, for: restarted, newCycleID: cycleC)
    ) { error in
      XCTAssertEqual(
        error as? PlanCycleError,
        .staleSuggestion(
          fromCycleNumber: 1, fromCycleID: cycleA, currentCycleNumber: 2,
          currentCycleID: cycleB))
    }
    XCTAssertEqual(try sortedJSON(restarted), restartedBytes)
  }

  // MARK: - (c)/(f) Codable round-trip and legacy-compatible shapes

  func testTestResultsAndCarryOverRoundTripAndLegacyBytesStayUnchanged() throws {
    let legacyLogJSON = """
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
      """
    let legacyLogData = Data(legacyLogJSON.utf8)
    let legacyLog = try JSONDecoder().decode(SessionLog.self, from: legacyLogData)
    XCTAssertNil(legacyLog.testResults)
    let encodedLegacyLog = try sortedJSON(legacyLog)
    let legacyObject = try XCTUnwrap(
      JSONSerialization.jsonObject(with: legacyLogData) as? [String: Any])
    let encodedObject = try XCTUnwrap(
      JSONSerialization.jsonObject(with: encodedLegacyLog) as? [String: Any])
    XCTAssertTrue((legacyObject as NSDictionary).isEqual(encodedObject))

    let resultDate = start.addingTimeInterval(100)
    var logWithResults = SessionLog(
      id: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!,
      planID: planID, startedAt: start, weekNumber: 2, dayName: "Final Test",
      exercises: [], completedAt: start.addingTimeInterval(3600),
      cycleID: cycleA, cycleNumber: 1, bodyWeightKg: 80)
    XCTAssertTrue(
      logWithResults.recordTestResult(
        TestResult(
          lift: " Bench Press ", date: resultDate, weightKg: 90, reps: 5,
          source: "cycle final test", appliesToTotalLoad: false, bodyweightKg: 80)))
    let logData = try JSONEncoder().encode(logWithResults)
    let decodedLog = try JSONDecoder().decode(SessionLog.self, from: logData)
    XCTAssertEqual(decodedLog, logWithResults)
    XCTAssertEqual(decodedLog.testResults?.first?.lift, "Bench Press")

    let plan = simplePlan(startTest: true, finalTest: true)
    let suggestion = NextCycleSuggestion(
      planID: planID,
      fromCycleID: cycleA,
      fromCycleNumber: 1,
      nextCycleNumber: 2,
      finalWeekNumber: 2,
      finalDayName: "Final Test",
      finalSessionID: logWithResults.id,
      finalCompletedAt: start.addingTimeInterval(3600),
      finalTestWeekNumber: 2,
      finalTestDayName: "Final Test",
      finalTestSessionID: logWithResults.id,
      testDate: resultDate,
      testResults: decodedLog.testResults ?? [],
      referenceProposals: [],
      startTestDays: [PlanDayReference(weekNumber: 1, dayName: "Start Test")])
    var updated = try PlanCycle.acceptNextCycleSuggestion(
      suggestion, for: plan, newCycleID: cycleB)
    updated.cycleCarryOver = PlanCycleCarryOver(
      fromCycleNumber: 1, fromCycleID: cycleA, sourceSessionID: logWithResults.id,
      sourceWeekNumber: 2, sourceDayName: "Final Test", testDate: resultDate,
      testResults: decodedLog.testResults ?? [],
      startTestDays: [PlanDayReference(weekNumber: 1, dayName: "Start Test")])

    let encodedPlan = try JSONEncoder().encode(updated)
    let payload = try XCTUnwrap(
      JSONSerialization.jsonObject(with: encodedPlan) as? [String: Any])
    XCTAssertNotNil(payload["cycleCarryOver"])
    XCTAssertEqual(try JSONDecoder().decode(Plan.self, from: encodedPlan), updated)

    // A legacy plan without carry-over still encodes without the new key.
    let legacyPlanData = try JSONEncoder().encode(plan)
    let legacyPlanObject = try XCTUnwrap(
      JSONSerialization.jsonObject(with: legacyPlanData) as? [String: Any])
    XCTAssertNil(legacyPlanObject["cycleCarryOver"])
  }
}
