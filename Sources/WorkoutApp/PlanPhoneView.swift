import Foundation

#if canImport(SwiftUI)
  import SwiftUI
  import WorkoutCore
  import WorkoutStore

  struct PlanView: View {
    @ObservedObject var model: AppShellModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
      if horizontalSizeClass == .regular {
        PlanPadView(model: model)
      } else {
        PlanPhoneView(model: model)
      }
    }
  }

  struct PlanPhoneView: View {
    @ObservedObject var model: AppShellModel

    @State private var selectedBlockIndex = 0
    @State private var selectedWeekNumber: Int?
    @State private var showingNewPlan = false
    @State private var showingAddBlock = false
    @State private var newBlockName = ""
    @State private var isEditingPlan = false

    private var blocks: [PlanBlock] {
      guard let plan = model.activePlan?.plan else { return [] }
      return PlanEditing.blocks(in: plan)
    }

    private var safeBlockIndex: Int {
      guard !blocks.isEmpty else { return 0 }
      return min(max(selectedBlockIndex, 0), blocks.count - 1)
    }

    private var selectedBlock: PlanBlock? {
      guard blocks.indices.contains(safeBlockIndex) else { return nil }
      return blocks[safeBlockIndex]
    }

    private var selectedWeek: PlanWeek? {
      guard let block = selectedBlock else { return nil }
      if let selectedWeekNumber,
        let match = block.weeks.first(where: { $0.number == selectedWeekNumber })
      {
        return match
      }
      return block.weeks.first
    }

    var body: some View {
      NavigationStack {
        Group {
          if let stored = model.activePlan {
            planList(stored: stored, plan: stored.plan)
          } else if model.isLoading {
            ProgressView()
          } else {
            emptyState
          }
        }
        .navigationTitle("Plan")
        .toolbar {
          ToolbarItemGroup(placement: .topBarTrailing) {
            if model.activePlan != nil {
              Button(isEditingPlan ? "Done" : "Edit") {
                isEditingPlan.toggle()
              }
            }
            NavigationLink {
              ArchivedPlansView(model: model)
            } label: {
              Image(systemName: "archivebox")
            }
            .accessibilityLabel("Archived Plans")

            Menu {
              Button {
                showingNewPlan = true
              } label: {
                Label("New Plan", systemImage: "doc.badge.plus")
              }
              if let stored = model.activePlan {
                Divider()
                Button {
                  newBlockName = "Block \(blocks.count + 1)"
                  showingAddBlock = true
                } label: {
                  Label("Add Block", systemImage: "square.stack.3d.up")
                }
                Button {
                  addWeek(toPlanID: stored.id)
                } label: {
                  Label("Add Week", systemImage: "calendar.badge.plus")
                }
                .disabled(blocks.isEmpty)
              }
            } label: {
              Image(systemName: "plus")
            }
            .accessibilityLabel("Add")
          }
        }
        .sheet(isPresented: $showingNewPlan) {
          NewPlanSheet(model: model) {
            selectedBlockIndex = 0
            selectedWeekNumber = nil
            isEditingPlan = false
          }
        }
        .alert("Add Block", isPresented: $showingAddBlock) {
          TextField("Block name", text: $newBlockName)
          Button("Add") {
            let name = newBlockName
            newBlockName = ""
            if let stored = model.activePlan,
              let updated = model.addBlock(toPlanID: stored.id, named: name)
            {
              let updatedBlocks = PlanEditing.blocks(in: updated)
              selectedBlockIndex = max(0, updatedBlocks.count - 1)
              selectedWeekNumber = updatedBlocks.last?.weeks.first?.number
            }
          }
          Button("Cancel", role: .cancel) { newBlockName = "" }
        } message: {
          Text("Adds a four-week block copying the last week's days.")
        }
        .onChange(of: model.activePlan?.id) { _, _ in
          selectedBlockIndex = 0
          selectedWeekNumber = nil
          isEditingPlan = false
        }
      }
    }

    private var emptyState: some View {
      VStack(spacing: 14) {
        Image(systemName: "list.bullet.rectangle")
          .font(.system(size: 44))
          .foregroundStyle(.secondary)
        Text("No active plan")
          .font(.headline)
        Text("Create a plan or activate one from the archive.")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
        Button("Add Plan") {
          showingNewPlan = true
        }
        .buttonStyle(.borderedProminent)
      }
      .padding()
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func planList(stored: StoredPlan, plan: Plan) -> some View {
      List {
        Section {
          if isEditingPlan {
            EditableNameField("Plan name", value: plan.name) { newName in
              model.renamePlan(id: stored.id, to: newName)
            }
            .font(.headline)
          } else {
            Text(plan.name)
              .font(.headline)
          }
          Text(ShellFormatting.planSummary(plan))
            .font(.subheadline)
            .foregroundStyle(.secondary)
          Toggle(
            "Allow Supersets",
            isOn: Binding(
              get: { model.supersetsAllowed(for: stored.id) },
              set: { model.setSupersetsAllowed($0, for: stored.id) }
            )
          )
        } header: {
          Text("Active Plan")
        }

        if !blocks.isEmpty {
          Section {
            Picker("Block", selection: blockSelectionBinding) {
              ForEach(blocks) { block in
                Text(block.name).tag(block.index)
              }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))

            weekStrip
              .listRowBackground(Color.clear)
              .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 6, trailing: 0))

            if isEditingPlan, let block = selectedBlock {
              HStack {
                EditableNameField("Block name", value: block.name) { newName in
                  model.renameBlock(
                    planID: stored.id, blockIndex: block.index, name: newName)
                }
                Button(role: .destructive) {
                  model.deleteBlock(planID: stored.id, blockIndex: block.index)
                  selectedBlockIndex = 0
                  selectedWeekNumber = nil
                } label: {
                  Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Delete Block")
              }
            }
            if isEditingPlan, let week = selectedWeek {
              HStack {
                Text("Delete selected week (W\(week.number))")
                  .font(.subheadline)
                  .foregroundStyle(.secondary)
                Spacer()
                Button(role: .destructive) {
                  model.deleteWeek(planID: stored.id, weekNumber: week.number)
                  selectedWeekNumber = nil
                } label: {
                  Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Delete Week \(week.number)")
              }
            }
          }

          if let week = selectedWeek {
            Section {
              ForEach(Array(week.days.enumerated()), id: \.offset) { _, day in
                HStack {
                  NavigationLink {
                    DayEditorView(
                      model: model, planID: stored.id, weekNumber: week.number, dayName: day.name,
                      initialEditing: isEditingPlan
                    )
                  } label: {
                    VStack(alignment: .leading, spacing: 2) {
                      Text(day.name)
                      Text(ShellFormatting.daySummary(day))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                  }
                  if isEditingPlan {
                    Button(role: .destructive) {
                      model.deleteDay(
                        planID: stored.id, weekNumber: week.number, dayName: day.name)
                    } label: {
                      Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Delete \(day.name)")
                  }
                }
              }
              if isEditingPlan {
                Button {
                  model.addDay(planID: stored.id, weekNumber: week.number)
                } label: {
                  Label("Add Day", systemImage: "plus")
                }
              }
            } header: {
              HStack {
                Text(ShellFormatting.weekBlockTitle(week: week))
                Spacer()
                Text("\(week.days.count) day\(week.days.count == 1 ? "" : "s")")
              }
            }
          }
        }
      }
    }

    private var blockSelectionBinding: Binding<Int> {
      Binding(
        get: { safeBlockIndex },
        set: { newValue in
          selectedBlockIndex = newValue
          selectedWeekNumber = nil
        }
      )
    }

    private var weekStrip: some View {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
          if let block = selectedBlock {
            ForEach(block.weeks, id: \.number) { week in
              let active = selectedWeek?.number == week.number
              Button {
                selectedWeekNumber = week.number
              } label: {
                Text("W\(week.number)")
                  .font(.subheadline.weight(active ? .semibold : .regular))
                  .foregroundStyle(active ? Color.white : Color.primary)
                  .padding(.horizontal, 18)
                  .padding(.vertical, 8)
                  .background(
                    active ? Color.orange : Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                  )
              }
              .buttonStyle(.plain)
            }
          }
        }
        .padding(.horizontal, 2)
      }
      .defaultScrollAnchor(.center)
      .frame(maxWidth: .infinity)
    }

    private func addWeek(toPlanID planID: UUID) {
      guard let updated = model.addWeek(toPlanID: planID, blockIndex: safeBlockIndex) else { return }
      let updatedBlocks = PlanEditing.blocks(in: updated)
      if updatedBlocks.indices.contains(safeBlockIndex) {
        selectedWeekNumber = updatedBlocks[safeBlockIndex].weeks.last?.number
      }
    }
  }

  // MARK: - Archived plans

  struct ArchivedPlansView: View {
    @ObservedObject var model: AppShellModel

    var body: some View {
      Group {
        if model.archivedPlans.isEmpty {
          ContentUnavailableView(
            "No archived plans",
            systemImage: "archivebox",
            description: Text("Plans you archive appear here.")
          )
        } else {
          List {
            Section {
              ForEach(model.archivedPlans, id: \.id) { stored in
                NavigationLink {
                  ArchivedPlanDetailView(model: model, planID: stored.id)
                } label: {
                  VStack(alignment: .leading, spacing: 2) {
                    Text(stored.plan.name)
                    Text(
                      "\(stored.plan.weeks.count) week\(stored.plan.weeks.count == 1 ? "" : "s") · \(ShellFormatting.sessionCountText(model.logs(forPlan: stored.id).count))"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                  }
                }
              }
            } header: {
              HStack {
                Text("Archived Plans")
                Spacer()
                Text(
                  "\(model.archivedPlans.count) plan\(model.archivedPlans.count == 1 ? "" : "s")"
                )
              }
            }
          }
        }
      }
      .navigationTitle("Archived Plans")
      .navigationBarTitleDisplayMode(.inline)
    }
  }

  struct ArchivedPlanDetailView: View {
    @ObservedObject var model: AppShellModel
    let planID: UUID

    @Environment(\.dismiss) private var dismiss
    @State private var showingDelete = false

    private var stored: StoredPlan? {
      model.plans.first { $0.id == planID }
    }

    var body: some View {
      Group {
        if let stored {
          let planLogs = model.logs(forPlan: planID)
          let blockCount = PlanEditing.blocks(in: stored.plan).count
          List {
            Section {
              VStack(alignment: .leading, spacing: 2) {
                Text(
                  "\(stored.plan.weeks.count) weeks · \(blockCount) block\(blockCount == 1 ? "" : "s") · \(ShellFormatting.sessionCountText(planLogs.count))"
                )
                if let last = planLogs.last {
                  Text("Last session \(ShellFormatting.logDate(last.startedAt))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
              }
              .padding(.vertical, 2)
            }

            Section("Actions") {
              Button {
                model.makeActive(id: planID)
                dismiss()
              } label: {
                actionLabel(
                  title: "Make Active", subtitle: "Use this plan for Today and Log"
                )
              }

              Button {
                model.useAsBase(id: planID)
                dismiss()
              } label: {
                actionLabel(
                  title: "Use as Base", subtitle: "Start a new plan copied from this one"
                )
              }
            }

            Section {
              Button(role: .destructive) {
                showingDelete = true
              } label: {
                Text("Delete Plan")
                  .frame(maxWidth: .infinity)
              }
            } header: {
              Text("Delete")
            } footer: {
              Text(
                "Deleting also removes the \(planLogs.count) session\(planLogs.count == 1 ? "" : "s") logged with this plan."
              )
            }
          }
          .confirmationDialog(
            "Delete \(stored.plan.name)?",
            isPresented: $showingDelete,
            titleVisibility: .visible
          ) {
            Button("Delete Plan", role: .destructive) {
              model.deletePlan(id: planID)
              dismiss()
            }
            Button("Cancel", role: .cancel) {}
          } message: {
            Text("This also removes its logged sessions.")
          }
        } else {
          ContentUnavailableView(
            "Plan unavailable",
            systemImage: "archivebox",
            description: Text("This plan is no longer archived.")
          )
        }
      }
      .navigationTitle(stored?.plan.name ?? "Archived Plan")
      .navigationBarTitleDisplayMode(.inline)
    }

    private func actionLabel(title: String, subtitle: String) -> some View {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .foregroundStyle(.tint)
        Text(subtitle)
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
#endif
