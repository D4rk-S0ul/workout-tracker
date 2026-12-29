import Foundation
import WorkoutCore

/// Display formatting shared by the app-shell views. Kept free of SwiftUI so
/// the Linux build still type-checks every rule here.
enum ShellFormatting {
  static func numberText(_ value: Double) -> String {
    if value.rounded() == value { return String(Int(value)) }
    return String(format: "%.1f", value)
  }

  static func loadText(_ basis: LoadBasis) -> String {
    switch basis {
    case .absoluteKg(let kg):
      return "\(numberText(kg)) kg"
    case .percentOfReference(let lift, let percent):
      return "\(numberText(percent))% of \(lift)"
    case .percentOfTotalLoad(let percent):
      return "\(numberText(percent))% total"
    case .bodyweight:
      return "Bodyweight"
    }
  }

  static func restText(seconds: Int) -> String {
    if seconds <= 0 { return "0 s" }
    if seconds % 60 == 0 { return "\(seconds / 60) min" }
    if seconds > 60 {
      let minutes = Double(seconds) / 60
      return "\(String(format: "%.1f", minutes)) min"
    }
    return "\(seconds) s"
  }

  static func fixedRepsText(_ sets: [SetPrescription]) -> String? {
    guard let first = sets.first else { return nil }
    guard case .fixed(let reps) = first.reps else { return nil }
    for set in sets.dropFirst() {
      guard case .fixed(let other) = set.reps, other == reps else { return nil }
    }
    return "\(reps) reps"
  }

  static func repsText(_ sets: [SetPrescription]) -> String {
    if let fixed = fixedRepsText(sets) { return fixed }
    if sets.isEmpty { return "0 reps" }
    return "varied reps"
  }

  static func repsText(_ sets: [SetLog]) -> String {
    guard let first = sets.first else { return "0 reps" }
    if sets.dropFirst().allSatisfy({ $0.targetReps == first.targetReps }) {
      return "\(first.targetReps) reps"
    }
    return "varied reps"
  }

  static func loadSummary(_ sets: [SetPrescription]) -> String {
    guard let first = sets.first else { return "No load" }
    if sets.dropFirst().allSatisfy({ $0.load == first.load }) {
      return loadText(first.load)
    }
    let kgs = sets.compactMap { set -> Double? in
      if case .absoluteKg(let kg) = set.load { return kg }
      return nil
    }
    if kgs.count == sets.count, let low = kgs.min(), let high = kgs.max() {
      return "\(numberText(low))–\(numberText(high)) kg"
    }
    return "Varies"
  }

  static func restSummary(_ sets: [SetPrescription]) -> String {
    guard let first = sets.first else { return "no rest" }
    if sets.dropFirst().allSatisfy({ $0.restSeconds == first.restSeconds }),
      case .fixed(let seconds) = first.restSeconds
    {
      return "\(restText(seconds: seconds)) rest"
    }
    return "varied rest"
  }

  static func setCount(_ exercise: Exercise) -> Int {
    switch exercise.setCount {
    case .fixed(let count): return count
    case .range(let range): return range.selected ?? range.upper
    }
  }

  /// "3 sets · 8 reps · 92.5 kg · 3 min rest" — the Today / session summary.
  static func exerciseSummary(_ exercise: Exercise) -> String {
    let sets = exercise.sets
    let count = sets.isEmpty ? setCount(exercise) : sets.count
    var parts = ["\(count) set\(count == 1 ? "" : "s")"]
    if let reps = fixedRepsText(sets) {
      parts.append(reps)
    } else if !sets.isEmpty {
      parts.append("varied reps")
    }
    if !sets.isEmpty {
      let load = loadSummary(sets)
      if load != "Varies" { parts.append(load) }
      let rest = restSummary(sets)
      if rest != "varied rest" { parts.append(rest) }
    }
    return parts.joined(separator: " · ")
  }

  static func setSummary(_ set: SetPrescription) -> String {
    var parts: [String] = []
    switch set.reps {
    case .fixed(let reps):
      parts.append("\(reps) reps")
    case .range(let range):
      parts.append("\(range.lower)–\(range.upper) reps")
    }
    parts.append(loadText(set.load))
    switch set.restSeconds {
    case .fixed(let seconds):
      parts.append(restText(seconds: seconds))
    case .range(let range):
      parts.append("\(range.lower)–\(range.upper) s")
    }
    return parts.joined(separator: " · ")
  }

  static func daySummary(_ day: TrainingDay) -> String {
    let sets = day.exercises.reduce(0) { $0 + $1.sets.count }
    return "\(day.exercises.count) exercise\(day.exercises.count == 1 ? "" : "s") · \(sets) sets"
  }

  static func planSummary(_ plan: Plan) -> String {
    let blockCount = PlanEditing.blocks(in: plan).count
    let daysPerWeek = plan.weeks.map(\.days.count).max() ?? 0
    let weeks = plan.weeks.count
    return "\(weeks) week\(weeks == 1 ? "" : "s") · \(blockCount) block\(blockCount == 1 ? "" : "s") · \(daysPerWeek) day\(daysPerWeek == 1 ? "" : "s") / week"
  }

  static func blockDisplayName(_ raw: String) -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return "Block" }
    if trimmed.lowercased().hasSuffix("block") { return trimmed }
    return "\(trimmed) Block"
  }

  static func weekBlockTitle(week: PlanWeek) -> String {
    "WEEK \(week.number) · \(week.block.uppercased())"
  }

  static func logSetCount(_ log: SessionLog) -> Int {
    log.exercises.reduce(0) { $0 + $1.sets.count }
  }

  static func logDate(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "EEE d MMM"
    return formatter.string(from: date)
  }

  static func logDateAndTime(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "EEE d MMM yyyy · HH:mm"
    return formatter.string(from: date)
  }

  static func elapsedText(seconds: TimeInterval) -> String {
    let total = max(0, Int(seconds))
    let minutes = total / 60
    let secs = total % 60
    return String(format: "%02d:%02d", minutes, secs)
  }

  static func percentText(_ value: Double) -> String {
    "\(numberText(value))%"
  }

  static func sessionCountText(_ count: Int) -> String {
    "\(count) session\(count == 1 ? "" : "s")"
  }
}
