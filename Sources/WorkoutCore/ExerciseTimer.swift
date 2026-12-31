import Foundation

/// Configuration for a timestamp-driven in-app exercise timer (spec §6.4.2):
/// pre-start countdown followed by work phases (a single hold or N interval
/// repetitions with rest between them).
public struct ExerciseTimerConfiguration: Codable, Sendable, Equatable {
  public var exerciseName: String
  public var setInfo: String?
  public var countdownSeconds: Int
  public var workSeconds: Double
  public var restSeconds: Double
  public var repetitions: Int
  /// Whether a rest phase follows the final work repetition.
  public var includeTrailingRest: Bool

  public init(
    exerciseName: String,
    setInfo: String? = nil,
    countdownSeconds: Int = 3,
    workSeconds: Double,
    restSeconds: Double = 0,
    repetitions: Int = 1,
    includeTrailingRest: Bool = false
  ) {
    self.exerciseName = exerciseName
    self.setInfo = setInfo
    self.countdownSeconds = countdownSeconds
    self.workSeconds = workSeconds
    self.restSeconds = restSeconds
    self.repetitions = repetitions
    self.includeTrailingRest = includeTrailingRest
  }

  private enum CodingKeys: String, CodingKey {
    case exerciseName
    case setInfo
    case countdownSeconds
    case workSeconds
    case restSeconds
    case repetitions
    case includeTrailingRest
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    exerciseName = try c.decode(String.self, forKey: .exerciseName)
    setInfo = try c.decodeIfPresent(String.self, forKey: .setInfo)
    countdownSeconds = try c.decodeIfPresent(Int.self, forKey: .countdownSeconds) ?? 3
    workSeconds = try c.decode(Double.self, forKey: .workSeconds)
    restSeconds = try c.decodeIfPresent(Double.self, forKey: .restSeconds) ?? 0
    repetitions = try c.decodeIfPresent(Int.self, forKey: .repetitions) ?? 1
    includeTrailingRest =
      try c.decodeIfPresent(Bool.self, forKey: .includeTrailingRest) ?? false
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(exerciseName, forKey: .exerciseName)
    if let setInfo { try c.encode(setInfo, forKey: .setInfo) }
    try c.encode(countdownSeconds, forKey: .countdownSeconds)
    try c.encode(workSeconds, forKey: .workSeconds)
    try c.encode(restSeconds, forKey: .restSeconds)
    try c.encode(repetitions, forKey: .repetitions)
    if includeTrailingRest { try c.encode(true, forKey: .includeTrailingRest) }
  }
}

public enum ExerciseTimerPhase: String, Codable, Sendable, Equatable {
  case countdown
  case work
  case rest
  case finished
}

public struct ExerciseTimerSnapshot: Sendable, Equatable {
  public var phase: ExerciseTimerPhase
  public var phaseIndex: Int
  public var remainingSeconds: Double
  public var elapsedSeconds: Double
  public var phaseRemainingSeconds: Double
  public var phaseElapsedSeconds: Double
  public var isFinished: Bool
  public var isPaused: Bool
  public var isCancelled: Bool

  public init(
    phase: ExerciseTimerPhase,
    phaseIndex: Int,
    remainingSeconds: Double,
    elapsedSeconds: Double,
    phaseRemainingSeconds: Double,
    phaseElapsedSeconds: Double,
    isFinished: Bool,
    isPaused: Bool,
    isCancelled: Bool
  ) {
    self.phase = phase
    self.phaseIndex = phaseIndex
    self.remainingSeconds = remainingSeconds
    self.elapsedSeconds = elapsedSeconds
    self.phaseRemainingSeconds = phaseRemainingSeconds
    self.phaseElapsedSeconds = phaseElapsedSeconds
    self.isFinished = isFinished
    self.isPaused = isPaused
    self.isCancelled = isCancelled
  }
}

/// Cue emitted by comparing two timer snapshots; the platform layer maps these
/// to haptic and audible feedback (spec §6.4.2).
public enum TimerCue: Sendable, Equatable {
  case countdownTick(remainingSecond: Int)
  case lastThreeSeconds(phase: ExerciseTimerPhase, remainingSecond: Int)
  case phaseChanged(from: ExerciseTimerPhase, to: ExerciseTimerPhase)
  case paused
  case resumed
  case finished
}

