import Foundation

/// A scheduled day identified by week number and day name.
public struct PlanDayReference: Codable, Sendable, Equatable, Hashable {
  public var weekNumber: Int
  public var dayName: String

  public init(weekNumber: Int, dayName: String) {
    self.weekNumber = weekNumber
    self.dayName = dayName
  }
}

/// The previous cycle's final test carried into a new cycle (spec §5.7): the
/// new cycle's start references come from these results, and any leading start
/// test days are already satisfied instead of requiring a second 1RM test one
/// training day later.
public struct PlanCycleCarryOver: Codable, Sendable, Equatable {
  public var fromCycleNumber: Int
  public var fromCycleID: UUID?
  public var sourceSessionID: UUID
  public var sourceWeekNumber: Int
  public var sourceDayName: String
  public var testDate: Date
  public var testResults: [TestResult]
  public var startTestDays: [PlanDayReference]

  public init(
    fromCycleNumber: Int,
    fromCycleID: UUID?,
    sourceSessionID: UUID,
    sourceWeekNumber: Int,
    sourceDayName: String,
    testDate: Date,
    testResults: [TestResult],
    startTestDays: [PlanDayReference]
  ) {
    self.fromCycleNumber = fromCycleNumber
    self.fromCycleID = fromCycleID
    self.sourceSessionID = sourceSessionID
    self.sourceWeekNumber = sourceWeekNumber
    self.sourceDayName = sourceDayName
    self.testDate = testDate
    self.testResults = testResults
    self.startTestDays = startTestDays
  }
}

/// Automatically derived suggestion to start the next cycle once the current
/// cycle's final scheduled day has been completed (spec §5.7). Building a
/// suggestion never changes the plan: reference changes still need explicit
/// confirmation when accepted.
public struct NextCycleSuggestion: Codable, Sendable, Equatable {
  public var planID: UUID?
  public var fromCycleID: UUID?
  public var fromCycleNumber: Int
  public var nextCycleNumber: Int
  public var finalWeekNumber: Int
  public var finalDayName: String
  public var finalSessionID: UUID
  public var finalCompletedAt: Date
  public var finalTestWeekNumber: Int?
  public var finalTestDayName: String?
  public var finalTestSessionID: UUID?
  public var testDate: Date?
  public var testResults: [TestResult]
  public var referenceProposals: [ReferenceUpdateProposal]
  public var startTestDays: [PlanDayReference]

  public init(
    planID: UUID?,
    fromCycleID: UUID?,
    fromCycleNumber: Int,
    nextCycleNumber: Int,
    finalWeekNumber: Int,
    finalDayName: String,
    finalSessionID: UUID,
    finalCompletedAt: Date,
    finalTestWeekNumber: Int?,
    finalTestDayName: String?,
    finalTestSessionID: UUID?,
    testDate: Date?,
    testResults: [TestResult],
    referenceProposals: [ReferenceUpdateProposal],
    startTestDays: [PlanDayReference]
  ) {
    self.planID = planID
    self.fromCycleID = fromCycleID
    self.fromCycleNumber = fromCycleNumber
    self.nextCycleNumber = nextCycleNumber
    self.finalWeekNumber = finalWeekNumber
    self.finalDayName = finalDayName
    self.finalSessionID = finalSessionID
    self.finalCompletedAt = finalCompletedAt
    self.finalTestWeekNumber = finalTestWeekNumber
    self.finalTestDayName = finalTestDayName
    self.finalTestSessionID = finalTestSessionID
    self.testDate = testDate
    self.testResults = testResults
    self.referenceProposals = referenceProposals
    self.startTestDays = startTestDays
  }

  /// Reference values from the carried test need explicit confirmation.
  public var requiresConfirmation: Bool { !referenceProposals.isEmpty }
}

public enum PlanCycleError: Error, Equatable, Sendable {
  /// The suggestion belongs to a different cycle than the plan now has.
  case staleSuggestion(
    fromCycleNumber: Int, fromCycleID: UUID?, currentCycleNumber: Int, currentCycleID: UUID?)
}

private struct ScheduledPlanDay {
  let week: PlanWeek
  let day: TrainingDay

  var reference: PlanDayReference {
    PlanDayReference(weekNumber: week.number, dayName: day.name)
  }

  /// A test day is explicitly flagged, or belongs to a test week.
  var isTest: Bool { day.isTestDay || week.kind == .test }
}

extension PlanCycle {
  /// Whether the final scheduled day of the plan's current cycle has a
  /// completed latest attempt (spec §5.7).
  public static func isCycleComplete(
    for plan: Plan,
    planID: UUID? = nil,
    logs: [SessionLog]
  ) -> Bool {
    completedFinalLog(for: plan, planID: planID, logs: logs) != nil
  }

