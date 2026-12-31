import Foundation

#if canImport(SwiftUI)
  import SwiftUI
  import WorkoutCore
  import WorkoutStore

  /// One training day's editor. View mode shows the plan with resolved actual
  /// kilograms; Edit mode edits one shared 1RM per exercise, per-set reps and
  /// %1RM loads, per-exercise rest, per-exercise weight step and workouts.
  struct DayEditorView: View {
    @ObservedObject var model: AppShellModel
    let planID: UUID
    let weekNumber: Int
    let dayName: String

    @State private var isEditing: Bool

    init(
      model: AppShellModel, planID: UUID, weekNumber: Int, dayName: String,
      initialEditing: Bool = false
    ) {
      self.model = model
      self.planID = planID
      self.weekNumber = weekNumber
      self.dayName = dayName
      _isEditing = State(initialValue: initialEditing)
    }

    private var stored: StoredPlan? {
      model.plans.first { $0.id == planID }
    }

    private var plan: Plan? {
      stored?.plan
    }

    private var day: TrainingDay? {
      plan?.weeks.first { $0.number == weekNumber }?
        .days.first { $0.name == dayName }
    }

    private var week: PlanWeek? {
      plan?.weeks.first { $0.number == weekNumber }
    }

    private var references: [String: Double] {
      plan?.references ?? [:]
    }

    var body: some View {
      Group {
        if let day, let week, let plan = plan {
          List {
            Section {
              VStack(alignment: .leading, spacing: 2) {
                Text(plan.name)
                  .font(.headline)
                Text(
                  "\(ShellFormatting.blockDisplayName(week.block)) · Week \(week.number) · \(day.name)"
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
              }
              .padding(.vertical, 2)
            }

            ForEach(Array(day.exercises.enumerated()), id: \.offset) { exerciseIndex, exercise in
              if isEditing {
                editingExerciseSection(
                  plan: plan, exercise: exercise, exerciseIndex: exerciseIndex)
              } else {
                viewingExerciseSection(exercise: exercise)
              }
            }

            if isEditing {
              Section {
                Button {
                  model.addExercise(
                    planID: planID, weekNumber: weekNumber, dayName: dayName)
                } label: {
                  Label("Add Exercise", systemImage: "plus")
                }
              } footer: {
                Text("Add Exercise copies the last exercise's sets, reps, loads and rest.")
              }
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
      .scrollDismissesKeyboard(.interactively)
      .navigationTitle(dayName)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        if day != nil {
          ToolbarItem(placement: .topBarTrailing) {
            Button(isEditing ? "Done" : "Edit") {
              isEditing.toggle()
            }
          }
        }
      }
    }

    // MARK: - Viewing the plan (actual kg)

    private func viewingExerciseSection(exercise: Exercise) -> some View {
      Section {
        ForEach(Array(exercise.sets.enumerated()), id: \.offset) { setIndex, set in
          HStack {
            Text("Set \(setIndex + 1)")
            Spacer()
            Text(
              ShellFormatting.setSummary(
                set, references: references, roundingStepKg: exercise.weightStepKg)
            )
            .font(.subheadline)
              .foregroundStyle(.secondary)
              .monospacedDigit()
          }
        }
        HStack {
          Text("Rest")
          Spacer()
          Text(ShellFormatting.restText(exercise.effectiveRestSeconds))
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        if let reference = references[exercise.lift] {
          HStack {
            Text("1RM")
            Spacer()
            Text("\(ShellFormatting.numberText(reference)) kg")
              .font(.subheadline)
              .foregroundStyle(.secondary)
          }
        }
      } header: {
        HStack {
          Text(exercise.lift)
          Spacer()
          if model.isExerciseInSuperset(
            planID: planID, weekNumber: weekNumber, dayName: dayName, lift: exercise.lift
          ) {
            Label("Superset", systemImage: "link")
              .font(.caption)
              .foregroundStyle(.tint)
          }
        }
      }
    }

    // MARK: - Editing the plan (%1RM)

    private func editingExerciseSection(
      plan: Plan, exercise: Exercise, exerciseIndex: Int
    ) -> some View {
      Section {
        HStack {
          EditableNameField("Exercise name", value: exercise.lift) { newName in
            model.renameExercise(
              planID: planID, weekNumber: weekNumber, dayName: dayName,
              exerciseIndex: exerciseIndex, name: newName
            )
          }
          .font(.body.weight(.medium))

          Button(role: .destructive) {
            model.deleteExercise(
              planID: planID, weekNumber: weekNumber, dayName: dayName,
              exerciseIndex: exerciseIndex
            )
          } label: {
            Image(systemName: "trash")
          }
          .buttonStyle(.borderless)
          .disabled((day?.exercises.count ?? 0) <= 1)
          .accessibilityLabel("Delete Exercise")
        }

        if model.isExerciseInSuperset(
          planID: planID, weekNumber: weekNumber, dayName: dayName, lift: exercise.lift
        ) {
          Label("Superset", systemImage: "link")
            .font(.caption)
            .foregroundStyle(.tint)
        }

        HStack {
          Text("1RM")
          Spacer()
          TextField(
            "1RM",
            value: Binding(
              get: { plan.references[exercise.lift] ?? 0 },
              set: { model.setReference(planID: planID, lift: exercise.lift, kg: max(0, $0)) }
            ),
            format: .number.precision(.fractionLength(0...1))
          )
          .keyboardType(.decimalPad)
          .multilineTextAlignment(.trailing)
          .frame(width: 72)
          Text("kg")
            .foregroundStyle(.secondary)
        }

        HStack {
          Text("Rest")
          Spacer()
          TextField(
            "Rest",
            value: Binding(
              get: { fixedValue(exercise.effectiveRestSeconds, fallback: 180) },
              set: {
                model.setExerciseRest(
                  planID: planID, weekNumber: weekNumber, dayName: dayName,
                  exerciseIndex: exerciseIndex, seconds: max(0, $0)
                )
              }
            ),
            format: .number
          )
          .keyboardType(.numberPad)
          .multilineTextAlignment(.trailing)
          .frame(width: 64)
          Text("s")
            .foregroundStyle(.secondary)
        }

        HStack {
          Text("Weight step")
          Spacer()
          Picker(
            "Weight step",
            selection: Binding(
              get: { exercise.weightStepKg },
              set: {
                model.setExerciseWeightStep(
                  planID: planID, weekNumber: weekNumber, dayName: dayName,
                  exerciseIndex: exerciseIndex, kg: $0
                )
              }
            )
          ) {
            ForEach(weightStepOptions(current: exercise.weightStepKg), id: \.self) { step in
              Text("\(ShellFormatting.numberText(step)) kg").tag(step)
            }
          }
          .labelsHidden()
          .pickerStyle(.menu)
        }

        ForEach(Array(exercise.sets.enumerated()), id: \.offset) { setIndex, set in
          setEditor(
            plan: plan, exercise: exercise, exerciseIndex: exerciseIndex,
            setIndex: setIndex, set: set
          )
        }

        Button {
          model.addSet(
            planID: planID, weekNumber: weekNumber, dayName: dayName, exerciseIndex: exerciseIndex
          )
        } label: {
          Label("Add Set", systemImage: "plus")
        }
      } header: {
        HStack {
          Text("Exercise \(exerciseIndex + 1)")
          Spacer()
          if model.supersetsAllowed(for: planID), (day?.exercises.count ?? 0) > 1 {
            supersetMenu(exercise: exercise)
          }
        }
      }
    }

    private func supersetMenu(exercise: Exercise) -> some View {
      Menu {
        ForEach(Array((day?.exercises ?? []).enumerated()), id: \.offset) { _, other in
          if other.lift != exercise.lift {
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
          .font(.caption)
      }
    }

    private func setEditor(
      plan: Plan, exercise: Exercise, exerciseIndex: Int, setIndex: Int, set: SetPrescription
    ) -> some View {
      let reference = plan.references[exercise.lift]
      let percent = ShellFormatting.percentOfReference(
        for: set.load, lift: exercise.lift, references: references)
      let currentReps = fixedValue(set.reps, fallback: 8)
      let isBodyweight: Bool = {
        if case .bodyweight = set.load { return true }
        return false
      }()
      let resolvedKg: Double? = {
        guard let reference else { return nil }
        return LoadResolution.roundToStep(
          percent / 100 * reference, stepKg: exercise.weightStepKg)
      }()
      return VStack(alignment: .leading, spacing: 6) {
        HStack {
          Text("Set \(setIndex + 1)")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
          Spacer()
          if exercise.sets.count > 1 {
            Button(role: .destructive) {
              model.deleteSet(
                planID: planID, weekNumber: weekNumber, dayName: dayName,
                exerciseIndex: exerciseIndex, setIndex: setIndex
              )
            } label: {
              Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Delete Set \(setIndex + 1)")
          }
        }
        HStack(spacing: 12) {
          Text("Reps")
            .font(.subheadline)
          TextField(
            "Reps",
            value: Binding(
              get: { currentReps },
              set: { newValue in
                model.updateSet(
                  planID: planID, weekNumber: weekNumber, dayName: dayName,
                  exerciseIndex: exerciseIndex, setIndex: setIndex,
                  load: set.load, reps: max(1, newValue)
                )
              }
            ),
            format: .number
          )
          .keyboardType(.numberPad)
          .multilineTextAlignment(.trailing)
          .frame(width: 52)
          Spacer()
          if isBodyweight {
            Text("Bodyweight")
              .font(.subheadline)
              .foregroundStyle(.secondary)
          } else {
            Text("% of 1RM")
              .font(.subheadline)
            TextField(
              "% of 1RM",
              value: Binding(
                get: { percent },
                set: { newValue in
                  if plan.references[exercise.lift] == nil {
                    model.setReference(planID: planID, lift: exercise.lift, kg: 100)
                  }
                  model.updateSet(
                    planID: planID, weekNumber: weekNumber, dayName: dayName,
                    exerciseIndex: exerciseIndex, setIndex: setIndex,
                    load: .percentOfReference(lift: exercise.lift, percent: max(0, newValue)),
                    reps: currentReps
                  )
                }
              ),
              format: .number.precision(.fractionLength(0...1))
            )
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .frame(width: 60)
            Text("%")
              .foregroundStyle(.secondary)
          }
        }
        if !isBodyweight {
          if let resolvedKg {
            Text("= \(ShellFormatting.numberText(resolvedKg)) kg")
              .font(.caption)
              .foregroundStyle(.secondary)
              .monospacedDigit()
          } else {
            Text("Set a 1RM above to store this load as % of 1RM.")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
      }
      .padding(.vertical, 2)
    }

    private func fixedValue(_ prescription: IntPrescription, fallback: Int) -> Int {
      switch prescription {
      case .fixed(let value):
        return value
      case .range(let range):
        return range.selected ?? range.upper
      }
    }

    private func weightStepOptions(current: Double) -> [Double] {
      var options = [0.5, 1.0, 1.25, 2.0, 2.5, 5.0]
      if !options.contains(where: { abs($0 - current) < 0.0001 }) {
        options.append(current)
      }
      return options.sorted()
    }
  }
#endif
