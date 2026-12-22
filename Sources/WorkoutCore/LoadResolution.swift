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
}

/// Everything a load basis needs beyond itself to become kilograms (spec §5.6):
/// reference values per lift, the athlete's body weight, and any added load
/// (vest/belt) that rides on top of body weight for percentOfTotalLoad.
public struct LoadContext: Sendable, Equatable {
  public var references: [String: Double]
  public var bodyweightKg: Double
  public var addedLoadKg: Double

  public init(references: [String: Double] = [:], bodyweightKg: Double, addedLoadKg: Double = 0) {
    self.references = references
    self.bodyweightKg = bodyweightKg
    self.addedLoadKg = addedLoadKg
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
    (value / stepKg).rounded() * stepKg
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
      rawKg = percent / 100 * referenceKg
    case .percentOfTotalLoad(let percent):
      rawKg = percent / 100 * (context.bodyweightKg + context.addedLoadKg)
    case .bodyweight:
      rawKg = context.bodyweightKg
    }
    return roundToStep(rawKg, stepKg: roundingStepKg)
  }
}
