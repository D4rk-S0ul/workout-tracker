/// Injected wall-clock source: seconds since an arbitrary fixed epoch.
public protocol TimerClock {
  var now: Double { get }
}

/// Why a timer cannot be constructed from its inputs. Non-positive durations
/// and repetition counts are refused instead of producing a timer that could
/// report negative remaining time (spec §6.4.3).
public enum TimerError: Error, Equatable, Sendable {
  case invalidDuration(Double)
  case invalidRepetitions(Int)
}

/// Which phase of an interval timer is active.
public enum TimerPhaseKind: String, Codable, Sendable, Equatable {
  case work
  case rest
}

/// A read of a timer at one clock instant. Remaining and elapsed times are
/// clamped to the timer's bounds; when finished the phase index is the phase
/// count and there is no active phase.
public struct TimerSnapshot: Equatable, Sendable {
  public let remainingSeconds: Double
  public let elapsedSeconds: Double
  public let phaseIndex: Int
  public let phase: TimerPhaseKind?
  public let phaseRemainingSeconds: Double
  public let phaseElapsedSeconds: Double
  public let isFinished: Bool

  public init(
    remainingSeconds: Double,
    elapsedSeconds: Double,
    phaseIndex: Int,
    phase: TimerPhaseKind?,
    phaseRemainingSeconds: Double,
    phaseElapsedSeconds: Double,
    isFinished: Bool
  ) {
    self.remainingSeconds = remainingSeconds
    self.elapsedSeconds = elapsedSeconds
    self.phaseIndex = phaseIndex
    self.phase = phase
    self.phaseRemainingSeconds = phaseRemainingSeconds
    self.phaseElapsedSeconds = phaseElapsedSeconds
    self.isFinished = isFinished
  }
}

/// Rest timer state: the countdown is fully determined by the duration and its
/// absolute end timestamp. Reading it needs only a clock, so the timer survives
/// suspension and relaunch without any ticking counter (spec §6.4.3).
public struct RestTimerState: Codable, Sendable, Equatable {
  public let durationSeconds: Double
  public let endTimestamp: Double

  public init(durationSeconds: Double, startTimestamp: Double) throws {
    guard durationSeconds.isFinite, durationSeconds > 0 else {
      throw TimerError.invalidDuration(durationSeconds)
    }
    self.durationSeconds = durationSeconds
    self.endTimestamp = startTimestamp + durationSeconds
  }

  /// Read the timer at a wall-clock instant. Times before the start are
  /// clamped to the start (full remaining, zero elapsed); times at or after
  /// the end are finished (zero remaining, full elapsed).
  public func snapshot(at now: Double) -> TimerSnapshot {
    guard now < endTimestamp else {
      return TimerSnapshot(
        remainingSeconds: 0,
        elapsedSeconds: durationSeconds,
        phaseIndex: 1,
        phase: nil,
        phaseRemainingSeconds: 0,
        phaseElapsedSeconds: 0,
        isFinished: true
      )
    }
    let remaining = min(durationSeconds, max(0, endTimestamp - now))
    let elapsed = durationSeconds - remaining
    return TimerSnapshot(
      remainingSeconds: remaining,
      elapsedSeconds: elapsed,
      phaseIndex: 0,
      phase: .rest,
      phaseRemainingSeconds: remaining,
      phaseElapsedSeconds: elapsed,
      isFinished: false
    )
  }

  public func snapshot(using clock: TimerClock) -> TimerSnapshot {
    snapshot(at: clock.now)
  }

  private enum CodingKeys: String, CodingKey {
    case durationSeconds
    case endTimestamp
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let duration = try container.decode(Double.self, forKey: .durationSeconds)
    let end = try container.decode(Double.self, forKey: .endTimestamp)
    guard duration.isFinite, duration > 0 else {
      throw DecodingError.dataCorruptedError(
        forKey: .durationSeconds,
        in: container,
        debugDescription: "rest timer duration must be positive and finite"
      )
    }
    guard end.isFinite else {
      throw DecodingError.dataCorruptedError(
        forKey: .endTimestamp,
        in: container,
        debugDescription: "rest timer end timestamp must be finite"
      )
    }
    self.durationSeconds = duration
    self.endTimestamp = end
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(durationSeconds, forKey: .durationSeconds)
    try container.encode(endTimestamp, forKey: .endTimestamp)
  }
}

/// Interval timer state: N repetitions of a work phase followed by a rest
/// phase. Every phase boundary is stored as an absolute end timestamp, so a
/// read derives elapsed/remaining time and the active phase from the clock
/// alone (spec §6.4.3).
public struct IntervalTimerState: Codable, Sendable, Equatable {
  public let workSeconds: Double
  public let restSeconds: Double
  public let repetitions: Int
  /// Absolute end timestamp of each phase: index 0 = work of rep 1,
  /// index 1 = rest of rep 1, ... (2 * repetitions entries).
  public let phaseEndTimestamps: [Double]

