import Foundation

/// Schema version of the plan payload. Bump only together with a migration that
/// keeps logs (spec §7.3); the codec refuses versions it cannot handle.
public enum PlanFormat {
  public static let currentSchemaVersion: Int = 2

  /// v1 predates ranged prescriptions; its fixed-only payloads remain readable
  /// directly so stored rows never need rewriting to preserve their values.
  public static func isSupportedSchemaVersion(_ version: Int) -> Bool {
    version == 1 || version == currentSchemaVersion
  }
}

/// What a week of a block is for (spec §5.1).
public enum WeekKind: String, Codable, Sendable, Equatable {
  case loading
  case deload
  case test
  case custom
}

/// What an exercise measures and logs (spec §5.3).
public enum ExerciseKind: String, Codable, Sendable, Equatable {
  case weightReps
  case bodyweightPlusAdded
  case timedHold
  case timedIntervals
}

/// How variants of one exercise are ordered by a plan (spec §5.3).
public enum VariantSchedule: String, Codable, Sendable, Equatable {
  /// Only one variant is prescribed.
  case single
  /// Variants alternate within a set (e.g. Half / Open grips).
  case alternatingWithinSet
  /// The first variant rotates by absolute plan-week parity.
  case alternatingFirstByWeek
  /// Variants are used in the explicit order of `Exercise.variants`.
  case explicit
}

/// One named variant of an exercise with its own reference key (spec §5.3).
public struct ExerciseVariant: Codable, Sendable, Equatable {
  public var name: String
  /// Key into `Plan.references` / `Plan.referenceRecords` for this variant.
  public var referenceKey: String
  public var order: Int

  public init(name: String, referenceKey: String, order: Int) {
    self.name = name
    self.referenceKey = referenceKey
    self.order = order
  }
}

public enum GroupingKind: String, Codable, Sendable, Equatable {
  case superset
  case contrastPair
}

/// A superset or contrast pair grouping within one training day (spec §5.5).
public struct ExerciseGrouping: Codable, Sendable, Equatable, Identifiable {
  public var id: UUID
  public var kind: GroupingKind
  /// Exercise names in order. A contrast pair is heavy member -> explosive member.
  public var exerciseNames: [String]
  /// Pause between the pair members in a contrast pair, in seconds (spec §5.5).
  public var intraPairPauseSeconds: Int?

  public init(
    id: UUID = UUID(),
    kind: GroupingKind,
    exerciseNames: [String],
    intraPairPauseSeconds: Int? = nil
  ) {
    self.id = id
    self.kind = kind
    self.exerciseNames = exerciseNames
    self.intraPairPauseSeconds = intraPairPauseSeconds
  }
}

/// One prescribed set: a load basis, reps or duration and rest (seconds), each
/// numeric prescription fixed or an inclusive range (spec §5.4). Target RIR and
/// a free-text note are optional per set (spec §5.4).
public struct SetPrescription: Codable, Sendable, Equatable {
  public var load: LoadBasis
  public var reps: IntPrescription
  public var restSeconds: IntPrescription
  public var durationSeconds: IntPrescription?
  public var targetRIR: Int?
  public var note: String?

  public init(
    load: LoadBasis,
    reps: IntPrescription,
    restSeconds: IntPrescription,
    durationSeconds: IntPrescription? = nil,
    targetRIR: Int? = nil,
    note: String? = nil
  ) {
    self.load = load
    self.reps = reps
    self.restSeconds = restSeconds
    self.durationSeconds = durationSeconds
    self.targetRIR = targetRIR
    self.note = note
  }

  private enum CodingKeys: String, CodingKey {
    case load
    case reps
    case restSeconds
    case durationSeconds
    case targetRIR
    case note
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    load = try container.decode(LoadBasis.self, forKey: .load)
    reps = try container.decode(IntPrescription.self, forKey: .reps)
    restSeconds = try container.decode(IntPrescription.self, forKey: .restSeconds)
    durationSeconds = try container.decodeIfPresent(
      IntPrescription.self, forKey: .durationSeconds)
    targetRIR = try container.decodeIfPresent(Int.self, forKey: .targetRIR)
    note = try container.decodeIfPresent(String.self, forKey: .note)
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(load, forKey: .load)
    try container.encode(reps, forKey: .reps)
    try container.encode(restSeconds, forKey: .restSeconds)
    if let durationSeconds { try container.encode(durationSeconds, forKey: .durationSeconds) }
    if let targetRIR { try container.encode(targetRIR, forKey: .targetRIR) }
    if let note { try container.encode(note, forKey: .note) }
  }
}

