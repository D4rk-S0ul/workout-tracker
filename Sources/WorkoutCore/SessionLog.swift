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
  case unresolvedRange(
    lift: String, field: PrescriptionField, lower: Int, upper: Int
  )
}

/// One logged training session: the plan's resolved targets snapshotted at
/// start. A SessionLog is history — the store persists it as-is, and later
/// plan edits never rewrite it (never-rule 3, spec §5.8). The snapshot is the
/// whole truth of what was prescribed; `planID` only groups sessions for the
/// active/archived plan lists and never participates in target resolution.
public struct SessionLog: Codable, Sendable, Equatable {
  public var id: UUID
  /// The stored plan this session was started from. Optional so legacy logs
  /// written before the app shell tied logs to plans stay readable and their
  /// encoded bytes unchanged when nil.
  public var planID: UUID?
  public var startedAt: Date
  public var weekNumber: Int
  public var dayName: String
  public var exercises: [ExerciseLog]

  public init(
    id: UUID, planID: UUID? = nil, startedAt: Date, weekNumber: Int, dayName: String,
    exercises: [ExerciseLog]
  ) {
    self.id = id
    self.planID = planID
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
    planID: UUID? = nil,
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
      let setCount = try Self.fixedValue(
        exercise.setCount, lift: exercise.lift, field: .setCount
      )
      let sets: [SetPrescription]
      if case .range = exercise.setCount {
        sets =
          exercise.sets.isEmpty
          ? []
          : (0..<setCount).map { exercise.sets[$0 % exercise.sets.count] }
      } else {
        sets = exercise.sets
      }
      return ExerciseLog(
        lift: exercise.lift,
        sets: try sets.map { set in
          let reps = try Self.fixedValue(
            set.reps, lift: exercise.lift, field: .reps
          )
          let restSeconds = try Self.fixedValue(
            set.restSeconds, lift: exercise.lift, field: .restSeconds
          )
          return SetLog(
            targetKg: try LoadResolution.resolve(
              set.load, context: context, roundingStepKg: roundingStepKg),
            targetReps: reps,
            targetRestSeconds: restSeconds
          )
        }
      )
    }
    return SessionLog(
      id: id, planID: planID, startedAt: startedAt, weekNumber: weekNumber, dayName: dayName,
      exercises: exercises
    )
  }

  private static func fixedValue(
    _ prescription: IntPrescription,
    lift: String,
    field: PrescriptionField
  ) throws -> Int {
    switch prescription {
    case .fixed(let value):
      return value
    case .range(let range):
      guard let selected = range.selected else {
        throw SessionLogError.unresolvedRange(
          lift: lift, field: field, lower: range.lower, upper: range.upper
        )
      }
      return selected
    }
  }
}
