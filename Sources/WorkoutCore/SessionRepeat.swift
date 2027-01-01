import Foundation

/// Why a session could not be repeated.
public enum SessionRepeatError: Error, Equatable, Sendable {
  /// Only a completed session can be repeated; an in-progress attempt is still
  /// active and must be completed or abandoned first.
  case sourceNotCompleted
}

/// Repeats a completed training day without touching the plan: the new session
/// copies the immutable target snapshot of the source and starts with empty
/// actuals, while both the old and new attempt stay in the log. The next plan
/// day is still derived from the scheduled week/day, so the plan continues as
/// usual after the repeated session.
public enum SessionRepeat {
  /// The newest completed session, optionally restricted to one plan.
  public static func latestCompleted(
    in logs: [SessionLog],
    planID: UUID? = nil
  ) -> SessionLog? {
    logs.filter { log in
      log.completedAt != nil && (planID == nil || log.planID == planID)
    }.max { lhs, rhs in
      let left = lhs.completedAt ?? lhs.startedAt
      let right = rhs.completedAt ?? rhs.startedAt
      if left != right { return left < right }
      return lhs.startedAt < rhs.startedAt
    }
  }

  /// Repeat the latest completed session, if there is one.
  public static func repeatLast(
    in logs: [SessionLog],
    planID: UUID? = nil,
    id: UUID = UUID(),
    startedAt: Date = Date(),
    bodyWeightKg: Double? = nil,
    notes: String? = nil
  ) throws -> SessionLog? {
    guard let source = latestCompleted(in: logs, planID: planID) else { return nil }
    return try repeatSession(
      source, id: id, startedAt: startedAt, bodyWeightKg: bodyWeightKg, notes: notes)
  }

  /// Start a fresh attempt from a completed session's target snapshot.
  /// Targets (including adjustment metadata) are copied exactly, all actuals,
  /// completion markers, set notes and hang counts are cleared, and the new
  /// log points at the session it repeats. The source log is not mutated.
  public static func repeatSession(
    _ source: SessionLog,
    id: UUID = UUID(),
    startedAt: Date = Date(),
    bodyWeightKg: Double? = nil,
    notes: String? = nil
  ) throws -> SessionLog {
    guard !source.isInProgress else {
      throw SessionRepeatError.sourceNotCompleted
    }
    let exercises = source.exercises.map { exercise in
      ExerciseLog(
        lift: exercise.lift,
        sets: exercise.sets.map { set in
          SetLog(
            targetKg: set.targetKg,
            targetReps: set.targetReps,
            targetRestSeconds: set.targetRestSeconds,
            targetDurationSeconds: set.targetDurationSeconds,
            targetRIR: set.targetRIR,
            targetNote: set.targetNote,
            adjustment: set.adjustment
          )
        },
        weightStepKg: exercise.weightStepKg,
        kind: exercise.kind,
        note: exercise.note,
        hangResults: nil
      )
    }
    return SessionLog(
      id: id,
      planID: source.planID,
      startedAt: startedAt,
      weekNumber: source.weekNumber,
      dayName: source.dayName,
      exercises: exercises,
      blockName: source.blockName,
      cycleID: source.cycleID,
      cycleNumber: source.cycleNumber,
      bodyWeightKg: bodyWeightKg ?? source.bodyWeightKg,
      notes: notes,
      repeatsSessionID: source.id
    )
  }
}