/// One exercise within a training day, keyed by lift name so reference values
/// (training maxes) can be attached to it. `setCount` is fixed (normally equal
/// to `sets.count`) or an inclusive range (spec §5.4).
///
/// Rest is an exercise-level setting (`restSeconds`); when absent (legacy v1/v2
/// payloads) it falls back to the first set's rest. `weightStepKg` is the
/// per-exercise rounding step for session weight +/- controls (default 0.5 kg).
/// New optional fields (kind, variants, interval pause, countdown, note) are
/// omitted at their legacy defaults so existing plan bytes keep their shape.
public struct Exercise: Codable, Sendable, Equatable {
  public var lift: String
  public var setCount: IntPrescription
  public var sets: [SetPrescription]
  public var restSeconds: IntPrescription?
  public var weightStepKg: Double
  public var kind: ExerciseKind
  public var variants: [ExerciseVariant]
  public var variantSchedule: VariantSchedule?
  public var note: String?
  /// TimedIntervals: pause between work intervals inside a set (seconds).
  public var intervalPauseSeconds: IntPrescription?
  /// Timed exercises: pre-start countdown override (seconds).
  public var preStartCountdownSeconds: Int?

  public init(lift: String, sets: [SetPrescription]) {
    self.lift = lift
    self.setCount = .fixed(sets.count)
    self.sets = sets
    self.restSeconds = nil
    self.weightStepKg = 0.5
    self.kind = .weightReps
    self.variants = []
    self.variantSchedule = nil
    self.note = nil
    self.intervalPauseSeconds = nil
    self.preStartCountdownSeconds = nil
  }

  public init(lift: String, setCount: IntPrescription, sets: [SetPrescription]) {
    self.lift = lift
    self.setCount = setCount
    self.sets = sets
    self.restSeconds = nil
    self.weightStepKg = 0.5
    self.kind = .weightReps
    self.variants = []
    self.variantSchedule = nil
    self.note = nil
    self.intervalPauseSeconds = nil
    self.preStartCountdownSeconds = nil
  }

  public init(
    lift: String,
    setCount: IntPrescription,
    sets: [SetPrescription],
    restSeconds: IntPrescription?,
    weightStepKg: Double = 0.5,
    kind: ExerciseKind = .weightReps,
    variants: [ExerciseVariant] = [],
    variantSchedule: VariantSchedule? = nil,
    note: String? = nil,
    intervalPauseSeconds: IntPrescription? = nil,
    preStartCountdownSeconds: Int? = nil
  ) {
    self.lift = lift
    self.setCount = setCount
    self.sets = sets
    self.restSeconds = restSeconds
    self.weightStepKg = weightStepKg
    self.kind = kind
    self.variants = variants
    self.variantSchedule = variantSchedule
    self.note = note
    self.intervalPauseSeconds = intervalPauseSeconds
    self.preStartCountdownSeconds = preStartCountdownSeconds
  }

  /// The rest prescription this exercise actually uses: its exercise-level
  /// setting when present, otherwise the legacy first set's rest.
  public var effectiveRestSeconds: IntPrescription {
    restSeconds ?? sets.first?.restSeconds ?? .fixed(0)
  }

