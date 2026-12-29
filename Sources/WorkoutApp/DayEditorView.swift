import Foundation

#if canImport(SwiftUI)
  import SwiftUI
  import WorkoutCore

  /// One training day's editor: numbered exercises with editable lift name,
  /// shared rep count, per-set load/rest, `+ Add Set` copying the previous set,
  /// `Add Exercise` copying the last exercise, and per-exercise superset menu.
  struct DayEditorView: View {
    @ObservedObject var model: AppShellModel
    let planID: UUID
    let weekNumber: Int
    let dayName: String

    private var day: TrainingDay? {
      model.plans.first { $0.id == planID }?
        .plan.weeks.first { $0.number == weekNumber }?
        .days.first { $0.name == dayName }
    }

    private var week: PlanWeek? {
      model.plans.first { $0.id == planID }?
        .plan.weeks.first { $0.number == weekNumber }
    }

    var body: some View {
      Group {
        if let day, let week {
          List {
            Section {
              VStack(alignment: .leading, spacing: 2) {
                if let stored = model.plans.first(where: { $0.id == planID }) {
                  Text(stored.plan.name)
                    .font(.headline)
                }
                Text(
                  "\(ShellFormatting.blockDisplayName(week.block)) · Week \(week.number) · \(day.name)"
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
              }
              .padding(.vertical, 2)
            }

            ForEach(Array(day.exercises.enumerated()), id: \.offset) { exerciseIndex, exercise in
              Section {
                ExerciseEditorRow(
                  model: model,
                  planID: planID,
                  weekNumber: weekNumber,
                  dayName: dayName,
                  exerciseIndex: exerciseIndex,
                  exercise: exercise
                )
              } header: {
                HStack {
                  Text("Exercise \(exerciseIndex + 1)")
                  Spacer()
                  exerciseMenu(exercise: exercise, exerciseIndex: exerciseIndex)
                }
              }
            }

            Section {
              Button {
                model.addExercise(planID: planID, weekNumber: weekNumber, dayName: dayName)
              } label: {
                Label("Add Exercise", systemImage: "plus")
              }
            } footer: {
              Text("Add Exercise copies the last exercise's sets, reps, loads and rest.")
            }
          }
        } else {
          ContentUnavailableView(
            "Day unavailable",
            systemImage: "calendar",
            description: Text("This day is no longer in the active plan.")
          )
        }
      }
      .navigationTitle(dayName)
      .navigationBarTitleDisplayMode(.inline)
    }

    private func exerciseMenu(exercise: Exercise, exerciseIndex: Int) -> some View {
      Menu {
        if model.supersetsAllowed(for: planID), let day, day.exercises.count > 1 {
          Menu {
            ForEach(Array(day.exercises.enumerated()), id: \.offset) { otherIndex, other in
              if otherIndex != exerciseIndex {
                Button {
                  model.toggleSupersetLink(
                    planID: planID, weekNumber: weekNumber, dayName: dayName,
                    firstLift: exercise.lift, secondLift: other.lift
                  )
                } label: {
                  if model.hasSupersetLink(
                    planID: planID, weekNumber: weekNumber, dayName: dayName,
                    firstLift: exercise.lift, secondLift: other.lift
                  ) {
                    Label(other.lift, systemImage: "checkmark")
                  } else {
                    Text(other.lift)
                  }
                }
              }
            }
          } label: {
            Label("Superset With", systemImage: "link")
          }
        }
        Button(role: .destructive) {
          model.deleteExercise(
            planID: planID, weekNumber: weekNumber, dayName: dayName, exerciseIndex: exerciseIndex
          )
        } label: {
          Label("Delete Exercise", systemImage: "trash")
        }
        .disabled((day?.exercises.count ?? 0) <= 1)
      } label: {
        Image(systemName: "ellipsis.circle")
          .accessibilityLabel("Exercise options")
      }
    }
  }

  private struct ExerciseEditorRow: View {
    @ObservedObject var model: AppShellModel
    let planID: UUID
    let weekNumber: Int
    let dayName: String
    let exerciseIndex: Int
    let exercise: Exercise

    @State private var nameText: String

    init(
      model: AppShellModel, planID: UUID, weekNumber: Int, dayName: String,
      exerciseIndex: Int, exercise: Exercise
    ) {
      self.model = model
      self.planID = planID
      self.weekNumber = weekNumber
      self.dayName = dayName
      self.exerciseIndex = exerciseIndex
      self.exercise = exercise
      _nameText = State(initialValue: exercise.lift)
    }

    private var sharedReps: Int {
      if let first = exercise.sets.first, case .fixed(let reps) = first.reps { return reps }
      return 8
    }

    private var sharedRest: Int {
      if let first = exercise.sets.first, case .fixed(let seconds) = first.restSeconds {
        return seconds
      }
      return 180
    }

    var body: some View {
      VStack(alignment: .leading, spacing: 10) {
        if model.isExerciseInSuperset(
          planID: planID, weekNumber: weekNumber, dayName: dayName, lift: exercise.lift
        ) {
          Label("Superset", systemImage: "link")
            .font(.caption)
            .foregroundStyle(.tint)
        }

        TextField("Exercise name", text: $nameText)
          .font(.body.weight(.medium))
          .onSubmit {
            model.renameExercise(
              planID: planID, weekNumber: weekNumber, dayName: dayName,
              exerciseIndex: exerciseIndex, name: nameText
            )
          }
          .onChange(of: exercise.lift) { _, newValue in
            if nameText != newValue { nameText = newValue }
          }

        HStack {
          Text("Reps (all sets)")
            .font(.subheadline)
          Spacer()
          Stepper(
            "\(sharedReps)",
            value: Binding(
              get: { sharedReps },
              set: { newValue in
                updateSet(
                  index: 0,
                  reps: max(1, newValue),
                  load: exercise.sets.first?.load ?? .absoluteKg(20),
                  restSeconds: sharedRest
                )
              }
            ),
            in: 1...50
          )
          .font(.subheadline.monospacedDigit())
        }

        ForEach(Array(exercise.sets.enumerated()), id: \.offset) { setIndex, set in
          SetEditorRow(
            setNumber: setIndex + 1,
            set: set,
            onLoadChange: { kg in
              updateSet(index: setIndex, reps: sharedReps, load: .absoluteKg(kg), restSeconds: restSeconds(of: set))
            },
            onRestChange: { seconds in
              updateSet(index: setIndex, reps: sharedReps, load: set.load, restSeconds: seconds)
            },
            onDelete: {
              model.deleteSet(
                planID: planID, weekNumber: weekNumber, dayName: dayName,
                exerciseIndex: exerciseIndex, setIndex: setIndex
              )
            },
            canDelete: exercise.sets.count > 1
          )
        }

        Button {
          model.addSet(
            planID: planID, weekNumber: weekNumber, dayName: dayName, exerciseIndex: exerciseIndex
          )
        } label: {
          Label("Add Set", systemImage: "plus")
        }
      }
      .padding(.vertical, 4)
    }

    private func restSeconds(of set: SetPrescription) -> Int {
      if case .fixed(let seconds) = set.restSeconds { return seconds }
      return 180
    }

    private func updateSet(index: Int, reps: Int, load: LoadBasis, restSeconds: Int) {
      model.updateSet(
        planID: planID, weekNumber: weekNumber, dayName: dayName,
        exerciseIndex: exerciseIndex, setIndex: index,
        load: load, reps: reps, restSeconds: restSeconds
      )
    }
  }

  private struct SetEditorRow: View {
    let setNumber: Int
    let set: SetPrescription
    let onLoadChange: (Double) -> Void
    let onRestChange: (Int) -> Void
    let onDelete: () -> Void
    let canDelete: Bool

    private var kg: Double {
      if case .absoluteKg(let value) = set.load { return value }
      return 0
    }

    private var restSeconds: Int {
      if case .fixed(let seconds) = set.restSeconds { return seconds }
      return 0
    }

    var body: some View {
      VStack(alignment: .leading, spacing: 4) {
        HStack {
          Text("Set \(setNumber)")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
          Spacer()
          if canDelete {
            Button(role: .destructive, action: onDelete) {
              Image(systemName: "minus.circle")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete Set \(setNumber)")
          }
        }
        HStack(spacing: 12) {
          if case .absoluteKg = set.load {
            Stepper(
              "\(ShellFormatting.numberText(kg)) kg",
              value: Binding(get: { kg }, set: onLoadChange),
              in: 0...500,
              step: 2.5
            )
            .font(.subheadline.monospacedDigit())
          } else {
            Text(ShellFormatting.loadText(set.load))
              .font(.subheadline)
              .foregroundStyle(.secondary)
          }
          Spacer(minLength: 4)
          Stepper(
            "\(ShellFormatting.restText(seconds: restSeconds)) rest",
            value: Binding(get: { restSeconds }, set: onRestChange),
            in: 0...600,
            step: 15
          )
          .font(.subheadline.monospacedDigit())
        }
      }
    }
  }
#endif
