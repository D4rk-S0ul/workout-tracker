import Foundation

/// Snapshot of the adjustment rule applied to a set target. Stored with the
/// immutable session target snapshot so later plan or settings edits never
/// change what was prescribed (spec §5.8).
public struct AdjustmentApplicationSnapshot: Codable, Sendable, Equatable {
  public var basePercent: Double
  public var adjustedPercent: Double
  public var reductionPercentagePoints: Double

  public init(basePercent: Double, adjustedPercent: Double, reductionPercentagePoints: Double) {
    self.basePercent = basePercent
    self.adjustedPercent = adjustedPercent
    self.reductionPercentagePoints = reductionPercentagePoints
  }
}

/// One logged set: the session's target as resolved when the session started,
/// plus the actuals recorded during logging. Target fields never change after
/// the snapshot; actual fields are filled while the session is performed.
/// All new fields are optional/defaulted and omitted when unset so legacy v1
/// log payload bytes decode and re-encode in their original shape.
public struct SetLog: Codable, Sendable, Equatable {
  public var targetKg: Double
  public var targetReps: Int
  public var targetRestSeconds: Int
  public var targetDurationSeconds: Double?
  public var targetRIR: Int?
  public var targetNote: String?
  public var adjustment: AdjustmentApplicationSnapshot?

  public var actualKg: Double?
  public var actualReps: Int?
  public var actualDurationSeconds: Double?
  public var actualRIR: Int?
  public var completedAt: Date?
  public var isSkipped: Bool
  public var note: String?

  public init(
    targetKg: Double,
    targetReps: Int,
    targetRestSeconds: Int,
    targetDurationSeconds: Double? = nil,
    targetRIR: Int? = nil,
    targetNote: String? = nil,
    adjustment: AdjustmentApplicationSnapshot? = nil,
    actualKg: Double? = nil,
    actualReps: Int? = nil,
    actualDurationSeconds: Double? = nil,
    actualRIR: Int? = nil,
    completedAt: Date? = nil,
    isSkipped: Bool = false,
    note: String? = nil
  ) {
    self.targetKg = targetKg
    self.targetReps = targetReps
    self.targetRestSeconds = targetRestSeconds
    self.targetDurationSeconds = targetDurationSeconds
    self.targetRIR = targetRIR
    self.targetNote = targetNote
    self.adjustment = adjustment
    self.actualKg = actualKg
    self.actualReps = actualReps
    self.actualDurationSeconds = actualDurationSeconds
    self.actualRIR = actualRIR
    self.completedAt = completedAt
    self.isSkipped = isSkipped
    self.note = note
  }

  /// Record actuals against the target without touching any target field.
  public mutating func recordActual(
    kg: Double? = nil,
    reps: Int? = nil,
    durationSeconds: Double? = nil,
    rir: Int? = nil,
    completedAt: Date? = nil,
    skipped: Bool = false,
    note: String? = nil
  ) {
    if let kg { actualKg = kg }
    if let reps { actualReps = reps }
    if let durationSeconds { actualDurationSeconds = durationSeconds }
    if let rir { actualRIR = rir }
    if let completedAt { self.completedAt = completedAt }
    self.isSkipped = skipped
    if let note { self.note = note }
    if skipped { self.completedAt = completedAt }
  }

  /// A set counts as recorded once any actual value, completion timestamp or
  /// explicit skip exists.
  public var isRecorded: Bool {
    isSkipped || completedAt != nil || actualKg != nil || actualReps != nil
      || actualDurationSeconds != nil || actualRIR != nil
  }

