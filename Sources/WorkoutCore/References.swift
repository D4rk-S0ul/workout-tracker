import Foundation

/// How a reference value was obtained (spec §5.5, §5.6).
public enum ReferenceKind: String, Codable, Sendable, Equatable {
  /// A directly tested 1RM.
  case direct
  /// Estimated from an nRM set (Brzycki).
  case estimated
}

/// Rich reference value ("training max") with provenance. Whether percentages
/// apply to total load (bodyweight + added) or added load only is explicit per
/// lift (spec §5.6).
public struct ReferenceValue: Codable, Sendable, Equatable {
  public var kg: Double
  public var kind: ReferenceKind
  public var date: Date?
  public var source: String?
  public var appliesToTotalLoad: Bool
  /// Bodyweight on the reference day for total-load formulas (spec §5.6).
  public var referenceBodyweightKg: Double?
  public var estimatedFromWeightKg: Double?
  public var estimatedFromReps: Int?

  public init(
    kg: Double,
    kind: ReferenceKind = .direct,
    date: Date? = nil,
    source: String? = nil,
    appliesToTotalLoad: Bool = false,
    referenceBodyweightKg: Double? = nil,
    estimatedFromWeightKg: Double? = nil,
    estimatedFromReps: Int? = nil
  ) {
    self.kg = kg
    self.kind = kind
    self.date = date
    self.source = source
    self.appliesToTotalLoad = appliesToTotalLoad
    self.referenceBodyweightKg = referenceBodyweightKg
    self.estimatedFromWeightKg = estimatedFromWeightKg
    self.estimatedFromReps = estimatedFromReps
  }

  private enum CodingKeys: String, CodingKey {
    case kg
    case kind
    case date
    case source
    case appliesToTotalLoad
    case referenceBodyweightKg
    case estimatedFromWeightKg
    case estimatedFromReps
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    kg = try c.decode(Double.self, forKey: .kg)
    kind = try c.decodeIfPresent(ReferenceKind.self, forKey: .kind) ?? .direct
    date = try c.decodeIfPresent(Date.self, forKey: .date)
    source = try c.decodeIfPresent(String.self, forKey: .source)
    appliesToTotalLoad =
      try c.decodeIfPresent(Bool.self, forKey: .appliesToTotalLoad) ?? false
    referenceBodyweightKg =
      try c.decodeIfPresent(Double.self, forKey: .referenceBodyweightKg)
    estimatedFromWeightKg = try c.decodeIfPresent(Double.self, forKey: .estimatedFromWeightKg)
    estimatedFromReps = try c.decodeIfPresent(Int.self, forKey: .estimatedFromReps)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(kg, forKey: .kg)
    if kind != .direct { try c.encode(kind, forKey: .kind) }
    if let date { try c.encode(date, forKey: .date) }
    if let source { try c.encode(source, forKey: .source) }
    if appliesToTotalLoad { try c.encode(true, forKey: .appliesToTotalLoad) }
    if let referenceBodyweightKg {
      try c.encode(referenceBodyweightKg, forKey: .referenceBodyweightKg)
    }
    if let estimatedFromWeightKg {
      try c.encode(estimatedFromWeightKg, forKey: .estimatedFromWeightKg)
    }
    if let estimatedFromReps { try c.encode(estimatedFromReps, forKey: .estimatedFromReps) }
  }
}

/// One recorded test-day result: either a direct 1RM or an nRM set that can be
/// converted to a 1RM with Brzycki (spec §5.6, §6.3).
public struct TestResult: Codable, Sendable, Equatable {
  public var lift: String
  public var date: Date
  public var weightKg: Double?
  public var reps: Int?
  public var directOneRepMaxKg: Double?
  public var source: String?
  public var appliesToTotalLoad: Bool?
  /// Bodyweight on the reference/test day for total-load references (spec §5.6).
  public var bodyweightKg: Double?

  public init(
    lift: String,
    date: Date,
    weightKg: Double? = nil,
    reps: Int? = nil,
    directOneRepMaxKg: Double? = nil,
    source: String? = nil,
    appliesToTotalLoad: Bool? = nil,
    bodyweightKg: Double? = nil
  ) {
    self.lift = lift
    self.date = date
    self.weightKg = weightKg
    self.reps = reps
    self.directOneRepMaxKg = directOneRepMaxKg
    self.source = source
    self.appliesToTotalLoad = appliesToTotalLoad
    self.bodyweightKg = bodyweightKg
  }
}

/// A proposed reference update. It is only applied after explicit user
/// confirmation (never-rule 4, spec §5.6).
public struct ReferenceUpdateProposal: Codable, Sendable, Equatable {
  public var lift: String
  public var previousKg: Double?
  public var proposedKg: Double
  public var kind: ReferenceKind
  public var date: Date
  public var source: String?
  public var appliesToTotalLoad: Bool
  public var brzyckiEstimateKg: Double?
  public var weightKg: Double?
  public var reps: Int?
  public var referenceBodyweightKg: Double?

