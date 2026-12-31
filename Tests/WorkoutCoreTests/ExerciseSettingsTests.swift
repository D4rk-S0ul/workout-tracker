import XCTest

@testable import WorkoutCore

/// Exercise-level settings added for the app-shell stage 2 feedback:
/// per-exercise rest, per-exercise weight rounding step, per-set reps and
/// session completion timestamps, all backward-compatible with legacy payloads.
final class ExerciseSettingsTests: XCTestCase {
  private let startedAt = Date(timeIntervalSince1970: 1_700_000_000)

  private func legacyExerciseJSON() -> Data {
    Data(
      """
      {
        "lift": "Back Squat",
        "sets": [
          {"load":{"absoluteKg":{"_0":60}},"reps":8,"restSeconds":180},
          {"load":{"absoluteKg":{"_0":65}},"reps":8,"restSeconds":180}
        ]
      }
      """.utf8
    )
  }

  func testLegacyExerciseDecodesWithExerciseRestFromFirstSetAndDefaultStep() throws {
    let exercise = try JSONDecoder().decode(Exercise.self, from: legacyExerciseJSON())
    XCTAssertNil(exercise.restSeconds)
    XCTAssertEqual(exercise.effectiveRestSeconds, .fixed(180))
    XCTAssertEqual(exercise.weightStepKg, 0.5)

    let encoded = try JSONEncoder().encode(exercise)
    let object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    XCTAssertNil(object["restSeconds"], "legacy exercise payload keeps its shape")
    XCTAssertNil(object["weightStepKg"], "default rounding step stays implicit")
  }

  func testExerciseRestAndWeightStepRoundTrip() throws {
    var exercise = Exercise(
      lift: "Bench Press",
      sets: [
        SetPrescription(load: .absoluteKg(60), reps: 8, restSeconds: 180),
        SetPrescription(load: .absoluteKg(65), reps: 6, restSeconds: 180),
      ]
    )
    exercise.restSeconds = .fixed(240)
    exercise.weightStepKg = 2.5

    let data = try JSONEncoder().encode(exercise)
    let decoded = try JSONDecoder().decode(Exercise.self, from: data)
    XCTAssertEqual(decoded, exercise)
    XCTAssertEqual(decoded.effectiveRestSeconds, .fixed(240))
    XCTAssertEqual(decoded.weightStepKg, 2.5)
  }

  func testSessionSnapshotUsesExerciseRestAndPerExerciseRoundingStep() throws {
    var exercise = Exercise(
      lift: "Bench Press",
      sets: [
        SetPrescription(
          load: .percentOfReference(lift: "Bench Press", percent: 63),
          reps: 8,
          restSeconds: 180
        ),
        SetPrescription(
          load: .percentOfReference(lift: "Bench Press", percent: 63),
          reps: 6,
          restSeconds: 180
        ),
      ]
    )
    exercise.restSeconds = .fixed(240)
    exercise.weightStepKg = 2.5
    let plan = Plan(
      name: "Step test",
      references: ["Bench Press": 100],
      weeks: [
        PlanWeek(
          number: 1, block: "Hypertrophy",
          days: [TrainingDay(name: "Day 1", exercises: [exercise])])
      ]
    )

    let log = try SessionLog.start(
      plan: plan, weekNumber: 1, dayName: "Day 1",
      context: LoadContext(references: plan.references, bodyweightKg: 82.5),
      startedAt: startedAt
    )
    let logged = try XCTUnwrap(log.exercises.first)
    XCTAssertEqual(logged.weightStepKg, 2.5)
    XCTAssertEqual(logged.sets.map(\.targetKg), [62.5, 62.5])
    XCTAssertEqual(logged.sets.map(\.targetReps), [8, 6], "reps remain per set")
    XCTAssertEqual(logged.sets.map(\.targetRestSeconds), [240, 240])
  }

  func testCompletedAtIsOptionalAndRoundTrips() throws {
    let exercise = ExerciseLog(
      lift: "Back Squat", sets: [SetLog(targetKg: 60, targetReps: 8, targetRestSeconds: 180)])
    let inProgress = SessionLog(
      id: UUID(), planID: UUID(), startedAt: startedAt, weekNumber: 1, dayName: "Day 1",
      exercises: [exercise]
    )
    let progressData = try JSONEncoder().encode(inProgress)
    let progressObject = try XCTUnwrap(
      JSONSerialization.jsonObject(with: progressData) as? [String: Any])
    XCTAssertNil(progressObject["completedAt"])
    XCTAssertNil(progressObject["weightStepKg"])

    var completed = inProgress
    completed.completedAt = startedAt.addingTimeInterval(3600)
    let data = try JSONEncoder().encode(completed)
    XCTAssertEqual(try JSONDecoder().decode(SessionLog.self, from: data), completed)
  }
}
