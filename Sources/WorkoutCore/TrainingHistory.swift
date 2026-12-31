import Foundation

/// What was actually performed for one lift on a prior session; available
/// while logging the next session (spec §6.3).
public struct PreviousPerformance: Codable, Sendable, Equatable {
  public var sessionID: UUID
  public var lift: String
  public var date: Date
  public var targetKg: Double
  public var targetReps: Int
  public var actualKg: Double
  public var actualReps: Int
  public var actualRIR: Int?
  public var actualDurationSeconds: Double?
  public var estimatedOneRepMaxKg: Double?

  public init(
    sessionID: UUID,
    lift: String,
    date: Date,
    targetKg: Double,
    targetReps: Int,
    actualKg: Double,
    actualReps: Int,
    actualRIR: Int? = nil,
    actualDurationSeconds: Double? = nil,
    estimatedOneRepMaxKg: Double? = nil
  ) {
    self.sessionID = sessionID
    self.lift = lift
    self.date = date
    self.targetKg = targetKg
    self.targetReps = targetReps
    self.actualKg = actualKg
    self.actualReps = actualReps
    self.actualRIR = actualRIR
    self.actualDurationSeconds = actualDurationSeconds
    self.estimatedOneRepMaxKg = estimatedOneRepMaxKg
  }
}

/// One estimated-1RM point in a lift's history (spec §6.3).
public struct EstimatedOneRepMaxPoint: Codable, Sendable, Equatable {
  public var lift: String
  public var date: Date
  public var weightKg: Double
  public var reps: Int
  public var estimatedKg: Double
  public var sessionID: UUID

  public init(
    lift: String, date: Date, weightKg: Double, reps: Int, estimatedKg: Double,
    sessionID: UUID
  ) {
    self.lift = lift
    self.date = date
    self.weightKg = weightKg
    self.reps = reps
    self.estimatedKg = estimatedKg
    self.sessionID = sessionID
  }
}

public enum TrainingHistory {
  /// Most recent recorded non-skipped set for `lift` before `date`.
  public static func previousPerformance(
    for lift: String,
    in logs: [SessionLog],
    before date: Date = .distantFuture
  ) -> PreviousPerformance? {
    var candidates: [PreviousPerformance] = []
    for log in logs {
      for exercise in log.exercises where exercise.lift == lift {
        for set in exercise.sets where set.isRecorded && !set.isSkipped {
          let when = set.completedAt ?? log.completedAt ?? log.startedAt
          guard when < date else { continue }
          let actualKg = set.actualKg ?? set.targetKg
          let actualReps = set.actualReps ?? set.targetReps
          let estimated: Double? = {
            guard let reps = set.actualReps, let kg = set.actualKg,
              reps >= 1, reps < 36, kg > 0
            else { return nil }
            return LoadResolution.brzyckiOneRepMax(weightKg: kg, reps: reps)
          }()
          candidates.append(
            PreviousPerformance(
              sessionID: log.id,
              lift: lift,
              date: when,
              targetKg: set.targetKg,
              targetReps: set.targetReps,
              actualKg: actualKg,
              actualReps: actualReps,
              actualRIR: set.actualRIR,
              actualDurationSeconds: set.actualDurationSeconds,
              estimatedOneRepMaxKg: estimated))
        }
      }
    }
    return candidates.max { lhs, rhs in
      if lhs.date != rhs.date { return lhs.date < rhs.date }
      return lhs.targetReps < rhs.targetReps
    }
  }

  /// Estimated 1RM over time for one lift, oldest first. Only sets with actual
  /// weight and reps contribute; targets are never mistaken for actuals.
  public static func estimatedOneRepMaxHistory(
    for lift: String,
    in logs: [SessionLog]
  ) -> [EstimatedOneRepMaxPoint] {
    var points: [EstimatedOneRepMaxPoint] = []
    for log in logs {
      for exercise in log.exercises where exercise.lift == lift {
        for set in exercise.sets where !set.isSkipped {
          guard let kg = set.actualKg, let reps = set.actualReps,
            kg > 0, reps >= 1, reps < 36
          else { continue }
          let date = set.completedAt ?? log.completedAt ?? log.startedAt
          points.append(
            EstimatedOneRepMaxPoint(
              lift: lift,
              date: date,
              weightKg: kg,
              reps: reps,
              estimatedKg: LoadResolution.brzyckiOneRepMax(weightKg: kg, reps: reps),
              sessionID: log.id))
        }
      }
    }
    return points.sorted { $0.date < $1.date }
  }

  /// Estimated-1RM histories keyed by lift, each oldest first.
  public static func estimatedOneRepMaxHistories(
    in logs: [SessionLog]
  ) -> [String: [EstimatedOneRepMaxPoint]] {
    var lifts = Set<String>()
    for log in logs {
      for exercise in log.exercises {
        if exercise.sets.contains(where: { !$0.isSkipped && $0.actualKg != nil && $0.actualReps != nil }) {
          lifts.insert(exercise.lift)
        }
      }
    }
    var result: [String: [EstimatedOneRepMaxPoint]] = [:]
    for lift in lifts {
      result[lift] = estimatedOneRepMaxHistory(for: lift, in: logs)
    }
    return result
  }
}
