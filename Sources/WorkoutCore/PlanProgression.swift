import Foundation

/// A block definition stored once in a plan (spec §5.2): base training days,
/// length in weeks and the rules that produce each week. Rule-based plans do
/// not duplicate their base days for every week; `PlanProgression.resolvedWeeks`
/// materializes the effective weeks for display, logging and validation.
public struct PlanBlockDefinition: Codable, Sendable, Equatable {
  public var name: String
  public var weekCount: Int
  public var baseDays: [TrainingDay]
  public var progression: BlockProgressionRule

  public init(
    name: String,
    weekCount: Int,
    baseDays: [TrainingDay],
    progression: BlockProgressionRule = BlockProgressionRule()
  ) {
    self.name = name
    self.weekCount = weekCount
    self.baseDays = baseDays
    self.progression = progression
  }
}

/// Progression rules applied by a block:
/// - `percentPointStepPerWeek` adds percentage points to percent-based loads;
/// - `referenceGrowthPercentPerWeek` compounds reference values per week
///   (1.5 means the reference grows by 1.5% per week: scale = 1.015^offset);
/// - `deloadVolumeScale` shrinks set counts on deload weeks while
///   `deloadIntensityScale` scales the load intensity;
/// - `weekOverrides` apply explicit per-week, per-exercise and per-set changes.
public struct BlockProgressionRule: Codable, Sendable, Equatable {
  public var percentPointStepPerWeek: Double
  public var referenceGrowthPercentPerWeek: Double
  public var deloadVolumeScale: Double
  public var deloadIntensityScale: Double
  public var weekOverrides: [WeekProgressionOverride]

  public init(
    percentPointStepPerWeek: Double = 0,
    referenceGrowthPercentPerWeek: Double = 0,
    deloadVolumeScale: Double = 1,
    deloadIntensityScale: Double = 1,
    weekOverrides: [WeekProgressionOverride] = []
  ) {
    self.percentPointStepPerWeek = percentPointStepPerWeek
    self.referenceGrowthPercentPerWeek = referenceGrowthPercentPerWeek
    self.deloadVolumeScale = deloadVolumeScale
    self.deloadIntensityScale = deloadIntensityScale
    self.weekOverrides = weekOverrides
  }

  private enum CodingKeys: String, CodingKey {
    case percentPointStepPerWeek
    case referenceGrowthPercentPerWeek
    case deloadVolumeScale
    case deloadIntensityScale
    case weekOverrides
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    percentPointStepPerWeek =
      try c.decodeIfPresent(Double.self, forKey: .percentPointStepPerWeek) ?? 0
    referenceGrowthPercentPerWeek =
      try c.decodeIfPresent(Double.self, forKey: .referenceGrowthPercentPerWeek) ?? 0
    deloadVolumeScale = try c.decodeIfPresent(Double.self, forKey: .deloadVolumeScale) ?? 1
    deloadIntensityScale =
      try c.decodeIfPresent(Double.self, forKey: .deloadIntensityScale) ?? 1
    weekOverrides =
      try c.decodeIfPresent([WeekProgressionOverride].self, forKey: .weekOverrides) ?? []
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    if percentPointStepPerWeek != 0 {
      try c.encode(percentPointStepPerWeek, forKey: .percentPointStepPerWeek)
    }
    if referenceGrowthPercentPerWeek != 0 {
      try c.encode(referenceGrowthPercentPerWeek, forKey: .referenceGrowthPercentPerWeek)
    }
    if deloadVolumeScale != 1 { try c.encode(deloadVolumeScale, forKey: .deloadVolumeScale) }
    if deloadIntensityScale != 1 {
      try c.encode(deloadIntensityScale, forKey: .deloadIntensityScale)
    }
    if !weekOverrides.isEmpty { try c.encode(weekOverrides, forKey: .weekOverrides) }
  }
}

/// Explicit override for one week (0-based offset within its block). Week kind
/// and label can be changed here as well as progression parameters and
/// exercise/set-level prescription overrides.
public struct WeekProgressionOverride: Codable, Sendable, Equatable {
  public var weekOffset: Int
  public var kind: WeekKind?
  public var label: String?
  /// Extra percentage points applied to percent-based loads for this week.
  public var percentPointAdjustment: Double?
  public var referenceGrowthPercentOverride: Double?
  public var deloadVolumeScale: Double?
  public var deloadIntensityScale: Double?
  public var exerciseOverrides: [ExerciseOverride]

  public init(
    weekOffset: Int,
    kind: WeekKind? = nil,
    label: String? = nil,
    percentPointAdjustment: Double? = nil,
    referenceGrowthPercentOverride: Double? = nil,
    deloadVolumeScale: Double? = nil,
    deloadIntensityScale: Double? = nil,
    exerciseOverrides: [ExerciseOverride] = []
  ) {
    self.weekOffset = weekOffset
    self.kind = kind
    self.label = label
    self.percentPointAdjustment = percentPointAdjustment
    self.referenceGrowthPercentOverride = referenceGrowthPercentOverride
    self.deloadVolumeScale = deloadVolumeScale
    self.deloadIntensityScale = deloadIntensityScale
    self.exerciseOverrides = exerciseOverrides
  }
}

