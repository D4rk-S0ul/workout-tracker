import Foundation

#if canImport(SwiftUI)
  import SwiftUI
  import WorkoutCore
  import WorkoutStore

  struct TodayView: View {
    @ObservedObject var model: AppShellModel
    @State private var activeSession: ActiveSession?
    @State private var showingNewPlan = false
    @State private var newPlanName = ""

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
        .alert("New Plan", isPresented: $showingNewPlan) {
          TextField("Plan name", text: $newPlanName)
          Button("Create") {
            model.createPlan(named: newPlanName)
            newPlanName = ""
          }
          Button("Cancel", role: .cancel) { newPlanName = "" }
        } message: {
          Text("Name the plan to create it.")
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
          newPlanName = ""
          showingNewPlan = true
        }
        .buttonStyle(.borderedProminent)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func todayList(stored: StoredPlan, week: PlanWeek, day: TrainingDay) -> some View {
      List {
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
        }

        Section {
          Button {
            if let session = model.startSession(
              for: stored, weekNumber: week.number, dayName: day.name
            ) {
              activeSession = session
            }
          } label: {
            Label("Start session", systemImage: "play.fill")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.borderedProminent)
          .controlSize(.large)
          .disabled(day.exercises.isEmpty)
          .listRowBackground(Color.clear)
          .listRowInsets(EdgeInsets())
        }

        Section("Exercises") {
          ForEach(Array(day.exercises.enumerated()), id: \.offset) { _, exercise in
            VStack(alignment: .leading, spacing: 2) {
              Text(exercise.lift)
                .font(.body)
              Text(ShellFormatting.exerciseSummary(exercise))
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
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

    init(model: AppShellModel, session: ActiveSession) {
      self.model = model
      self.session = session
      if let firstExercise = session.log.exercises.first,
        let firstSet = firstExercise.sets.first
      {
        _weight = State(initialValue: firstSet.targetKg)
        _reps = State(initialValue: firstSet.targetReps)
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
        }
        .sheet(isPresented: $showingSuperset) {
          supersetSheet
        }
      }
    }

    private var restHero: some View {
      RestRingView(timer: restTimer, nextText: nextRestText) {
        restTimer = nil
      }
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
      if completedAll || index < setIndex { return .accentColor }
      if index == setIndex { return .accentColor.opacity(0.55) }
      return Color(.systemGray4)
    }

    private var steppers: some View {
      HStack(spacing: 12) {
        stepperTile(title: "Weight", value: ShellFormatting.numberText(weight), unit: "kg") {
          weight = max(0, weight - 2.5)
        } increment: {
          weight += 2.5
        }
        stepperTile(title: "Reps", value: "\(reps)", unit: "") {
          reps = max(0, reps - 1)
        } increment: {
          reps += 1
        }
      }
    }

    private func stepperTile(
      title: String, value: String, unit: String, decrement: @escaping () -> Void,
      increment: @escaping () -> Void
    ) -> some View {
      VStack(spacing: 10) {
        Text(title)
          .font(.caption)
          .foregroundStyle(.secondary)
        HStack(alignment: .firstTextBaseline, spacing: 4) {
          Text(value)
            .font(.system(size: 34, weight: .bold, design: .rounded))
            .monospacedDigit()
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
      if completedAll {
        dismiss()
        return
      }
      guard let exercise = currentExercise, let set = currentSet else { return }
      if set.targetRestSeconds > 0,
        let timer = try? RestTimerState(
          durationSeconds: Double(set.targetRestSeconds),
          startTimestamp: Date().timeIntervalSinceReferenceDate
        )
      {
        restTimer = timer
      }
      if setIndex + 1 < exercise.sets.count {
        setIndex += 1
        let next = exercise.sets[setIndex]
        weight = next.targetKg
        reps = next.targetReps
      } else if exerciseIndex + 1 < session.log.exercises.count {
        exerciseIndex += 1
        setIndex = 0
        let nextExercise = session.log.exercises[exerciseIndex]
        if let next = nextExercise.sets.first {
          weight = next.targetKg
          reps = next.targetReps
        }
      } else {
        completedAll = true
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
    let onSkip: () -> Void

    var body: some View {
      TimelineView(.periodic(from: .now, by: 0.5)) { context in
        RestRingContent(
          timer: timer,
          now: context.date.timeIntervalSinceReferenceDate,
          nextText: nextText,
          onSkip: onSkip
        )
      }
    }
  }

  private struct RestRingContent: View {
    let timer: RestTimerState?
    let now: Double
    let nextText: String
    let onSkip: () -> Void

    private var snapshot: TimerSnapshot? {
      timer?.snapshot(at: now)
    }

    private var remaining: Double {
      snapshot?.remainingSeconds ?? 0
    }

    private var progress: Double {
      guard let timer else { return 0 }
      let start = timer.endTimestamp - timer.durationSeconds
      let elapsed = now - start
      return min(1, max(0, elapsed / timer.durationSeconds))
    }

    private var isActive: Bool {
      guard let snapshot else { return false }
      return !snapshot.isFinished
    }

    var body: some View {
      HStack(spacing: 20) {
        ZStack {
          Circle()
            .stroke(Color(.systemGray5), lineWidth: 10)
          Circle()
            .trim(from: 0, to: progress)
            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 10, lineCap: .round))
            .rotationEffect(.degrees(-90))
          Text(ShellFormatting.elapsedText(seconds: remaining))
            .font(.title2.weight(.bold))
            .monospacedDigit()
        }
        .frame(width: 112, height: 112)

        VStack(alignment: .leading, spacing: 6) {
          Text("Rest")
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