  private enum CodingKeys: String, CodingKey {
    case lift
    case setCount
    case sets
    case restSeconds
    case weightStepKg
    case kind
    case variants
    case variantSchedule
    case note
    case intervalPauseSeconds
    case preStartCountdownSeconds
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    lift = try container.decode(String.self, forKey: .lift)
    sets = try container.decode([SetPrescription].self, forKey: .sets)
    setCount =
      try container.decodeIfPresent(IntPrescription.self, forKey: .setCount)
      ?? .fixed(sets.count)
    restSeconds = try container.decodeIfPresent(IntPrescription.self, forKey: .restSeconds)
    let decodedStep = try container.decodeIfPresent(Double.self, forKey: .weightStepKg) ?? 0.5
    weightStepKg = decodedStep > 0 ? decodedStep : 0.5
    kind = try container.decodeIfPresent(ExerciseKind.self, forKey: .kind) ?? .weightReps
    variants = try container.decodeIfPresent([ExerciseVariant].self, forKey: .variants) ?? []
    variantSchedule = try container.decodeIfPresent(
      VariantSchedule.self, forKey: .variantSchedule)
    note = try container.decodeIfPresent(String.self, forKey: .note)
    intervalPauseSeconds = try container.decodeIfPresent(
      IntPrescription.self, forKey: .intervalPauseSeconds)
    preStartCountdownSeconds = try container.decodeIfPresent(
      Int.self, forKey: .preStartCountdownSeconds)
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(lift, forKey: .lift)
    try container.encode(sets, forKey: .sets)
    // Fixed set counts that match the sets array are already carried by its
    // length, so a fixed-only plan keeps the v1 JSON shape.
    if case .fixed(let count) = setCount, count == sets.count {
      // fall through to the other optional fields
    } else {
      try container.encode(setCount, forKey: .setCount)
    }
    if let restSeconds {
      try container.encode(restSeconds, forKey: .restSeconds)
    }
    if weightStepKg != 0.5 {
      try container.encode(weightStepKg, forKey: .weightStepKg)
    }
    if kind != .weightReps { try container.encode(kind, forKey: .kind) }
    if !variants.isEmpty { try container.encode(variants, forKey: .variants) }
    if let variantSchedule { try container.encode(variantSchedule, forKey: .variantSchedule) }
    if let note { try container.encode(note, forKey: .note) }
    if let intervalPauseSeconds {
      try container.encode(intervalPauseSeconds, forKey: .intervalPauseSeconds)
    }
    if let preStartCountdownSeconds {
      try container.encode(preStartCountdownSeconds, forKey: .preStartCountdownSeconds)
    }
  }
}

/// One scheduled training day. Test days are the reset point of the adjustment
/// rule (spec §5.7) and are flagged as such. `suggestedWeekday` uses 1=Sunday
/// ... 7=Saturday in `Calendar` tradition; `groups` holds supersets and contrast
/// pairs (spec §5.5).
public struct TrainingDay: Codable, Sendable, Equatable {
  public var name: String
  public var isTestDay: Bool
  public var exercises: [Exercise]
  public var suggestedWeekday: Int?
  public var groups: [ExerciseGrouping]
  public var notes: String?

  public init(
    name: String,
    isTestDay: Bool = false,
    exercises: [Exercise],
    suggestedWeekday: Int? = nil,
    groups: [ExerciseGrouping] = [],
    notes: String? = nil
  ) {
    self.name = name
    self.isTestDay = isTestDay
    self.exercises = exercises
    self.suggestedWeekday = suggestedWeekday
    self.groups = groups
    self.notes = notes
  }

  private enum CodingKeys: String, CodingKey {
    case name
    case isTestDay
    case exercises
    case suggestedWeekday
    case groups
    case notes
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    name = try container.decode(String.self, forKey: .name)
    isTestDay = try container.decode(Bool.self, forKey: .isTestDay)
    exercises = try container.decode([Exercise].self, forKey: .exercises)
    suggestedWeekday = try container.decodeIfPresent(Int.self, forKey: .suggestedWeekday)
    groups = try container.decodeIfPresent([ExerciseGrouping].self, forKey: .groups) ?? []
    notes = try container.decodeIfPresent(String.self, forKey: .notes)
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(name, forKey: .name)
    try container.encode(isTestDay, forKey: .isTestDay)
    try container.encode(exercises, forKey: .exercises)
    if let suggestedWeekday { try container.encode(suggestedWeekday, forKey: .suggestedWeekday) }
    if !groups.isEmpty { try container.encode(groups, forKey: .groups) }
    if let notes { try container.encode(notes, forKey: .notes) }
  }
}

