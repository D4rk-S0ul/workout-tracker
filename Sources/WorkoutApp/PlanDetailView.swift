import Foundation

#if canImport(SwiftUI)
  import SwiftUI
  import WorkoutCore
  import WorkoutStore

  /// Read-only rendering of one plan: weeks → days → exercises → set lines
  /// (user decision 2026-12-29: prescriptions, read-only, at stage 0).
  struct PlanDetailView: View {
    let storedPlan: StoredPlan

    var body: some View {
      List {
        ForEach(Array(storedPlan.plan.weeks.enumerated()), id: \.offset) { _, week in
          Section {
            ForEach(Array(week.days.enumerated()), id: \.offset) { _, day in
              Text(day.isTestDay ? "\(day.name) · Test day" : day.name)
                .font(.subheadline.weight(.semibold))
              ForEach(Array(day.exercises.enumerated()), id: \.offset) { _, exercise in
                exerciseRow(exercise)
              }
            }
          } header: {
            Text("Week \(week.number) · \(week.block)")
          }
        }
      }
      .navigationTitle(storedPlan.plan.name)
    }

    @ViewBuilder
    private func exerciseRow(_ exercise: Exercise) -> some View {
      VStack(alignment: .leading, spacing: 2) {
        Text(exercise.lift)
          .font(.subheadline.weight(.medium))
        Text(setCountText(exercise.setCount))
          .font(.caption)
          .foregroundStyle(.secondary)
        ForEach(Array(exercise.sets.enumerated()), id: \.offset) { _, set in
          Text(setLine(set))
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
      .padding(.vertical, 2)
    }
  }

  // MARK: - Prescription text

  private func setCountText(_ setCount: IntPrescription) -> String {
    switch setCount {
    case .fixed(let count):
      return "\(count) set\(count == 1 ? "" : "s")"
    case .range(let range):
      return "\(range.lower)–\(range.upper) sets"
    }
  }

  private func setLine(_ set: SetPrescription) -> String {
    let reps = fixedOrRangeText(set.reps)
    return "\(reps) × \(loadText(set.load)) · rest \(fixedOrRangeText(set.restSeconds)) s"
  }

  private func fixedOrRangeText(_ value: IntPrescription) -> String {
    switch value {
    case .fixed(let number):
      return "\(number)"
    case .range(let range):
      if let selected = range.selected {
        return "\(range.lower)–\(range.upper) (picked \(selected))"
      }
      return "\(range.lower)–\(range.upper)"
    }
  }

  private func loadText(_ basis: LoadBasis) -> String {
    switch basis {
    case .absoluteKg(let kg):
      return "\(numberText(kg)) kg"
    case .percentOfReference(let lift, let percent):
      return "\(numberText(percent))% of \(lift)"
    case .percentOfTotalLoad(let percent):
      return "\(numberText(percent))% of total load"
    case .bodyweight:
      return "bodyweight"
    }
  }

  /// 100.0 renders as "100", 102.5 as "102.5".
  private func numberText(_ value: Double) -> String {
    value.rounded() == value ? String(Int(value)) : String(value)
  }
#endif