import Foundation

#if canImport(SwiftUI)
  import SwiftUI
  import WorkoutCore
  import WorkoutStore

  enum AppTab: Hashable {
    case today
    case log
    case plan
  }

  struct SupersetLink: Codable, Hashable {
    let weekNumber: Int
    let dayName: String
    let firstLift: String
    let secondLift: String
  }

  struct ActiveSession: Identifiable {
    let id: UUID
    let planID: UUID
    let log: SessionLog
  }

  /// App-shell state: active plan lifecycle, plan/log repositories, adjustment
  /// settings, and the local shell preferences (single active plan, archived
  /// plans, per-plan superset options). GRDB stays behind repositories and
  /// database work runs off the main thread (spec §7.2).
  @MainActor
  final class AppShellModel: ObservableObject {
    @Published var selectedTab: AppTab = .today
    @Published private(set) var plans: [StoredPlan] = []
    @Published private(set) var logs: [SessionLog] = []
    @Published private(set) var settings = AdjustmentSettings()
    @Published private(set) var activePlanID: UUID?
    @Published private(set) var archivedPlanIDs: Set<UUID> = []
    @Published private(set) var supersetsAllowedByPlan: [UUID: Bool] = [:]
    @Published private(set) var supersetLinksByPlan: [UUID: [SupersetLink]] = [:]
    @Published var storeError: String?
    @Published var alertMessage: String?
    @Published private(set) var isLoading = false

    private let planRepository: GRDBPlanRepository?
    private let logRepository: GRDBSessionLogRepository?
    private let settingsRepository: GRDBSettingsRepository?
    private let defaults: UserDefaults
    private var planSaveChain: Task<Void, Never>?
    private var logSaveChain: Task<Void, Never>?
    private var settingsSaveChain: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
      self.defaults = defaults
      do {
        let support = FileManager.default.urls(
          for: .applicationSupportDirectory, in: .userDomainMask
        )[0]
        let store = try WorkoutStore.openLocalStore(in: support)
        planRepository = GRDBPlanRepository(writer: store.writer)
        logRepository = GRDBSessionLogRepository(writer: store.writer)
        settingsRepository = GRDBSettingsRepository(writer: store.writer)
      } catch {
        planRepository = nil
        logRepository = nil
        settingsRepository = nil
        storeError = "Could not open the local database: \(error)"
      }
      loadPreferences()
    }

    // MARK: - Derived state

    var activePlan: StoredPlan? {
      guard let activePlanID else { return nil }
      return plans.first { $0.id == activePlanID }
    }

    var archivedPlans: [StoredPlan] {
      plans.filter { archivedPlanIDs.contains($0.id) }
        .sorted { $0.plan.name.localizedCaseInsensitiveCompare($1.plan.name) == .orderedAscending }
    }

    /// Logged sessions for the active plan, oldest first so the latest is at the bottom.
    var activeLogs: [SessionLog] {
      guard let activePlanID else { return [] }
      return logs
        .filter { $0.planID == activePlanID }
        .sorted { $0.startedAt < $1.startedAt }
    }

    func logs(forPlan planID: UUID) -> [SessionLog] {
      logs.filter { $0.planID == planID }.sorted { $0.startedAt < $1.startedAt }
    }

    func currentContext(for stored: StoredPlan) -> (week: PlanWeek, day: TrainingDay)? {
      PlanEditing.nextDay(after: activeLogs.last(where: { $0.planID == stored.id }), in: stored.plan)
    }

    func supersetsAllowed(for planID: UUID) -> Bool {
      supersetsAllowedByPlan[planID] ?? true
    }

    func isExerciseInSuperset(planID: UUID, weekNumber: Int, dayName: String, lift: String) -> Bool {
      let links = supersetLinksByPlan[planID] ?? []
      return links.contains {
        $0.weekNumber == weekNumber && $0.dayName == dayName
          && ($0.firstLift == lift || $0.secondLift == lift)
      }
    }

    func hasSupersetLink(
      planID: UUID, weekNumber: Int, dayName: String, firstLift: String, secondLift: String
    ) -> Bool {
      let links = supersetLinksByPlan[planID] ?? []
      return links.contains {
        $0.weekNumber == weekNumber && $0.dayName == dayName
          && $0.firstLift == firstLift && $0.secondLift == secondLift
      }
    }

    // MARK: - Loading

    func refreshAll() {
      guard let planRepository, let logRepository, let settingsRepository else { return }
      isLoading = true
      Task.detached(priority: .userInitiated) { [planRepository, logRepository, settingsRepository] in
        do {
          let storedPlans = try planRepository.list()
          let storedLogs = try logRepository.list()
          let storedSettings = try settingsRepository.load()
          await MainActor.run {
            self.plans = storedPlans.sorted {
              $0.plan.name.localizedCaseInsensitiveCompare($1.plan.name) == .orderedAscending
            }
            self.logs = storedLogs
            self.settings = storedSettings
            self.isLoading = false
            self.reconcilePlanLifecycle()
          }
        } catch {
          await MainActor.run {
            self.storeError = "Could not load local data: \(error)"
            self.isLoading = false
          }
        }
      }
    }

    private func reconcilePlanLifecycle() {
      let ids = Set(plans.map(\.id))
      archivedPlanIDs = archivedPlanIDs.intersection(ids)
      if let active = activePlanID, !ids.contains(active) || archivedPlanIDs.contains(active) {
        activePlanID = nil
      }
      if activePlanID == nil {
        activePlanID = plans.first { !archivedPlanIDs.contains($0.id) }?.id
      }
      if let active = activePlanID {
        for stored in plans where stored.id != active && !archivedPlanIDs.contains(stored.id) {
          archivedPlanIDs.insert(stored.id)
        }
      }
      supersetsAllowedByPlan = supersetsAllowedByPlan.filter { ids.contains($0.key) }
      supersetLinksByPlan = supersetLinksByPlan.filter { ids.contains($0.key) }
      persistPreferences()
    }

    // MARK: - Plan lifecycle

    func createPlan(named rawName: String) {
      createPlan(
        named: rawName, exercises: [], blocks: 1, weeksPerBlock: 4, daysPerWeek: 1)
    }

    func createPlan(
      named rawName: String,
      exercises: [String],
      blocks: Int,
      weeksPerBlock: Int,
      daysPerWeek: Int
    ) {
      let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !name.isEmpty else { return }
      let plan = PlanEditing.makePlan(
        named: name,
        exercises: exercises,
        blocks: blocks,
        weeksPerBlock: weeksPerBlock,
        daysPerWeek: daysPerWeek
      )
      let id = UUID()
      if let old = activePlanID { archivedPlanIDs.insert(old) }
      activePlanID = id
      archivedPlanIDs.remove(id)
      supersetsAllowedByPlan[id] = true
      var updated = plans
      updated.append(StoredPlan(id: id, plan: plan))
      plans = sortedPlans(updated)
      persistPreferences()
      persistPlan(plan, id: id)
    }

    func renamePlan(id: UUID, to name: String) {
      updatePlan(id: id) { PlanEditing.renamePlan(&$0, to: name) }
    }

    func archiveActivePlan() {
      guard let activePlanID else { return }
      archivedPlanIDs.insert(activePlanID)
      self.activePlanID = nil
      persistPreferences()
    }

    func makeActive(id: UUID) {
      guard plans.contains(where: { $0.id == id }) else { return }
      if let old = activePlanID, old != id { archivedPlanIDs.insert(old) }
      archivedPlanIDs.remove(id)
      activePlanID = id
      persistPreferences()
    }

    func useAsBase(id: UUID) {
      guard let source = plans.first(where: { $0.id == id }) else { return }
      let copyID = UUID()
      var copy = source.plan
      copy.name = "\(source.plan.name) Copy"
      if let old = activePlanID { archivedPlanIDs.insert(old) }
      activePlanID = copyID
      archivedPlanIDs.remove(copyID)
      supersetsAllowedByPlan[copyID] = supersetsAllowed(for: id)
      var updated = plans
      updated.append(StoredPlan(id: copyID, plan: copy))
      plans = sortedPlans(updated)
      persistPreferences()
      persistPlan(copy, id: copyID)
    }

    func deletePlan(id: UUID) {
      guard plans.contains(where: { $0.id == id }) else { return }
      let logIDs = logs.filter { $0.planID == id }.map(\.id)
      plans = plans.filter { $0.id != id }
      logs = logs.filter { $0.planID != id }
      archivedPlanIDs.remove(id)
      supersetsAllowedByPlan.removeValue(forKey: id)
      supersetLinksByPlan.removeValue(forKey: id)
      if activePlanID == id { activePlanID = nil }
      persistPreferences()
      guard let planRepository, let logRepository else { return }
      let previous = planSaveChain
      planSaveChain = Task { [weak self] in
        _ = await previous?.value
        let message = await Task.detached(priority: .utility) {
          do {
            for logID in logIDs { try logRepository.delete(id: logID) }
            try planRepository.delete(id: id)
            return nil as String?
          } catch {
            return "Could not delete the plan: \(error)"
          }
        }.value
        if let message { self?.alertMessage = message }
      }
    }

    // MARK: - Plan editing

    @discardableResult
    func updatePlan(id: UUID, _ mutate: (inout Plan) -> Void) -> Plan? {
      guard let index = plans.firstIndex(where: { $0.id == id }) else { return nil }
      var plan = plans[index].plan
      mutate(&plan)
      var updated = plans
      updated[index] = StoredPlan(id: id, plan: plan)
      plans = updated
      persistPlan(plan, id: id)
      return plan
    }

    @discardableResult
    func addWeek(toPlanID planID: UUID, blockIndex: Int) -> Plan? {
      updatePlan(id: planID) { PlanEditing.addWeek(to: &$0, blockIndex: blockIndex) }
    }

    @discardableResult
    func addBlock(toPlanID planID: UUID, named name: String) -> Plan? {
      updatePlan(id: planID) { PlanEditing.addBlock(to: &$0, named: name) }
    }

    func addDay(planID: UUID, weekNumber: Int) {
      updatePlan(id: planID) { plan in
        guard let index = plan.weeks.firstIndex(where: { $0.number == weekNumber }) else { return }
        PlanEditing.addDay(to: &plan.weeks[index])
      }
    }

    func addExercise(planID: UUID, weekNumber: Int, dayName: String) {
      updatePlan(id: planID) { plan in
        guard let weekIndex = plan.weeks.firstIndex(where: { $0.number == weekNumber }),
          let dayIndex = plan.weeks[weekIndex].days.firstIndex(where: { $0.name == dayName })
        else { return }
        PlanEditing.addExercise(to: &plan.weeks[weekIndex].days[dayIndex])
      }
    }

    func addSet(planID: UUID, weekNumber: Int, dayName: String, exerciseIndex: Int) {
      updatePlan(id: planID) { plan in
        guard let weekIndex = plan.weeks.firstIndex(where: { $0.number == weekNumber }),
          let dayIndex = plan.weeks[weekIndex].days.firstIndex(where: { $0.name == dayName }),
          plan.weeks[weekIndex].days[dayIndex].exercises.indices.contains(exerciseIndex)
        else { return }
        PlanEditing.addSet(to: &plan.weeks[weekIndex].days[dayIndex].exercises[exerciseIndex])
      }
    }

    func updateSet(
      planID: UUID, weekNumber: Int, dayName: String, exerciseIndex: Int, setIndex: Int,
      load: LoadBasis, reps: Int
    ) {
      updatePlan(id: planID) { plan in
        guard let weekIndex = plan.weeks.firstIndex(where: { $0.number == weekNumber }),
          let dayIndex = plan.weeks[weekIndex].days.firstIndex(where: { $0.name == dayName }),
          plan.weeks[weekIndex].days[dayIndex].exercises.indices.contains(exerciseIndex)
        else { return }
        PlanEditing.updateSet(
          in: &plan.weeks[weekIndex].days[dayIndex].exercises[exerciseIndex],
          at: setIndex, load: load, reps: reps
        )
      }
    }

    func setExerciseRest(
      planID: UUID, weekNumber: Int, dayName: String, exerciseIndex: Int, seconds: Int
    ) {
      updatePlan(id: planID) { plan in
        guard let weekIndex = plan.weeks.firstIndex(where: { $0.number == weekNumber }),
          let dayIndex = plan.weeks[weekIndex].days.firstIndex(where: { $0.name == dayName }),
          plan.weeks[weekIndex].days[dayIndex].exercises.indices.contains(exerciseIndex)
        else { return }
        PlanEditing.setRest(
          seconds: seconds,
          in: &plan.weeks[weekIndex].days[dayIndex].exercises[exerciseIndex]
        )
      }
    }

    func setExerciseWeightStep(
      planID: UUID, weekNumber: Int, dayName: String, exerciseIndex: Int, kg: Double
    ) {
      updatePlan(id: planID) { plan in
        guard let weekIndex = plan.weeks.firstIndex(where: { $0.number == weekNumber }),
          let dayIndex = plan.weeks[weekIndex].days.firstIndex(where: { $0.name == dayName }),
          plan.weeks[weekIndex].days[dayIndex].exercises.indices.contains(exerciseIndex)
        else { return }
        PlanEditing.setWeightStep(
          kg: kg, in: &plan.weeks[weekIndex].days[dayIndex].exercises[exerciseIndex])
      }
    }

    func setReference(planID: UUID, lift: String, kg: Double) {
      updatePlan(id: planID) { PlanEditing.setReference(in: &$0, for: lift, kg: kg) }
    }

    func renameBlock(planID: UUID, blockIndex: Int, name: String) {
      updatePlan(id: planID) { PlanEditing.renameBlock(in: &$0, blockIndex: blockIndex, to: name) }
    }

    func deleteBlock(planID: UUID, blockIndex: Int) {
      updatePlan(id: planID) { PlanEditing.deleteBlock(in: &$0, blockIndex: blockIndex) }
    }

    func deleteWeek(planID: UUID, weekNumber: Int) {
      updatePlan(id: planID) { PlanEditing.deleteWeek(in: &$0, weekNumber: weekNumber) }
    }

    func deleteDay(planID: UUID, weekNumber: Int, dayName: String) {
      updatePlan(id: planID) { PlanEditing.deleteDay(in: &$0, weekNumber: weekNumber, dayName: dayName) }
    }

    func deleteSet(
      planID: UUID, weekNumber: Int, dayName: String, exerciseIndex: Int, setIndex: Int
    ) {
      updatePlan(id: planID) { plan in
        guard let weekIndex = plan.weeks.firstIndex(where: { $0.number == weekNumber }),
          let dayIndex = plan.weeks[weekIndex].days.firstIndex(where: { $0.name == dayName }),
          plan.weeks[weekIndex].days[dayIndex].exercises.indices.contains(exerciseIndex)
        else { return }
        PlanEditing.deleteSet(
          from: &plan.weeks[weekIndex].days[dayIndex].exercises[exerciseIndex], at: setIndex)
      }
    }

    func renameExercise(
      planID: UUID, weekNumber: Int, dayName: String, exerciseIndex: Int, name: String
    ) {
      let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { return }
      let oldName = plans.first { $0.id == planID }?
        .plan.weeks.first { $0.number == weekNumber }?
        .days.first { $0.name == dayName }?
        .exercises[safe: exerciseIndex]?.lift
      guard oldName != trimmed else { return }
      updatePlan(id: planID) { plan in
        PlanEditing.renameExercise(
          in: &plan, weekNumber: weekNumber, dayName: dayName,
          exerciseIndex: exerciseIndex, to: trimmed
        )
      }
      if let oldName, var links = supersetLinksByPlan[planID] {
        links = links.map { link in
          guard link.weekNumber == weekNumber, link.dayName == dayName else { return link }
          return SupersetLink(
            weekNumber: link.weekNumber,
            dayName: link.dayName,
            firstLift: link.firstLift == oldName ? trimmed : link.firstLift,
            secondLift: link.secondLift == oldName ? trimmed : link.secondLift
          )
        }
        supersetLinksByPlan[planID] = links
        persistPreferences()
      }
    }

    func deleteExercise(planID: UUID, weekNumber: Int, dayName: String, exerciseIndex: Int) {
      updatePlan(id: planID) { plan in
        guard let weekIndex = plan.weeks.firstIndex(where: { $0.number == weekNumber }),
          let dayIndex = plan.weeks[weekIndex].days.firstIndex(where: { $0.name == dayName }),
          plan.weeks[weekIndex].days[dayIndex].exercises.indices.contains(exerciseIndex),
          plan.weeks[weekIndex].days[dayIndex].exercises.count > 1
        else { return }
        plan.weeks[weekIndex].days[dayIndex].exercises.remove(at: exerciseIndex)
      }
    }

    // MARK: - Plan options & supersets

    func setSupersetsAllowed(_ allowed: Bool, for planID: UUID) {
      supersetsAllowedByPlan[planID] = allowed
      persistPreferences()
    }

    func toggleSupersetLink(
      planID: UUID, weekNumber: Int, dayName: String, firstLift: String, secondLift: String
    ) {
      var links = supersetLinksByPlan[planID] ?? []
      let link = SupersetLink(
        weekNumber: weekNumber, dayName: dayName, firstLift: firstLift, secondLift: secondLift)
      if let index = links.firstIndex(of: link) {
        links.remove(at: index)
      } else {
        links.append(link)
      }
      supersetLinksByPlan[planID] = links
      persistPreferences()
    }

    // MARK: - Settings

    func setGlobalAdjustmentEnabled(_ enabled: Bool) {
      settings.isEnabledGlobally = enabled
      persistSettings()
    }

    func setReductionPercentagePoints(_ points: Double) {
      settings.reductionPercentagePoints = min(max(points, 0.5), 50)
      persistSettings()
    }

    func setDefaultRestSeconds(_ seconds: Int) {
      settings.defaultRestSeconds = max(0, seconds)
      persistSettings()
    }

    func setCountdownSeconds(_ seconds: Int) {
      settings.countdownSeconds = max(0, seconds)
      persistSettings()
    }

    func setSoundCuesEnabled(_ enabled: Bool) {
      settings.soundCuesEnabled = enabled
      persistSettings()
    }

    func setHapticCuesEnabled(_ enabled: Bool) {
      settings.hapticCuesEnabled = enabled
      persistSettings()
    }

    func setRoundingStepKg(_ kg: Double) {
      settings.roundingStepKg = kg > 0 ? kg : 0.5
      persistSettings()
    }

    @discardableResult
    func recordBodyWeight(_ kg: Double, at date: Date = Date()) -> Bool {
      guard settings.recordBodyWeight(kg, at: date) else { return false }
      persistSettings()
      return true
    }

    func restartPlanCycle(id: UUID) {
      updatePlan(id: id) { plan in
        guard let restarted = try? PlanCycle.restart(plan) else { return }
        plan = restarted
      }
    }

    // MARK: - Sessions

    func startSession(for stored: StoredPlan, weekNumber: Int, dayName: String) -> ActiveSession? {
      let bodyweight = settings.latestBodyWeightKg ?? 0
      let context = LoadContext(
        references: stored.plan.references,
        bodyweightKg: bodyweight,
        totalLoadReferenceLifts: stored.plan.totalLoadReferenceLifts,
        referenceBodyweightByLift: stored.plan.totalLoadReferenceBodyweights
      )
      let planLogs = logs.filter { $0.planID == stored.id }
      do {
        let log = try SessionLog.start(
          plan: stored.plan, planID: stored.id, weekNumber: weekNumber, dayName: dayName,
          context: context,
          roundingStepKg: settings.roundingStepKg,
          settings: settings,
          logs: planLogs
        )
        logs.append(log)
        persistLog(log)
        return ActiveSession(id: log.id, planID: stored.id, log: log)
      } catch {
        alertMessage = "Could not start the session: \(error)"
        return nil
      }
    }

    /// Records the weight/reps actually completed for one set of an in-progress
    /// session. Target snapshots are immutable; only actuals are filled in.
    func updateSessionSet(
      id: UUID, exerciseIndex: Int, setIndex: Int, weightKg: Double, reps: Int
    ) {
      guard let logIndex = logs.firstIndex(where: { $0.id == id }) else { return }
      logs[logIndex].recordSet(
        exerciseIndex: exerciseIndex,
        setIndex: setIndex,
        actualKg: max(0, weightKg),
        actualReps: max(1, reps)
      )
      persistLog(logs[logIndex])
    }

    func completeSession(id: UUID, at date: Date = Date()) {
      guard let index = logs.firstIndex(where: { $0.id == id }),
        logs[index].completedAt == nil
      else { return }
      logs[index].completedAt = date
      if logs[index].endedAt == nil { logs[index].endedAt = date }
      persistLog(logs[index])
    }

    // MARK: - Persistence helpers

    private func sortedPlans(_ items: [StoredPlan]) -> [StoredPlan] {
      items.sorted {
        $0.plan.name.localizedCaseInsensitiveCompare($1.plan.name) == .orderedAscending
      }
    }

    private func persistPlan(_ plan: Plan, id: UUID) {
      guard let planRepository else { return }
      let previous = planSaveChain
      planSaveChain = Task { [weak self] in
        _ = await previous?.value
        let message = await Task.detached(priority: .utility) {
          do {
            try planRepository.save(plan, id: id)
            return nil as String?
          } catch {
            return "Could not save the plan: \(error)"
          }
        }.value
        if let message { self?.alertMessage = message }
      }
    }

    private func persistLog(_ log: SessionLog) {
      guard let logRepository else { return }
      let previous = logSaveChain
      logSaveChain = Task { [weak self] in
        _ = await previous?.value
        let message = await Task.detached(priority: .utility) {
          do {
            try logRepository.save(log)
            return nil as String?
          } catch {
            return "Could not save the session: \(error)"
          }
        }.value
        if let message { self?.alertMessage = message }
      }
    }

    private func persistSettings() {
      guard let settingsRepository else { return }
      let snapshot = settings
      let previous = settingsSaveChain
      settingsSaveChain = Task { [weak self] in
        _ = await previous?.value
        let message = await Task.detached(priority: .utility) {
          do {
            try settingsRepository.save(snapshot)
            return nil as String?
          } catch {
            return "Could not save settings: \(error)"
          }
        }.value
        if let message { self?.alertMessage = message }
      }
    }

    // MARK: - Local shell preferences

    private func key(_ name: String) -> String { "workouttracker.shell.\(name)" }

    private func loadPreferences() {
      if let raw = defaults.string(forKey: key("activePlanID")),
        let id = UUID(uuidString: raw)
      {
        activePlanID = id
      }
      let decoder = JSONDecoder()
      if let data = defaults.data(forKey: key("archivedPlanIDs")),
        let rawIDs = try? decoder.decode([String].self, from: data)
      {
        archivedPlanIDs = Set(rawIDs.compactMap(UUID.init(uuidString:)))
      }
      if let data = defaults.data(forKey: key("supersetsAllowed")),
        let rawMap = try? decoder.decode([String: Bool].self, from: data)
      {
        var map: [UUID: Bool] = [:]
        for (rawID, value) in rawMap {
          if let id = UUID(uuidString: rawID) { map[id] = value }
        }
        supersetsAllowedByPlan = map
      }
      if let data = defaults.data(forKey: key("supersetLinks")),
        let rawMap = try? decoder.decode([String: [SupersetLink]].self, from: data)
      {
        var map: [UUID: [SupersetLink]] = [:]
        for (rawID, value) in rawMap {
          if let id = UUID(uuidString: rawID) { map[id] = value }
        }
        supersetLinksByPlan = map
      }
    }

    private func persistPreferences() {
      let encoder = JSONEncoder()
      if let activePlanID {
        defaults.set(activePlanID.uuidString, forKey: key("activePlanID"))
      } else {
        defaults.removeObject(forKey: key("activePlanID"))
      }
      if let data = try? encoder.encode(archivedPlanIDs.map(\.uuidString).sorted()) {
        defaults.set(data, forKey: key("archivedPlanIDs"))
      }
      var allowedMap: [String: Bool] = [:]
      for (id, value) in supersetsAllowedByPlan { allowedMap[id.uuidString] = value }
      if let data = try? encoder.encode(allowedMap) {
        defaults.set(data, forKey: key("supersetsAllowed"))
      }
      var linksMap: [String: [SupersetLink]] = [:]
      for (id, value) in supersetLinksByPlan { linksMap[id.uuidString] = value }
      if let data = try? encoder.encode(linksMap) {
        defaults.set(data, forKey: key("supersetLinks"))
      }
    }
  }
#endif

extension Array {
  subscript(safe index: Int) -> Element? {
    indices.contains(index) ? self[index] : nil
  }
}