/// One week of a block-periodized plan: block label, week kind/label and the
/// scheduled days. `referenceScale` carries compounding reference growth for
/// rule-based blocks (1.0 / nil means no growth).
public struct PlanWeek: Codable, Sendable, Equatable {
  public var number: Int
  public var block: String
  public var days: [TrainingDay]
  public var kind: WeekKind
  public var label: String?
  public var referenceScale: Double?

  public init(
    number: Int,
    block: String,
    days: [TrainingDay],
    kind: WeekKind = .loading,
    label: String? = nil,
    referenceScale: Double? = nil
  ) {
    self.number = number
    self.block = block
    self.days = days
    self.kind = kind
    self.label = label
    self.referenceScale = referenceScale
  }

  private enum CodingKeys: String, CodingKey {
    case number
    case block
    case days
    case kind
    case label
    case referenceScale
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    number = try container.decode(Int.self, forKey: .number)
    block = try container.decode(String.self, forKey: .block)
    days = try container.decode([TrainingDay].self, forKey: .days)
    kind = try container.decodeIfPresent(WeekKind.self, forKey: .kind) ?? .loading
    label = try container.decodeIfPresent(String.self, forKey: .label)
    referenceScale = try container.decodeIfPresent(Double.self, forKey: .referenceScale)
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(number, forKey: .number)
    try container.encode(block, forKey: .block)
    try container.encode(days, forKey: .days)
    if kind != .loading { try container.encode(kind, forKey: .kind) }
    if let label { try container.encode(label, forKey: .label) }
    if let referenceScale { try container.encode(referenceScale, forKey: .referenceScale) }
  }
}

/// A block-periodized training plan (spec: multi-week, blocks, test weeks).
/// `references` maps lift name to its reference (training max) in kg; per
/// never-rule 4 they are never updated silently. `referenceRecords` carries
/// richer reference metadata (kind/date/source/total-load setting) additively;
/// rule-based plans store base days once in `blocks` instead of duplicating
/// weeks, resolved by `PlanProgression.materialize(_:)`.
public struct Plan: Codable, Sendable, Equatable {
  public var schemaVersion: Int
  public var name: String
  public var references: [String: Double]
  public var weeks: [PlanWeek]
  public var blocks: [PlanBlockDefinition]?
  public var referenceRecords: [String: ReferenceValue]?
  public var adjustmentRuleEnabled: Bool
  public var cycleID: UUID?
  public var cycleNumber: Int
  public var defaultRestSeconds: Int?
  /// Earlier cycles preserved when the plan is restarted (spec §5.7).
  public var cycleHistory: [PlanCycleSnapshot]
  /// Set on a new cycle whose start test/references were carried over from the
  /// previous cycle's final test; nil otherwise (omitted from legacy payloads).
  public var cycleCarryOver: PlanCycleCarryOver?

  public init(
    name: String,
    schemaVersion: Int = PlanFormat.currentSchemaVersion,
    references: [String: Double] = [:],
    weeks: [PlanWeek],
    blocks: [PlanBlockDefinition]? = nil,
    referenceRecords: [String: ReferenceValue]? = nil,
    adjustmentRuleEnabled: Bool = false,
    cycleID: UUID? = nil,
    cycleNumber: Int = 1,
    defaultRestSeconds: Int? = nil,
    cycleHistory: [PlanCycleSnapshot] = [],
    cycleCarryOver: PlanCycleCarryOver? = nil
  ) {
    self.schemaVersion = schemaVersion
    self.name = name
    self.references = references
    self.weeks = weeks
    self.blocks = blocks
    self.referenceRecords = referenceRecords
    self.adjustmentRuleEnabled = adjustmentRuleEnabled
    self.cycleID = cycleID
    self.cycleNumber = cycleNumber
    self.defaultRestSeconds = defaultRestSeconds
    self.cycleHistory = cycleHistory
    self.cycleCarryOver = cycleCarryOver
  }