  private enum CodingKeys: String, CodingKey {
    case targetKg
    case targetReps
    case targetRestSeconds
    case targetDurationSeconds
    case targetRIR
    case targetNote
    case adjustment
    case actualKg
    case actualReps
    case actualDurationSeconds
    case actualRIR
    case completedAt
    case isSkipped
    case note
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    targetKg = try c.decode(Double.self, forKey: .targetKg)
    targetReps = try c.decode(Int.self, forKey: .targetReps)
    targetRestSeconds = try c.decode(Int.self, forKey: .targetRestSeconds)
    targetDurationSeconds = try c.decodeIfPresent(Double.self, forKey: .targetDurationSeconds)
    targetRIR = try c.decodeIfPresent(Int.self, forKey: .targetRIR)
    targetNote = try c.decodeIfPresent(String.self, forKey: .targetNote)
    adjustment = try c.decodeIfPresent(
      AdjustmentApplicationSnapshot.self, forKey: .adjustment)
    actualKg = try c.decodeIfPresent(Double.self, forKey: .actualKg)
    actualReps = try c.decodeIfPresent(Int.self, forKey: .actualReps)
    actualDurationSeconds = try c.decodeIfPresent(
      Double.self, forKey: .actualDurationSeconds)
    actualRIR = try c.decodeIfPresent(Int.self, forKey: .actualRIR)
    completedAt = try c.decodeIfPresent(Date.self, forKey: .completedAt)
    isSkipped = try c.decodeIfPresent(Bool.self, forKey: .isSkipped) ?? false
    note = try c.decodeIfPresent(String.self, forKey: .note)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(targetKg, forKey: .targetKg)
    try c.encode(targetReps, forKey: .targetReps)
    try c.encode(targetRestSeconds, forKey: .targetRestSeconds)
    if let targetDurationSeconds {
      try c.encode(targetDurationSeconds, forKey: .targetDurationSeconds)
    }
    if let targetRIR { try c.encode(targetRIR, forKey: .targetRIR) }
    if let targetNote { try c.encode(targetNote, forKey: .targetNote) }
    if let adjustment { try c.encode(adjustment, forKey: .adjustment) }
    if let actualKg { try c.encode(actualKg, forKey: .actualKg) }
    if let actualReps { try c.encode(actualReps, forKey: .actualReps) }
    if let actualDurationSeconds {
      try c.encode(actualDurationSeconds, forKey: .actualDurationSeconds)
    }
    if let actualRIR { try c.encode(actualRIR, forKey: .actualRIR) }
    if let completedAt { try c.encode(completedAt, forKey: .completedAt) }
    if isSkipped { try c.encode(true, forKey: .isSkipped) }
    if let note { try c.encode(note, forKey: .note) }
  }
}

/// One exercise within a logged session, mirroring the plan's Exercise shape.
public struct ExerciseLog: Codable, Sendable, Equatable {
  public var lift: String
  public var sets: [SetLog]
  /// Per-exercise rounding step snapshotted from the plan's Exercise; default
  /// 0.5 kg and omitted from the payload at that legacy default.
  public var weightStepKg: Double
  public var kind: ExerciseKind
  public var note: String?
  public var hangResults: [HangSetResult]?

  public init(
    lift: String,
    sets: [SetLog],
    weightStepKg: Double = 0.5,
    kind: ExerciseKind = .weightReps,
    note: String? = nil,
    hangResults: [HangSetResult]? = nil
  ) {
    self.lift = lift
    self.sets = sets
    self.weightStepKg = weightStepKg > 0 ? weightStepKg : 0.5
    self.kind = kind
    self.note = note
    self.hangResults = hangResults
  }

  private enum CodingKeys: String, CodingKey {
    case lift
    case sets
    case weightStepKg
    case kind
    case note
    case hangResults
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    lift = try container.decode(String.self, forKey: .lift)
    sets = try container.decode([SetLog].self, forKey: .sets)
    let decodedStep = try container.decodeIfPresent(Double.self, forKey: .weightStepKg) ?? 0.5
    weightStepKg = decodedStep > 0 ? decodedStep : 0.5
    kind = try container.decodeIfPresent(ExerciseKind.self, forKey: .kind) ?? .weightReps
    note = try container.decodeIfPresent(String.self, forKey: .note)
    hangResults = try container.decodeIfPresent([HangSetResult].self, forKey: .hangResults)
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(lift, forKey: .lift)
    try container.encode(sets, forKey: .sets)
    if weightStepKg != 0.5 {
      try container.encode(weightStepKg, forKey: .weightStepKg)
    }
    if kind != .weightReps { try container.encode(kind, forKey: .kind) }
    if let note { try container.encode(note, forKey: .note) }
    if let hangResults { try container.encode(hangResults, forKey: .hangResults) }
  }
}

