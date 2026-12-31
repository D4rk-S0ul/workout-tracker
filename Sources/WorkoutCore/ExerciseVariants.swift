import Foundation

/// One variant assignment for a set. `referenceKey` indexes the plan's
/// reference values (`Plan.referenceKg(for:)`) independently per variant.
public struct VariantAssignment: Sendable, Equatable {
  public var setIndex: Int
  public var variant: ExerciseVariant
  public var referenceKey: String

  public init(setIndex: Int, variant: ExerciseVariant, referenceKey: String) {
    self.setIndex = setIndex
    self.variant = variant
    self.referenceKey = referenceKey
  }
}

/// Resolves an exercise's variants by week/set order (spec §5.3). Variants are
/// ordered by their explicit `order`, then name; alternating schedules rotate
/// deterministically and never silently reorder references.
public enum ExerciseVariants {
  public static func ordered(_ exercise: Exercise, weekNumber: Int) -> [ExerciseVariant] {
    let base = exercise.variants.sorted {
      if $0.order != $1.order { return $0.order < $1.order }
      return $0.name < $1.name
    }
    guard !base.isEmpty else { return [] }
    switch exercise.variantSchedule ?? .explicit {
    case .single:
      return [base[0]]
    case .explicit, .alternatingWithinSet:
      return base
    case .alternatingFirstByWeek:
      guard weekNumber % 2 == 0, base.count > 1 else { return base }
      return Array(base.dropFirst()) + [base[0]]
    }
  }

  /// Per-set assignments for an exercise with variants. `alternatingWithinSet`
  /// cycles variants across sets; the other schedules keep the week's order.
  public static func assignments(
    for exercise: Exercise, weekNumber: Int, setCount: Int
  ) -> [VariantAssignment] {
    let order = ordered(exercise, weekNumber: weekNumber)
    guard !order.isEmpty, setCount > 0 else { return [] }
    return (0..<setCount).map { setIndex in
      let variant = order[setIndex % order.count]
      return VariantAssignment(
        setIndex: setIndex, variant: variant, referenceKey: variant.referenceKey)
    }
  }
}

/// Helpers for superset and contrast-pair groupings inside one training day.
public enum ExerciseGroupingResolver {
  public static func groups(
    containing lift: String, in day: TrainingDay
  ) -> [ExerciseGrouping] {
    day.groups.filter { $0.exerciseNames.contains(lift) }
  }

  public static func intraPairPauseSeconds(
    for group: ExerciseGrouping
  ) -> Int? {
    group.intraPairPauseSeconds
  }

  /// True when the two lifts are grouped in a contrast pair in that order
  /// (heavy member -> explosive member).
  public static func formsContrastPair(
    heavy: String, explosive: String, in day: TrainingDay
  ) -> Bool {
    day.groups.contains { group in
      group.kind == .contrastPair && group.exerciseNames.count == 2
        && group.exerciseNames[0] == heavy && group.exerciseNames[1] == explosive
    }
  }

  /// All member lifts of the group containing `lift`, in grouping order.
  public static func partnerOrder(for lift: String, in day: TrainingDay) -> [String]? {
    day.groups.first { $0.exerciseNames.contains(lift) }?.exerciseNames
  }
}

extension Exercise {
  /// Variant assignments for a fixed set count in a given plan week.
  public func variantAssignments(
    weekNumber: Int, setCount: Int? = nil
  ) -> [VariantAssignment] {
    let count: Int
    if let setCount {
      count = setCount
    } else {
      switch self.setCount {
      case .fixed(let value): count = value
      case .range(let range): count = range.selected ?? range.upper
      }
    }
    return ExerciseVariants.assignments(for: self, weekNumber: weekNumber, setCount: count)
  }
}
