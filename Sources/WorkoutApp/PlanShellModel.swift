import Foundation

#if canImport(SwiftUI)
  import GRDB
  import WorkoutCore
  import WorkoutStore

  /// Observable shell state for the plan list (AGENTS.md: GRDB + ObservableObject
  /// remain the chosen stack; @Observable macros are unverified in this toolchain).
  /// Database reads happen off the main thread (spec §7.2).
  @MainActor
  final class PlanShellModel: ObservableObject {
    @Published private(set) var plans: [StoredPlan] = []
    @Published var storeError: String?
    @Published private(set) var isLoadingPlans = false

    private let planRepository: GRDBPlanRepository?

    init() {
      do {
        let support = FileManager.default.urls(
          for: .applicationSupportDirectory, in: .userDomainMask
        )[0]
        let database = try DatabaseQueue(
          path: support.appendingPathComponent("workouttracker.sqlite").path
        )
        let store = WorkoutStore(writer: database)
        try store.runMigrations()
        planRepository = GRDBPlanRepository(writer: store.writer)
      } catch {
        planRepository = nil
        storeError = "Could not open the local database: \(error)"
      }
    }

    /// Loads stored plans off the main thread and republishes them sorted by name.
    func refreshPlans() {
      guard let planRepository else { return }
      isLoadingPlans = true
      Task.detached { [planRepository] in
        do {
          let stored = try planRepository.list()
          let sorted = stored.sorted {
            $0.plan.name.localizedCaseInsensitiveCompare($1.plan.name) == .orderedAscending
          }
          await MainActor.run {
            self.plans = sorted
            self.isLoadingPlans = false
          }
        } catch {
          await MainActor.run {
            self.storeError = "Could not load plans: \(error)"
            self.isLoadingPlans = false
          }
        }
      }
    }

    /// Creates a starter-skeleton plan and refreshes the list (user decision
    /// 2026-12-29: name + skeleton — one block/week/day/exercise to navigate).
    func createPlan(named rawName: String) {
      guard let planRepository else { return }
      let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !name.isEmpty else { return }
      do {
        try planRepository.save(Self.starterSkeleton(named: name), id: UUID())
        refreshPlans()
      } catch {
        storeError = "Could not save the plan: \(error)"
      }
    }

    static func starterSkeleton(named name: String) -> Plan {
      Plan(
        name: name,
        weeks: [
          PlanWeek(
            number: 1,
            block: "Block 1",
            days: [
              TrainingDay(
                name: "Day 1",
                exercises: [
                  Exercise(
                    lift: "Back Squat",
                    sets: [
                      SetPrescription(load: .absoluteKg(60), reps: 5, restSeconds: 180),
                      SetPrescription(load: .absoluteKg(65), reps: 5, restSeconds: 180),
                      SetPrescription(load: .absoluteKg(70), reps: 5, restSeconds: 180),
                    ]
                  )
                ]
              )
            ]
          )
        ]
      )
    }
  }
#endif