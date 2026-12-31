import Foundation

/// Local notification scheduled for the end of a rest timer as a safety net
/// when the Live Activity is unavailable or the app is backgrounded (spec §6.4.1).
public struct RestNotificationPlan: Codable, Sendable, Equatable {
  public var identifier: String
  public var title: String
  public var body: String
  public var fireDate: Date
  public var soundEnabled: Bool
  /// Starting a new rest replaces the previous pending notification.
  public var replacesPending: Bool

  public init(
    identifier: String,
    title: String,
    body: String,
    fireDate: Date,
    soundEnabled: Bool,
    replacesPending: Bool = true
  ) {
    self.identifier = identifier
    self.title = title
    self.body = body
    self.fireDate = fireDate
    self.soundEnabled = soundEnabled
    self.replacesPending = replacesPending
  }
}

public enum RestNotificationPlanner {
  public static let defaultIdentifier = "workouttracker.rest.end"

  public static func plan(
    restEndsAt: Date,
    exerciseName: String,
    setInfo: String,
    soundEnabled: Bool
  ) -> RestNotificationPlan {
    let name = exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
    let detail = setInfo.trimmingCharacters(in: .whitespacesAndNewlines)
    let bodyParts = [name.isEmpty ? "Rest" : name, detail].filter { !$0.isEmpty }
    return RestNotificationPlan(
      identifier: defaultIdentifier,
      title: "Rest complete",
      body: bodyParts.joined(separator: " · "),
      fireDate: restEndsAt,
      soundEnabled: soundEnabled
    )
  }

  public static func plan(
    for timer: RestTimerState,
    shiftRestStartTo shiftedStart: Date,
    exerciseName: String,
    setInfo: String,
    soundEnabled: Bool
  ) -> RestNotificationPlan {
    let restEndsAt = shiftedStart.addingTimeInterval(timer.durationSeconds)
    return plan(
      restEndsAt: restEndsAt, exerciseName: exerciseName, setInfo: setInfo,
      soundEnabled: soundEnabled)
  }
}

/// Live Activity content state passed with the activity request/update; no
/// push token or App Group is required (spec §3, §6.4.1).
public struct RestActivityState: Codable, Sendable, Equatable {
  public static let maximumLiveDurationSeconds: TimeInterval = 8 * 60 * 60

  public var exerciseName: String
  public var setInfo: String
  public var restStartedAt: Date
  public var restEndsAt: Date
  public var totalRestSeconds: Double

  public init(
    exerciseName: String,
    setInfo: String,
    restStartedAt: Date,
    restEndsAt: Date,
    totalRestSeconds: Double
  ) {
    self.exerciseName = exerciseName
    self.setInfo = setInfo
    self.restStartedAt = restStartedAt
    self.restEndsAt = restEndsAt
    self.totalRestSeconds = totalRestSeconds
  }

  public init(
    timer: RestTimerState,
    restStartedAt: Date,
    exerciseName: String,
    setInfo: String
  ) {
    self.init(
      exerciseName: exerciseName,
      setInfo: setInfo,
      restStartedAt: restStartedAt,
      restEndsAt: restStartedAt.addingTimeInterval(timer.durationSeconds),
      totalRestSeconds: timer.durationSeconds)
  }

  /// `staleDate` passed to ActivityKit: no Live Activity may remain active
  /// beyond the 8-hour system limit.
  public var staleDate: Date {
    restStartedAt.addingTimeInterval(Self.maximumLiveDurationSeconds)
  }

  public func isStale(at now: Date) -> Bool {
    now >= staleDate
  }

  public func remainingSeconds(at now: Date) -> TimeInterval {
    max(0, restEndsAt.timeIntervalSince(now))
  }

  /// The activity should be ended on next app foreground when the rest has
  /// already finished or the 8-hour Live Activity limit has passed.
  public func shouldEndOnForeground(at now: Date) -> Bool {
    now >= restEndsAt || isStale(at: now)
  }
}

public enum RestActivityAction: Sendable, Equatable {
  case start(RestActivityState)
  case update(RestActivityState)
  case end(identifier: String, at: Date)
}

public enum RestActivityPolicy {
  public static let defaultIdentifier = "workouttracker.rest.activity"

  /// Action when a new rest starts: replaces the previous activity.
  public static func start(
    timer: RestTimerState,
    restStartedAt: Date,
    exerciseName: String,
    setInfo: String
  ) -> RestActivityAction {
    .start(
      RestActivityState(
        timer: timer, restStartedAt: restStartedAt,
        exerciseName: exerciseName, setInfo: setInfo))
  }

  /// Reconcile an existing activity on foreground/timer tick. An expired rest
  /// or an activity at/after its 8-hour stale date is ended instead of updated.
  public static func reconcile(
    _ state: RestActivityState, at now: Date
  ) -> RestActivityAction {
    if state.shouldEndOnForeground(at: now) {
      return .end(identifier: defaultIdentifier, at: now)
    }
    return .update(state)
  }

  /// A rest is always ended when the user skips or finishes it.
  public static func end(at now: Date) -> RestActivityAction {
    .end(identifier: defaultIdentifier, at: now)
  }
}