/// Why a session could not be started: the code reports that it cannot answer
/// instead of producing a log it cannot resolve faithfully.
public enum SessionLogError: Error, Equatable {
  case unknownWeek(number: Int)
  case unknownDay(name: String)
  case unresolvedRange(
    lift: String, field: PrescriptionField, lower: Int, upper: Int
  )
  case sessionAlreadyCompleted
}

/// Position of the next unfinished set in a resumable in-progress session.
public struct SessionResumePosition: Sendable, Equatable {
  public var exerciseIndex: Int
  public var setIndex: Int

  public init(exerciseIndex: Int, setIndex: Int) {
    self.exerciseIndex = exerciseIndex
    self.setIndex = setIndex
  }
}

/// One logged training session: the plan's resolved targets snapshotted at
/// start. A SessionLog is history — the store persists it as-is, and later
/// plan edits never rewrite it (never-rule 3, spec §5.8). The snapshot is the
/// whole truth of what was prescribed; `planID` only groups sessions for the
/// active/archived plan lists and never participates in target resolution.
public struct SessionLog: Codable, Sendable, Equatable {
  public var id: UUID
  public var planID: UUID?
  public var startedAt: Date
  public var weekNumber: Int
  public var dayName: String
  public var exercises: [ExerciseLog]
  public var completedAt: Date?
  public var endedAt: Date?
  public var blockName: String?
  public var cycleID: UUID?
  public var cycleNumber: Int?
  public var bodyWeightKg: Double?
  public var notes: String?
  /// Set when this session is a fresh attempt of an earlier completed session
  /// (same scheduled day/targets, plan unchanged). Omitted when nil so legacy
  /// log payloads keep their bytes.
  public var repeatsSessionID: UUID?
  /// Test-day results recorded with this session (nRM or direct 1RM). Optional
  /// and omitted when empty so existing log payloads keep their bytes.
  public var testResults: [TestResult]?

  public init(
    id: UUID, planID: UUID? = nil, startedAt: Date, weekNumber: Int, dayName: String,
    exercises: [ExerciseLog], completedAt: Date? = nil, endedAt: Date? = nil,
    blockName: String? = nil, cycleID: UUID? = nil, cycleNumber: Int? = nil,
    bodyWeightKg: Double? = nil, notes: String? = nil,
    repeatsSessionID: UUID? = nil, testResults: [TestResult]? = nil
  ) {
    self.id = id
    self.planID = planID
    self.startedAt = startedAt
    self.weekNumber = weekNumber
    self.dayName = dayName
    self.exercises = exercises
    self.completedAt = completedAt
    self.endedAt = endedAt
    self.blockName = blockName
    self.cycleID = cycleID
    self.cycleNumber = cycleNumber
    self.bodyWeightKg = bodyWeightKg
    self.notes = notes
    self.repeatsSessionID = repeatsSessionID
    self.testResults = testResults
  }

  /// Record a test-day result on this session. The lift is trimmed and blank
  /// lifts are refused; value validation happens when a reference proposal is
  /// built with `ReferenceUpdates.proposal`.
  @discardableResult
  public mutating func recordTestResult(_ result: TestResult) -> Bool {
    let lift = result.lift.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !lift.isEmpty else { return false }
    var normalized = result
    normalized.lift = lift
    testResults = (testResults ?? []) + [normalized]
    return true
  }

  /// True while the session can still be resumed.
  public var isInProgress: Bool { completedAt == nil }

  /// The next set without an actual/completion/skip marker; nil when every set
  /// is recorded or the session is completed.
  public var resumePosition: SessionResumePosition? {
    guard isInProgress else { return nil }
    for (exerciseIndex, exercise) in exercises.enumerated() {
      for (setIndex, set) in exercise.sets.enumerated() where !set.isRecorded {
        return SessionResumePosition(exerciseIndex: exerciseIndex, setIndex: setIndex)
      }
    }
    return nil
  }

