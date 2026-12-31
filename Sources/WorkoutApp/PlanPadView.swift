import Foundation

#if canImport(SwiftUI)
  import SwiftUI
  import WorkoutCore

  /// iPad three-column plan editor: blocks/weeks sidebar | days | day editor.
  /// Uses the standard iPadOS navigation bar (no custom chrome) per the approved
  /// mockup.
  struct PlanPadView: View {
    @ObservedObject var model: AppShellModel

    @State private var selectedBlockIndex = 0
    @State private var selectedWeekNumber: Int?
    @State private var selectedDayName: String?
    @State private var showingNewPlan = false
    @State private var showingAddBlock = false
    @State private var newBlockName = ""
    @State private var isEditingPlan = false
    @State private var columnVisibility = NavigationSplitViewVisibility.all

    private var plan: Plan? {
      model.activePlan?.plan
    }

    private var blocks: [PlanBlock] {
      guard let plan else { return [] }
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

    private var selectedDay: TrainingDay? {
      guard let week = selectedWeek else { return nil }
      if let selectedDayName,
        let match = week.days.first(where: { $0.name == selectedDayName })
      {
        return match
      }
      return week.days.first
    }

    var body: some View {
      NavigationSplitView(columnVisibility: $columnVisibility) {
        sidebar
      } content: {
        daysColumn
      } detail: {
        detailColumn
      }
      .navigationSplitViewStyle(.balanced)
      .sheet(isPresented: $showingNewPlan) {
        NewPlanSheet(model: model) {
          resetSelection()
          isEditingPlan = false
        }
      }
      .alert("Add Block", isPresented: $showingAddBlock) {
        TextField("Block name", text: $newBlockName)
        Button("Add") {
          let name = newBlockName
          newBlockName = ""
          guard let stored = model.activePlan,
            let updated = model.addBlock(toPlanID: stored.id, named: name)
          else { return }
          let updatedBlocks = PlanEditing.blocks(in: updated)
          selectedBlockIndex = max(0, updatedBlocks.count - 1)
          selectedWeekNumber = updatedBlocks.last?.weeks.first?.number
          selectedDayName = updatedBlocks.last?.weeks.first?.days.first?.name
        }
        Button("Cancel", role: .cancel) { newBlockName = "" }
      } message: {
        Text("Adds a four-week block copying the last week's days.")
      }
    }

    // MARK: - Sidebar (blocks and weeks)

    private var sidebar: some View {
      List {
        if let stored = model.activePlan {
          Section {
            if isEditingPlan {
              EditableNameField("Plan name", value: stored.plan.name) { newName in
                model.renamePlan(id: stored.id, to: newName)
              }
              .font(.headline)
            } else {
              Text(stored.plan.name)
                .font(.headline)
            }
            Text(ShellFormatting.planSummary(stored.plan))
              .font(.caption)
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

          ForEach(blocks) { block in
            Section {
              if isEditingPlan {
                HStack {
                  EditableNameField("Block name", value: block.name) { newName in
                    model.renameBlock(
                      planID: stored.id, blockIndex: block.index, name: newName)
                  }
                  .font(.subheadline.weight(.semibold))
                  Button(role: .destructive) {
                    model.deleteBlock(planID: stored.id, blockIndex: block.index)
                    selectedBlockIndex = 0
                    selectedWeekNumber = nil
                    selectedDayName = nil
                  } label: {
                    Image(systemName: "trash")
                  }
                  .buttonStyle(.borderless)
                  .accessibilityLabel("Delete Block")
                }
              }
              ForEach(block.weeks, id: \.number) { week in
                HStack {
                  Button {
                    selectedBlockIndex = block.index
                    selectedWeekNumber = week.number
                    selectedDayName = week.days.first?.name
                  } label: {
                    HStack {
                      Text("Week \(week.number)")
                        .foregroundStyle(.primary)
                      Spacer()
                      Text("\(week.days.count) day\(week.days.count == 1 ? "" : "s")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                  }
                  .buttonStyle(.plain)
                  if isEditingPlan {
                    Button(role: .destructive) {
                      model.deleteWeek(planID: stored.id, weekNumber: week.number)
                      selectedWeekNumber = nil
                      selectedDayName = nil
                    } label: {
                      Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Delete Week \(week.number)")
                  }
                }
                .listRowBackground(
                  selectedWeek?.number == week.number && safeBlockIndex == block.index
                    ? Color.orange.opacity(0.15) : Color.clear
                )
              }
            } header: {
              Text(ShellFormatting.blockDisplayName(block.name))
            }
          }
        } else {
          ContentUnavailableView(
            "No active plan",
            systemImage: "list.bullet.rectangle",
            description: Text("Create a plan or activate one from the archive.")
          )
        }

        Section {
          Button {
            newBlockName = "Block \(blocks.count + 1)"
            showingAddBlock = true
          } label: {
            Label("Add Block", systemImage: "square.stack.3d.up")
          }
          .disabled(model.activePlan == nil)

          Button {
            guard let stored = model.activePlan,
              let updated = model.addWeek(toPlanID: stored.id, blockIndex: safeBlockIndex)
            else { return }
            let updatedBlocks = PlanEditing.blocks(in: updated)
            if updatedBlocks.indices.contains(safeBlockIndex) {
              selectedWeekNumber = updatedBlocks[safeBlockIndex].weeks.last?.number
            }
          } label: {
            Label("Add Week", systemImage: "calendar.badge.plus")
          }
          .disabled(blocks.isEmpty)
        } header: {
          Text("Add")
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

          Button {
            showingNewPlan = true
          } label: {
            Image(systemName: "plus")
          }
          .accessibilityLabel("New Plan")
        }
      }
    }

    // MARK: - Days column

    private var daysColumn: some View {
      Group {
        if let stored = model.activePlan, let week = selectedWeek, let block = selectedBlock {
          List {
            Section {
              VStack(alignment: .leading, spacing: 2) {
                Text(stored.plan.name)
                  .font(.headline)
                Text("\(ShellFormatting.blockDisplayName(block.name)) · Week \(week.number)")
                  .font(.subheadline)
                  .foregroundStyle(.secondary)
              }
            }
            Section {
              ForEach(Array(week.days.enumerated()), id: \.offset) { _, day in
                HStack {
                  Button {
                    selectedDayName = day.name
                  } label: {
                    HStack {
                      VStack(alignment: .leading, spacing: 2) {
                        Text(day.name)
                          .foregroundStyle(.primary)
                        Text(ShellFormatting.daySummary(day))
                          .font(.caption)
                          .foregroundStyle(.secondary)
                      }
                      Spacer()
                      if selectedDay?.name == day.name {
                        Image(systemName: "checkmark")
                          .foregroundStyle(.tint)
                      }
                    }
                  }
                  .buttonStyle(.plain)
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
                .listRowBackground(
                  selectedDay?.name == day.name ? Color.orange.opacity(0.12) : Color.clear
                )
              }
              Button {
                let previousNames = Set(week.days.map(\.name))
                model.addDay(planID: stored.id, weekNumber: week.number)
                if let updatedDays = model.plans.first(where: { $0.id == stored.id })?
                  .plan.weeks.first(where: { $0.number == week.number })?.days,
                  let added = updatedDays.last(where: { !previousNames.contains($0.name) })
                {
                  selectedDayName = added.name
                }
              } label: {
                Label("Add Day", systemImage: "plus")
              }
            } header: {
              HStack {
                Text(ShellFormatting.weekBlockTitle(week: week))
                Spacer()
                Text("\(week.days.count) day\(week.days.count == 1 ? "" : "s")")
              }
            } footer: {
              Text("Add Day copies the last entered day's values.")
            }
          }
        } else {
          ContentUnavailableView(
            "No week selected",
            systemImage: "calendar",
            description: Text("Choose a block and week in the sidebar.")
          )
        }
      }
      .navigationTitle(selectedWeek.map { "Week \($0.number)" } ?? "Days")
      .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Detail column

    @ViewBuilder
    private var detailColumn: some View {
      if let planID = model.activePlan?.id, let week = selectedWeek, let day = selectedDay {
        NavigationStack {
          DayEditorView(
            model: model, planID: planID, weekNumber: week.number, dayName: day.name,
            initialEditing: isEditingPlan
          )
          .id("\(week.number)-\(day.name)-\(isEditingPlan)")
        }
      } else {
        ContentUnavailableView(
          "Select a day",
          systemImage: "dumbbell",
          description: Text("Pick a day to edit its exercises.")
        )
      }
    }

    private func resetSelection() {
      selectedBlockIndex = 0
      selectedWeekNumber = nil
      selectedDayName = nil
    }
  }
#endif
