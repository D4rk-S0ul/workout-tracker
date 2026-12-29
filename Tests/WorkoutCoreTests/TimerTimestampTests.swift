import Foundation
import XCTest

@testable import WorkoutCore

private final class ManualTimerClock: TimerClock {
  var now: Double

  init(now: Double) {
    self.now = now
  }
}

/// Stage 0 for the timer-timestamps component (spec §6.4.3): reads come only
/// from absolute end timestamps and an injected clock, never a decrementing
/// counter. Expected values come from `TimerOracle`, not from the timer code.
final class TimerTimestampTests: XCTestCase {
  private let start = TimerOracle.startTimestamp

  private func oracleView(_ snapshot: TimerSnapshot) -> OracleTimerSnapshot {
    let phase: OracleTimerPhase?
    switch snapshot.phase {
    case .work: phase = .work
    case .rest: phase = .rest
    case nil: phase = nil
    }
    return OracleTimerSnapshot(
      remainingSeconds: snapshot.remainingSeconds,
      elapsedSeconds: snapshot.elapsedSeconds,
      phaseIndex: snapshot.phaseIndex,
      phase: phase,
      phaseRemainingSeconds: snapshot.phaseRemainingSeconds,
      phaseElapsedSeconds: snapshot.phaseElapsedSeconds,
      isFinished: snapshot.isFinished
    )
  }

  private func restState() throws -> RestTimerState {
    try RestTimerState(
      durationSeconds: TimerOracle.restDuration, startTimestamp: start)
  }

  private func intervalState() throws -> IntervalTimerState {
    try IntervalTimerState(
      workSeconds: TimerOracle.intervalWorkSeconds,
      restSeconds: TimerOracle.intervalRestSeconds,
      repetitions: TimerOracle.intervalRepetitions,
      startTimestamp: start
    )
  }

  // MARK: - hand-computed wall-clock samples

  func testRestTimerMatchesHandComputedOracle() throws {
    let state = try restState()
    for sample in TimerOracle.restSamples {
      let clock = ManualTimerClock(now: start + sample.offsetSeconds)
      XCTAssertEqual(
        oracleView(state.snapshot(using: clock)), sample.expected, sample.label)
    }
  }

  func testIntervalTimerMatchesHandComputedOracle() throws {
    let state = try intervalState()
    for sample in TimerOracle.intervalSamples {
      let clock = ManualTimerClock(now: start + sample.offsetSeconds)
      XCTAssertEqual(
        oracleView(state.snapshot(using: clock)), sample.expected, sample.label)
    }
  }

  // MARK: - simulated suspension and relaunch

  func testRestTimerSurvivesSimulatedSuspensionAndRelaunch() throws {
    let state = try restState()
    let encoded = try JSONEncoder().encode(state)
    let clock = ManualTimerClock(now: start)
    XCTAssertEqual(state.snapshot(using: clock).remainingSeconds, 180)

    // While stopped the clock advances; nothing ticks the timer.
    clock.now = start + 60

    let decoded = try JSONDecoder().decode(RestTimerState.self, from: encoded)
    XCTAssertEqual(decoded, state)
    let relaunched = decoded.snapshot(using: clock)
    XCTAssertEqual(relaunched.remainingSeconds, 120)
    XCTAssertEqual(relaunched.elapsedSeconds, 60)
    XCTAssertEqual(relaunched.phaseIndex, 0)
    XCTAssertEqual(relaunched.phase, .rest)
    XCTAssertEqual(relaunched.phaseRemainingSeconds, 120)
    XCTAssertEqual(relaunched.phaseElapsedSeconds, 60)
    XCTAssertFalse(relaunched.isFinished)
  }

  func testIntervalTimerSurvivesSimulatedSuspensionAndRelaunch() throws {
    let state = try intervalState()
    let encoded = try JSONEncoder().encode(state)
    let clock = ManualTimerClock(now: start)
    XCTAssertEqual(state.snapshot(using: clock).remainingSeconds, 32)

    // Simulated suspension: 13 s of wall-clock time pass with no ticks.
    clock.now = start + 13

    let decoded = try JSONDecoder().decode(IntervalTimerState.self, from: encoded)
    XCTAssertEqual(decoded, state)
    let relaunched = decoded.snapshot(using: clock)
    XCTAssertEqual(relaunched.remainingSeconds, 19)
    XCTAssertEqual(relaunched.elapsedSeconds, 13)
    XCTAssertEqual(relaunched.phaseIndex, 1)
    XCTAssertEqual(relaunched.phase, .rest)
    XCTAssertEqual(relaunched.phaseRemainingSeconds, 3)
    XCTAssertEqual(relaunched.phaseElapsedSeconds, 3)
    XCTAssertFalse(relaunched.isFinished)
  }

  // MARK: - clock stepping equals one jump