/// Per-exercise override within a week. `dayName` optionally restricts the
/// override to one training day; `setOverrides` applies after exercise-level
/// values and wins per set.
public struct ExerciseOverride: Codable, Sendable, Equatable {
  public var lift: String
  public var dayName: String?
  public var setCount: Int?
  public var reps: IntPrescription?
  public var load: LoadBasis?
  public var restSeconds: IntPrescription?
  public var durationSeconds: IntPrescription?
  public var targetRIR: Int?
  public var note: String?
  public var setOverrides: [SetOverride]

  public init(
    lift: String,
    dayName: String? = nil,
    setCount: Int? = nil,
    reps: IntPrescription? = nil,
    load: LoadBasis? = nil,
    restSeconds: IntPrescription? = nil,
    durationSeconds: IntPrescription? = nil,
    targetRIR: Int? = nil,
    note: String? = nil,
    setOverrides: [SetOverride] = []
  ) {
    self.lift = lift
    self.dayName = dayName
    self.setCount = setCount
    self.reps = reps
    self.load = load
    self.restSeconds = restSeconds
    self.durationSeconds = durationSeconds
    self.targetRIR = targetRIR
    self.note = note
    self.setOverrides = setOverrides
  }
}

/// Override for one zero-based set index within an exercise occurrence.
public struct SetOverride: Codable, Sendable, Equatable {
  public var setIndex: Int
  public var reps: IntPrescription?
  public var load: LoadBasis?
  public var restSeconds: IntPrescription?
  public var durationSeconds: IntPrescription?
  public var targetRIR: Int?
  public var note: String?

  public init(
    setIndex: Int,
    reps: IntPrescription? = nil,
    load: LoadBasis? = nil,
    restSeconds: IntPrescription? = nil,
    durationSeconds: IntPrescription? = nil,
    targetRIR: Int? = nil,
    note: String? = nil
  ) {
    self.setIndex = setIndex
    self.reps = reps
    self.load = load
    self.restSeconds = restSeconds
    self.durationSeconds = durationSeconds
    self.targetRIR = targetRIR
    self.note = note
  }
}

/// Materializes a rule-based plan's effective weeks. Legacy plans without
/// `blocks` return their stored `weeks` unchanged.
public enum PlanProgression {
  public static func resolvedWeeks(of plan: Plan) -> [PlanWeek] {
    guard let blocks = plan.blocks, !blocks.isEmpty else { return plan.weeks }
    var weeks: [PlanWeek] = []
    var nextNumber = 1
    for block in blocks {
      let count = max(0, block.weekCount)
      for offset in 0..<count {
        let override = block.progression.weekOverrides.first { $0.weekOffset == offset }
        let kind = override?.kind ?? .loading
        let growth =
          override?.referenceGrowthPercentOverride
          ?? block.progression.referenceGrowthPercentPerWeek
        let rawScale = growth == 0 ? 1 : pow(1 + growth / 100, Double(offset))
        let scale = abs(rawScale - 1) > 1e-12 ? rawScale : nil
        let stepPoints =
          block.progression.percentPointStepPerWeek * Double(offset)
          + (override?.percentPointAdjustment ?? 0)
        var days = block.baseDays
        if stepPoints != 0 || kind == .deload {
          let volume = override?.deloadVolumeScale ?? block.progression.deloadVolumeScale
          let intensity =
            override?.deloadIntensityScale ?? block.progression.deloadIntensityScale
          for dayIndex in days.indices {
            for exerciseIndex in days[dayIndex].exercises.indices {
              var exercise = days[dayIndex].exercises[exerciseIndex]
              if stepPoints != 0 {
                for setIndex in exercise.sets.indices {
                  exercise.sets[setIndex].load = addPercentPoints(
                    stepPoints, to: exercise.sets[setIndex].load)
                }
              }
              if kind == .deload {
                arrangeDeload(
                  &exercise, volumeScale: volume, intensityScale: intensity)
              }
              days[dayIndex].exercises[exerciseIndex] = exercise
            }
          }
        }
        if let overrides = override?.exerciseOverrides, !overrides.isEmpty {
          for override in overrides {
            for dayIndex in days.indices {
              if let dayName = override.dayName, days[dayIndex].name != dayName {
                continue
              }
              for exerciseIndex in days[dayIndex].exercises.indices
              where days[dayIndex].exercises[exerciseIndex].lift == override.lift {
                apply(override, to: &days[dayIndex].exercises[exerciseIndex])
              }
            }
          }
        }
        for dayIndex in days.indices {
          for exerciseIndex in days[dayIndex].exercises.indices {
            var exercise = days[dayIndex].exercises[exerciseIndex]
            if !exercise.sets.isEmpty {
              let count = resolvedSetCount(exercise)
              if count > 0, count != exercise.sets.count {
                exercise.sets = expandedSets(exercise.sets, count: count)
              }
            }
            days[dayIndex].exercises[exerciseIndex] = exercise
          }
        }
        weeks.append(
          PlanWeek(
            number: nextNumber,
            block: block.name,
            days: days,
            kind: kind,
            label: override?.label,
            referenceScale: scale
          )
        )
        nextNumber += 1
      }
    }
    return weeks
  }