  /// Build the next-cycle suggestion from the current plan and its logs, or
  /// nil while the current cycle's final scheduled day is not completed. This
  /// is a pure derivation, so it appears automatically as soon as the final
  /// session completes and never mutates the plan.
  public static func nextCycleSuggestion(
    for plan: Plan,
    planID: UUID? = nil,
    logs: [SessionLog]
  ) -> NextCycleSuggestion? {
    let scheduled = scheduledDays(in: plan)
    guard let final = scheduled.last,
      let finalLog = completedFinalLog(for: plan, planID: planID, logs: logs),
      let completedAt = finalLog.completedAt
    else { return nil }

    let cycleLogs = currentCycleLogs(logs, plan: plan, planID: planID)
    let startTests = leadingStartTestDays(in: scheduled)
    let finalTest = scheduled.last {
      $0.isTest && !startTests.contains($0.reference)
    }
    var testLog: SessionLog?
    if let finalTest {
      testLog = latestCompletedLog(
        weekNumber: finalTest.week.number,
        dayName: finalTest.day.name,
        in: cycleLogs)
    }
    let results = testLog.map { extractTestResults(from: $0, plan: plan) } ?? []
    let proposals = results.compactMap { result in
      try? ReferenceUpdates.proposal(for: result, in: plan)
    }.sorted { $0.lift < $1.lift }

    return NextCycleSuggestion(
      planID: planID,
      fromCycleID: plan.cycleID,
      fromCycleNumber: plan.cycleNumber,
      nextCycleNumber: plan.cycleNumber + 1,
      finalWeekNumber: final.week.number,
      finalDayName: final.day.name,
      finalSessionID: finalLog.id,
      finalCompletedAt: completedAt,
      finalTestWeekNumber: finalTest?.week.number,
      finalTestDayName: finalTest?.day.name,
      finalTestSessionID: testLog?.id,
      testDate: testLog.map { $0.completedAt ?? $0.startedAt },
      testResults: results,
      referenceProposals: proposals,
      startTestDays: startTests
    )
  }

  /// Accept a suggestion and start the next cycle. Reference values carried
  /// from the final test are applied only with `confirmed: true` (never-rule
  /// 4); without confirmation the plan is returned untouched via the thrown
  /// `ReferenceUpdateError.confirmationRequired`. Old logs keep their bytes and
  /// the old cycle is snapshotted before any value changes.
  public static func acceptNextCycleSuggestion(
    _ suggestion: NextCycleSuggestion,
    for plan: Plan,
    newCycleID: UUID = UUID(),
    confirmed: Bool = false
  ) throws -> Plan {
    guard suggestion.fromCycleNumber == plan.cycleNumber,
      suggestion.fromCycleID == plan.cycleID
    else {
      throw PlanCycleError.staleSuggestion(
        fromCycleNumber: suggestion.fromCycleNumber,
        fromCycleID: suggestion.fromCycleID,
        currentCycleNumber: plan.cycleNumber,
        currentCycleID: plan.cycleID)
    }
    var updates: [String: ReferenceValue] = [:]
    for proposal in suggestion.referenceProposals {
      updates[proposal.lift] = proposal.referenceValue
    }
    var restarted = try restart(
      plan,
      newCycleID: newCycleID,
      updatedReferences: updates.isEmpty ? nil : updates,
      confirmed: confirmed)
    let carriedResults = suggestion.testResults.filter { updates[$0.lift] != nil }
    if !carriedResults.isEmpty {
      restarted.cycleCarryOver = PlanCycleCarryOver(
        fromCycleNumber: suggestion.fromCycleNumber,
        fromCycleID: suggestion.fromCycleID,
        sourceSessionID: suggestion.finalTestSessionID ?? suggestion.finalSessionID,
        sourceWeekNumber: suggestion.finalTestWeekNumber ?? suggestion.finalWeekNumber,
        sourceDayName: suggestion.finalTestDayName ?? suggestion.finalDayName,
        testDate: suggestion.testDate ?? suggestion.finalCompletedAt,
        testResults: carriedResults,
        startTestDays: suggestion.startTestDays)
    }
    return restarted
  }

  /// True when a start test day is already covered by the carried-over final
  /// test of the previous cycle, so no new 1RM test is needed there.
  public static func isStartTestSatisfied(
    weekNumber: Int, dayName: String, in plan: Plan
  ) -> Bool {
    guard let carryOver = plan.cycleCarryOver else { return false }
    return carryOver.startTestDays.contains(
      PlanDayReference(weekNumber: weekNumber, dayName: dayName))
  }

  // MARK: - Completion and test extraction

  private static func scheduledDays(in plan: Plan) -> [ScheduledPlanDay] {
    PlanProgression.resolvedWeeks(of: plan).flatMap { week in
      week.days.map { ScheduledPlanDay(week: week, day: $0) }
    }
  }