  public init(
    lift: String,
    previousKg: Double?,
    proposedKg: Double,
    kind: ReferenceKind,
    date: Date,
    source: String?,
    appliesToTotalLoad: Bool,
    brzyckiEstimateKg: Double?,
    weightKg: Double?,
    reps: Int?,
    referenceBodyweightKg: Double? = nil
  ) {
    self.lift = lift
    self.previousKg = previousKg
    self.proposedKg = proposedKg
    self.kind = kind
    self.date = date
    self.source = source
    self.appliesToTotalLoad = appliesToTotalLoad
    self.brzyckiEstimateKg = brzyckiEstimateKg
    self.weightKg = weightKg
    self.reps = reps
    self.referenceBodyweightKg = referenceBodyweightKg
  }
}

extension ReferenceUpdateProposal {
  /// The rich reference record produced when this proposal is confirmed.
  public var referenceValue: ReferenceValue {
    ReferenceValue(
      kg: proposedKg,
      kind: kind,
      date: date,
      source: source,
      appliesToTotalLoad: appliesToTotalLoad,
      referenceBodyweightKg: referenceBodyweightKg,
      estimatedFromWeightKg: weightKg,
      estimatedFromReps: reps
    )
  }
}

public enum ReferenceUpdateError: Error, Equatable, Sendable {
  case confirmationRequired(lift: String)
  case invalidTestResult(lift: String)
  case nonPositiveReference(lift: String, kg: Double)
}

public enum ReferenceUpdates {
  /// Build a proposal from a test result without changing the plan.
  public static func proposal(
    for result: TestResult, in plan: Plan
  ) throws -> ReferenceUpdateProposal {
    let lift = result.lift.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !lift.isEmpty else { throw ReferenceUpdateError.invalidTestResult(lift: lift) }
    let existing = plan.referenceRecords?[lift]
    let appliesToTotalLoad = result.appliesToTotalLoad ?? existing?.appliesToTotalLoad ?? false
    let direct = result.directOneRepMaxKg
    let kind: ReferenceKind
    let proposed: Double
    let brzycki: Double?
    if let direct {
      guard direct.isFinite, direct > 0 else {
        throw ReferenceUpdateError.nonPositiveReference(lift: lift, kg: direct)
      }
      kind = .direct
      proposed = direct
      brzycki = nil
    } else {
      guard let weight = result.weightKg, let reps = result.reps,
        weight.isFinite, weight > 0, reps >= 1, reps < 36
      else {
        throw ReferenceUpdateError.invalidTestResult(lift: lift)
      }
      let estimate = LoadResolution.brzyckiOneRepMax(weightKg: weight, reps: reps)
      guard estimate.isFinite, estimate > 0 else {
        throw ReferenceUpdateError.invalidTestResult(lift: lift)
      }
      kind = .estimated
      proposed = estimate
      brzycki = estimate
    }
    return ReferenceUpdateProposal(
      lift: lift,
      previousKg: plan.referenceKg(for: lift),
      proposedKg: proposed,
      kind: kind,
      date: result.date,
      source: result.source ?? "test-day",
      appliesToTotalLoad: appliesToTotalLoad,
      brzyckiEstimateKg: brzycki,
      weightKg: result.weightKg,
      reps: result.reps,
      referenceBodyweightKg: result.bodyweightKg
    )
  }

  /// Apply a proposal only when the user confirmed it. Without confirmation
  /// this throws and returns no plan, so a reference is never updated silently.
  public static func apply(
    _ proposal: ReferenceUpdateProposal, to plan: Plan, confirmed: Bool
  ) throws -> Plan {
    guard confirmed else {
      throw ReferenceUpdateError.confirmationRequired(lift: proposal.lift)
    }
    guard proposal.proposedKg.isFinite, proposal.proposedKg > 0 else {
      throw ReferenceUpdateError.nonPositiveReference(
        lift: proposal.lift, kg: proposal.proposedKg)
    }
    var updated = plan
    updated.references[proposal.lift] = proposal.proposedKg
    var records = updated.referenceRecords ?? [:]
    records[proposal.lift] = proposal.referenceValue
    updated.referenceRecords = records
    return updated
  }

  public static func record(
    _ result: TestResult, in plan: Plan, confirmed: Bool
  ) throws -> (plan: Plan, proposal: ReferenceUpdateProposal) {
    let proposal = try proposal(for: result, in: plan)
    let updated = try apply(proposal, to: plan, confirmed: confirmed)
    return (updated, proposal)
  }
}
