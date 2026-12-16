import Foundation

/// Load-resolution primitives shared by the plan engine.
/// - percentOfReference: load as % of a reference (direct 1RM or estimated).
/// - percentOfTotalLoad: load as % of total load (body weight + added load).
/// - bodyweight: load equals body weight.
public enum LoadBasis: Sendable, Equatable {
    case absoluteKg(Double)
    case percentOfReference(lift: String, percent: Double)
    case percentOfTotalLoad(percent: Double)
    case bodyweight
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
}