  public init(
    workSeconds: Double,
    restSeconds: Double,
    repetitions: Int,
    startTimestamp: Double
  ) throws {
    guard workSeconds.isFinite, workSeconds > 0 else {
      throw TimerError.invalidDuration(workSeconds)
    }
    guard restSeconds.isFinite, restSeconds > 0 else {
      throw TimerError.invalidDuration(restSeconds)
    }
    guard repetitions > 0 else {
      throw TimerError.invalidRepetitions(repetitions)
    }
    self.workSeconds = workSeconds
    self.restSeconds = restSeconds
    self.repetitions = repetitions
    var ends: [Double] = []
    ends.reserveCapacity(repetitions * 2)
    var cursor = startTimestamp
    for _ in 0..<repetitions {
      cursor += workSeconds
      ends.append(cursor)
      cursor += restSeconds
      ends.append(cursor)
    }
    self.phaseEndTimestamps = ends
  }

  public var phaseCount: Int { repetitions * 2 }

  public var totalDurationSeconds: Double {
    Double(repetitions) * (workSeconds + restSeconds)
  }

  /// Read the timer at a wall-clock instant. Before the first phase the
  /// remaining time is the full total; at each boundary the next phase is
  /// active (phases are half-open); at or past the last end the timer is
  /// finished.
  public func snapshot(at now: Double) -> TimerSnapshot {
    let total = totalDurationSeconds
    let count = phaseCount
    guard let lastEnd = phaseEndTimestamps.last, let firstEnd = phaseEndTimestamps.first
    else { return finishedSnapshot(total: 0, count: 0) }
    if now >= lastEnd {
      return finishedSnapshot(total: total, count: count)
    }
    let index = phaseEndTimestamps.firstIndex { now < $0 } ?? (count - 1)
    let phaseKind: TimerPhaseKind = index % 2 == 0 ? .work : .rest
    let phaseDuration = phaseKind == .work ? workSeconds : restSeconds
    let phaseEnd = phaseEndTimestamps[index]
    let phaseStart = phaseEnd - phaseDuration
    let phaseElapsed = min(phaseDuration, max(0, now - phaseStart))
    let phaseRemaining = phaseDuration - phaseElapsed
    let start = firstEnd - workSeconds
    let elapsed = min(total, max(0, now - start))
    let remaining = total - elapsed
    return TimerSnapshot(
      remainingSeconds: remaining,
      elapsedSeconds: elapsed,
      phaseIndex: index,
      phase: phaseKind,
      phaseRemainingSeconds: phaseRemaining,
      phaseElapsedSeconds: phaseElapsed,
      isFinished: false
    )
  }

  public func snapshot(using clock: TimerClock) -> TimerSnapshot {
    snapshot(at: clock.now)
  }

  private func finishedSnapshot(total: Double, count: Int) -> TimerSnapshot {
    TimerSnapshot(
      remainingSeconds: 0,
      elapsedSeconds: total,
      phaseIndex: count,
      phase: nil,
      phaseRemainingSeconds: 0,
      phaseElapsedSeconds: 0,
      isFinished: true
    )
  }

  private enum CodingKeys: String, CodingKey {
    case workSeconds
    case restSeconds
    case repetitions
    case phaseEndTimestamps
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let work = try container.decode(Double.self, forKey: .workSeconds)
    let rest = try container.decode(Double.self, forKey: .restSeconds)
    let reps = try container.decode(Int.self, forKey: .repetitions)
    let ends = try container.decode([Double].self, forKey: .phaseEndTimestamps)
    guard work.isFinite, work > 0 else {
      throw DecodingError.dataCorruptedError(
        forKey: .workSeconds,
        in: container,
        debugDescription: "interval work duration must be positive and finite"
      )
    }
    guard rest.isFinite, rest > 0 else {
      throw DecodingError.dataCorruptedError(
        forKey: .restSeconds,
        in: container,
        debugDescription: "interval rest duration must be positive and finite"
      )
    }
    guard reps > 0 else {
      throw DecodingError.dataCorruptedError(
        forKey: .repetitions,
        in: container,
        debugDescription: "interval repetitions must be positive"
      )
    }
    guard ends.count == reps * 2, ends.allSatisfy({ $0.isFinite }) else {
      throw DecodingError.dataCorruptedError(
        forKey: .phaseEndTimestamps,
        in: container,
        debugDescription: "interval phase timestamps must be finite and match 2 * repetitions"
      )
    }
    var previous = -Double.infinity
    for end in ends {
      guard end > previous else {
        throw DecodingError.dataCorruptedError(
          forKey: .phaseEndTimestamps,
          in: container,
          debugDescription: "interval phase end timestamps must increase"
        )
      }
      previous = end
    }
    self.workSeconds = work
    self.restSeconds = rest
    self.repetitions = reps
    self.phaseEndTimestamps = ends
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(workSeconds, forKey: .workSeconds)
    try container.encode(restSeconds, forKey: .restSeconds)
    try container.encode(repetitions, forKey: .repetitions)
    try container.encode(phaseEndTimestamps, forKey: .phaseEndTimestamps)
  }
}