public enum ExerciseTimerCues {
  public static func cues(
    previous: ExerciseTimerSnapshot?, current: ExerciseTimerSnapshot
  ) -> [TimerCue] {
    var result: [TimerCue] = []
    guard let previous else {
      if current.isFinished { result.append(.finished) }
      return result
    }
    if !previous.isPaused && current.isPaused { result.append(.paused) }
    if previous.isPaused && !current.isPaused && !current.isCancelled {
      result.append(.resumed)
    }
    if previous.phase != current.phase && !current.isCancelled {
      result.append(.phaseChanged(from: previous.phase, to: current.phase))
    }
    if !previous.isFinished && current.isFinished { result.append(.finished) }
    let second = Int(ceil(current.phaseRemainingSeconds))
    let previousSecond =
      previous.isFinished ? -1 : Int(ceil(previous.phaseRemainingSeconds))
    if !current.isFinished, second >= 1, second <= 3, second != previousSecond {
      if current.phase == .countdown {
        result.append(.countdownTick(remainingSecond: second))
      }
      if current.phase == .countdown || current.phase == .work || current.phase == .rest {
        result.append(.lastThreeSeconds(phase: current.phase, remainingSecond: second))
      }
    }
    return result
  }
}

/// Result of one hang set: how many hangs completed before failure, the failed
/// hang count, and the actual hold duration reached (spec §5.3).
public struct HangSetResult: Codable, Sendable, Equatable {
  public var grip: String?
  public var setIndex: Int?
  public var completedHangs: Int
  public var failedHangs: Int
  public var actualHoldSeconds: Double?
  public var targetHangs: Int?
  public var targetDurationSeconds: Double?

  public init(
    grip: String? = nil,
    setIndex: Int? = nil,
    completedHangs: Int,
    failedHangs: Int = 0,
    actualHoldSeconds: Double? = nil,
    targetHangs: Int? = nil,
    targetDurationSeconds: Double? = nil
  ) {
    self.grip = grip
    self.setIndex = setIndex
    self.completedHangs = completedHangs
    self.failedHangs = failedHangs
    self.actualHoldSeconds = actualHoldSeconds
    self.targetHangs = targetHangs
    self.targetDurationSeconds = targetDurationSeconds
  }

  /// e.g. "11/9" when completed/failed counts are recorded.
  public var countText: String { "\(completedHangs)/\(failedHangs)" }
}

/// Timestamp-driven exercise timer. Every phase end is an absolute timestamp;
/// pausing freezes time and resuming rebases the remaining timeline by the
/// paused duration, so state survives suspension and relaunch (spec §6.4.3).
public struct ExerciseTimerState: Codable, Sendable, Equatable {
  public let configuration: ExerciseTimerConfiguration
  public private(set) var startTimestamp: Double
  public private(set) var phaseEndTimestamps: [Double]
  public private(set) var pausedAt: Double?
  public private(set) var cancelledAt: Double?
  public private(set) var failureResult: HangSetResult?
  public let phaseKinds: [ExerciseTimerPhase]
  public let phaseDurations: [Double]

  public init(configuration: ExerciseTimerConfiguration, startTimestamp: Double) throws {
    guard configuration.workSeconds.isFinite, configuration.workSeconds > 0 else {
      throw TimerError.invalidDuration(configuration.workSeconds)
    }
    guard configuration.restSeconds.isFinite, configuration.restSeconds >= 0 else {
      throw TimerError.invalidDuration(configuration.restSeconds)
    }
    guard configuration.countdownSeconds >= 0 else {
      throw TimerError.invalidDuration(Double(configuration.countdownSeconds))
    }
    guard configuration.repetitions > 0 else {
      throw TimerError.invalidRepetitions(configuration.repetitions)
    }
    guard startTimestamp.isFinite else {
      throw TimerError.invalidDuration(startTimestamp)
    }
    var kinds: [ExerciseTimerPhase] = []
    var durations: [Double] = []
    if configuration.countdownSeconds > 0 {
      kinds.append(.countdown)
      durations.append(Double(configuration.countdownSeconds))
    }
    for repetition in 0..<configuration.repetitions {
      kinds.append(.work)
      durations.append(configuration.workSeconds)
      let needsRest =
        configuration.restSeconds > 0
        && (repetition < configuration.repetitions - 1
          || configuration.includeTrailingRest)
      if needsRest {
        kinds.append(.rest)
        durations.append(configuration.restSeconds)
      }
    }
    self.configuration = configuration
    self.startTimestamp = startTimestamp
    self.phaseKinds = kinds
    self.phaseDurations = durations
    var ends: [Double] = []
    var cursor = startTimestamp
    for duration in durations {
      cursor += duration
      ends.append(cursor)
    }
    self.phaseEndTimestamps = ends
  }

  public var totalDurationSeconds: Double {
    phaseDurations.reduce(0, +)
  }