  /// Effective reference value for a lift: rich record first, legacy map fallback.
  public func referenceKg(for lift: String) -> Double? {
    referenceRecords?[lift]?.kg ?? references[lift]
  }

  /// Legacy references merged with rich records (rich records win on conflict).
  public var effectiveReferences: [String: Double] {
    var merged = references
    for (lift, record) in referenceRecords ?? [:] {
      merged[lift] = record.kg
    }
    return merged
  }

  /// Lifts whose percentages apply to total load (bodyweight + added), per
  /// their explicit reference setting (spec §5.6).
  public var totalLoadReferenceLifts: Set<String> {
    var result = Set<String>()
    for (lift, record) in referenceRecords ?? [:] where record.appliesToTotalLoad == true {
      result.insert(lift)
    }
    return result
  }

  /// Reference-day bodyweights for lifts whose percentages apply to total
  /// load, used to derive the displayed added load (spec §5.6).
  public var totalLoadReferenceBodyweights: [String: Double] {
    var result: [String: Double] = [:]
    for (lift, record) in referenceRecords ?? [:] {
      if record.appliesToTotalLoad, let bodyweight = record.referenceBodyweightKg {
        result[lift] = bodyweight
      }
    }
    return result
  }

  /// Rich reference metadata for a lift; legacy-only references synthesize a
  /// direct record with `kg` and default total-load setting.
  public func referenceValue(for lift: String) -> ReferenceValue? {
    if let record = referenceRecords?[lift] { return record }
    guard let kg = references[lift] else { return nil }
    return ReferenceValue(kg: kg)
  }

  private enum CodingKeys: String, CodingKey {
    case schemaVersion
    case name
    case references
    case weeks
    case blocks
    case referenceRecords
    case adjustmentRuleEnabled
    case cycleID
    case cycleNumber
    case defaultRestSeconds
    case cycleHistory
    case cycleCarryOver
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
    name = try container.decode(String.self, forKey: .name)
    references = try container.decode([String: Double].self, forKey: .references)
    weeks = try container.decodeIfPresent([PlanWeek].self, forKey: .weeks) ?? []
    blocks = try container.decodeIfPresent([PlanBlockDefinition].self, forKey: .blocks)
    referenceRecords = try container.decodeIfPresent(
      [String: ReferenceValue].self, forKey: .referenceRecords)
    adjustmentRuleEnabled =
      try container.decodeIfPresent(Bool.self, forKey: .adjustmentRuleEnabled) ?? false
    cycleID = try container.decodeIfPresent(UUID.self, forKey: .cycleID)
    cycleNumber = try container.decodeIfPresent(Int.self, forKey: .cycleNumber) ?? 1
    defaultRestSeconds = try container.decodeIfPresent(Int.self, forKey: .defaultRestSeconds)
    cycleHistory = try container.decodeIfPresent(
      [PlanCycleSnapshot].self, forKey: .cycleHistory) ?? []
    cycleCarryOver = try container.decodeIfPresent(
      PlanCycleCarryOver.self, forKey: .cycleCarryOver)
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(schemaVersion, forKey: .schemaVersion)
    try container.encode(name, forKey: .name)
    try container.encode(references, forKey: .references)
    try container.encode(weeks, forKey: .weeks)
    if let blocks, !blocks.isEmpty { try container.encode(blocks, forKey: .blocks) }
    if let referenceRecords, !referenceRecords.isEmpty {
      try container.encode(referenceRecords, forKey: .referenceRecords)
    }
    if adjustmentRuleEnabled { try container.encode(true, forKey: .adjustmentRuleEnabled) }
    if let cycleID { try container.encode(cycleID, forKey: .cycleID) }
    if cycleNumber != 1 { try container.encode(cycleNumber, forKey: .cycleNumber) }
    if let defaultRestSeconds {
      try container.encode(defaultRestSeconds, forKey: .defaultRestSeconds)
    }
    if !cycleHistory.isEmpty { try container.encode(cycleHistory, forKey: .cycleHistory) }
    if let cycleCarryOver {
      try container.encode(cycleCarryOver, forKey: .cycleCarryOver)
    }
  }
}