  /// The reference values in effect for one materialized week. Compounding
  /// reference growth scales every reference by `week.referenceScale`.
  public static func effectiveReferences(for week: PlanWeek, in plan: Plan) -> [String: Double] {
    let base = plan.effectiveReferences
    guard let scale = week.referenceScale, scale != 1 else { return base }
    return base.mapValues { $0 * scale }
  }

  private static func applyPercentScale(_ factor: Double, to load: LoadBasis) -> LoadBasis {
    switch load {
    case .absoluteKg(let kg):
      return .absoluteKg(kg * factor)
    case .percentOfReference(let lift, let percent):
      return .percentOfReference(lift: lift, percent: percent * factor)
    case .percentOfTotalLoad(let percent):
      return .percentOfTotalLoad(percent: percent * factor)
    case .bodyweight:
      return .bodyweight
    case .bodyweightPlusAdded(let addedKg):
      return .bodyweightPlusAdded(addedKg: addedKg * factor)
    }
  }

  private static func addPercentPoints(_ points: Double, to load: LoadBasis) -> LoadBasis {
    switch load {
    case .percentOfReference(let lift, let percent):
      return .percentOfReference(lift: lift, percent: percent + points)
    case .percentOfTotalLoad(let percent):
      return .percentOfTotalLoad(percent: percent + points)
    case .absoluteKg, .bodyweight, .bodyweightPlusAdded:
      return load
    }
  }

  private static func arrangeDeload(
    _ exercise: inout Exercise,
    volumeScale: Double,
    intensityScale: Double
  ) {
    if volumeScale != 1 {
      let count = resolvedSetCount(exercise)
      let scaled = max(1, Int((Double(count) * max(0, volumeScale)).rounded()))
      exercise.setCount = .fixed(scaled)
      exercise.sets = expandedSets(exercise.sets, count: scaled)
    }
    if intensityScale != 1 {
      for index in exercise.sets.indices {
        exercise.sets[index].load = applyPercentScale(
          intensityScale, to: exercise.sets[index].load)
      }
    }
  }

  private static func resolvedSetCount(_ exercise: Exercise) -> Int {
    switch exercise.setCount {
    case .fixed(let count): return count
    case .range(let range): return range.selected ?? range.upper
    }
  }

  private static func apply(_ override: ExerciseOverride, to exercise: inout Exercise) {
    if let setCount = override.setCount {
      let count = max(1, setCount)
      exercise.setCount = .fixed(count)
      exercise.sets = expandedSets(exercise.sets, count: count)
    }
    if let reps = override.reps {
      exercise.sets = expandedSets(exercise.sets, count: max(exercise.sets.count, 1))
      for index in exercise.sets.indices { exercise.sets[index].reps = reps }
    }
    if let load = override.load {
      exercise.sets = expandedSets(exercise.sets, count: max(exercise.sets.count, 1))
      for index in exercise.sets.indices { exercise.sets[index].load = load }
    }
    if let rest = override.restSeconds {
      exercise.restSeconds = rest
      for index in exercise.sets.indices { exercise.sets[index].restSeconds = rest }
    }
    if let duration = override.durationSeconds {
      exercise.sets = expandedSets(exercise.sets, count: max(exercise.sets.count, 1))
      for index in exercise.sets.indices { exercise.sets[index].durationSeconds = duration }
    }
    if let rir = override.targetRIR {
      exercise.sets = expandedSets(exercise.sets, count: max(exercise.sets.count, 1))
      for index in exercise.sets.indices { exercise.sets[index].targetRIR = rir }
    }
    if let note = override.note {
      exercise.note = note
      for index in exercise.sets.indices { exercise.sets[index].note = note }
    }
    for setOverride in override.setOverrides {
      guard exercise.sets.indices.contains(setOverride.setIndex) else { continue }
      if let reps = setOverride.reps {
        exercise.sets[setOverride.setIndex].reps = reps
      }
      if let load = setOverride.load { exercise.sets[setOverride.setIndex].load = load }
      if let rest = setOverride.restSeconds {
        exercise.sets[setOverride.setIndex].restSeconds = rest
      }
      if let duration = setOverride.durationSeconds {
        exercise.sets[setOverride.setIndex].durationSeconds = duration
      }
      if let rir = setOverride.targetRIR {
        exercise.sets[setOverride.setIndex].targetRIR = rir
      }
      if let note = setOverride.note {
        exercise.sets[setOverride.setIndex].note = note
      }
    }
  }

  /// Repeats the exercise's set templates cyclically so a set-count change
  /// keeps every set populated without inventing a new load/rep template.
  public static func expandedSets(
    _ sets: [SetPrescription], count: Int
  ) -> [SetPrescription] {
    guard count > 0 else { return [] }
    guard !sets.isEmpty else {
      return Array(
        repeating: SetPrescription(load: .bodyweight, reps: 1, restSeconds: 0),
        count: count)
    }
    return (0..<count).map { sets[$0 % sets.count] }
  }
}
