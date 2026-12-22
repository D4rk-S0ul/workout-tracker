import XCTest

@testable import WorkoutCore

/// Stage-0 oracle for the logging model (never-rule 3, spec §5.8): a session log
/// is history, and history is what the plan looked like when the session started.
/// Every expected kg below is hand-computed from the spec §5.6 formulas — the
/// test never asks LoadResolution for its own answer.
final class LoggingModelTests: XCTestCase {
  /// TestPlans.valid() references: Back Squat 140, Bench Press 100, Deadlift 180.
  /// Body weight 82.5 kg, no added load:
  /// - Back Squat set 1: 72.5% x 140 = 101.5 kg, 8 reps, 180 s rest
  /// - Back Squat set 2: absolute        = 102.5 kg, 8 reps, 180 s rest
  /// - Pull-ups: body weight             = 82.5 kg, 6 reps, 120 s rest
  /// - Bench Press: 80% x 100 = 80.0 kg, 5 reps, 240 s rest
  /// - Weighted dip: 60% x (82.5 + 0) = 49.5 kg, 6 reps, 150 s rest
  /// - Deadlift: 85% x 180 = 153.0 kg, 3 reps, 300 s rest
  private let sessionId = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
  private let startedAt = Date(timeIntervalSince1970: 1_700_000_000)

  private func context(for plan: Plan) -> LoadContext {
    LoadContext(references: plan.references, bodyweightKg: 82.5)
  }

  private func start(
    _ plan: Plan, weekNumber: Int, dayName: String
  ) throws -> SessionLog {
    try SessionLog.start(
      plan: plan, weekNumber: weekNumber, dayName: dayName, context: context(for: plan),
      id: sessionId, startedAt: startedAt
    )
  }

  // MARK: - (a) the snapshot equals the hand-computed resolved target

  func testLowerASnapshotMatchesHandComputedTargets() throws {
    let session = try start(TestPlans.valid(), weekNumber: 1, dayName: "Lower A")
    XCTAssertEqual(session.id, sessionId)
    XCTAssertEqual(session.startedAt, startedAt)
    XCTAssertEqual(session.weekNumber, 1)
    XCTAssertEqual(session.dayName, "Lower A")
    XCTAssertEqual(
      session.exercises,
      [
        ExerciseLog(
          lift: "Back Squat",
          sets: [
            SetLog(targetKg: 101.5, targetReps: 8, targetRestSeconds: 180),
            SetLog(targetKg: 102.5, targetReps: 8, targetRestSeconds: 180),
          ]
        ),
        ExerciseLog(
          lift: "Pull-ups",
          sets: [SetLog(targetKg: 82.5, targetReps: 6, targetRestSeconds: 120)]
        ),
      ]
    )
  }

  func testUpperASnapshotMatchesHandComputedTargets() throws {
    let session = try start(TestPlans.valid(), weekNumber: 1, dayName: "Upper A")
    XCTAssertEqual(
      session.exercises,
      [
        ExerciseLog(
          lift: "Bench Press",
          sets: [SetLog(targetKg: 80.0, targetReps: 5, targetRestSeconds: 240)]
        ),
        ExerciseLog(
          lift: "Weighted dip",
          sets: [SetLog(targetKg: 49.5, targetReps: 6, targetRestSeconds: 150)]
        ),
      ]
    )
  }

  func testTestDaySnapshotMatchesHandComputedTargets() throws {
    let session = try start(TestPlans.valid(), weekNumber: 2, dayName: "Test day")
    XCTAssertEqual(session.weekNumber, 2)
    XCTAssertEqual(
      session.exercises,
      [
        ExerciseLog(
          lift: "Deadlift",
          sets: [SetLog(targetKg: 153.0, targetReps: 3, targetRestSeconds: 300)]
        )
      ]
    )
  }

  // MARK: - (b) never-rule 3 probe: plan edits never rewrite stored logs

  /// The stored log is the session's history. This edit is the one a live-linked
  /// log would feel — Back Squat reference 140 -> 160 moves its resolved target
  /// from 101.5 to 116.0 kg — plus a rep change and a deleted week. The encoded
  /// bytes of the stored log must not move.
  func testPlanEditNeverRewritesStoredLog() throws {
    var plan = TestPlans.valid()
    let stored = [try start(plan, weekNumber: 1, dayName: "Lower A")]
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let bytesBefore = try encoder.encode(stored)

    plan.references["Back Squat"] = 160
    plan.weeks[0].days[0].exercises[0].sets[0].reps = 5
    plan.weeks.removeAll { $0.number == 2 }

    let bytesAfter = try encoder.encode(stored)
    XCTAssertEqual(bytesBefore, bytesAfter, "a plan edit changed the stored log's bytes")
    XCTAssertEqual(stored.first?.exercises.first?.sets.first?.targetKg, 101.5)
    XCTAssertEqual(stored.first?.exercises.first?.sets.first?.targetReps, 8)

    // The edit did take effect on the plan: a session started now sees the new
    // numbers — which is exactly why the old log must not follow it.
    let fresh = try start(plan, weekNumber: 1, dayName: "Lower A")
    XCTAssertEqual(fresh.exercises.first?.sets.first?.targetKg, 116.0)
    XCTAssertEqual(fresh.exercises.first?.sets.first?.targetReps, 5)
  }

  // MARK: - (c) adversarial: report that it cannot answer, never answer wrong

  func testUnknownWeekAndDayRefuseToSnapshot() {
    let plan = TestPlans.valid()
    XCTAssertThrowsError(try start(plan, weekNumber: 99, dayName: "Lower A")) { error in
      XCTAssertEqual(error as? SessionLogError, .unknownWeek(number: 99))
    }
    XCTAssertThrowsError(try start(plan, weekNumber: 1, dayName: "Nowhere")) { error in
      XCTAssertEqual(error as? SessionLogError, .unknownDay(name: "Nowhere"))
    }
  }

  func testMissingReferenceRefusesToSnapshot() {
    var plan = TestPlans.valid()
    plan.references.removeValue(forKey: "Back Squat")
    XCTAssertThrowsError(try start(plan, weekNumber: 1, dayName: "Lower A")) { error in
      XCTAssertEqual(error as? LoadResolutionError, .missingReference(lift: "Back Squat"))
    }
  }

  // MARK: - the snapshot survives storage as-is

  func testSessionLogRoundTripsThroughCodable() throws {
    let session = try start(TestPlans.valid(), weekNumber: 1, dayName: "Upper A")
    let data = try JSONEncoder().encode(session)
    let decoded = try JSONDecoder().decode(SessionLog.self, from: data)
    XCTAssertEqual(decoded, session)
  }
}