  /// Resume an interrupted session: returns the same history with start time
  /// untouched and no completed marker, plus the next set position. Refuses a
  /// completed session instead of resurrecting it.
  public func resume(at date: Date = Date()) throws -> (log: SessionLog, position: SessionResumePosition?) {
    guard isInProgress else { throw SessionLogError.sessionAlreadyCompleted }
    var resumed = self
    resumed.notes = notes
    _ = date
    return (resumed, resumePosition)
  }

  /// Record actuals for one set in place without touching target snapshots.
  @discardableResult
  public mutating func recordSet(
    exerciseIndex: Int,
    setIndex: Int,
    actualKg: Double? = nil,
    actualReps: Int? = nil,
    actualDurationSeconds: Double? = nil,
    actualRIR: Int? = nil,
    completedAt: Date? = nil,
    skipped: Bool = false,
    note: String? = nil
  ) -> Bool {
    guard exercises.indices.contains(exerciseIndex),
      exercises[exerciseIndex].sets.indices.contains(setIndex)
    else { return false }
    exercises[exerciseIndex].sets[setIndex].recordActual(
      kg: actualKg,
      reps: actualReps,
      durationSeconds: actualDurationSeconds,
      rir: actualRIR,
      completedAt: completedAt ?? Date(),
      skipped: skipped,
      note: note
    )
    return true
  }

  /// Snapshot a session from the plan as it is now: every set's load resolves
  /// through `LoadResolution` (spec §5.6) and is stored with its reps, rest,
  /// RIR/note, duration and any applied adjustment metadata.
  public static func start(
    plan: Plan,
    planID: UUID? = nil,
    weekNumber: Int,
    dayName: String,
    context: LoadContext,
    roundingStepKg: Double = 0.5,
    id: UUID = UUID(),
    startedAt: Date = Date(),
    settings: AdjustmentSettings? = nil,
    logs: [SessionLog] = [],
    bodyWeightKg: Double? = nil,
    notes: String? = nil
  ) throws -> SessionLog {
    let weeks = PlanProgression.resolvedWeeks(of: plan)
    guard let week = weeks.first(where: { $0.number == weekNumber }) else {
      throw SessionLogError.unknownWeek(number: weekNumber)
    }
    guard let day = week.days.first(where: { $0.name == dayName }) else {
      throw SessionLogError.unknownDay(name: dayName)
    }
    var resolvedContext = context
    let planReferences = PlanProgression.effectiveReferences(for: week, in: plan)
    if !planReferences.isEmpty || plan.referenceRecords != nil || week.referenceScale != nil {
      resolvedContext.references = planReferences
    }
    resolvedContext.totalLoadReferenceLifts = plan.totalLoadReferenceLifts
    resolvedContext.referenceBodyweightByLift = plan.totalLoadReferenceBodyweights
    if let bodyWeightKg { resolvedContext.bodyweightKg = bodyWeightKg }

    let useAdjustment = settings != nil

    let exercises = try day.exercises.map { exercise in
      let setCount = try Self.fixedValue(
        exercise.setCount, lift: exercise.lift, field: .setCount
      )
      let sets = PlanProgression.expandedSets(exercise.sets, count: setCount)
      let exerciseRest = try Self.fixedValue(
        exercise.effectiveRestSeconds, lift: exercise.lift, field: .restSeconds
      )
      let stepKg =
        exercise.weightStepKg == 0.5 ? roundingStepKg : exercise.weightStepKg
      let loggedSets = try sets.map { set in
        let reps = try Self.fixedValue(
          set.reps, lift: exercise.lift, field: .reps
        )
        let duration = try set.durationSeconds.map {
          try Self.fixedValue($0, lift: exercise.lift, field: .durationSeconds)
        }
        var basis = set.load
        var adjustmentSnapshot: AdjustmentApplicationSnapshot?
        if useAdjustment, let settings = settings {
          if let adjusted = AdjustmentApplication.adjustmentForSet(
            lift: exercise.lift,
            basis: basis,
            plan: plan,
            weekNumber: weekNumber,
            dayName: dayName,
            logs: logs,
            settings: settings,
            planAdjustmentEnabled: plan.adjustmentRuleEnabled
          ) {
            basis = adjusted.basis
            adjustmentSnapshot = adjusted.snapshot
          }
        }
        return SetLog(
          targetKg: try LoadResolution.resolve(
            basis, context: resolvedContext, roundingStepKg: stepKg),
          targetReps: reps,
          targetRestSeconds: exerciseRest,
          targetDurationSeconds: duration.map(Double.init),
          targetRIR: set.targetRIR,
          targetNote: set.note,
          adjustment: adjustmentSnapshot
        )
      }
      return ExerciseLog(
        lift: exercise.lift,
        sets: loggedSets,
        weightStepKg: stepKg,
        kind: exercise.kind,
        note: exercise.note
      )
    }
    return SessionLog(
      id: id, planID: planID, startedAt: startedAt, weekNumber: week.number,
      dayName: dayName, exercises: exercises, blockName: week.block,
      cycleID: plan.cycleID, cycleNumber: plan.cycleNumber,
      bodyWeightKg: bodyWeightKg ?? context.bodyweightKg, notes: notes
    )
  }