  func testSteppingClockInOneSecondIncrementsMatchesOneJump() throws {
    let rest = try restState()
    let restClock = ManualTimerClock(now: start)
    for second in 0...180 {
      let stepped = rest.snapshot(using: restClock)
      let jumped = rest.snapshot(at: start + Double(second))
      XCTAssertEqual(stepped, jumped, "rest timer at +\(second) s")
      restClock.now += 1
    }

    let interval = try intervalState()
    let intervalClock = ManualTimerClock(now: start)
    for second in 0...32 {
      let stepped = interval.snapshot(using: intervalClock)
      let jumped = interval.snapshot(at: start + Double(second))
      XCTAssertEqual(stepped, jumped, "interval timer at +\(second) s")
      intervalClock.now += 1
    }
    XCTAssertEqual(
      oracleView(interval.snapshot(at: start + 13)),
      TimerOracle.intervalSamples.first { $0.offsetSeconds == 13 }?.expected
    )
  }

  // MARK: - backwards clock and invalid durations

  func testBackwardsClockMovementIsClamped() throws {
    let rest = try restState()
    let restClock = ManualTimerClock(now: start + 60)
    XCTAssertEqual(rest.snapshot(using: restClock).remainingSeconds, 120)

    restClock.now = start - 25
    let rewoundRest = rest.snapshot(using: restClock)
    XCTAssertEqual(rewoundRest.remainingSeconds, 180)
    XCTAssertEqual(rewoundRest.elapsedSeconds, 0)
    XCTAssertEqual(rewoundRest.phaseIndex, 0)
    XCTAssertEqual(rewoundRest.phase, .rest)
    XCTAssertEqual(rewoundRest.phaseRemainingSeconds, 180)
    XCTAssertEqual(rewoundRest.phaseElapsedSeconds, 0)
    XCTAssertFalse(rewoundRest.isFinished)
    XCTAssertGreaterThanOrEqual(rewoundRest.remainingSeconds, 0)

    let interval = try intervalState()
    let intervalClock = ManualTimerClock(now: start + 13)
    XCTAssertEqual(interval.snapshot(using: intervalClock).phaseRemainingSeconds, 3)

    // Rewind into an earlier phase: the read follows absolute timestamps, so
    // it reports that phase without negative values.
    intervalClock.now = start + 8
    let backInWork = interval.snapshot(using: intervalClock)
    XCTAssertEqual(backInWork.remainingSeconds, 24)
    XCTAssertEqual(backInWork.elapsedSeconds, 8)
    XCTAssertEqual(backInWork.phaseIndex, 0)
    XCTAssertEqual(backInWork.phase, .work)
    XCTAssertEqual(backInWork.phaseRemainingSeconds, 2)
    XCTAssertEqual(backInWork.phaseElapsedSeconds, 8)
    XCTAssertFalse(backInWork.isFinished)

    intervalClock.now = start - 5
    let beforeStart = interval.snapshot(using: intervalClock)
    XCTAssertEqual(beforeStart.remainingSeconds, 32)
    XCTAssertEqual(beforeStart.elapsedSeconds, 0)
    XCTAssertEqual(beforeStart.phaseIndex, 0)
    XCTAssertEqual(beforeStart.phase, .work)
    XCTAssertEqual(beforeStart.phaseRemainingSeconds, 10)
    XCTAssertEqual(beforeStart.phaseElapsedSeconds, 0)
    XCTAssertFalse(beforeStart.isFinished)
    XCTAssertGreaterThanOrEqual(beforeStart.remainingSeconds, 0)
  }

  func testZeroAndNegativeDurationsAreRefused() {
    for duration in [0.0, -5.0, -0.5] {
      XCTAssertThrowsError(
        try RestTimerState(durationSeconds: duration, startTimestamp: start)
      ) { error in
        XCTAssertEqual(error as? TimerError, .invalidDuration(duration))
      }
      XCTAssertThrowsError(
        try IntervalTimerState(
          workSeconds: duration, restSeconds: 6, repetitions: 2,
          startTimestamp: start)
      ) { error in
        XCTAssertEqual(error as? TimerError, .invalidDuration(duration))
      }
      XCTAssertThrowsError(
        try IntervalTimerState(
          workSeconds: 10, restSeconds: duration, repetitions: 2,
          startTimestamp: start)
      ) { error in
        XCTAssertEqual(error as? TimerError, .invalidDuration(duration))
      }
    }
    for repetitions in [0, -1] {
      XCTAssertThrowsError(
        try IntervalTimerState(
          workSeconds: 10, restSeconds: 6, repetitions: repetitions,
          startTimestamp: start)
      ) { error in
        XCTAssertEqual(error as? TimerError, .invalidRepetitions(repetitions))
      }
    }
  }

  // MARK: - core timer logic stays free of platform imports

  func testTimerCoreSourceHasNoPlatformImports() throws {
    let sourceURL = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("Sources/WorkoutCore/TimerTimestamps.swift")
    let source = try String(contentsOf: sourceURL, encoding: .utf8)
    let imports = source.split(separator: "\n")
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { $0.hasPrefix("import ") }
    XCTAssertEqual(
      imports, [], "timer core logic must compile in WorkoutCore with no platform imports")
  }
}
