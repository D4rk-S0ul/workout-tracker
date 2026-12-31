import Foundation

/// Load-resolution primitives shared by the plan engine.
/// - absoluteKg: load in kilograms exactly as prescribed.
/// - percentOfReference: load as % of a reference (direct 1RM or estimated).
/// - percentOfTotalLoad: load as % of total load (body weight + added load).
/// - bodyweight: load equals body weight.
public enum LoadBasis: Codable, Sendable, Equatable {
  case absoluteKg(Double)
  case percentOfReference(lift: String, percent: Double)
  case percentOfTotalLoad(percent: Double)
  case bodyweight
  /// Bodyweight plus an explicit added (or negative, for assistance) load.
  case bodyweightPlusAdded(addedKg: Double)
}

/// Everything a load basis needs beyond itself to become kilograms (spec §5.6):
/// reference values per lift, the athlete's body weight, and any added load
/// (vest/belt) that rides on top of body weight for percentOfTotalLoad.
public struct LoadContext: Sendable, Equatable {
  public var references: [String: Double]
  public var bodyweightKg: Double
  public var addedLoadKg: Double
  /// Lifts whose percentages apply to total load (bodyweight + added); the
  /// resolved value is the added load, so bodyweight is subtracted.
  public var totalLoadReferenceLifts: Set<String>
  /// Bodyweight on the reference day for total-load formulas; nil uses the
  /// per-lift value in `referenceBodyweightByLift` or the session body weight.
  public var referenceBodyweightKg: Double?
  /// Per-lift reference-day bodyweight, used when a plan's rich reference
  /// records carry different bodyweights for different lifts (spec §5.6).
  public var referenceBodyweightByLift: [String: Double]

  public init(
    references: [String: Double] = [:],
    bodyweightKg: Double,
    addedLoadKg: Double = 0,
    totalLoadReferenceLifts: Set<String> = [],
    referenceBodyweightKg: Double? = nil,
    referenceBodyweightByLift: [String: Double] = [:]
  ) {
    self.references = references
    self.bodyweightKg = bodyweightKg
    self.addedLoadKg = addedLoadKg
    self.totalLoadReferenceLifts = totalLoadReferenceLifts
    self.referenceBodyweightKg = referenceBodyweightKg
    self.referenceBodyweightByLift = referenceBodyweightByLift
  }
}

/// Why a load could not be resolved.
public enum LoadResolutionError: Error, Equatable {
  /// A percentOfReference basis names a lift the context holds no reference value for.
  case missingReference(lift: String)
}

/// Brzycki estimate: 1RM = w / (1.0278 - 0.0278 * reps).
/// Most reliable below 10 reps (spec §5.6).
public enum LoadResolution {
  public static func brzyckiOneRepMax(weightKg: Double, reps: Int) -> Double {
    weightKg / (1.0278 - 0.0278 * Double(reps))
  }

  /// Round to the configurable step (default 0.5 kg).
  public static func roundToStep(_ value: Double, stepKg: Double = 0.5) -> Double {
    let step = stepKg > 0 ? stepKg : 0.5
    return (value / step).rounded() * step
  }

  /// Resolve a load basis to kilograms, rounded to the plate step (default 0.5 kg,
  /// spec §5.6). percentOfTotalLoad uses body weight + added load as the total;
  /// percentOfReference throws when the lift has no reference value.
  public static func resolve(
    _ basis: LoadBasis, context: LoadContext, roundingStepKg: Double = 0.5
  ) throws -> Double {
    let rawKg: Double
    switch basis {
    case .absoluteKg(let kg):
      rawKg = kg
    case .percentOfReference(let lift, let percent):
      guard let referenceKg = context.references[lift] else {
        throw LoadResolutionError.missingReference(lift: lift)
      }
      if context.totalLoadReferenceLifts.contains(lift) {
        let referenceBodyweight =
          context.referenceBodyweightByLift[lift]
          ?? context.referenceBodyweightKg
          ?? context.bodyweightKg
        rawKg = percent / 100 * referenceKg - referenceBodyweight
      } else {
        rawKg = percent / 100 * referenceKg
      }
    case .percentOfTotalLoad(let percent):
      rawKg = percent / 100 * (context.bodyweightKg + context.addedLoadKg)
    case .bodyweight:
      rawKg = context.bodyweightKg
    case .bodyweightPlusAdded(let addedKg):
      rawKg = context.bodyweightKg + addedKg
    }
    return roundToStep(rawKg, stepKg: roundingStepKg)
  }
}