  private static func leadingStartTestDays(in scheduled: [ScheduledPlanDay]) -> [PlanDayReference] {
    var result: [PlanDayReference] = []
    for item in scheduled {
      guard item.isTest else { break }
      result.append(item.reference)
    }
    return result
  }

  private static func isCurrentCycleLog(_ log: SessionLog, plan: Plan) -> Bool {
    guard log.cycleID == plan.cycleID else { return false }
    return (log.cycleNumber ?? 1) == plan.cycleNumber
  }

  private static func currentCycleLogs(
    _ logs: [SessionLog], plan: Plan, planID: UUID?
  ) -> [SessionLog] {
    logs.filter { log in
      if let planID, log.planID != planID { return false }
      return isCurrentCycleLog(log, plan: plan)
    }
  }

  private static func attemptOrder(_ lhs: SessionLog, _ rhs: SessionLog) -> Bool {
    if lhs.startedAt != rhs.startedAt { return lhs.startedAt < rhs.startedAt }
    let leftCompleted = lhs.completedAt ?? .distantPast
    let rightCompleted = rhs.completedAt ?? .distantPast
    if leftCompleted != rightCompleted { return leftCompleted < rightCompleted }
    return lhs.id.uuidString < rhs.id.uuidString
  }

  private static func completedFinalLog(
    for plan: Plan, planID: UUID?, logs: [SessionLog]
  ) -> SessionLog? {
    guard let final = scheduledDays(in: plan).last else { return nil }
    let cycleLogs = currentCycleLogs(logs, plan: plan, planID: planID)
    let attempts = cycleLogs.filter {
      $0.weekNumber == final.week.number && $0.dayName == final.day.name
    }.sorted(by: attemptOrder)
    guard let latest = attempts.last, latest.completedAt != nil else { return nil }
    return latest
  }

  private static func latestCompletedLog(
    weekNumber: Int, dayName: String, in logs: [SessionLog]
  ) -> SessionLog? {
    logs.filter {
      $0.weekNumber == weekNumber && $0.dayName == dayName && $0.completedAt != nil
    }.sorted(by: attemptOrder).last
  }

  /// Extract final-test results from one completed test-day log: explicit
  /// `testResults` (last entry per lift wins) take precedence; otherwise
  /// recorded actual sets derive a direct 1RM for 1 rep or a Brzycki estimate,
  /// choosing the best set per lift. Total-load lifts add body weight to the
  /// logged added load and record reference-day body weight.
  private static func extractTestResults(from log: SessionLog, plan: Plan) -> [TestResult] {
    var resultsByLift: [String: TestResult] = [:]

    for raw in log.testResults ?? [] {
      let lift = raw.lift.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !lift.isEmpty else { continue }
      var normalized = raw
      normalized.lift = lift
      resultsByLift[lift] = normalized
    }

    for exercise in log.exercises {
      let lift = exercise.lift.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !lift.isEmpty, resultsByLift[lift] == nil else { continue }
      let totalLoad = plan.referenceRecords?[lift]?.appliesToTotalLoad ?? false
      let date = log.completedAt ?? log.startedAt
      var bestResult: TestResult?
      var bestKg = -Double.infinity

      for set in exercise.sets where !set.isSkipped {
        guard let actualKg = set.actualKg, let actualReps = set.actualReps,
          actualKg.isFinite, actualReps >= 1, actualReps < 36
        else { continue }
        let bodyWeight = log.bodyWeightKg
        let weight: Double
        if totalLoad {
          guard let bodyWeight, bodyWeight.isFinite, bodyWeight > 0 else { continue }
          weight = bodyWeight + actualKg
        } else {
          weight = actualKg
        }
        guard weight.isFinite, weight > 0 else { continue }

        let result: TestResult
        let kg: Double
        if actualReps == 1 {
          kg = weight
          result = TestResult(
            lift: lift,
            date: date,
            directOneRepMaxKg: weight,
            source: "cycle final test",
            appliesToTotalLoad: totalLoad,
            bodyweightKg: totalLoad ? bodyWeight : nil)
        } else {
          let estimate = LoadResolution.brzyckiOneRepMax(
            weightKg: weight, reps: actualReps)
          guard estimate.isFinite, estimate > 0 else { continue }
          kg = estimate
          result = TestResult(
            lift: lift,
            date: date,
            weightKg: weight,
            reps: actualReps,
            source: "cycle final test",
            appliesToTotalLoad: totalLoad,
            bodyweightKg: totalLoad ? bodyWeight : nil)
        }
        if kg > bestKg {
          bestKg = kg
          bestResult = result
        }
      }
      if let bestResult { resultsByLift[lift] = bestResult }
    }

    return resultsByLift.keys.sorted().compactMap { resultsByLift[$0] }
  }
}
