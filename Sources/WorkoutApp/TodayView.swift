import Foundation

#if canImport(SwiftUI)
  import SwiftUI
  import WorkoutCore
  import WorkoutStore

  struct TodayView: View {
    @ObservedObject var model: AppShellModel
    @State private var activeSession: ActiveSession?
    @State private var showingNewPlan = false

    var body: some View {
      NavigationStack {
        Group {
          if let stored = model.activePlan {
            if let context = model.currentContext(for: stored) {
              todayList(stored: stored, week: context.week, day: context.day)
            } else {
              ContentUnavailableView(
                "No training day yet",
                systemImage: "calendar.badge.plus",
                description: Text("Add a day in Plan to start training.")
              )
            }
          } else {
            emptyState
          }
        }
        .navigationTitle("Today")
        .toolbar {
          ToolbarItem(placement: .topBarTrailing) {
            NavigationLink {
              SettingsView(model: model)
            } label: {
              Image(systemName: "gearshape")
            }
            .accessibilityLabel("Settings")
          }
        }
        .sheet(isPresented: $showingNewPlan) {
          NewPlanSheet(model: model)
        }
        .fullScreenCover(item: $activeSession) { session in
          CurrentSessionView(model: model, session: session)
        }
      }
    }

    private var emptyState: some View {
      VStack(spacing: 14) {
        Image(systemName: "figure.strengthtraining.traditional")
          .font(.system(size: 44))
          .foregroundStyle(.secondary)
        Text("No active plan")
          .font(.headline)
        Text("Create a plan to start training.")
          .font(.subheadline)
          .foregroundStyle(.secondary)
        Button("Add Plan") {
          showingNewPlan = true
        }
        .buttonStyle(.borderedProminent)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func startButton(
      stored: StoredPlan, week: PlanWeek, day: TrainingDay, subtle: Bool
    ) -> some View {
      Button {
        if let session = model.startSession(
          for: stored, weekNumber: week.number, dayName: day.name
        ) {
          activeSession = session
        }
      } label: {
        HStack(spacing: 8) {
          Image(systemName: "play.fill")
          Text(subtle ? "Start another session" : "Start session")
            .fontWeight(subtle ? .regular : .semibold)
        }
        .frame(maxWidth: .infinity)
      }
    }

    private func todayList(stored: StoredPlan, week: PlanWeek, day: TrainingDay) -> some View {
      let completedToday = model.activeLogs.last { log in
        guard let completedAt = log.completedAt else { return false }
        return Calendar.current.isDateInToday(completedAt)
      }
      return List {
        Section {
          VStack(alignment: .leading, spacing: 2) {
            Text(stored.plan.name)
              .font(.headline)
            Text(
              "\(ShellFormatting.blockDisplayName(week.block)) · Week \(week.number) · \(day.name)"
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
          }
          .padding(.vertical, 2)
        } header: {
          Text("Current Plan")
        }

        Section("Exercises") {
          ForEach(Array(day.exercises.enumerated()), id: \.offset) { _, exercise in
            VStack(alignment: .leading, spacing: 2) {
              Text(exercise.lift)
                .font(.body)
              Text(ShellFormatting.exerciseSummary(exercise, references: stored.plan.references))
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
          }
        }

        if let completedToday {
          Section {
            HStack(spacing: 12) {
              Image(systemName: "checkmark.circle.fill")
                .font(.title2)
                .foregroundStyle(.green)
              VStack(alignment: .leading, spacing: 2) {
                Text("Session completed today")
                  .font(.headline)
                Text(
                  "\(completedToday.dayName) · \(ShellFormatting.timeText(completedToday.completedAt ?? completedToday.startedAt)) · \(ShellFormatting.logSetCount(completedToday)) sets"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
              }
            }
            .padding(.vertical, 2)
          }
        }

        Section {
          if completedToday == nil {
            startButton(stored: stored, week: week, day: day, subtle: false)
              .buttonStyle(.borderedProminent)
              .controlSize(.large)
              .foregroundStyle(Color.white)
              .disabled(day.exercises.isEmpty)
              .listRowBackground(Color.clear)
              .listRowInsets(EdgeInsets())
          } else {
            startButton(stored: stored, week: week, day: day, subtle: true)
              .buttonStyle(.bordered)
              .controlSize(.regular)
              .foregroundStyle(Color.secondary)
              .disabled(day.exercises.isEmpty)
              .listRowBackground(Color.clear)
              .listRowInsets(EdgeInsets())
          }
        }
      }
    }
  }

  // MARK: - Current Session

  struct CurrentSessionView: View {
    @ObservedObject var model: AppShellModel
    let session: ActiveSession

    @Environment(\.dismiss) private var dismiss
    @State private var exerciseIndex = 0
    @State private var setIndex = 0
    @State private var weight = 0.0
    @State private var reps = 0
    @State private var restTimer: RestTimerState?
    @State private var supersetIndices: Set<Int> = []
    @State private var showingSuperset = false
    @State private var completedAll = false
    @FocusState private var focusedField: SessionField?

    private enum SessionField {
      case weight
      case reps
    }

    init(model: AppShellModel, session: ActiveSession) {
      self.model = model
      self.session = session
      if let firstExercise = session.log.exercises.first,
        let firstSet = firstExercise.sets.first
      {
        _weight = State(initialValue: firstSet.actualKg ?? firstSet.targetKg)
        _reps = State(initialValue: firstSet.actualReps ?? firstSet.targetReps)
      }
    }

    private var currentExercise: ExerciseLog? {
      guard session.log.exercises.indices.contains(exerciseIndex) else { return nil }
      return session.log.exercises[exerciseIndex]
    }

    private var currentSet: SetLog? {
      guard let exercise = currentExercise, exercise.sets.indices.contains(setIndex) else {
        return nil
      }
      return exercise.sets[setIndex]
    }

    private var nextRestText: String {
      guard !completedAll, let exercise = currentExercise else { return "Session complete" }
      return "Next: Set \(setIndex + 1) of \(exercise.sets.count)\n\(exercise.lift)"
    }

    var body: some View {
      NavigationStack {
        ScrollView {
          VStack(spacing: 20) {
            restHero
            if let exercise = currentExercise {
              exerciseHeader(exercise)
              steppers
              completeButton
              if model.supersetsAllowed(for: session.planID) {
                Button {
                  showingSuperset = true
                } label: {
                  Label("Add to Superset", systemImage: "link")
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
              }
            } else {
              ContentUnavailableView(
                "No exercises",
                systemImage: "dumbbell",
                description: Text("This training day has no exercises to log.")
              )
            }
          }
          .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Current Session")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .topBarLeading) {
            Button("End", role: .destructive) { dismiss() }
          }
          ToolbarItem(placement: .topBarTrailing) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
              Text(
                ShellFormatting.elapsedText(
                  seconds: context.date.timeIntervalSince(session.log.startedAt)
                )
              )
              .monospacedDigit()
              .foregroundStyle(.secondary)
            }
          }
          ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") { focusedField = nil }
          }
        }
        .sheet(isPresented: $showingSuperset) {
          supersetSheet
        }
      }
    }

    private var restHero: some View {
      RestRingView(
        timer: restTimer,
        nextText: nextRestText,
        idleTitle: completedAll ? "Session complete" : "Ready"
      ) {
        restTimer = nil
      }
    }

    private var weightStepKg: Double {
      currentExercise?.weightStepKg ?? 0.5
    }

    private func exerciseHeader(_ exercise: ExerciseLog) -> some View {
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: 2) {
          Text(exercise.lift)
            .font(.title3.weight(.semibold))
          Text(
            "Exercise \(exerciseIndex + 1) of \(session.log.exercises.count) · Set \(min(setIndex + 1, max(1, exercise.sets.count))) of \(exercise.sets.count)"
          )
          .font(.subheadline)
          .foregroundStyle(.secondary)
        }
        Spacer()
        if supersetIndices.contains(exerciseIndex) {
          Image(systemName: "link")
            .foregroundStyle(.tint)
            .accessibilityLabel("In a superset")
        }
        HStack(spacing: 6) {
          ForEach(0..<exercise.sets.count, id: \.self) { index in
            Circle()
              .fill(dotColor(index, total: exercise.sets.count))
              .frame(width: 8, height: 8)
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func dotColor(_ index: Int, total: Int) -> Color {
      if completedAll || index < setIndex { return .green }
      if index == setIndex { return .orange.opacity(0.55) }
      return Color(.systemGray4)
    }

    private var steppers: some View {
      HStack(spacing: 12) {
        stepperTile(title: "Weight", unit: "kg") {
          TextField(
            "Weight",
            value: Binding(
              get: { weight },
              set: { weight = max(0, $0) }
            ),
            format: .number.precision(.fractionLength(0...2))
          )
          .keyboardType(.decimalPad)
          .multilineTextAlignment(.trailing)
          .font(.system(size: 34, weight: .bold, design: .rounded))
          .monospacedDigit()
          .frame(width: 78)
          .focused($focusedField, equals: .weight)
          .accessibilityLabel("Weight in kilograms")
          .onChange(of: weight) { _, newValue in
            if newValue < 0 { weight = 0 }
          }
        } decrement: {
          weight = max(0, LoadResolution.roundToStep(weight - weightStepKg, stepKg: weightStepKg))
        } increment: {
          weight = LoadResolution.roundToStep(weight + weightStepKg, stepKg: weightStepKg)
        }
        stepperTile(title: "Reps", unit: "") {
          TextField(
            "Reps",
            value: Binding(
              get: { reps },
              set: { reps = max(1, $0) }
            ),
            format: .number
          )
          .keyboardType(.numberPad)
          .multilineTextAlignment(.trailing)
          .font(.system(size: 34, weight: .bold, design: .rounded))
          .monospacedDigit()
          .frame(width: 56)
          .focused($focusedField, equals: .reps)
          .accessibilityLabel("Reps")
        } decrement: {
          reps = max(1, reps - 1)
        } increment: {
          reps += 1
        }
      }
    }

    private func stepperTile<Value: View>(
      title: String, unit: String, @ViewBuilder value: () -> Value,
      decrement: @escaping () -> Void, increment: @escaping () -> Void
    ) -> some View {
      VStack(spacing: 10) {
        Text(title)
          .font(.caption)
          .foregroundStyle(.secondary)
        HStack(alignment: .firstTextBaseline, spacing: 2) {
          value()
          if !unit.isEmpty {
            Text(unit)
              .font(.subheadline)
              .foregroundStyle(.secondary)
          }
        }
        HStack(spacing: 18) {
          roundControl(systemName: "minus", action: decrement)
          roundControl(systemName: "plus", action: increment)
        }
      }
      .frame(maxWidth: .infinity)
      .padding(.vertical, 16)
      .background(
        Color(.secondarySystemGroupedBackground),
        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
      )
    }

    private func roundControl(systemName: String, action: @escaping () -> Void) -> some View {
      Button(action: action) {
        Image(systemName: systemName)
          .font(.body.weight(.semibold))
          .frame(width: 44, height: 44)
          .background(Color(.tertiarySystemGroupedBackground), in: Circle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(systemName == "plus" ? "Increase" : "Decrease")
    }

    private var completeButton: some View {
      Button {
        completeSet()
      } label: {
        Label(completedAll ? "Finish Session" : "Complete Set", systemImage: "checkmark")
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.large)
      .disabled(!completedAll && currentSet == nil)
    }

    private func completeSet() {
      focusedField = nil
      if completedAll {
        dismiss()
        return
      }
      guard let exercise = currentExercise, let set = currentSet else { return }
      let hasNextSet = setIndex + 1 < exercise.sets.count
      let hasNextExercise = exerciseIndex + 1 < session.log.exercises.count
      model.updateSessionSet(
        id: session.id, exerciseIndex: exerciseIndex, setIndex: setIndex,
        weightKg: weight, reps: reps
      )
      if hasNextSet || hasNextExercise {
        if set.targetRestSeconds > 0,
          let timer = try? RestTimerState(
            durationSeconds: Double(set.targetRestSeconds),
            startTimestamp: Date().timeIntervalSinceReferenceDate
          )
        {
          restTimer = timer
        }
      } else {
        restTimer = nil
      }
      if hasNextSet {
        setIndex += 1
        let next = exercise.sets[setIndex]
        weight = next.actualKg ?? next.targetKg
        reps = next.actualReps ?? next.targetReps
      } else if hasNextExercise {
        exerciseIndex += 1
        setIndex = 0
        let nextExercise = session.log.exercises[exerciseIndex]
        if let next = nextExercise.sets.first {
          weight = next.actualKg ?? next.targetKg
          reps = next.actualReps ?? next.targetReps
        }
      } else {
        completedAll = true
        model.completeSession(id: session.id)
      }
    }

    private func supersetRowSubtitle(_ exercise: ExerciseLog) -> String {
      let count = exercise.sets.count
      let setWord = count == 1 ? "set" : "sets"
      let reps = ShellFormatting.repsText(exercise.sets)
      return "\(count) \(setWord) · \(reps)"
    }

    private var supersetSheet: some View {
      NavigationStack {
        List {
          Section("With \(currentExercise?.lift ?? "Exercise")") {
            ForEach(Array(session.log.exercises.enumerated()), id: \.offset) { index, exercise in
              if index != exerciseIndex {
                Button {
                  if supersetIndices.contains(index) {
                    supersetIndices.remove(index)
                  } else {
                    supersetIndices.insert(index)
                  }
                } label: {
                  HStack {
                    VStack(alignment: .leading, spacing: 2) {
                      Text(exercise.lift)
                       .foregroundStyle(.primary)
                      Text(supersetRowSubtitle(exercise))
                        .font(.caption)
                      .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(
                      systemName: supersetIndices.contains(index)
                        ? "checkmark.circle.fill" : "plus.circle"
                    )
                    .font(.title3)
                  }
                }
              }
            }
          }
        }
        .navigationTitle("Add to Superset")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .topBarTrailing) {
            Button("Done") { showingSuperset = false }
          }
        }
      }
      .presentationDetents([.medium])
    }
  }

  struct RestRingView: View {
    let timer: RestTimerState?
    let nextText: String
    var idleTitle: String = "Ready"
    let onSkip: () -> Void

    var body: some View {
      TimelineView(.periodic(from: .now, by: 0.5)) { context in
        RestRingContent(
          timer: timer,
          now: context.date.timeIntervalSinceReferenceDate,
          nextText: nextText,
          idleTitle: idleTitle,
          onSkip: onSkip
        )
      }
    }
  }

  private struct RestRingContent: View {
    let timer: RestTimerState?
    let now: Double
    let nextText: String
    let idleTitle: String
    let onSkip: () -> Void

    private var snapshot: TimerSnapshot? {
      timer?.snapshot(at: now)
    }

    private var remaining: Double {
      snapshot?.remainingSeconds ?? 0
    }

    private var progress: Double {
      guard let timer else { return 0 }
      // Depletes downward like Apple's timer: full ring at start, empty at end.
      return min(1, max(0, remaining / timer.durationSeconds))
    }

    private var isActive: Bool {
      guard let snapshot else { return false }
      return !snapshot.isFinished
    }

    private var ringTitle: String {
      guard let timer else { return idleTitle }
      if timer.snapshot(at: now).isFinished { return "Rest complete" }
      return "Rest"
    }

    var body: some View {
      HStack(spacing: 20) {
        ZStack {
          Circle()
            .stroke(Color(.systemGray5), lineWidth: 10)
          Circle()
            .trim(from: 0, to: progress)
            .stroke(Color.orange, style: StrokeStyle(lineWidth: 10, lineCap: .round))
            .rotationEffect(.degrees(-90))
          Text(ShellFormatting.elapsedText(seconds: remaining))
            .font(.title2.weight(.bold))
            .monospacedDigit()
        }
        .frame(width: 112, height: 112)

        VStack(alignment: .leading, spacing: 6) {
          Text(ringTitle)
            .font(.title3.weight(.semibold))
          Text(nextText)
            .font(.subheadline)
            .foregroundStyle(.secondary)
          if isActive {
            Button("Skip", action: onSkip)
              .buttonStyle(.bordered)
              .controlSize(.small)
          }
        }
        Spacer(minLength: 0)
      }
      .padding(18)
      .background(
        Color(.secondarySystemGroupedBackground),
        in: RoundedRectangle(cornerRadius: 18, style: .continuous)
      )
    }
  }
#endif
