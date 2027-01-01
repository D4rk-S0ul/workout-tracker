import Foundation

/// Snapshot of one plan cycle kept when the plan is restarted. Old session logs
/// keep their own immutable target snapshots; this preserves the reference
/// values and cycle identity of earlier cycles inside the plan (spec §5.7).
public struct PlanCycleSnapshot: Codable, Sendable, Equatable {
  public var cycleID: UUID?
  public var cycleNumber: Int
  public var references: [String: Double]
  public var referenceRecords: [String: ReferenceValue]?
  /// Carry-over metadata that was active in this preserved cycle, if any.
  public var cycleCarryOver: PlanCycleCarryOver?

  public init(
    cycleID: UUID?,
    cycleNumber: Int,
    references: [String: Double],
    referenceRecords: [String: ReferenceValue]? = nil,
    cycleCarryOver: PlanCycleCarryOver? = nil
  ) {
    self.cycleID = cycleID
    self.cycleNumber = cycleNumber
    self.references = references
    self.referenceRecords = referenceRecords
    self.cycleCarryOver = cycleCarryOver
  }
}

/// Restarting a plan as a new cycle from updated reference values while
/// preserving old cycle snapshots and leaving logs untouched (spec §5.7).
public enum PlanCycle {
  /// Restart a cycle. If updated references are supplied, the caller must
  /// confirm them explicitly; otherwise throws instead of updating silently.
  public static func restart(
    _ plan: Plan,
    newCycleID: UUID = UUID(),
    updatedReferences: [String: ReferenceValue]? = nil,
    updatedLegacyReferences: [String: Double]? = nil,
    confirmed: Bool = false
  ) throws -> Plan {
    if updatedReferences != nil || updatedLegacyReferences != nil {
      guard confirmed else {
        throw ReferenceUpdateError.confirmationRequired(lift: "*")
      }
    }
    var restarted = plan
    let snapshot = PlanCycleSnapshot(
      cycleID: plan.cycleID,
      cycleNumber: plan.cycleNumber,
      references: plan.effectiveReferences,
      referenceRecords: plan.referenceRecords,
      cycleCarryOver: plan.cycleCarryOver
    )
    restarted.cycleHistory.append(snapshot)
    restarted.cycleID = newCycleID
    restarted.cycleNumber = plan.cycleNumber + 1
    restarted.cycleCarryOver = nil
    if let updatedLegacyReferences {
      for (lift, kg) in updatedLegacyReferences {
        guard kg.isFinite, kg > 0 else {
          throw ReferenceUpdateError.nonPositiveReference(lift: lift, kg: kg)
        }
        restarted.references[lift] = kg
        if var record = restarted.referenceRecords?[lift] {
          record.kg = kg
          restarted.referenceRecords?[lift] = record
        }
      }
    }
    if let updatedReferences {
      for (lift, value) in updatedReferences {
        guard value.kg.isFinite, value.kg > 0 else {
          throw ReferenceUpdateError.nonPositiveReference(lift: lift, kg: value.kg)
        }
        restarted.references[lift] = value.kg
        var records = restarted.referenceRecords ?? [:]
        records[lift] = value
        restarted.referenceRecords = records
      }
    }
    return restarted
  }

  /// IDs/numbers of all cycles in the plan, newest first.
  public static func cycleSummaries(in plan: Plan) -> [PlanCycleSummary] {
    var summaries = plan.cycleHistory.map {
      PlanCycleSummary(cycleID: $0.cycleID, cycleNumber: $0.cycleNumber, isCurrent: false)
    }
    summaries.append(
      PlanCycleSummary(
        cycleID: plan.cycleID, cycleNumber: plan.cycleNumber, isCurrent: true))
    return summaries
  }
}

public struct PlanCycleSummary: Codable, Sendable, Equatable {
  public var cycleID: UUID?
  public var cycleNumber: Int
  public var isCurrent: Bool

  public init(cycleID: UUID?, cycleNumber: Int, isCurrent: Bool) {
    self.cycleID = cycleID
    self.cycleNumber = cycleNumber
    self.isCurrent = isCurrent
  }
}
