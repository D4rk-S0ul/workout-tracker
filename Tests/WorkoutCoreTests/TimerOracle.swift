/// Test-only oracle: hand-computed snapshots for a rest timer and an interval
/// timer, written from the definitions in spec §6.4.3. The expected numbers
/// below are arithmetic on the wall-clock samples, not calls into the timer
/// implementation.
enum OracleTimerPhase: String {
  case work
  case rest
}

struct OracleTimerSnapshot: Equatable {
  let remainingSeconds: Double
  let elapsedSeconds: Double
  let phaseIndex: Int
  let phase: OracleTimerPhase?
  let phaseRemainingSeconds: Double
  let phaseElapsedSeconds: Double
  let isFinished: Bool
}

struct OracleTimerSample: Equatable {
  let label: String
  let offsetSeconds: Double
  let expected: OracleTimerSnapshot
}

enum TimerOracle {
  static let startTimestamp: Double = 1_700_000_000

  /// 180 s rest timer starting at T; one .rest phase [T, T+180).
  static let restDuration: Double = 180
  static let restSamples: [OracleTimerSample] = [
    OracleTimerSample(
      label: "rest before start",
      offsetSeconds: -10,
      expected: OracleTimerSnapshot(
        remainingSeconds: 180, elapsedSeconds: 0, phaseIndex: 0, phase: .rest,
        phaseRemainingSeconds: 180, phaseElapsedSeconds: 0, isFinished: false
      )
    ),
    OracleTimerSample(
      label: "rest exactly at start",
      offsetSeconds: 0,
      expected: OracleTimerSnapshot(
        remainingSeconds: 180, elapsedSeconds: 0, phaseIndex: 0, phase: .rest,
        phaseRemainingSeconds: 180, phaseElapsedSeconds: 0, isFinished: false
      )
    ),
    OracleTimerSample(
      label: "rest mid-phase",
      offsetSeconds: 60,
      expected: OracleTimerSnapshot(
        remainingSeconds: 120, elapsedSeconds: 60, phaseIndex: 0, phase: .rest,
        phaseRemainingSeconds: 120, phaseElapsedSeconds: 60, isFinished: false
      )
    ),
    OracleTimerSample(
      label: "rest exactly at end boundary",
      offsetSeconds: 180,
      expected: OracleTimerSnapshot(
        remainingSeconds: 0, elapsedSeconds: 180, phaseIndex: 1, phase: nil,
        phaseRemainingSeconds: 0, phaseElapsedSeconds: 0, isFinished: true
      )
    ),
    OracleTimerSample(
      label: "rest past end",
      offsetSeconds: 240,
      expected: OracleTimerSnapshot(
        remainingSeconds: 0, elapsedSeconds: 180, phaseIndex: 1, phase: nil,
        phaseRemainingSeconds: 0, phaseElapsedSeconds: 0, isFinished: true
      )
    ),
  ]

  /// 2 repetitions of 10 s work + 6 s rest starting at T:
  /// 0: work [0,10), 1: rest [10,16), 2: work [16,26), 3: rest [26,32).
  static let intervalWorkSeconds: Double = 10
  static let intervalRestSeconds: Double = 6
  static let intervalRepetitions: Int = 2
  static let intervalSamples: [OracleTimerSample] = [
    OracleTimerSample(
      label: "interval before start",
      offsetSeconds: -5,
      expected: OracleTimerSnapshot(
        remainingSeconds: 32, elapsedSeconds: 0, phaseIndex: 0, phase: .work,
        phaseRemainingSeconds: 10, phaseElapsedSeconds: 0, isFinished: false
      )
    ),
    OracleTimerSample(
      label: "interval exactly at start",
      offsetSeconds: 0,
      expected: OracleTimerSnapshot(
        remainingSeconds: 32, elapsedSeconds: 0, phaseIndex: 0, phase: .work,
        phaseRemainingSeconds: 10, phaseElapsedSeconds: 0, isFinished: false
      )
    ),
    OracleTimerSample(
      label: "interval work 1 mid-phase",
      offsetSeconds: 4,
      expected: OracleTimerSnapshot(
        remainingSeconds: 28, elapsedSeconds: 4, phaseIndex: 0, phase: .work,
        phaseRemainingSeconds: 6, phaseElapsedSeconds: 4, isFinished: false
      )
    ),
    OracleTimerSample(
      label: "interval work 1 to rest 1 boundary",
      offsetSeconds: 10,
      expected: OracleTimerSnapshot(
        remainingSeconds: 22, elapsedSeconds: 10, phaseIndex: 1, phase: .rest,
        phaseRemainingSeconds: 6, phaseElapsedSeconds: 0, isFinished: false
      )
    ),
    OracleTimerSample(
      label: "interval rest 1 mid-phase",
      offsetSeconds: 13,
      expected: OracleTimerSnapshot(
        remainingSeconds: 19, elapsedSeconds: 13, phaseIndex: 1, phase: .rest,
        phaseRemainingSeconds: 3, phaseElapsedSeconds: 3, isFinished: false
      )
    ),
    OracleTimerSample(
      label: "interval rest 1 to work 2 boundary",
      offsetSeconds: 16,
      expected: OracleTimerSnapshot(
        remainingSeconds: 16, elapsedSeconds: 16, phaseIndex: 2, phase: .work,
        phaseRemainingSeconds: 10, phaseElapsedSeconds: 0, isFinished: false
      )
    ),
    OracleTimerSample(
      label: "interval work 2 mid-phase",
      offsetSeconds: 20,
      expected: OracleTimerSnapshot(
        remainingSeconds: 12, elapsedSeconds: 20, phaseIndex: 2, phase: .work,
        phaseRemainingSeconds: 6, phaseElapsedSeconds: 4, isFinished: false
      )
    ),
    OracleTimerSample(
      label: "interval work 2 to rest 2 boundary",
      offsetSeconds: 26,
      expected: OracleTimerSnapshot(
        remainingSeconds: 6, elapsedSeconds: 26, phaseIndex: 3, phase: .rest,
        phaseRemainingSeconds: 6, phaseElapsedSeconds: 0, isFinished: false
      )
    ),
    OracleTimerSample(
      label: "interval exactly at end boundary",
      offsetSeconds: 32,
      expected: OracleTimerSnapshot(
        remainingSeconds: 0, elapsedSeconds: 32, phaseIndex: 4, phase: nil,
        phaseRemainingSeconds: 0, phaseElapsedSeconds: 0, isFinished: true
      )
    ),
    OracleTimerSample(
      label: "interval past end",
      offsetSeconds: 50,
      expected: OracleTimerSnapshot(
        remainingSeconds: 0, elapsedSeconds: 32, phaseIndex: 4, phase: nil,
        phaseRemainingSeconds: 0, phaseElapsedSeconds: 0, isFinished: true
      )
    ),
  ]
}