  private static func fixedValue(
    _ prescription: IntPrescription,
    lift: String,
    field: PrescriptionField
  ) throws -> Int {
    switch prescription {
    case .fixed(let value):
      return value
    case .range(let range):
      guard let selected = range.selected else {
        throw SessionLogError.unresolvedRange(
          lift: lift, field: field, lower: range.lower, upper: range.upper
        )
      }
      return selected
    }
  }

  private enum CodingKeys: String, CodingKey {
    case id
    case planID
    case startedAt
    case weekNumber
    case dayName
    case exercises
    case completedAt
    case endedAt
    case blockName
    case cycleID
    case cycleNumber
    case bodyWeightKg
    case notes
    case repeatsSessionID
    case testResults
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id = try c.decode(UUID.self, forKey: .id)
    planID = try c.decodeIfPresent(UUID.self, forKey: .planID)
    startedAt = try c.decode(Date.self, forKey: .startedAt)
    weekNumber = try c.decode(Int.self, forKey: .weekNumber)
    dayName = try c.decode(String.self, forKey: .dayName)
    exercises = try c.decode([ExerciseLog].self, forKey: .exercises)
    completedAt = try c.decodeIfPresent(Date.self, forKey: .completedAt)
    endedAt = try c.decodeIfPresent(Date.self, forKey: .endedAt)
    blockName = try c.decodeIfPresent(String.self, forKey: .blockName)
    cycleID = try c.decodeIfPresent(UUID.self, forKey: .cycleID)
    cycleNumber = try c.decodeIfPresent(Int.self, forKey: .cycleNumber)
    bodyWeightKg = try c.decodeIfPresent(Double.self, forKey: .bodyWeightKg)
    notes = try c.decodeIfPresent(String.self, forKey: .notes)
    repeatsSessionID = try c.decodeIfPresent(UUID.self, forKey: .repeatsSessionID)
    testResults = try c.decodeIfPresent([TestResult].self, forKey: .testResults)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(id, forKey: .id)
    if let planID { try c.encode(planID, forKey: .planID) }
    try c.encode(startedAt, forKey: .startedAt)
    try c.encode(weekNumber, forKey: .weekNumber)
    try c.encode(dayName, forKey: .dayName)
    try c.encode(exercises, forKey: .exercises)
    if let completedAt { try c.encode(completedAt, forKey: .completedAt) }
    if let endedAt { try c.encode(endedAt, forKey: .endedAt) }
    if let blockName { try c.encode(blockName, forKey: .blockName) }
    if let cycleID { try c.encode(cycleID, forKey: .cycleID) }
    if let cycleNumber { try c.encode(cycleNumber, forKey: .cycleNumber) }
    if let bodyWeightKg { try c.encode(bodyWeightKg, forKey: .bodyWeightKg) }
    if let notes { try c.encode(notes, forKey: .notes) }
    if let repeatsSessionID { try c.encode(repeatsSessionID, forKey: .repeatsSessionID) }
    if let testResults, !testResults.isEmpty {
      try c.encode(testResults, forKey: .testResults)
    }
  }
}
