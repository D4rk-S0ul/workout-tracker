import Foundation
import WorkoutCore

/// Why a plan could not be prepared for sharing.
public enum PlanSharingError: Error, Equatable {
  case planNotFound(id: UUID)
}

extension WorkoutStore {
  /// Build the shared-plan file bytes for a stored plan. Only the plan row is
  /// read; session logs in the same store are never included (spec §6.2).
  public func sharedPlanData(id: UUID) throws -> Data {
    guard let stored = try GRDBPlanRepository(writer: writer).plan(id: id) else {
      throw PlanSharingError.planNotFound(id: id)
    }
    return try SharedPlanCodec.encode(stored.plan)
  }
}
