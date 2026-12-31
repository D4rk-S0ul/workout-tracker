import Foundation

#if canImport(SwiftUI)
  import SwiftUI

  /// Low-click plan creation: one sheet asks for the plan name, its exercises
  /// and the block/week/day structure up front instead of building day by day.
  struct NewPlanSheet: View {
    @ObservedObject var model: AppShellModel
    var onCreated: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var planName = ""
    @State private var exercises: [String] = [""]
    @State private var blocks = 1
    @State private var weeksPerBlock = 4
    @State private var daysPerWeek = 3

    private var trimmedName: String {
      planName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filledExercises: [String] {
      exercises
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
    }

    private var canCreate: Bool {
      !trimmedName.isEmpty && !filledExercises.isEmpty
    }

    var body: some View {
      NavigationStack {
        Form {
          Section {
            TextField("Plan name", text: $planName)
              .textInputAutocapitalization(.words)
          } header: {
            Text("Plan")
          }

          Section {
            ForEach(Array(exercises.enumerated()), id: \.offset) { index, _ in
              HStack {
                TextField("Exercise \(index + 1)", text: exerciseBinding(index))
                  .textInputAutocapitalization(.words)
                if exercises.count > 1 {
                  Button(role: .destructive) {
                    exercises.remove(at: index)
                  } label: {
                    Image(systemName: "minus.circle")
                  }
                  .buttonStyle(.plain)
                  .accessibilityLabel("Delete Exercise \(index + 1)")
                }
              }
            }
            Button {
              exercises.append("")
            } label: {
              Label("Add Exercise", systemImage: "plus")
            }
          } header: {
            Text("Exercises")
          } footer: {
            Text("Each exercise starts with 3 sets of 8 reps at 70% of a 100 kg 1RM, 3 min rest. Edit the values in Plan afterwards.")
          }

          Section {
            Stepper("Blocks: \(blocks)", value: $blocks, in: 1...8)
            Stepper("Weeks per block: \(weeksPerBlock)", value: $weeksPerBlock, in: 1...12)
            Stepper("Days per week: \(daysPerWeek)", value: $daysPerWeek, in: 1...7)
          } header: {
            Text("Structure")
          } footer: {
            Text(
              "Creates \(blocks * weeksPerBlock) week\(blocks * weeksPerBlock == 1 ? "" : "s") in \(blocks) block\(blocks == 1 ? "" : "s") with \(daysPerWeek) training day\(daysPerWeek == 1 ? "" : "s") per week."
            )
          }
        }
        .navigationTitle("New Plan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { dismiss() }
          }
          ToolbarItem(placement: .confirmationAction) {
            Button("Create") {
              model.createPlan(
                named: planName,
                exercises: filledExercises,
                blocks: blocks,
                weeksPerBlock: weeksPerBlock,
                daysPerWeek: daysPerWeek
              )
              dismiss()
              onCreated?()
            }
            .disabled(!canCreate)
          }
        }
      }
    }

    private func exerciseBinding(_ index: Int) -> Binding<String> {
      Binding(
        get: { exercises.indices.contains(index) ? exercises[index] : "" },
        set: { newValue in
          if exercises.indices.contains(index) {
            exercises[index] = newValue
          }
        }
      )
    }
  }
#endif