  public func snapshot(at now: Double) -> ExerciseTimerSnapshot {
    if cancelledAt != nil {
      return ExerciseTimerSnapshot(
        phase: .finished, phaseIndex: phaseKinds.count,
        remainingSeconds: 0, elapsedSeconds: totalDurationSeconds,
        phaseRemainingSeconds: 0, phaseElapsedSeconds: 0,
        isFinished: true, isPaused: false, isCancelled: true)
    }
    let effectiveNow = pausedAt ?? now
    let isPaused = pausedAt != nil
    let lastEnd = phaseEndTimestamps.last ?? startTimestamp
    if effectiveNow >= lastEnd {
      return ExerciseTimerSnapshot(
        phase: .finished, phaseIndex: phaseKinds.count,
        remainingSeconds: 0, elapsedSeconds: totalDurationSeconds,
        phaseRemainingSeconds: 0, phaseElapsedSeconds: 0,
        isFinished: true, isPaused: isPaused, isCancelled: false)
    }
    let index = phaseEndTimestamps.firstIndex { effectiveNow < $0 } ?? 0
    let phase = phaseKinds[index]
    let phaseDuration = phaseDurations[index]
    let phaseEnd = phaseEndTimestamps[index]
    let phaseStart = phaseEnd - phaseDuration
    let phaseElapsed = min(phaseDuration, max(0, effectiveNow - phaseStart))
    let phaseRemaining = phaseDuration - phaseElapsed
    let elapsed = min(totalDurationSeconds, max(0, effectiveNow - startTimestamp))
    let remaining = totalDurationSeconds - elapsed
    return ExerciseTimerSnapshot(
      phase: phase,
      phaseIndex: index,
      remainingSeconds: remaining,
      elapsedSeconds: elapsed,
      phaseRemainingSeconds: phaseRemaining,
      phaseElapsedSeconds: phaseElapsed,
      isFinished: false,
      isPaused: isPaused,
      isCancelled: false
    )
  }

  public func snapshot(using clock: TimerClock) -> ExerciseTimerSnapshot {
    snapshot(at: clock.now)
  }

  public mutating func pause(at now: Double) {
    guard pausedAt == nil, cancelledAt == nil, !snapshot(at: now).isFinished else { return }
    pausedAt = now
  }

  public mutating func resume(at now: Double) {
    guard let pausedAt else { return }
    let pauseDuration = max(0, now - pausedAt)
    if pauseDuration > 0 {
      phaseEndTimestamps = phaseEndTimestamps.map { $0 + pauseDuration }
      startTimestamp += pauseDuration
    }
    self.pausedAt = nil
  }

  public mutating func abort(at now: Double) {
    guard cancelledAt == nil else { return }
    cancelledAt = now
  }

  /// Record a failed hang during a work phase: counts completed hangs before
  /// the current one and the actual hold duration reached, then stops the timer.
  @discardableResult
  public mutating func captureFailure(
    at now: Double, grip: String? = nil, setIndex: Int? = nil
  ) -> HangSetResult {
    let snap = snapshot(at: now)
    let completedBefore = zip(phaseKinds, phaseDurations).prefix(snap.phaseIndex)
      .filter { $0.0 == .work }.count
    var actualHold: Double = 0
    if snap.phase == .work {
      actualHold = snap.phaseElapsedSeconds
    }
    let result = HangSetResult(
      grip: grip,
      setIndex: setIndex,
      completedHangs: completedBefore,
      failedHangs: 1,
      actualHoldSeconds: actualHold,
      targetHangs: configuration.repetitions,
      targetDurationSeconds: configuration.workSeconds)
    failureResult = result
    if cancelledAt == nil { cancelledAt = now }
    return result
  }

  /// Final result for a (normally completed or failed) set.
  public func result(at now: Double, grip: String? = nil, setIndex: Int? = nil) -> HangSetResult {
    if let failureResult {
      var copy = failureResult
      if copy.grip == nil { copy.grip = grip }
      if copy.setIndex == nil { copy.setIndex = setIndex }
      return copy
    }
    let snap = snapshot(at: now)
    let completed: Int
    if snap.isFinished {
      completed = configuration.repetitions
    } else {
      completed = zip(phaseKinds, phaseDurations).prefix(snap.phaseIndex)
        .filter { $0.0 == .work }.count
    }
    let holdSeconds =
      snap.isFinished
      ? configuration.workSeconds * Double(configuration.repetitions)
      : configuration.workSeconds * Double(completed)
    return HangSetResult(
      grip: grip,
      setIndex: setIndex,
      completedHangs: completed,
      failedHangs: 0,
      actualHoldSeconds: holdSeconds,
      targetHangs: configuration.repetitions,
      targetDurationSeconds: configuration.workSeconds)
  }

  private enum CodingKeys: String, CodingKey {
    case configuration
    case startTimestamp
    case phaseEndTimestamps
    case pausedAt
    case cancelledAt
    case failureResult
    case phaseKinds
    case phaseDurations
  }
}
