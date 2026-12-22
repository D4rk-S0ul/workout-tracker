import Foundation

/// One logged set: the session's target as resolved when the session started.
/// Snapshot semantics (never-rule 3, spec §5.8): these values are the session's
/// history — editing the plan afterwards never changes a stored SetLog.
public struct SetLog: Codable, Sendable, Equatable {
  public var targetKg: Double
  public var targetReps: Int
  public var targetRestSeconds: Int

  public init(targetKg: Double, targetReps: Int, targetRestSeconds: Int) {
    self.targetKg = targetKg
    self.targetReps = targetReps
    self.targetRestSeconds = targetRestSeconds
  }
}

/// One exercise within a logged session, mirroring the plan's Exercise shape.
public struct ExerciseLog: Codable, Sendable, Equatable {
  public var lift: String
  public var sets: [SetLog]

  public init(lift: String, sets: [SetLog]) {
    self.lift = lift
    self.sets = sets
  }
}

/// Why a session could not be started: the code reports that it cannot answer
/// instead of producing a log it cannot resolve faithfully.
public enum SessionLogError: Error, Equatable {
  case unknownWeek(number: Int)
  case unknownDay(name: String)
}

/// One logged training session: the plan's resolved targets snapshotted at
/// start. A SessionLog is history — the store persists it as-is, and later
/// plan edits never rewrite it (never-rule 3, spec §5.8). Value type with no
/// plan reference: the snapshot is the whole truth of what was prescribed.
public struct SessionLog: Codable, Sendable, Equatable {
  public var id: UUID
  public var startedAt: Date
  public var weekNumber: Int
  public var dayName: String
  public var exercises: [ExerciseLog]

  public init(
    id: UUID, startedAt: Date, weekNumber: Int, dayName: String,
    exercises: [ExerciseLog]
  ) {
    self.id = id
    self.startedAt = startedAt
    self.weekNumber = weekNumber
    self.dayName = dayName
    self.exercises = exercises
  }

  /// Snapshot a session from the plan as it is now: every set's load resolves
  /// through `LoadResolution` (spec §5.6) and is stored with its reps and rest.
  /// Throws `LoadResolutionError.missingReference` or `SessionLogError` rather
  /// than snapshotting a target it cannot resolve.
  public static func start(
    plan: Plan,
    weekNumber: Int,
    dayName: String,
    context: LoadContext,
    roundingStepKg: Double = 0.5,
    id: UUID = UUID(),
    startedAt: Date = Date()
  ) throws -> SessionLog {
    guard let week = plan.weeks.first(where: { $0.number == weekNumber }) else {
      throw SessionLogError.unknownWeek(number: weekNumber)
    }
    guard let day = week.days.first(where: { $0.name == dayName }) else {
      throw SessionLogError.unknownDay(name: dayName)
    }
    let exercises = try day.exercises.map { exercise in
      ExerciseLog(
        lift: exercise.lift,
        sets: try exercise.sets.map { set in
          SetLog(
            targetKg: try LoadResolution.resolve(
              set.load, context: context, roundingStepKg: roundingStepKg),
            targetReps: set.reps,
            targetRestSeconds: set.restSeconds
          )
        }
      )
    }
    return SessionLog(
      id: id, startedAt: startedAt, weekNumber: weekNumber, dayName: dayName,
      exercises: exercises
    )
  }
}
